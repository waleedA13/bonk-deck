--!strict
-- Which sounds the pack screen starts (#111), read off the timeline so a sound stays on its motion when the timing
-- changes. Names only: the takes are SoundManifest entries (#181), and Sfx.play is silent until they exist.
-- Pure; PacksController plays what this returns. Spec: tests/unit/client/ui/Packs/PacksSounds.spec.luau

local PacksTiming = require(script.Parent.PacksTiming)

local PacksSounds = {}

type Cue = { t: number, name: string }

local HINTS = table.freeze({ ["#9AA3AD"] = "HintMid", ["#3B8CFF"] = "HintBased", ["#A24CFF"] = "HintGoated" })

-- Layer -> the sound its first row in a phase starts.
local VEND = table.freeze({ MachineRoot = "PackShake", PackDrop = "PackDrop", Bits = "PackOpen" })
local FLIP = table.freeze({ Edge = "CardFlip", NewCell = "LevelUp" })
local GOATED = table.freeze({
	Card = "RevealGoatedBuild",
	Pop = "RevealGoatedSlam",
	Stars = "Confetti",
	Foil = "FoilShine",
})
local FLIPS: { [string]: { [string]: string } } = table.freeze({
	FlipMid = table.freeze({ Pop = "RevealMid" }),
	FlipBased = table.freeze({ Card = "RevealBasedTease", Pop = "RevealBased" }),
	FlipGoated = GOATED,
	FlipGoatedQuick = table.freeze({
		Card = "RevealGoatedBuildShort",
		Pop = GOATED.Pop,
		Stars = GOATED.Stars,
		Foil = GOATED.Foil,
	}),
})

local function build(rows: string): { Cue }
	if rows == "Idle" then
		return {} -- these rows start over every 2 s, so PacksController loops the hum instead
	elseif rows == "Summary" then
		return { { t = 0, name = "Summary" } }
	end
	local cues: { Cue }, done: { [string]: boolean } = {}, {}
	local function add(name: string?, t: number)
		if name and not done[name] then
			done[name] = true
			table.insert(cues, { t = t, name = name })
		end
	end
	local own: { [string]: string }? = FLIPS[rows]
	for _, r in (PacksTiming :: any)[rows] :: { PacksTiming.Row } do -- in time order
		if own then
			add(own[r.layer], r.t0)
			add((FLIP :: any)[r.layer], r.t0)
		else
			-- the pack is heard when it lands in the tray, not when it lets go
			add((VEND :: any)[r.layer], if r.layer == "PackDrop" then r.t1 else r.t0)
			if r.layer == "Leak" and r.tint then
				add((HINTS :: any)[r.tint], r.t0)
			end
		end
	end
	return cues
end

local CUES: { [string]: { Cue } } = {}
-- Every sound of the show itself, which a skip cuts short.
local show: { string } = {}
for rows in PacksTiming :: any do
	CUES[rows] = build(rows)
	for _, cue in CUES[rows] do
		if rows ~= "Summary" and not table.find(show, cue.name) then
			table.insert(show, cue.name)
		end
	end
end
PacksSounds.SHOW = table.freeze(show)

-- The sounds that start after `from` and up to `to`, in a phase's local time.
function PacksSounds.between(rows: string, from: number, to: number, levelUp: boolean): { string }
	local names: { string } = {}
	local cues: { Cue } = CUES[rows] or {}
	for _, cue in cues do
		if cue.t > from and cue.t <= to and (levelUp or cue.name ~= "LevelUp") then
			table.insert(names, cue.name)
		end
	end
	return names
end

return table.freeze(PacksSounds)
