--!strict
-- Playing cards on a living body (#105): HandService with the real combat. Max health and shield cards work at once
-- and once only (hatimthegoat-ui, 2026-12-22); the draft's setBuild still waits for the next character.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local HandService = require(ServerScriptService.Server.Hands.HandService)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local BASE = Vector3.new(-3000, 50, 600)
local clock = 200000
local nextId = 710000
local made: { { player: any, model: Model } } = {}

type Body = { id: number, player: any, model: Model, humanoid: Humanoid }

local function newModel(): Model
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = BASE
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	return model
end

local function humanoidOf(model: Model): Humanoid
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	assert(humanoid, "the rig has no Humanoid")
	return humanoid
end

local function body(cards: { string }, character: string?): Body
	nextId += 1
	local model = newModel()
	local attributes: { [string]: any } = {}
	local player: any = {
		UserId = nextId,
		Character = model,
		GetNetworkPing = function(_self)
			return 0
		end,
		SetAttribute = function(_self, key: string, value: any)
			attributes[key] = value
		end,
		GetAttribute = function(_self, key: string)
			return attributes[key]
		end,
	}
	table.insert(made, { player = player, model = model })
	CombatService.track(nextId, model, player, clock)
	HandService.give(nextId, { deck = cards, pile = {}, cards = table.clone(cards), character = character })
	return { id = nextId, player = player, model = model, humanoid = humanoidOf(model) }
end

local function play(b: Body, cardId: string): (boolean, string?)
	clock += 1
	return HandService.playCard(b.player, { cardId = cardId })
end

local function hurt(b: Body, damage: number)
	CombatService.hazardHits("FoodLauncher", damage, BASE, clock, { { victim = b.id } })
end

beforeEach(function()
	HandService.use({
		enabled = function()
			return true
		end,
		clock = function()
			return clock
		end,
		inRound = function()
			return true
		end,
		alive = CombatService.canFight,
		cardWeapon = WeaponStats.cardWeapon,
		levelsOf = function()
			return nil
		end,
		setBuild = CombatService.setBuild,
		sendHand = function() end,
		sendPlayed = function() end,
		log = function() end,
	})
end)

afterEach(function()
	for _, entry in made do
		HandService.forget(entry.player.UserId)
		CombatService.forget(entry.player)
		entry.model:Destroy()
	end
	table.clear(made)
	clock += 1000
end)

describe("a max health card played mid-round", function()
	it("raises max health and health by the same amount at once", function()
		local b = body({ "ThiccSkin" }, "PaperPlateArmor")
		hurt(b, 60)
		expect((play(b, "PaperPlateArmor"))).toBe(true)
		expect(b.humanoid.MaxHealth).toBeCloseTo(140, 3)
		expect(b.humanoid.Health).toBeCloseTo(80, 3)
		play(b, "ThiccSkin")
		expect(b.humanoid.MaxHealth).toBeCloseTo(155, 3)
		expect(b.humanoid.Health).toBeCloseTo(95, 3)
	end)

	it("gives nothing again when any later card is played, or when that play is refused", function()
		local b = body({ "Zoomies", "BiggerMag", "ButterFingers" }, "PaperPlateArmor")
		play(b, "PaperPlateArmor")
		hurt(b, 100)
		for _, id in { "Zoomies", "BiggerMag", "PaperPlateArmor", "ButterFingers" } do
			play(b, id)
			expect(b.humanoid.MaxHealth).toBeCloseTo(140, 3)
			expect(b.humanoid.Health).toBeCloseTo(40, 3)
		end
	end)

	it("keeps the health until the next body when the round ends, then starts that one at 100", function()
		local b = body({ "ThiccSkin", "Zoomies" })
		play(b, "ThiccSkin")
		HandService.endRound()
		expect(b.humanoid.MaxHealth).toBeCloseTo(115, 3)
		local nextModel = newModel()
		b.player.Character = nextModel
		CombatService.track(b.id, nextModel, b.player, clock)
		local humanoid = humanoidOf(nextModel)
		expect(humanoid.MaxHealth).toBe(100)
		play(b, "Zoomies")
		expect(humanoid.MaxHealth).toBe(100)
		nextModel:Destroy()
	end)
end)

describe("a shield card played mid-round", function()
	it("gives its shield at once, on top of what is left, and never again", function()
		local card = Cards.get("BubbleWrapArmor") :: Cards.Card
		local full = CardBuild.roundStartShield(CardBuild.new({ card }))
		local b = body({ "BubbleWrapArmor", "BubbleWrapArmor", "Zoomies" })
		expect(b.player:GetAttribute("Shield")).toBe(0)
		play(b, "BubbleWrapArmor")
		expect(b.player:GetAttribute("Shield")).toBe(full)
		hurt(b, 10)
		expect(b.humanoid.Health).toBe(100)
		play(b, "Zoomies")
		expect(b.player:GetAttribute("Shield")).toBe(full - 10)
		play(b, "BubbleWrapArmor")
		expect(b.player:GetAttribute("Shield")).toBe(2 * full - 10)
		hurt(b, 2 * full)
		expect(b.player:GetAttribute("Shield")).toBe(0)
		expect(b.humanoid.Health).toBe(90)
	end)
end)

describe("playing on a body that is down", function()
	it("is refused from the hit that knocks the player out, and can't bring them back", function()
		local b = body({ "ThiccSkin" })
		hurt(b, 500)
		expect({ play(b, "ThiccSkin") } :: { any }).toEqual({ false, "NotAlive" } :: { any })
		expect(b.humanoid.Health <= 0).toBe(true)
		-- even a build set straight into combat
		CombatService.setBuild(b.id, CardBuild.new({ Cards.get("ThiccSkin") :: Cards.Card }), clock, true)
		expect(b.humanoid.Health <= 0).toBe(true)
	end)
end)

describe("a weapon card played mid-round (#177)", function()
	it("puts the weapon in slot 2 at once and refuses a second one", function()
		local b = body({ "ChickenBlaster", "ChickenBlaster" })
		expect((play(b, "ChickenBlaster"))).toBe(true)
		expect(b.player:GetAttribute("CardWeapon")).toBe("ChickenBlaster")
		expect(b.player:GetAttribute("Weapon")).toBe("ChickenBlaster")
		expect({ play(b, "ChickenBlaster") } :: { any }).toEqual({ false, "WeaponHeld" } :: { any })
		HandService.endRound()
		expect(b.player:GetAttribute("CardWeapon")).toBe("")
	end)
end)

describe("the draft's setBuild (hands off)", function()
	it("still leaves max health, health and shield to the next character", function()
		local b = body({})
		hurt(b, 30)
		local cards: { any } = { Cards.get("ThiccSkin"), Cards.get("BubbleWrapArmor") }
		CombatService.setBuild(b.id, CardBuild.new(cards), clock)
		expect(b.humanoid.MaxHealth).toBe(100)
		expect(b.humanoid.Health).toBe(70)
		expect(b.player:GetAttribute("Shield")).toBe(0)
	end)
end)

return nil
