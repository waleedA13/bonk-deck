--!strict
-- Spec for src/client/ui/CardBar/HandClient.luau: the switch (#105). The remotes and the bar need a real client; that
-- part is checked in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HandClient = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.HandClient)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("HandClient.start", function()
	it("builds nothing while hands are off", function()
		-- the specs run on a server, which has no LocalPlayer, so building the bar would throw
		expect(function()
			HandClient.start(false)
		end).never.toThrow()
	end)
end)
