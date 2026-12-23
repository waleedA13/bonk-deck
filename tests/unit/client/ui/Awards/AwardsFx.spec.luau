--!strict
-- Which picture of its sheet a moving trophy shows (#25). Pure.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AwardsFx = require(StarterPlayer.StarterPlayerScripts.Client.ui.Awards.AwardsFx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("AwardsFx.frame", function()
	it("starts every trophy in its calm pose", function()
		for turn = 0, 5 do
			expect(AwardsFx.frame(0, turn)).toBe(0)
		end
	end)

	it("plays all sixteen pictures in order, then rests in the calm pose", function()
		local seen = {}
		for step = 0, 200 do -- 4 s, before the second round
			local frame = AwardsFx.frame(step / 50, 0)
			if frame ~= seen[#seen] then
				table.insert(seen, frame)
			end
		end
		expect(#seen).toBe(17)
		for i = 1, 16 do
			expect(seen[i]).toBe(i - 1)
		end
		expect(seen[17]).toBe(0)
	end)

	it("never moves more than two of the six trophies at once", function()
		for step = 0, 1000 do
			local moving = 0
			for turn = 0, 5 do
				if AwardsFx.frame(step / 50, turn) > 0 then
					moving += 1
				end
			end
			expect(moving).toBeLessThanOrEqual(2)
		end
	end)
end)
