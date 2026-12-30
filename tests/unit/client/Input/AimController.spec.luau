--!strict
-- Who auto-fire may shoot at: bots as well as players, but only while they stand. The aim maths is in
-- AimRules.spec.luau. A person testing in Studio is a target too, so each spec asks about its own bot only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local AimController = require(StarterPlayer.StarterPlayerScripts.Client.Input.AimController)

describe("AimController.targetsOf", function()
	local folder: Folder
	local body: Model
	local root: Part
	local humanoid: Humanoid

	-- The point auto-fire checks on the bot, or nil while it isn't a target.
	local function aimPoint(): Vector3?
		local positions, models = AimController.targetsOf(nil :: any)
		local index = table.find(models, body)
		return if index then positions[index] else nil
	end

	beforeEach(function()
		folder = Instance.new("Folder")
		folder.Name = "Bots"
		body = Instance.new("Model")
		body:SetAttribute("BotId", -4)
		root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Position = Vector3.new(10, 5, -20)
		root.Parent = body
		humanoid = Instance.new("Humanoid")
		humanoid.Parent = body
		body.Parent = folder
		folder.Parent = Workspace
	end)

	afterEach(function()
		folder:Destroy()
	end)

	it("aims at a standing bot's chest", function()
		expect(aimPoint()).toEqual(Vector3.new(10, 6, -20))
	end)

	it("lets go of a bot that is knocked out", function()
		expect(aimPoint()).never.toBeNil()
		body:SetAttribute("Ragdolled", true)
		expect(aimPoint()).toBeNil()
	end)

	it("lets go of a bot with no health left", function()
		expect(aimPoint()).never.toBeNil()
		humanoid.Health = 0
		expect(aimPoint()).toBeNil()
	end)

	it("skips a bot whose root part hasn't loaded", function()
		expect(aimPoint()).never.toBeNil()
		root.Parent = nil
		expect(aimPoint()).toBeNil()
	end)
end)

-- The range's targets are no players and no bots: without this, auto-fire never shot at one on a phone.
describe("AimController.targetsOf in the Practice Range (#24)", function()
	local board = Instance.new("Model")
	local spot = Vector3.new(0, 3.4, -20)

	local function aimPoint(): Vector3?
		local positions, models = AimController.targetsOf(nil :: any)
		local index = table.find(models, board)
		return if index then positions[index] else nil
	end

	afterEach(function()
		(AimController :: any).practiceTargets = nil
	end)

	it("aims at a target that stands, where the range says its middle is, and lets go once it is down", function()
		local standing = { [board] = spot }
		(AimController :: any).practiceTargets = function()
			return standing
		end
		expect(aimPoint()).toEqual(spot)
		standing = {}
		expect(aimPoint()).toBeNil()
	end)
end)
