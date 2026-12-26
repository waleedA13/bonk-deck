--!strict
-- The dodge charges you have left (#12, #23): how full each pip is, and that they follow the player's attributes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local DodgePips = require(StarterPlayer.StarterPlayerScripts.Client.ui.DodgePips)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

local RECHARGE = DodgeRules.Config.RechargeSeconds

describe("DodgePips.levels", function()
	it("is full for each charge you have", function()
		expect(DodgePips.levels(2, 0, 100)).toEqual({ 1, 1 })
	end)

	it("fills the next one while it recharges, one at a time", function()
		expect(DodgePips.levels(1, 100 + RECHARGE / 2, 100)).toEqual({ 1, 0.5 })
		expect(DodgePips.levels(0, 100 + RECHARGE / 4, 100)).toEqual({ 0.75, 0 })
	end)

	it("never reads as full before the server gives the charge back", function()
		expect(DodgePips.levels(1, 100, 101)[2] < 1).toBe(true)
	end)
end)

describe("DodgePips on screen", function()
	local folder: Folder
	local player: Folder -- stands in for the Player: only its attributes are read
	beforeEach(function()
		folder = Instance.new("Folder")
		player = Instance.new("Folder")
		player:SetAttribute("DodgeCharges", 2)
		player:SetAttribute("DodgeRechargeAt", 0)
	end)
	afterEach(function()
		folder:Destroy()
		player:Destroy()
	end)

	local function fills(holder: Frame): { number }
		local list = {}
		for i = 1, DodgeRules.Config.MaxCharges do
			local fill = (holder:FindFirstChild(`Pip{i}`) :: Frame):FindFirstChild("Fill") :: Frame
			table.insert(list, fill.Size.X.Scale)
		end
		return list
	end

	it("follows a dodge and its recharge", function()
		local holder = DodgePips.new(folder, player)
		expect(fills(holder)).toEqual({ 1, 1 })
		player:SetAttribute("DodgeRechargeAt", Workspace:GetServerTimeNow() + RECHARGE)
		player:SetAttribute("DodgeCharges", 1)
		task.wait(0.3)
		local now = fills(holder)
		expect(now[1]).toBe(1)
		expect(now[2] > 0 and now[2] < 0.5).toBe(true)
		player:SetAttribute("DodgeCharges", 2)
		player:SetAttribute("DodgeRechargeAt", 0)
		task.wait()
		expect(fills(holder)).toEqual({ 1, 1 })
	end)

	it("takes no taps, so the button under it still works", function()
		local holder = DodgePips.new(folder, player)
		expect(holder.Active).toBe(false)
		expect(holder.Interactable).toBe(false)
	end)
end)
