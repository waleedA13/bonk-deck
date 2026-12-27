--!strict
-- A match with hands on (#105) on the real round loop, combat, draft and match summary: fake players, stand-in bots
-- that play as BotService's do, the loop stepped by hand. One match, told in order.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotTakeover = require(ServerScriptService.Server.Bots.BotTakeover)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local Config = require(ReplicatedStorage.Shared.Config)
local DraftService = require(ServerScriptService.Server.Draft.DraftService)
local HandRounds = require(ServerScriptService.Server.Hands.HandRounds)
local HandService = require(ServerScriptService.Server.Hands.HandService)
local MatchEntryService = require(ServerScriptService.Server.Rounds.MatchEntryService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local ME, LATE, BOT, HEIR = -9201, -9202, -9203, -9204
local FIRST, LATER = Config.Hands.FirstDeal, Config.Hands.LaterDeal

local models: { Model } = {}
local players: { [number]: any } = {}
local hands: { [number]: any } = {} -- the last HandState each player got
local heldAtLoad: { [number]: number } = {} -- cards the player had been sent when their body loaded
local tally: { [number]: number } = {} -- plays that stood, by id
local offered = 0

local function rig(at: CFrame): Model
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model:PivotTo(at)
	model.Parent = workspace
	table.insert(models, model)
	return model
end

local function fakePlayer(id: number, skin: string?): any
	local fake = { UserId = id, DisplayName = `P{id}`, Name = `P{id}`, Parent = workspace, Character = nil :: Model? }
	local attributes: { [string]: any } = { EquippedSkin = skin }
	function fake.SetAttribute(_self: any, key: string, value: any)
		attributes[key] = value
	end
	function fake.GetAttribute(_self: any, key: string): any
		return attributes[key]
	end
	function fake.GetNetworkPing(_self: any): number
		return 0
	end
	function fake.IsDescendantOf(self: any): boolean
		return self.Parent ~= nil
	end
	function fake.LoadCharacterAsync(self: any)
		heldAtLoad[id] = if hands[id] then #hands[id].cards else 0
		if self.Character then
			self.Character:Destroy()
		end
		local model = rig(CFrame.new(0, 5, 0))
		self.Character = model
		CombatService.track(id, model, self)
	end
	players[id] = fake
	return fake
end

-- Everything in an id's hand, the character card too.
local function heldBy(id: number): number
	local hand = HandService.handOf(id)
	return if hand then #hand.cards + (if hand.character then 1 else 0) else 0
end

local function botRespawn(id: number): RoundService.Respawn
	return function(at: CFrame): Model?
		local model = rig(at)
		CombatService.track(id, model)
		local held = heldBy(id)
		HandRounds.playAll(id, "Tank", workspace:GetServerTimeNow()) -- as BotService does
		tally[id] = (tally[id] or 0) + held - heldBy(id)
		return model
	end
end

local function nextPhase()
	RoundService.step(RoundService.snapshot().endsAt)
	task.wait()
end

local function cardsOf(id: number): number
	local hand = HandService.handOf(id)
	return if hand then #hand.cards else -1
end

-- Plays the first `n` cards of the hand the player was sent that stand.
local function playSome(id: number, n: number)
	local cards: { string } = table.clone(hands[id].cards)
	for _, cardId in cards do
		if n > 0 and (HandService.play(id, cardId)) then
			n -= 1
			tally[id] = (tally[id] or 0) + 1
		end
	end
	expect(n).toBe(0)
end

local function remote(record: (to: any, payload: any) -> ()): any
	return {
		FireClient = function(_self, to: any, payload: any)
			record(to, payload)
		end,
		FireAllClients = function() end,
	}
end

local function playerOf(id: number): any
	return players[id]
end

local serviceDeps: any = HandService.defaults({
	HandState = remote(function(to, payload)
		hands[to.UserId] = payload
	end),
	CardPlayed = remote(function() end),
	AimedCurse = remote(function() end),
}, playerOf)
local roundDeps: any = HandRounds.defaults(playerOf)
local draftDeps: any = table.clone(DraftService.Defaults)
for _, deps in { serviceDeps, roundDeps } do
	deps.enabled = function()
		return true
	end
end
draftDeps.handsOn = serviceDeps.enabled
draftDeps.humans = function()
	return { ME }
end
draftDeps.sendOffers = function()
	offered += 1
end
HandService.use(serviceDeps)
HandRounds.use(roundDeps)
DraftService.use(draftDeps)

local heir: any = nil -- who the takeover is for, once the spec asks for one
local stops = {
	RoundService.onPhase(DraftService.phase),
	RoundService.onPhase(HandRounds.phase),
	RoundService.onLeaving(function(id: number)
		if id == heir then
			BotTakeover.run(id, HEIR, {
				adopt = function(from, to)
					DraftService.adopt(from, to)
					HandRounds.adopt(from, to)
				end,
				handOver = function()
					return RoundService.handOver(id, HEIR, botRespawn(HEIR), nil, "Heir")
				end,
				drop = function() end,
				forget = function() end,
			})
		end
	end),
}

afterAll(function()
	for _, id in { ME, LATE, BOT, HEIR } do
		RoundService.removeParticipant(id)
		HandService.forget(id)
		CombatService.untrack(id)
	end
	for _ = 1, 5 do
		if RoundService.phase() ~= "Intermission" then
			nextPhase()
		end
	end
	for _, stop in stops do
		stop()
	end
	for _, model in models do
		model:Destroy()
	end
end)

describe("a match with hands on", function()
	local me, late = fakePlayer(ME, "CapyBaraBa"), fakePlayer(LATE)

	it("deals 6 and the character card before the first body, and bots play theirs at spawn", function()
		for _ = 1, 10 do
			if RoundService.phase() ~= "Intermission" then
				nextPhase()
			end
		end
		RoundService.enterMatch(me)
		RoundService.addParticipant(BOT, botRespawn(BOT), nil, "Bot")
		RoundService.step(workspace:GetServerTimeNow())
		task.wait()
		expect(hands[ME]).toBeNil() -- nothing in the lobby
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		expect(heldAtLoad[ME]).toBe(FIRST)
		expect(#hands[ME].cards).toBe(FIRST)
		expect(hands[ME].character).toBe("HotSpring")
		expect(cardsOf(BOT) < FIRST).toBe(true)
		expect(tally[BOT] > 0).toBe(true)
	end)

	it("carries unplayed cards over and shows 3 more between rounds, with no draft offers", function()
		playSome(ME, 2)
		expect((MatchEntryService.request(late, { ready = true }, os.clock() + 300))).toBe("Join")
		me:SetAttribute("EquippedSkin", "Forge") -- a skin change mid-match
		nextPhase()
		expect(RoundService.phase()).toBe("Draft")
		expect(#hands[ME].cards).toBe(FIRST - 2 + LATER)
		expect(hands[ME].character).toBe("HotSpring")
		expect(offered).toBe(0)
		expect(DraftService.offersFor(ME)).toBeNil()
		expect(hands[LATE]).toBeNil()
	end)

	it("gives the player who joined during the round 6 at their first spawn", function()
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		expect(heldAtLoad[LATE]).toBe(FIRST)
		expect(#hands[LATE].cards).toBe(FIRST)
		expect(#hands[ME].cards).toBe(FIRST - 2 + LATER)
		playSome(LATE, 1)
	end)

	it("leaves nothing in the hand of someone who goes to the menu", function()
		expect((MatchEntryService.request(late, { ready = false }, os.clock() + 400))).toBe("Leave")
		expect(HandService.handOf(LATE)).toBeNil()
		expect(hands[LATE]).toEqual({ cards = {} })
	end)

	it("hands a leaver's cards to the bot that takes the slot, which plays them on", function()
		playSome(ME, 1)
		heir = ME
		expect((MatchEntryService.request(me, { ready = false }, os.clock() + 400))).toBe("Leave")
		task.wait()
		expect(HandService.handOf(ME)).toBeNil()
		expect(hands[ME]).toEqual({ cards = {} })
		expect(cardsOf(HEIR) >= 0).toBe(true)
		expect(tally[HEIR] > 0).toBe(true)
		expect(tally[HEIR] + heldBy(HEIR)).toBe(FIRST - 2 + LATER - 1 + 1) -- and the leaver's character card
	end)

	it("ends with empty hands and every play counted once in the summary (#25)", function()
		local rounds = 2
		for _ = 1, 20 do
			if RoundService.phase() == "MatchEnd" then
				break
			end
			nextPhase()
			rounds += if RoundService.phase() == "Round" then 1 else 0
		end
		expect(RoundService.phase()).toBe("MatchEnd")
		expect(rounds <= Config.Match.MaxRounds).toBe(true)
		for _, id in { ME, LATE, BOT, HEIR } do
			expect(HandService.handOf(id)).toBeNil()
		end
		local counted: { [number]: number } = {}
		for _, line in (RoundService.matchSummary() :: any).players do
			counted[line.id] = line.cards
		end
		expect(counted).toEqual(tally)
	end)
end)

return nil
