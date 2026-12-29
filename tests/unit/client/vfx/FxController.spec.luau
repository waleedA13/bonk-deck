--!strict
-- What a HitLanded sets off. A test server has no LocalPlayer, so onHitLanded throws at the first piece that needs one:
-- what is checked here has to come before that.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardPieceFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardPieceFx)
local CurseFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseFx)
local FxController = require(StarterPlayer.StarterPlayerScripts.Client.vfx.FxController)
local ShieldPopFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ShieldPopFx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local BOT = -715 -- no other spec's bot

describe("FxController.onHitLanded and card shields", function()
	local bots: Folder
	local body: Model

	beforeEach(function()
		bots = Instance.new("Folder")
		bots.Name = "Bots"
		body = Instance.new("Model")
		body:SetAttribute("BotId", BOT)
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = body
		body.PrimaryPart = root
		body.Parent = bots
		bots.Parent = workspace
	end)
	afterEach(function()
		ShieldPopFx.clear(body)
		bots:Destroy()
	end)

	local function hit(shieldLeft: number?)
		pcall(
			FxController.onHitLanded,
			{
				shotId = 1,
				attacker = -716,
				victim = BOT,
				weaponId = "StarterPistol",
				position = Vector3.new(0, 1, 0),
				shieldLeft = shieldLeft,
			} :: any
		)
	end

	it("shows the shield of whoever was hit, and ends it on the hit that breaks it", function()
		hit(18)
		expect(ShieldPopFx.shieldLeft(body)).toBe(18)
		hit(6)
		expect(ShieldPopFx.shieldLeft(body)).toBe(6)
		hit(0)
		expect(ShieldPopFx.isActive(body)).toBe(false)
	end)

	it("breaks a shield nobody saw before, when one hit takes all of it", function()
		hit(0)
		local root = body:FindFirstChild("HumanoidRootPart") :: Instance
		expect(root:FindFirstChild("ShieldPopFxBreak")).never.toBeNil()
	end)

	it("shows nothing on a body without a shield", function()
		hit(nil)
		expect(ShieldPopFx.isActive(body)).toBe(false)
	end)
end)

describe("FxController.shapes", function()
	it("warms the cards' models with the guns, so a match's first card shows its mesh in time", function()
		local before = ReplicatedStorage:FindFirstChild("CardModels")
		local models = before or Instance.new("Folder")
		local flame = Instance.new("Part")
		flame.Parent = models
		models.Name = "CardModels"
		models.Parent = ReplicatedStorage
		local found = table.find(FxController.shapes(), flame)
		flame:Destroy()
		if before == nil then
			models:Destroy()
		end
		expect(found ~= nil).toBe(true)
	end)
end)

describe("FxController.dropGone", function()
	it("lets go of a bot whose body is gone, and keeps bots that are here and every player", function()
		local here = Instance.new("Model")
		here.Parent = workspace
		local bodies: { [number]: any } = {}
		for id, character in { [BOT] = Instance.new("Model"), [BOT - 1] = here, [7] = Instance.new("Model") } do
			bodies[id] = { character = character, spawnedAt = 0, freeAt = 0 }
		end
		FxController.dropGone(bodies)
		here:Destroy()
		expect(bodies[BOT]).toBeNil()
		expect(bodies[BOT - 1]).never.toBeNil()
		expect(bodies[7]).never.toBeNil() -- a player's goes when they leave
	end)
end)

describe("FxController.showShield", function()
	local gui: Folder
	local body: Model

	beforeEach(function()
		gui = Instance.new("Folder")
		body = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = body
		body.Parent = workspace
	end)
	afterEach(function()
		ShieldPopFx.clear(body)
		body:Destroy()
		gui:Destroy()
	end)

	it("puts your shield's number on screen in a round, and takes it away after it", function()
		FxController.showShield(body, 30, true, gui)
		expect(ShieldPopFx.chipText(gui)).toBe("+30")
		FxController.showShield(body, 30, false, gui)
		expect(ShieldPopFx.chipText(gui)).toBeNil()
	end)

	it("leaves a loss to the hit, which knows where it landed", function()
		FxController.showShield(body, 30, true, gui)
		FxController.showShield(body, 12, true, gui)
		expect(ShieldPopFx.shieldLeft(body)).toBe(30)
	end)

	it("follows the server when no hit explains the loss: a new life without the card", function()
		FxController.showShield(body, 30, true, gui)
		FxController.showShield(body, 12, true, gui, true)
		expect(ShieldPopFx.shieldLeft(body)).toBe(12)
		FxController.showShield(body, 0, true, gui, true)
		expect(ShieldPopFx.chipText(gui)).toBeNil()
	end)

	it("shows nothing without a shield", function()
		FxController.showShield(body, 0, true, gui)
		FxController.showShield(body, nil, true, gui)
		expect(ShieldPopFx.isActive(body)).toBe(false)
	end)
end)

describe("FxController at the end of a match", function()
	local phase: any
	local models: Folder

	local function curse()
		pcall(
			FxController.onCurseState,
			{
				target = BOT,
				curses = { { cardId = "ButterFingers", endsAt = workspace:GetServerTimeNow() + 60, usesLeft = 1 } },
			} :: any
		)
	end

	beforeEach(function()
		phase = workspace:GetAttribute("RoundPhase")
		workspace:SetAttribute("RoundPhase", "Round")
		models = Instance.new("Folder")
		models.Name = "CardModels"
		local pack = Instance.new("Model")
		pack.Name = "PackCards"
		local butter = Instance.new("Part")
		butter.Name = "Butter"
		butter.Parent = pack
		pack.Parent = models
		models.Parent = ReplicatedStorage
	end)
	afterEach(function()
		workspace:SetAttribute("RoundPhase", phase)
		CurseFx.stop()
		CardPieceFx.stop()
		models:Destroy()
	end)

	it("takes a Curse's look off with the match, and no reload during the awards puts it back", function()
		curse()
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
		pcall(FxController.matchOver)
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		task.wait(0.1) -- the Curse's own step would put it back: the server lets a Curse run past the match
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		workspace:SetAttribute("RoundPhase", "MatchEnd")
		curse()
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
	end)
end)
