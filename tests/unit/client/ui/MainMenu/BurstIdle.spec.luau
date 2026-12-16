--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local BurstIdle = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.BurstIdle)

describe("BurstIdle", function()
	it("loops without a seam: every list of keys runs the whole loop and ends where it began", function()
		expect(#BurstIdle.sprites > 0).toBe(true)
		for _, sprite in BurstIdle.sprites do
			for _, keys in { sprite.move, sprite.fade } do
				local first, last = keys[1], keys[#keys]
				expect(first[1]).toBe(0)
				for i = 2, #keys do
					expect(keys[i][1] > keys[i - 1][1]).toBe(true)
				end
				if #keys > 1 then
					expect(last[1]).toBe(BurstIdle.seconds)
					for column = 2, #first - 1 do
						expect(last[column]).toBe(first[column])
					end
				end
			end
		end
	end)
end)
