--!strict
-- Curse visuals (#23): finding the target's body, a player's character or a bot's model.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, afterEach = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.afterEach

local CurseFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseFx)

describe("CurseFx.characterOf", function()
	local folder: Folder? = nil

	afterEach(function()
		if folder then
			folder:Destroy()
			folder = nil
		end
	end)

	it("finds a bot's body by its BotId, since a bot has no Player", function()
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		local other = Instance.new("Model")
		other:SetAttribute("BotId", -4)
		other.Parent = bots
		local body = Instance.new("Model")
		body:SetAttribute("BotId", -5)
		body.Parent = bots
		bots.Parent = Workspace
		folder = bots
		expect(CurseFx.characterOf(-5)).toBe(body)
	end)

	it("returns nil for no target or an unknown id", function()
		expect(CurseFx.characterOf(nil)).toBeNil()
		expect(CurseFx.characterOf(-99)).toBeNil()
	end)
end)
