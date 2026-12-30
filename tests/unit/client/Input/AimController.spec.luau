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
local AimRules = require(StarterPlayer.StarterPlayerScripts.Client.Input.AimRules)

-- What auto-fire is told about `model`: the point to check and how wide it is, or nil while it isn't a target.
local function aimAt(model: Model): any
	local positions, models, widths = (AimController :: any).targetsOf(nil)
	local index = table.find(models, model)
	return if index then { at = positions[index], width = if widths then widths[index] else nil } else nil
end

describe("AimController.targetsOf", function()
	local folder: Folder
	local body: Model
	local root: Part
	local humanoid: Humanoid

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

	it("aims at a standing bot's chest, an R15 body wide", function()
		expect(aimAt(body)).toEqual({ at = Vector3.new(10, 6, -20), width = AimRules.Config.BodyWidth })
	end)

	it("lets go of a bot that is knocked out", function()
		expect(aimAt(body)).never.toBeNil()
		body:SetAttribute("Ragdolled", true)
		expect(aimAt(body)).toBeNil()
	end)

	it("lets go of a bot with no health left", function()
		expect(aimAt(body)).never.toBeNil()
		humanoid.Health = 0
		expect(aimAt(body)).toBeNil()
	end)

	it("skips a bot whose root part hasn't loaded", function()
		expect(aimAt(body)).never.toBeNil()
		root.Parent = nil
		expect(aimAt(body)).toBeNil()
	end)
end)

-- The range's targets are no players and no bots: without this, auto-fire never shot at one on a phone.
describe("AimController.targetsOf in the Practice Range (#24)", function()
	local board = Instance.new("Model")
	local spot = Vector3.new(0, 3.4, -20)

	afterEach(function()
		AimController.practiceTargets = nil
	end)

	it("aims at a target that stands, as wide as the range says it is, and lets go once it is down", function()
		local standing: { any } = { { model = board, at = spot, width = 3.6 } }
		(AimController :: any).practiceTargets = function()
			return standing
		end
		expect(aimAt(board)).toEqual({ at = spot, width = 3.6 })
		standing = {}
		expect(aimAt(board)).toBeNil()
	end)
end)
