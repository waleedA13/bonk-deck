--!strict
-- Playing cards on a living body (#105): HandService with the real combat. Max health and shield cards work at once
-- and once only (hatimthegoat-ui, 2026-12-22); the draft's setBuild still waits for the next character.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Config = require(ReplicatedStorage.Shared.Config)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)
local HandService = require(ServerScriptService.Server.Hands.HandService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local BASE = Vector3.new(-3000, 50, 600)
local clock = 200000
local nextId = 710000
local request = 0
local made: { { player: any, model: Model } } = {}

type Body = { id: number, player: any, model: Model, humanoid: Humanoid }

local function newModel(offset: Vector3?): Model
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = BASE + (offset or Vector3.zero)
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

local function body(cards: { string }, character: string?, offset: Vector3?): Body
	nextId += 1
	local model = newModel(offset)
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

local function play(b: Body, cardId: string, target: number?): (boolean, string?)
	clock += 1
	request += 1
	return HandService.playCard(b.player, { cardId = cardId, request = request, target = target })
end

local function hurt(b: Body, damage: number)
	CombatService.hazardHits("FoodLauncher", damage, BASE, clock, { { victim = b.id } })
end

-- As the server starts it, so a Curse that lands reaches combat's attributes. Nobody joins or leaves here.
local nobody: any = { Connect = function() end }
HandService.start({ PlayerAdded = nobody, PlayerRemoving = nobody })

-- What a real server runs on, so a lost link to combat or saved data fails here. Stand-ins: the remotes, the switch, the
-- clock, "in the round" and its end.
beforeEach(function()
	local quiet: any = { FireClient = function() end, FireAllClients = function() end }
	local deps: any = HandService.defaults({ HandState = quiet, CardPlayed = quiet, AimedCurse = quiet }, function(id)
		for _, entry in made do
			if entry.player.UserId == id then
				return entry.player
			end
		end
		return nil
	end)
	deps.enabled = function()
		return true
	end
	deps.inRound = deps.enabled
	deps.clock = function()
		return clock
	end
	deps.roundEndsAt = function()
		return clock + 60
	end
	deps.log = function() end
	HandService.use(deps)
end)

afterEach(function()
	for _, entry in made do
		HandService.forget(entry.player.UserId)
		CombatService.forget(entry.player)
		entry.model:Destroy()
	end
	table.clear(made)
	clock += 1000
	DataRuntime.reset()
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

describe("a card the player has leveled up (#107)", function()
	it("plays at their own level, and at level 1 for someone whose save isn't loaded", function()
		local owner, other = body({ "ThiccSkin" }), body({ "ThiccSkin" })
		DataRuntime.use(
			{
				cardLevels = function(_self: any, player: any): { [string]: number }?
					return if player == owner.player then { ThiccSkin = 5 } else nil
				end,
			} :: any,
			{ cardPicked = function() end } :: any,
			{} :: any
		)
		play(owner, "ThiccSkin")
		play(other, "ThiccSkin")
		local leveled = CardBuild.new({ Cards.get("ThiccSkin") :: Cards.Card }, { ThiccSkin = 5 })
		expect(owner.humanoid.MaxHealth).toBeCloseTo(CardBuild.stat(leveled, "MaxHealth", 100), 3)
		expect(owner.humanoid.MaxHealth > 115).toBe(true)
		expect(other.humanoid.MaxHealth).toBeCloseTo(115, 3)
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

describe("a Curse thrown at someone (#106)", function()
	it("doubles the target's published ReloadTime with Butter Fingers, and a wall in between refuses it", function()
		local thrower = body({ "ButterFingers" })
		local target = body({}, nil, Vector3.new(0, 0, -30))
		CombatService.sample(clock)
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(20, 20, 1)
		wall.Position = BASE + Vector3.new(0, 0, -15)
		wall.Parent = workspace
		local normal = WeaponConfig.Weapons.StarterPistol.ReloadTime

		expect({ play(thrower, "ButterFingers", target.id) } :: { any }).toEqual({ false, "NoSight" } :: { any })
		expect(target.player:GetAttribute("ReloadTime")).toBe(normal)
		wall:Destroy()
		expect((play(thrower, "ButterFingers", target.id))).toBe(true)
		expect(target.player:GetAttribute("ReloadTime")).toBeCloseTo(2 * normal, 6)
		expect(thrower.player:GetAttribute("ReloadTime")).toBe(normal)
		HandService.endRound()
		expect(target.player:GetAttribute("ReloadTime")).toBe(normal)
	end)

	it("reaches as far as Config.Hands.CurseRange", function()
		local thrower = body({ "SauceTrail" })
		local target = body({}, nil, Vector3.new(0, 0, -(Config.Hands.CurseRange + 1)))
		CombatService.sample(clock)
		expect({ play(thrower, "SauceTrail", target.id) } :: { any }).toEqual({ false, "TooFar" } :: { any })
	end)
end)

describe("a weapon card played, then MENU and PLAY (#162, #177)", function()
	it("keeps the weapon for that round only, and its card can be played again in the next one", function()
		local b = body({ "NoodleSniper", "NoodleSniper" })
		expect((play(b, "NoodleSniper"))).toBe(true)
		CombatService.forget(b.player, true) -- MENU
		CombatService.track(b.id, b.model, b.player, clock) -- PLAY
		expect(b.player:GetAttribute("CardWeapon")).toBe("NoodleSniper")
		HandService.endRound()
		expect(b.player:GetAttribute("CardWeapon")).toBe("")
		expect(WeaponStats.cardWeapon(b.id)).toBeNil()
		expect((play(b, "NoodleSniper"))).toBe(true)
	end)
end)

-- What a real server runs on, with only the remotes and the player list replaced: a hand must never reach anyone but
-- its owner, and "in the round" comes from the real round loop.
describe("HandService.defaults", function()
	local ID = -971
	local owner: any = { UserId = ID }
	local sent: { any } = {}
	local function remote(name: string): any
		return {
			FireClient = function(_self, to: any, payload: any)
				table.insert(sent, { name = name, to = to, payload = payload })
			end,
			FireAllClients = function(_self, payload: any)
				table.insert(sent, { name = name, to = "everyone", payload = payload })
			end,
		}
	end
	local function defaults(): any
		table.clear(sent)
		local remotes =
			{ HandState = remote("HandState"), CardPlayed = remote("CardPlayed"), AimedCurse = remote("AimedCurse") }
		return HandService.defaults(remotes, function(id)
			return if id == ID then owner else nil
		end)
	end

	it("sends a hand to its owner only, and to nobody when they are gone", function()
		local deps = defaults()
		deps.sendHand(ID, { cards = { "Zoomies" } })
		expect(#sent).toBe(1)
		expect(sent[1].name).toBe("HandState")
		expect(sent[1].to).toBe(owner)
		deps.sendHand(ID - 1, { cards = { "Zoomies" } })
		expect(#sent).toBe(1)
	end)

	it("sends a Curse to everyone, or to the one player who joins (#106)", function()
		local deps = defaults()
		local payload = { target = 5, immune = true }
		deps.sendCurse(payload)
		deps.sendCurse(payload, ID)
		deps.sendCurse(payload, ID - 1) -- gone already
		expect(#sent).toBe(2)
		expect(sent[1]).toEqual({ name = "AimedCurse", to = "everyone", payload = payload })
		expect(sent[2].name).toBe("AimedCurse")
		expect(sent[2].to).toBe(owner)
	end)

	it("is off with the config's switch", function()
		expect(defaults().enabled()).toBe(false)
	end)

	it("tells the analytics about a player's played card, never a bot's (#331)", function()
		local told: { any } = {}
		local analytics = {
			cardPicked = function(_self, player)
				table.insert(told, player)
			end,
		}
		DataRuntime.use({} :: any, analytics :: any, MatchActivity.new())
		local deps = defaults()
		deps.countPlay(ID)
		deps.countPlay(ID - 1)
		expect(#told).toBe(1)
		expect(told[1]).toBe(owner)
	end)

	it("plays only while the real round loop runs a round, and shows everyone the card but not the hand", function()
		local deps = defaults()
		deps.enabled = function()
			return true
		end
		HandService.use(deps)
		local bodies: { Model } = {}
		for _, id in { ID, ID - 1 } do
			RoundService.addParticipant(id, function(at: CFrame): Model?
				local model = newModel()
				model:PivotTo(at)
				table.insert(bodies, model)
				CombatService.track(id, model)
				return model
			end)
		end
		HandService.give(ID, { deck = {}, pile = {}, cards = { "Zoomies", "BiggerMag" }, character = nil })
		local function ask(cardId: string): { any }
			return { HandService.play(ID, cardId) }
		end
		RoundService.step(workspace:GetServerTimeNow())
		expect(RoundService.phase()).toBe("Intermission")
		expect(ask("Zoomies")).toEqual({ false, "NotInRound" } :: { any })
		for _ = 1, 3 do
			if RoundService.phase() == "Intermission" then
				RoundService.step(RoundService.snapshot().endsAt)
			end
		end
		expect(RoundService.phase()).toBe("Round")
		expect(deps.roundEndsAt()).toBe(RoundService.snapshot().endsAt)
		task.wait() -- spawns run after the listeners
		table.clear(sent)
		expect((HandService.play(ID, "Zoomies"))).toBe(true)
		expect(#sent).toBe(2)
		for _, s in sent do
			expect(`{s.name} to {if s.to == owner then "owner" else s.to}`).toBe(
				if s.name == "HandState" then "HandState to owner" else "CardPlayed to everyone"
			)
			if s.name == "CardPlayed" then
				expect(s.payload).toEqual({ playerId = ID, cardId = "Zoomies" })
			end
		end
		-- nobody has won a round yet, so nobody is behind: the real loop's answer (#205)
		HandService.give(ID, { deck = {}, pile = {}, cards = { "UnderdogArc", "BiggerMag" }, character = nil })
		expect(ask("UnderdogArc")).toEqual({ false, "AddsNothing" } :: { any })
		HandService.give(ID - 5, { deck = {}, pile = {}, cards = { "Zoomies" }, character = nil })
		expect({ HandService.play(ID - 5, "Zoomies") } :: { any }).toEqual({ false, "NotInRound" } :: { any }) -- a hand, but not in the match
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.phase()).toBe("Draft")
		expect(ask("BiggerMag")).toEqual({ false, "NotInRound" } :: { any })

		HandService.forget(ID)
		HandService.forget(ID - 5)
		for _, id in { ID, ID - 1 } do
			RoundService.removeParticipant(id)
			CombatService.untrack(id)
		end
		for _, model in bodies do
			model:Destroy()
		end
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
