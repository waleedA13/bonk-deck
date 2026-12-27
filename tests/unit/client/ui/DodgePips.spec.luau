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

describe("DodgePips.tint", function()
	it("is one colour when ready or spent, two while it fills, each state its own", function()
		local ready, spent, half = DodgePips.tint(1), DodgePips.tint(0), DodgePips.tint(0.5)
		expect(#ready.Keypoints).toBe(2)
		expect(#half.Keypoints).toBe(4)
		expect(half.Keypoints[4].Value).toEqual(spent.Keypoints[1].Value)
		expect(half.Keypoints[1].Value).never.toEqual(ready.Keypoints[1].Value)
		expect(ready.Keypoints[1].Value).never.toEqual(spent.Keypoints[1].Value)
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

	local function tint(holder: Frame, i: number): ColorSequence
		local pip = holder:FindFirstChild(`Pip{i}`) :: ImageLabel
		return (pip:FindFirstChildOfClass("UIGradient") :: UIGradient).Color
	end

	it("follows a dodge and its recharge", function()
		local holder = DodgePips.new(folder, player)
		expect(tint(holder, 2)).toEqual(DodgePips.tint(1))
		player:SetAttribute("DodgeRechargeAt", Workspace:GetServerTimeNow() + RECHARGE)
		player:SetAttribute("DodgeCharges", 1)
		task.wait(0.3)
		expect(tint(holder, 1)).toEqual(DodgePips.tint(1))
		local edge = tint(holder, 2).Keypoints[2].Time
		expect(edge > DodgePips.tint(0.001).Keypoints[2].Time).toBe(true)
		expect(edge < DodgePips.tint(0.5).Keypoints[2].Time).toBe(true)
		player:SetAttribute("DodgeCharges", 2)
		player:SetAttribute("DodgeRechargeAt", 0)
		task.wait()
		expect(tint(holder, 2)).toEqual(DodgePips.tint(1))
	end)

	it("rests once the charge is due, though the server never says so (you left the match)", function()
		player:SetAttribute("DodgeCharges", 1)
		player:SetAttribute("DodgeRechargeAt", Workspace:GetServerTimeNow() + 0.1)
		local holder = DodgePips.new(folder, player)
		task.wait(0.3)
		local gradient = holder:FindFirstChildWhichIsA("UIGradient", true) :: UIGradient
		local mine = ColorSequence.new(Color3.new(1, 0, 1))
		gradient.Color = mine
		task.wait(0.1)
		expect(gradient.Color).toEqual(mine) -- nothing draws over it any more
	end)

	it("takes no taps, so the button under it still works", function()
		local holder = DodgePips.new(folder, player)
		expect(holder.Active).toBe(false)
		expect(holder.Interactable).toBe(false)
	end)
end)
