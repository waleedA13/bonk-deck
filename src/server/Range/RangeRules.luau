--!strict
-- The Practice Range's rules (#24), pure apart from `shield` and `tellClients`. The range is its own place in the
-- experience, reached by teleport from the main menu's Practice Range card and left through its exit pad.
--   isRange   which server this is: the experience's configured range place, or a Studio session with the Workspace
--             flag set (teleports can't reach an unpublished file, so Studio tests the range server this way).
--   tellClients  the two Workspace attributes clients read: `PracticeRange`, whether this is the range (no main menu
--             and no match HUD there), and `PracticeRangeOpen`, whether there is a range place to go to.
--   open      OpenPracticeRange: rate limit first, then an empty payload, then no teleport already on its way, the
--             range place made (NotReady), and the player in the main menu: not in the match nor waiting for a seat
--             (InMatch).
--   leave     LeavePracticeRange: rate limit, empty payload, no teleport on its way, a start place to go back to.
--   The client hears back (RangeTeleportFailed) only for refusals that leave it waiting (`clientReason`); spam, bad
--   payloads and a repeat while a teleport is on its way (the menu stays closed while the trip lands) get no answer.
--   trySpawn  a range player's spawn, tried again when LoadCharacterAsync throws (bounded).
--   nextRackWeapon, inReach   the rack: the next weapon it hands out, and whether the player stands at it (server
--             positions).
--   shield    the range's "no damage from anything": a hidden ForceField, which Humanoid:TakeDamage respects.
-- Spec: tests/unit/server/Range/RangeRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local RangeRules = {}

export type Places = { Start: number, Range: number }
export type Limit = { nextAt: number }
export type Refusal = "RateLimited" | "BadPayload" | "Busy" | "NotReady" | "InMatch"
export type OpenState = {
	rangePlaceId: number, -- 0 while the range place isn't made
	entered: boolean, -- pressed PLAY: in the match or waiting for a seat (RoundService.entered)
	busy: boolean, -- a teleport for this player is on its way
}
export type SpawnDeps = {
	load: () -> (), -- player:LoadCharacterAsync()
	wait: (seconds: number) -> (),
	wanted: () -> boolean, -- still in the server, with no living character
}
export type SpawnResult = "Spawned" | "Cancelled" | "Failed"
export type LeaveState = { startPlaceId: number, busy: boolean }

-- One request per this long. An honest client sends one per tap of the card or step onto the exit pad.
RangeRules.CooldownSeconds = 0.5 -- two a second: room under the client's 1.1 s gap (Range.RangeEntry) for jitter
RangeRules.SpawnTries = 3
RangeRules.SpawnBackoff = table.freeze({ 1, 2 }) -- seconds before the 2nd and 3rd spawn try
-- The first spawn waits this long at most for the save (the saved skin). Over 5: a save the last server still held is
-- read again after ProfileStore's 5 s pause (FIRST_LOAD_REPEAT), so a shorter wait would always miss it.
RangeRules.FirstSpawnWaitSeconds = 8

local SHIELD_NAME = "RangeShield"
local NO_PLACES: Places = table.freeze({ Start = 0, Range = 0 })

-- The start and range place ids of experience `gameId`; zeros for one the config doesn't know.
function RangeRules.placesFor(places: { [number]: Places }, gameId: number): Places
	return places[gameId] or NO_PLACES
end

-- Whether this server is the Practice Range. `studioFlag` is the Workspace attribute (RangeConfig.StudioFlag) and
-- counts only when `isStudio`.
function RangeRules.isRange(
	places: { [number]: Places },
	gameId: number,
	placeId: number,
	isStudio: boolean,
	studioFlag: unknown
): boolean
	if isStudio and studioFlag == true then
		return true
	end
	local rangeId = RangeRules.placesFor(places, gameId).Range
	return rangeId > 0 and placeId == rangeId
end

-- Sets what clients are told about the place they are in, on `world` (Workspace). Clients read `PracticeRange` once,
-- when they start, so it has to be set before the first player joins.
function RangeRules.tellClients(world: Instance, places: { [number]: Places }, gameId: number, inRange: boolean)
	world:SetAttribute("PracticeRange", inRange)
	world:SetAttribute("PracticeRangeOpen", RangeRules.placesFor(places, gameId).Range > 0)
end

-- Both requests carry nothing: the client fires them with no arguments.
function RangeRules.parse(payload: unknown): boolean
	return payload == nil
end

function RangeRules.newLimit(): Limit
	return { nextAt = -math.huge }
end

local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- Counts one request; false while the cooldown (`cooldown` seconds, default CooldownSeconds) runs. A NaN or infinite
-- clock is refused and changes nothing.
function RangeRules.allow(limit: Limit, now: number, cooldown: number?): boolean
	if not finite(now) or now < limit.nextAt then
		return false
	end
	limit.nextAt = now + (cooldown or RangeRules.CooldownSeconds)
	return true
end

-- One OpenPracticeRange request. nil: teleport the player to the range.
function RangeRules.open(limit: Limit, payload: unknown, state: OpenState, now: number): Refusal?
	if not RangeRules.allow(limit, now) then
		return "RateLimited"
	elseif not RangeRules.parse(payload) then
		return "BadPayload"
	elseif state.busy then
		return "Busy"
	elseif state.rangePlaceId <= 0 then
		return "NotReady"
	elseif state.entered then
		return "InMatch"
	end
	return nil
end

-- One LeavePracticeRange request. nil: teleport the player back to the start place.
function RangeRules.leave(limit: Limit, payload: unknown, state: LeaveState, now: number): Refusal?
	if not RangeRules.allow(limit, now) then
		return "RateLimited"
	elseif not RangeRules.parse(payload) then
		return "BadPayload"
	elseif state.busy then
		return "Busy"
	elseif state.startPlaceId <= 0 then
		return "NotReady"
	end
	return nil
end

-- The reason sent back to the client (RangeTeleportFailed) for a refusal, so its menu can open again, or nil for one
-- an honest client never gets (spam, a bad payload, a repeat while a teleport is on its way): those get no answer.
function RangeRules.clientReason(reason: Refusal): Types.RangeTeleportRefusal?
	if reason == "NotReady" then
		return "NotReady"
	elseif reason == "InMatch" then
		return "InMatch"
	end
	return nil
end

-- Spawns a range player (LoadCharacterAsync through `deps.load`), which can throw (an appearance fetch). Tried
-- `SpawnTries` times with `SpawnBackoff` waits, while `deps.wanted` says the player is still here with no living
-- body. "Spawned", "Cancelled" (no longer wanted), or "Failed": the caller sends the player home, as the range has no
-- other way to give them a body (Players.CharacterAutoLoads is off).
function RangeRules.trySpawn(deps: SpawnDeps): SpawnResult
	for try = 1, RangeRules.SpawnTries do
		if not deps.wanted() then
			return "Cancelled"
		end
		local ok, err = pcall(function(): any
			deps.load()
			return nil
		end)
		if ok then
			return "Spawned"
		end
		warn(`[Range] spawn try {try} failed: {err}`)
		if try < RangeRules.SpawnTries then
			deps.wait(RangeRules.SpawnBackoff[try] or RangeRules.SpawnBackoff[#RangeRules.SpawnBackoff])
		end
	end
	return "Failed"
end

-- The weapon the rack hands out next: the one after `held` on the rack, wrapping, or the first when `held` isn't
-- on it.
function RangeRules.nextRackWeapon(held: string, rack: { string }): string
	local index = table.find(rack, held) or 0
	return rack[index % #rack + 1]
end

-- Whether a player whose root is at `root` stands within `reach` studs of the rack at `rack`.
function RangeRules.inReach(root: Vector3, rack: Vector3, reach: number): boolean
	if not (finite(root.X) and finite(root.Y) and finite(root.Z)) then
		return false
	end
	return (root - rack).Magnitude <= reach
end

-- Gives a range character its own hidden ForceField (one, however often it is called). Humanoid:TakeDamage does
-- nothing to a character (a Humanoid with a HumanoidRootPart) that has one, so no shot, hazard or future script can
-- hurt anyone in the range. It is looked up
-- by name, not class: a SpawnLocation's own ForceField goes away after its Duration, this one stays.
function RangeRules.shield(character: Model)
	if character:FindFirstChild(SHIELD_NAME) then
		return
	end
	local field = Instance.new("ForceField")
	field.Name = SHIELD_NAME
	field.Visible = false
	field.Parent = character
end

-- Whether a player's first spawn can go ahead: once their save has loaded or failed (`settled`), so SkinService
-- knows their saved skin, or after FirstSpawnWaitSeconds (`waited`, seconds) at most. A clock that isn't a finite
-- number spawns at once rather than wait forever.
function RangeRules.firstSpawnReady(settled: boolean, waited: number): boolean
	if settled then
		return true
	end
	return not (waited == waited and waited < RangeRules.FirstSpawnWaitSeconds)
end

return table.freeze(RangeRules)
