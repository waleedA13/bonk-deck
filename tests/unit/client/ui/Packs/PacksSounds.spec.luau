--!strict
-- The pack screen's sounds (#111, takes in #181): each one starts on the motion it belongs to, once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Packs = StarterPlayer.StarterPlayerScripts.Client.ui.Packs
local PacksSounds = require(Packs.PacksSounds)
local PacksTiming = require(Packs.PacksTiming)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function start(rows: string, layer: string): number
	for _, r in (PacksTiming :: any)[rows] :: { PacksTiming.Row } do
		if r.layer == layer then
			return r.t0
		end
	end
	error(`{rows} has no {layer}`)
end

describe("PacksSounds.between", function()
	it("rips on the frame the pack bursts", function()
		for _, rows in { "VendMid", "VendBased", "VendGoated" } do
			local t = start(rows, "Bits")
			expect(PacksSounds.between(rows, t - 0.01, t, false)).toEqual({ "PackOpen" })
			expect(PacksSounds.between(rows, t, t + 0.01, false)).toEqual({})
		end
	end)

	it("hints one colour at a time, as far as the best card and no further", function()
		local function hints(rows: string): { string }
			local found = {}
			for _, name in PacksSounds.between(rows, -1, 60, false) do
				if string.sub(name, 1, 4) == "Hint" then
					table.insert(found, name)
				end
			end
			return found
		end
		expect(hints("VendMid")).toEqual({ "HintMid" })
		expect(hints("VendBased")).toEqual({ "HintMid", "HintBased" })
		expect(hints("VendGoated")).toEqual({ "HintMid", "HintBased", "HintGoated" })
	end)

	it("plays the level up only when a card levels up", function()
		expect(table.find(PacksSounds.between("FlipMid", -1, 60, true), "LevelUp")).never.toBeNil()
		expect(table.find(PacksSounds.between("FlipMid", -1, 60, false), "LevelUp")).toBeNil()
	end)

	it("plays each card's sounds on its own moments", function()
		local WANT: { [string]: { { any } } } = {
			FlipMid = { { 0.16, "CardFlip" }, { 0.24, "RevealMid" } },
			FlipBased = { { 0, "RevealBasedTease" }, { 0.49, "CardFlip" }, { 0.6, "RevealBased" } },
			FlipGoated = {
				{ 0, "RevealGoatedBuild" },
				{ 1.2, "CardFlip" },
				{ 1.3, "RevealGoatedSlam" },
				{ 1.38, "Confetti" },
				{ 1.46, "FoilShine" },
			},
			FlipGoatedQuick = {
				{ 0, "RevealGoatedBuildShort" }, -- the long one would run over the hit
				{ 0.365, "CardFlip" },
				{ 0.43, "RevealGoatedSlam" },
				{ 0.51, "Confetti" },
				{ 0.59, "FoilShine" },
			},
		}
		for rows, cues in WANT do
			local all = {}
			for _, cue in cues do
				expect(PacksSounds.between(rows, cue[1] - 0.005, cue[1] + 0.001, false)).toEqual({ cue[2] })
				table.insert(all, cue[2])
			end
			expect(PacksSounds.between(rows, -1, 60, false)).toEqual(all)
		end
	end)

	it("lets a skip silence everything the show plays, but not the summary or the machine", function()
		for rows in PacksTiming :: any do
			local show = rows ~= "Summary" and rows ~= "Idle"
			for _, name in PacksSounds.between(rows, -1, 60, true) do
				expect(table.find(PacksSounds.SHOW, name) ~= nil).toBe(show)
			end
		end
	end)

	it("has no sound to start over while the machine waits: its hum loops in PacksController", function()
		expect(PacksSounds.between("Idle", -1, 60, false)).toEqual({})
	end)

	it("starts the summary once and is quiet for rows it doesn't know", function()
		expect(PacksSounds.between("Summary", -1, 60, false)).toEqual({ "Summary" })
		expect(PacksSounds.between("Nope", -1, 60, false)).toEqual({})
	end)
end)
