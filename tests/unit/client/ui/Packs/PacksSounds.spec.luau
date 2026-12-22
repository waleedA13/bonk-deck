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

	it("builds up and slams for a Goated card", function()
		expect(PacksSounds.between("FlipGoated", -1, 0, false)).toEqual({ "RevealGoatedBuild" })
		local slam = start("FlipGoated", "Bits")
		expect(table.find(PacksSounds.between("FlipGoated", slam - 0.01, slam, false), "RevealGoatedSlam")).never.toBeNil()
	end)

	it("starts the summary once and is quiet for rows it doesn't know", function()
		expect(PacksSounds.between("Summary", -1, 60, false)).toEqual({ "Summary" })
		expect(PacksSounds.between("Nope", -1, 60, false)).toEqual({})
	end)
end)
