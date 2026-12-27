--!strict
-- Banana Drop's peels (#66). CombatService drops one on each accepted dodge of a player whose build has the drop
-- (`CardBuild.dodgeDrops`) and runs `step` on every combat step. Each peel is checked with a server overlap query
-- (`GetPartBoundsInBox` over the peel, up to TriggerHeight), never `Touched`: the owner of a character simulates it
-- and could fake or hide its touches. The first combatant found on it who isn't its dropper and can slip (the
-- caller decides: alive, not spinning, not frozen) slips, and the peel is used up.
-- Limits for low-end phones: at most MaxPerPlayer peels per player (a new one removes that player's oldest), each
-- gone after LifetimeSeconds, all cleared on every round phase change (RoundService.onPhase, wired in
-- init.server.luau) and a player's own on leave (CombatService.forget).
-- The peel is a PLACEHOLDER: one plain anchored part that blocks nothing (no collide, query or touch), so shots,
-- bots and the floor rays ignore it. Its model, colour and any squash or sound belong to feel and world / art.
-- Spec: tests/unit/server/Movement/BananaPeels.spec.luau

local BananaPeels = {}

BananaPeels.Config = table.freeze({
	placeholder = true, -- numbers for the balance pass (#26)
	MaxPerPlayer = 3,
	LifetimeSeconds = 10,
	Size = Vector3.new(1.6, 0.3, 1.6),
	Color = Color3.fromHex("#FFD23F"), -- PLACEHOLDER banana yellow until art replaces the part
	TriggerSize = Vector3.new(2.5, 2, 2.5), -- the box a foot must reach: the peel's footprint, ankle high
	-- Room for every part of several characters (a ragdolled body on a peel shouldn't hide a live one).
	MaxPartsPerQuery = 64,
	-- After a spin or a fridge freeze (#244), no new slip for this long, so they can't chain into a stunlock
	-- (CombatService).
	SlipGraceSeconds = 0.5,
})

-- `box`: the trigger box's centre (ankle high over the floor point), kept so a step builds no CFrame.
export type Peel = { owner: number, spinSeconds: number, expiresAt: number, part: BasePart, box: CFrame }
export type Slip = { victim: number, owner: number, spinSeconds: number, position: Vector3 }

local peels: { Peel } = {} -- oldest first
local NO_SLIPS: { Slip } = table.freeze({})

local folder: Folder? = nil
local function container(): Folder
	if not folder or folder.Parent ~= workspace then
		local made = Instance.new("Folder")
		made.Name = "BananaPeels"
		made.Parent = workspace
		folder = made
	end
	return folder :: Folder
end

local function removeAt(index: number)
	local peel = table.remove(peels, index)
	if peel then
		peel.part:Destroy()
	end
end

function BananaPeels.countOf(owner: number): number
	local count = 0
	for _, peel in peels do
		if peel.owner == owner then
			count += 1
		end
	end
	return count
end

-- Drops a peel of `owner` lying on the floor point `at`, gone at `now + LifetimeSeconds`.
function BananaPeels.drop(owner: number, at: Vector3, spinSeconds: number, now: number): Peel
	local c = BananaPeels.Config
	if BananaPeels.countOf(owner) >= c.MaxPerPlayer then
		for i, peel in peels do
			if peel.owner == owner then
				removeAt(i)
				break
			end
		end
	end
	local part = Instance.new("Part")
	part.Name = "BananaPeel"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = c.Color
	part.Size = c.Size
	part.CFrame = CFrame.new(at + Vector3.new(0, c.Size.Y / 2, 0))
	part:SetAttribute("Owner", owner)
	part.Parent = container()
	local peel: Peel = {
		owner = owner,
		spinSeconds = spinSeconds,
		expiresAt = now + c.LifetimeSeconds,
		part = part,
		box = CFrame.new(at + Vector3.new(0, c.TriggerSize.Y / 2, 0)),
	}
	table.insert(peels, peel)
	return peel
end

-- Removes expired peels, then finds who stepped on the rest. `params` should include only characters;
-- `slipper(part)` returns the combatant id of a part's character if that combatant can slip now, else nil.
-- Each combatant slips on at most one peel per step. Returns the slips (the peels they used are gone).
function BananaPeels.step(now: number, params: OverlapParams, slipper: (BasePart) -> number?): { Slip }
	if #peels == 0 then
		return NO_SLIPS -- a quiet step allocates nothing
	end
	local c = BananaPeels.Config
	-- Built on the first slip only: a step with peels but no slip allocates nothing but the query results.
	local slips: { Slip }? = nil
	local slipped: { [number]: boolean }? = nil
	params.MaxParts = c.MaxPartsPerQuery
	for i = #peels, 1, -1 do
		local peel = peels[i]
		if now >= peel.expiresAt then
			removeAt(i)
			continue
		end
		for _, part in workspace:GetPartBoundsInBox(peel.box, c.TriggerSize, params) do
			local victim = slipper(part)
			if victim and victim ~= peel.owner and not (slipped and slipped[victim]) then
				local list, seen = slips or {}, slipped or {}
				slips, slipped = list, seen
				seen[victim] = true
				table.insert(list, {
					victim = victim,
					owner = peel.owner,
					spinSeconds = peel.spinSeconds,
					position = peel.box.Position - Vector3.new(0, c.TriggerSize.Y / 2, 0),
				})
				removeAt(i)
				break
			end
		end
	end
	return slips or NO_SLIPS
end

function BananaPeels.clearOwner(owner: number)
	for i = #peels, 1, -1 do
		if peels[i].owner == owner then
			removeAt(i)
		end
	end
end

function BananaPeels.clear()
	for i = #peels, 1, -1 do
		removeAt(i)
	end
end

return BananaPeels
