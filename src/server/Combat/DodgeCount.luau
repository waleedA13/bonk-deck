--!strict
-- How often a dodge meets a shot (#205). The share under fire decides whether the Perfect Dodge card gets built; the
-- share of all dodges is reported next to it.
-- Counted from what the server accepted, never from a client's word, and only for dodges in a running round (combat
-- checks that), because the card would only work there. Bots never dodge, so here they only shoot.
--   Under fire: someone else fired at the dodger within FIRE_SECONDS before or after the dodge. "At" means the shot's
--     line passes within NEAR_STUDS of where the dodger stood when it was fired, as its shooter saw them. The line
--     ends at the weapon's range or the first wall. A shot that ends at the dodger's cover isn't at them, however
--     close the cover is; one that hits the floor at their feet is.
--   Met: a weapon shot reached the dodger inside that dodge's i-frames. Map hazards (`hazardHits`) don't count.
-- A slow shot fired longer ago can still meet a dodge: that one is met without being under fire.
-- RoundService prints `line` after every round, with totals since the server started (server console, F9).
-- Spec: tests/unit/server/Combat/DodgeCount.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local ProjectileMath = require(ReplicatedStorage.Shared.Weapons.ProjectileMath)
local ProjectileSim = require(script.Parent.ProjectileSim)

local FIRE_SECONDS = 1 -- #205's rule
local NEAR_STUDS = 8 -- #205's starting value: change it only if it is clearly wrong, and say so on the issue
local LAG_MS = 140 -- a lagging dodger's ping: 150 ms in Studio's Network Simulator measured 153 to 160
-- When a dodge moves to the totals. Shots change it within about 1.5 s; the rest is slack for a server hitch.
local KEEP_SECONDS = 5

local DodgeCount = {}

type Dodge = {
	id: number,
	at: number, -- server time it was accepted
	lagged: boolean,
	underFire: boolean,
	met: boolean,
}

local function noDodges()
	return { underFire = 0, underFireMet = 0, lagged = 0, laggedMet = 0, all = 0, allMet = 0 }
end

local totals = noDodges()
local recent: { Dodge } = {} -- not in `totals` yet, because a shot can still change them
local firedAt: { [number]: number } = {} -- when the newest shot at each body was fired
local dodgers: { [number]: boolean } = {} -- everyone who dodged under fire

-- Adds one dodge to `sums`: what each number counts.
local function add(sums: typeof(totals), dodge: Dodge)
	local met = if dodge.met then 1 else 0
	sums.all += 1
	sums.allMet += met
	if dodge.underFire then
		sums.underFire += 1
		sums.underFireMet += met
		if dodge.lagged then
			sums.lagged += 1
			sums.laggedMet += met
		end
	end
end

-- Someone fired at `id` at server time `at`.
local function underFire(id: number, at: number)
	for _, dodge in recent do
		if dodge.id == id and math.abs(at - dodge.at) <= FIRE_SECONDS then
			dodge.underFire = true
			dodgers[id] = true
		end
	end
end

-- The server accepted `shot`. `raycast` and `targets` are the ones ProjectileSim.step gets.
function DodgeCount.shot(shot: ProjectileSim.Shot, raycast: ProjectileSim.Raycast, targets: { ProjectileSim.Target })
	local reach = shot.direction * shot.maxRange
	local stop = raycast(shot.origin, reach, shot.radius) or shot.origin + reach
	for _, target in targets do
		local stood = if target.id ~= shot.attacker then target.positionAt(shot.startedAt - shot.rewind) else nil
		if stood then
			-- a capsule from `stood` to `stood`: everything within NEAR_STUDS of that one point
			local nearest = ProjectileMath.segmentCapsule(shot.origin, stop, stood, stood, NEAR_STUDS)
			-- 1: it ended before it got as far as them. With a wall between the two, it hit their cover.
			if nearest and not (nearest == 1 and raycast(stood, stop - stood, 0)) then
				firedAt[target.id] = math.max(firedAt[target.id] or shot.startedAt, shot.startedAt)
				underFire(target.id, shot.startedAt)
			end
		end
	end
end

-- The server accepted `id`'s dodge at server time `t`. `ping` is their round trip in seconds.
function DodgeCount.dodge(id: number, t: number, ping: number)
	for i = #recent, 1, -1 do
		if t - recent[i].at > KEEP_SECONDS then
			add(totals, recent[i])
			table.remove(recent, i)
		end
	end
	for body, at in firedAt do
		if t - at > KEEP_SECONDS then
			firedAt[body] = nil
		end
	end
	table.insert(recent, { id = id, at = t, lagged = ping * 1000 >= LAG_MS, underFire = false, met = false })
	underFire(id, firedAt[id] or -math.huge)
end

-- A weapon shot reached `id` at server time `at` and returned Dodged. It met the dodge whose i-frames were open then,
-- which may not be the newest one: a backdated shot can be processed after the next dodge.
function DodgeCount.met(id: number, at: number)
	for _, dodge in recent do
		if dodge.id == id and at >= dodge.at and at <= dodge.at + DodgeRules.Config.IFrameSeconds then
			dodge.met = true
		end
	end
end

-- Rounded down, so a share under 1 in 5 never reads as 20%.
local function percent(met: number, of: number): number
	return met * 100 // math.max(of, 1)
end

-- The log line. "players" are the people who dodged under fire: #205 asks for at least 3, and 100 dodges under fire.
function DodgeCount.line(): string
	local sums = table.clone(totals)
	for _, dodge in recent do
		add(sums, dodge)
	end
	local players = 0
	for _ in dodgers do
		players += 1
	end
	return string.format(
		"[Combat] dodges under fire: %d of %d met a shot (%d%%), at %d+ ms ping %d of %d (%d%%); all dodges %d of %d (%d%%); %d players",
		sums.underFireMet,
		sums.underFire,
		percent(sums.underFireMet, sums.underFire),
		LAG_MS,
		sums.laggedMet,
		sums.lagged,
		percent(sums.laggedMet, sums.lagged),
		sums.allMet,
		sums.all,
		percent(sums.allMet, sums.all),
		players
	)
end

-- For specs.
function DodgeCount.reset()
	totals = noDodges()
	table.clear(recent)
	table.clear(firedAt)
	table.clear(dodgers)
end

return table.freeze(DodgeCount)
