--!strict
-- HandRounds (#105): when hands are dealt, driven through `phase` with hand-built snapshots, the real HandService and
-- fakes for everything outside. The same on the real round loop: tests/integration/HandMatch.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AimedCurses = require(ServerScriptService.Server.Combat.AimedCurses)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)
local BotSkins = require(ServerScriptService.Server.Bots.BotSkins)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)
local HandRounds = require(ServerScriptService.Server.Hands.HandRounds)
local HandService = require(ServerScriptService.Server.Hands.HandService)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local ME, OTHER, LATE, BOT = 1, 2, 3, -1
local NOW, ROUND_END = 100, 160
local IDS = { ME, OTHER, LATE, BOT }
local FIRST, LATER = Config.Hands.FirstDeal, Config.Hands.LaterDeal

local on = true
local decks: { [number]: { string } } = {}
local characters: { [number]: string } = {} -- the card of the skin each id wears; none listed: a skin without one
local notLoaded: { [number]: boolean } = {} -- their skin isn't known yet
local armed: { [number]: boolean } = {}
local sent: { [number]: Types.HandStatePayload } = {} -- the last hand each id was sent
local plays: { string } = {}
local cleared = 0
local refusal: any = nil -- what the range and sight check says to every throw
local rounds: HandRounds.Deps -- the fakes HandRounds runs on

-- 25 upgrades, none twice in a row: enough for every deal of a match.
local function upgrades(): { string }
	local deck = {}
	for i = 1, 25 do
		table.insert(deck, ({ "Zoomies", "BiggerMag", "ThiccSkin", "FastHands", "ExtraCrispy" })[i % 5 + 1])
	end
	return deck
end

-- One of each: a deck without copies, so one deal can be told from another.
local function oneOfEach(): { string }
	local deck = {}
	for _, card in Cards.all() do
		if card.type == "Upgrade" and card.character == nil then
			table.insert(deck, card.id)
		end
	end
	return deck
end

local function phase(name: any, round: number, participants: { number }?)
	HandRounds.phase(
		name,
		{
			phase = name,
			endsAt = 0,
			round = round,
			wins = {},
			knockoutOrder = {},
			participants = participants or { ME, OTHER },
		} :: any
	)
end

local function count(id: number): number
	local hand = HandService.handOf(id)
	return if hand then #hand.cards else -1
end

local function cardsOf(id: number): { string }
	return table.clone((HandService.handOf(id) :: any).cards)
end

-- The last `n` cards of a hand: the newest.
local function newest(id: number, n: number): { string }
	local cards = cardsOf(id)
	return table.move(cards, #cards - n + 1, #cards, 1, {})
end

local function character(id: number): string?
	local hand = HandService.handOf(id)
	return if hand then hand.character else nil
end

beforeEach(function()
	on, cleared, refusal = true, 0, nil
	for _, list in { decks, characters, notLoaded, armed, sent, plays } :: { any } do
		table.clear(list)
	end
	for _, id in IDS do
		decks[id] = upgrades()
	end
	HandService.use({
		enabled = function()
			return on
		end,
		clock = function()
			return NOW
		end,
		inRound = function()
			return true
		end,
		alive = function()
			return true
		end,
		cardOf = Cards.get,
		cardWeapon = function()
			return nil
		end,
		clearKept = function()
			cleared += 1
		end,
		winsBehind = function()
			return 0
		end,
		levelsOf = function()
			return nil
		end,
		setBuild = function(_id: number, _build: CardBuild.Build) end,
		sendHand = function(id, payload)
			sent[id] = payload
		end,
		sendPlayed = function(payload)
			table.insert(plays, `{payload.playerId} {payload.cardId}`)
		end,
		throwCheck = function()
			return refusal
		end,
		roundEndsAt = function()
			return ROUND_END
		end,
		refreshHeld = function() end,
		sendCurse = function() end,
		countPlay = function() end,
		log = function() end,
	})
	rounds = {
		enabled = function()
			return on
		end,
		rng = Random.new(105),
		deckOf = function(id)
			return decks[id]
		end,
		characterOf = function(id)
			return if notLoaded[id] then nil else characters[id] or ""
		end,
		armed = function(id)
			return armed[id] == true
		end,
		botCharacterCards = true,
	}
	HandRounds.use(rounds)
end)

afterEach(function()
	on = true
	phase("Intermission", 0, {})
	for _, id in IDS do
		HandService.forget(id)
	end
	expect(HandService.trackedCount()).toBe(0)
end)

describe("HandRounds dealing", function()
	it("deals 6 and the character card at the start of round 1, to everyone in the match", function()
		characters[ME] = "HotSpring"
		phase("Round", 0)
		expect({ count(ME), count(OTHER) }).toEqual({ FIRST, FIRST })
		expect(FIRST).toBe(6)
		expect(#sent[ME].cards).toBe(FIRST)
		expect(sent[ME].character).toBe("HotSpring")
		expect(count(LATE)).toBe(-1)
	end)

	it("deals 3 more as the phase between rounds starts, so they show for all of it, and none at the round", function()
		phase("Round", 0)
		phase("Draft", 1)
		expect(LATER).toBe(3)
		expect(#sent[ME].cards).toBe(FIRST + LATER)
		phase("Round", 1)
		expect(count(ME)).toBe(FIRST + LATER)
	end)

	it("holds 10 at most however many rounds go by unplayed", function()
		phase("Round", 0)
		for round = 1, 4 do
			phase("Draft", round)
			phase("Round", round)
		end
		expect(count(ME)).toBe(Config.Hands.MaxCards)
	end)

	it("gives the character card back each round, played or not, never twice", function()
		characters[ME] = "PaperPlateArmor"
		phase("Round", 0)
		expect((HandService.play(ME, "PaperPlateArmor"))).toBe(true)
		expect(character(ME)).toBeNil()
		phase("Draft", 1)
		expect(character(ME)).toBe("PaperPlateArmor")
		expect(count(ME)).toBe(FIRST + LATER)
	end)

	it("deals Curses like any card (#106)", function()
		decks[ME] = { "ButterFingers", "SauceTrail", "Zoomies", "ButterFingers", "BiggerMag" }
		phase("Round", 0)
		expect(sent[ME].cards).toEqual({ "BiggerMag", "ButterFingers", "ButterFingers", "SauceTrail", "Zoomies" })
		expect((HandService.handOf(ME) :: any).deck).toEqual(decks[ME])
	end)

	it("ends the round's cards at the next phase, and the kept weapons with them", function()
		phase("Round", 0)
		phase("Draft", 1)
		expect(cleared).toBe(1)
	end)
end)

describe("HandRounds joiners (hatimthegoat-ui)", function()
	it("gives someone who joins during a round the full 6 at their first spawn, not before", function()
		phase("Round", 0)
		phase("Draft", 1, { ME, OTHER, LATE })
		expect(count(LATE)).toBe(-1)
		phase("Round", 1, { ME, OTHER, LATE })
		expect(count(LATE)).toBe(FIRST)
		expect(count(ME)).toBe(FIRST + LATER)
		phase("Draft", 2, { ME, OTHER, LATE })
		expect(count(LATE)).toBe(FIRST + LATER)
	end)
end)

describe("HandRounds coming back in the same match (hatimthegoat-ui)", function()
	-- MENU, or leaving the server: with the hand gone to a bot, or just gone.
	local function leave(id: number)
		HandRounds.adopt(id, BOT)
		HandService.forget(id)
	end

	it("deals 3 at the next round start after MENU between rounds, also just after seeing the new cards", function()
		phase("Round", 0)
		phase("Draft", 1)
		expect(count(ME)).toBe(FIRST + LATER)
		leave(ME)
		expect(count(ME)).toBe(-1)
		phase("Round", 1)
		expect(count(ME)).toBe(LATER)
		expect(count(BOT)).toBe(FIRST + LATER)
	end)

	it("gives the same 3 cards back to someone who returns before the next round starts", function()
		decks[ME] = oneOfEach()
		phase("Round", 0)
		phase("Draft", 1)
		local dealt = newest(ME, LATER)
		leave(ME)
		phase("Round", 1)
		expect(cardsOf(ME)).toEqual(dealt)
	end)

	it("gives all 3 back, also the ones their full hand had no room for", function()
		decks[ME] = oneOfEach()
		phase("Round", 0)
		phase("Draft", 1) -- 9 held
		phase("Round", 1)
		phase("Draft", 2) -- room for 1 of 3
		local kept = newest(ME, 1)[1]
		leave(ME)
		phase("Round", 2)
		expect(count(ME)).toBe(LATER)
		expect(cardsOf(ME)[1]).toBe(kept)
	end)

	it("deals new cards to someone who missed a round, not the 3 from before it", function()
		decks[ME] = oneOfEach()
		phase("Round", 0)
		phase("Draft", 1)
		local missed = newest(ME, LATER)
		leave(ME)
		phase("Round", 1, { OTHER, BOT })
		phase("Draft", 2, { OTHER, BOT })
		phase("Round", 2, { ME, OTHER, BOT })
		expect(count(ME)).toBe(LATER)
		for _, id in cardsOf(ME) do
			expect(table.find(missed, id)).toBeNil()
		end
	end)

	it("goes on with the deck as it was shuffled: no card comes twice, however often they leave", function()
		decks[ME] = oneOfEach()
		local seen: { [string]: boolean } = {}
		for round = 0, 3 do
			phase("Round", round)
			for _, id in cardsOf(ME) do
				expect(seen[id]).toBeNil()
				seen[id] = true
			end
			leave(ME)
			phase("Draft", round + 1)
		end
	end)

	it("draws from their own deck, whatever the bot with their hand has drawn since", function()
		decks[ME] = oneOfEach()
		phase("Round", 0)
		leave(ME)
		phase("Draft", 1, { OTHER, BOT })
		local drawnByBot = newest(BOT, LATER)
		phase("Round", 1, { ME, OTHER, BOT })
		expect(cardsOf(ME)).toEqual(drawnByBot) -- the next 3 for both: neither draw moved the other's deck
	end)

	it("shuffles their own deck again when it has run out", function()
		decks[ME] = { "Zoomies", "BiggerMag", "ThiccSkin", "FastHands" }
		phase("Round", 0) -- all of it
		leave(ME)
		phase("Draft", 1)
		phase("Round", 1)
		expect(count(ME)).toBe(LATER)
	end)

	it("keeps the deck they started the match with: one saved since then counts in the next match", function()
		decks[ME] = table.create(25, "Zoomies")
		phase("Round", 0)
		decks[ME] = table.create(25, "FastHands")
		leave(ME)
		phase("Draft", 1)
		phase("Round", 1)
		expect(cardsOf(ME)).toEqual(table.create(LATER, "Zoomies"))
		phase("MatchEnd", 1)
		phase("Intermission", 0)
		phase("Round", 0)
		expect(cardsOf(ME)).toEqual(table.create(FIRST, "FastHands"))
	end)

	it("deals 3 once, not 3 more between rounds, when they are back before the round ends", function()
		for _, played in { 0, 1 } do -- round 1, before and after playing
			phase("Round", 0)
			for _ = 1, played do
				expect((HandService.play(ME, (HandService.handOf(ME) :: any).cards[1]))).toBe(true)
			end
			HandService.forget(ME)
			phase("Draft", 1)
			expect(count(ME)).toBe(-1)
			phase("Round", 1)
			expect(count(ME)).toBe(LATER)
			phase("Draft", 2)
			expect(count(ME)).toBe(LATER + LATER)
			phase("MatchEnd", 2)
			phase("Intermission", 0)
		end
	end)

	it("never gives more to play than staying, however often they leave", function()
		local function playAll(id: number): number
			local cards: { string } = table.clone((HandService.handOf(id) :: any).cards)
			for _, cardId in cards do
				expect((HandService.play(id, cardId))).toBe(true)
			end
			return #cards
		end
		local stayed, left = 0, 0
		for round = 0, Config.Match.MaxRounds - 1 do
			phase("Round", round)
			stayed += playAll(OTHER)
			left += playAll(ME)
			leave(ME)
			phase("Draft", round + 1)
		end
		expect(left).toBe(stayed)
	end)

	it("still brings the character card, one copy", function()
		characters[ME] = "HotSpring"
		phase("Round", 0)
		leave(ME)
		phase("Draft", 1)
		phase("Round", 1)
		expect(character(ME)).toBe("HotSpring")
		expect(table.find((HandService.handOf(ME) :: any).cards, "HotSpring")).toBeNil()
	end)

	it("is a first deal of 6 for someone who left before they ever got cards", function()
		phase("Round", 0)
		HandService.forget(LATE)
		phase("Round", 1, { ME, OTHER, LATE })
		expect(count(LATE)).toBe(FIRST)
	end)

	it("is forgotten when the match ends: 6 again in the next", function()
		phase("Round", 0)
		leave(ME)
		phase("MatchEnd", 1)
		phase("Intermission", 0)
		phase("Round", 0)
		expect(count(ME)).toBe(FIRST)
	end)
end)

describe("HandRounds character card (hatimthegoat-ui)", function()
	it("stays the first one when the skin changes mid-match, and follows the skin in the next match", function()
		characters[ME] = "HotSpring"
		phase("Round", 0)
		characters[ME] = "PaperPlateArmor"
		phase("Draft", 1)
		expect(character(ME)).toBe("HotSpring")
		phase("MatchEnd", 1)
		phase("Intermission", 0)
		phase("Round", 0)
		expect(character(ME)).toBe("PaperPlateArmor")
	end)

	it("stays the first one through MENU and PLAY too", function()
		characters[ME] = "HotSpring"
		phase("Round", 0)
		HandService.forget(ME)
		characters[ME] = "PaperPlateArmor"
		phase("Draft", 1)
		phase("Round", 1)
		expect(character(ME)).toBe("HotSpring")
	end)

	it("is none for the whole match for a skin without one, even if the skin changes", function()
		phase("Round", 0)
		characters[ME] = "HotSpring"
		phase("Draft", 1)
		expect(character(ME)).toBeNil()
	end)

	it("is the one their save loads with when that is after the first deal, not one picked later", function()
		notLoaded[ME] = true
		phase("Round", 0)
		notLoaded[ME] = nil
		characters[ME] = "HotSpring"
		HandRounds.skinKnown(ME)
		expect(character(ME)).toBeNil() -- this round goes on without one
		characters[ME] = "PaperPlateArmor"
		phase("Draft", 1)
		expect(character(ME)).toBe("HotSpring")
	end)

	it("is locked by the load for someone who is in the menu or off the server by then too", function()
		notLoaded[ME] = true
		phase("Round", 0)
		HandService.forget(ME)
		notLoaded[ME] = nil
		characters[ME] = "HotSpring"
		HandRounds.skinKnown(ME)
		characters[ME] = "PaperPlateArmor"
		phase("Draft", 1)
		phase("Round", 1)
		expect(character(ME)).toBe("HotSpring")
	end)

	it("isn't changed by the save loading again after a rejoin", function()
		characters[ME] = "HotSpring"
		phase("Round", 0)
		HandService.forget(ME)
		characters[ME] = "PaperPlateArmor"
		HandRounds.skinKnown(ME)
		phase("Draft", 1)
		phase("Round", 1)
		expect(character(ME)).toBe("HotSpring")
	end)

	it("stays free to change until the first deal, when the save has loaded before it", function()
		characters[ME] = "HotSpring"
		HandRounds.skinKnown(ME)
		characters[ME] = "PaperPlateArmor"
		phase("Round", 0)
		expect(character(ME)).toBe("PaperPlateArmor")
	end)

	it("isn't locked for the next match by a save that loads after this one", function()
		notLoaded[ME] = true
		phase("Round", 0)
		phase("MatchEnd", 1)
		notLoaded[ME] = nil
		characters[ME] = "HotSpring"
		HandRounds.skinKnown(ME)
		characters[ME] = "PaperPlateArmor"
		phase("Intermission", 0)
		phase("Round", 0)
		expect(character(ME)).toBe("PaperPlateArmor")
	end)

	it("comes with the next deal when the save loads after the first one, and is locked from then on", function()
		notLoaded[ME] = true
		phase("Round", 0)
		expect(count(ME)).toBe(FIRST)
		expect(character(ME)).toBeNil()
		phase("Draft", 1)
		expect(character(ME)).toBeNil()
		notLoaded[ME] = nil
		characters[ME] = "HotSpring"
		phase("Round", 1)
		phase("Draft", 2)
		expect(character(ME)).toBe("HotSpring")
		characters[ME] = "PaperPlateArmor"
		phase("Draft", 3)
		expect(character(ME)).toBe("HotSpring")
	end)
end)

describe("HandRounds at the match end", function()
	it("empties every hand and tells its owner", function()
		characters[ME] = "HotSpring"
		phase("Round", 0)
		phase("MatchEnd", 1)
		expect(HandService.trackedCount()).toBe(0)
		expect(sent[ME]).toEqual({ cards = {} })
	end)
end)

describe("HandRounds takeover (#22)", function()
	it("moves the leaver's hand and character card to the bot, which is dealt on from the same deck", function()
		characters[ME] = "HotSpring"
		characters[BOT] = "FingerGuns"
		decks[ME] = table.create(25, "Zoomies")
		phase("Round", 0)
		HandRounds.adopt(ME, BOT)
		expect(count(ME)).toBe(-1)
		phase("Draft", 1, { BOT, OTHER })
		expect(count(BOT)).toBe(FIRST + LATER)
		expect(table.find((HandService.handOf(BOT) :: any).cards, "BiggerMag")).toBeNil()
		expect(character(BOT)).toBe("HotSpring")
	end)

	it("keeps the leaver's character card locked if they come back in the same match", function()
		characters[ME] = "HotSpring"
		phase("Round", 0)
		HandRounds.adopt(ME, BOT)
		characters[ME] = "PaperPlateArmor"
		phase("Round", 1, { ME, OTHER, BOT })
		expect(character(ME)).toBe("HotSpring")
	end)

	it("deals the bot its own first hand when the leaver was never dealt one", function()
		phase("Round", 0)
		HandRounds.adopt(LATE, BOT)
		expect(count(BOT)).toBe(-1)
		phase("Round", 1, { ME, OTHER, BOT })
		expect(count(BOT)).toBe(FIRST)
	end)
end)

describe("HandRounds bots", function()
	local function bot(cards: { string }, characterCard: string?)
		HandService.give(BOT, { deck = {}, pile = {}, cards = cards, character = characterCard })
	end

	it("play every Upgrade in the hand, with their switch on the character card too, and keep Curses", function()
		bot({ "Zoomies", "ButterFingers", "ThiccSkin", "Zoomies" }, "HotSpring")
		HandRounds.playAll(BOT, "Tank", NOW)
		expect(#plays).toBe(4)
		expect((HandService.handOf(BOT) :: any).cards).toEqual({ "ButterFingers" })
		expect(character(BOT)).toBeNil()
	end)

	it("never play a character card with their switch off (#430), not even one a leaver left them", function()
		rounds.botCharacterCards = false
		bot({ "Zoomies", "ThiccSkin" }, "HotSpring")
		HandRounds.playAll(BOT, "Tank", NOW)
		expect(#plays).toBe(2)
		expect(character(BOT)).toBe("HotSpring")
	end)

	it("never play Bubble Wrap Armor (#430), not even one a leaver left them", function()
		bot({ "BubbleWrapArmor", "Zoomies" })
		HandRounds.playAll(BOT, "Tank", NOW)
		expect(plays).toEqual({ `{BOT} Zoomies` })
		expect((HandService.handOf(BOT) :: any).cards).toEqual({ "BubbleWrapArmor" })
	end)

	it("play one weapon card, their theme's, and keep the other for a later round", function()
		bot({ "ChickenBlaster", "NoodleSniper" })
		HandRounds.playAll(BOT, "Hitter", NOW)
		expect(plays).toEqual({ `{BOT} NoodleSniper` })
		bot({ "NoodleSniper", "ChickenBlaster" })
		table.clear(plays)
		HandRounds.playAll(BOT, "Spray", NOW)
		expect(plays).toEqual({ `{BOT} ChickenBlaster` })
	end)

	it("play no weapon card over one the slot already has this round (a leaver's)", function()
		armed[BOT] = true
		bot({ "ChickenBlaster", "Zoomies" })
		HandRounds.playAll(BOT, "Spray", NOW)
		expect(plays).toEqual({ `{BOT} Zoomies` })
	end)

	it("do nothing without a hand", function()
		HandRounds.playAll(BOT, "Spray", NOW)
		expect(HandRounds.throwCurse(BOT, ME, NOW + 10)).toBe(false)
		expect(#plays).toBe(0)
	end)

	-- When the bot's throw at `target` lands, asked ten times a second for 6 s from `from` on, as BotService does.
	local function throwsAt(target: number, from: number): number?
		for tenth = 0, 60 do
			local t = from + tenth / 10
			if HandRounds.throwCurse(BOT, target, t) then
				return t
			end
		end
		return nil
	end

	it("throw a Curse at whoever they fight, 2 to 5 s after their body came in (#106)", function()
		bot({ "Zoomies", "SauceTrail" })
		HandRounds.playAll(BOT, "Tank", NOW)
		local at = throwsAt(ME, NOW) or 0
		expect(at).toBeGreaterThanOrEqual(NOW + 2)
		expect(at).toBeLessThanOrEqual(NOW + 5.1)
		expect(AimedCurses.running(ME, at)).toBe("SauceTrail")
		expect(plays).toEqual({ `{BOT} Zoomies`, `{BOT} SauceTrail` })
		expect(count(BOT)).toBe(0)
	end)

	it("wait again after a throw that lands, but not after a refused one", function()
		bot({ "SauceTrail", "SauceTrail" })
		HandRounds.playAll(BOT, "Tank", NOW)
		refusal = "NoSight"
		expect(throwsAt(ME, NOW)).toBeNil()
		expect(count(BOT)).toBe(2)
		refusal = nil
		expect(HandRounds.throwCurse(BOT, ME, NOW + 6)).toBe(true)
		local again = throwsAt(OTHER, NOW + 6) or 0
		expect(again).toBeGreaterThanOrEqual(NOW + 8)
		expect(again).toBeLessThanOrEqual(NOW + 11.1)
	end)

	it("keep the Curse while another one runs on that player, and while they are immune", function()
		local sauce = Cards.get("SauceTrail") :: any -- 10 s
		bot({ "ButterFingers" })
		HandRounds.playAll(BOT, "Tank", NOW)
		AimedCurses.land(ME, sauce, OTHER, NOW, ROUND_END)
		expect(HandRounds.throwCurse(BOT, ME, NOW + 9.9)).toBe(false)
		AimedCurses.land(ME, sauce, OTHER, NOW + 9.9, ROUND_END)
		expect(HandRounds.throwCurse(BOT, ME, NOW + 30)).toBe(false)
		expect(cardsOf(BOT)).toEqual({ "ButterFingers" })
		expect(HandRounds.throwCurse(BOT, OTHER, NOW + 30)).toBe(true)
	end)

	it("throw nothing once the round is over, until their next body", function()
		bot({ "SauceTrail" })
		HandRounds.playAll(BOT, "Tank", NOW)
		phase("Draft", 1, { ME })
		expect(HandRounds.throwCurse(BOT, ME, NOW + 10)).toBe(false)
		HandRounds.playAll(BOT, "Tank", NOW + 20)
		expect(HandRounds.throwCurse(BOT, ME, NOW + 21.9)).toBe(false)
		expect(HandRounds.throwCurse(BOT, ME, NOW + 25.1)).toBe(true)
	end)
end)

describe("HandRounds while hands are off", function()
	it("deals nothing, sends nothing and leaves combat alone in every phase", function()
		on = false
		for _, name in { "Round", "Draft", "Round", "MatchEnd", "Intermission" } do
			phase(name, 1)
			expect(HandService.trackedCount()).toBe(0)
		end
		expect((next(sent))).toBeNil()
		expect(cleared).toBe(0)
	end)
end)

describe("HandRounds.start", function()
	it("locks the card when a save loads late, for players already here and for those who join later", function()
		-- a player as far as the hands look: an id and attributes, on a real Instance for its signals
		local function standIn(id: number): (any, Instance)
			local attributes = Instance.new("Configuration")
			return {
				UserId = id,
				GetAttribute = function(_self: any, name: string): any
					return attributes:GetAttribute(name)
				end,
				GetAttributeChangedSignal = function(_self: any, name: string): RBXScriptSignal
					return attributes:GetAttributeChangedSignal(name)
				end,
			},
				attributes
		end
		local here, hereSkin = standIn(ME)
		local later, laterSkin = standIn(LATE)
		local joined: ((player: any) -> ())? = nil
		HandRounds.start({
			GetPlayers = function(_self: any): { Player }
				return { here }
			end,
			PlayerAdded = {
				Connect = function(_self: any, handler: (player: any) -> ())
					joined = handler
				end,
			} :: any,
		})
		assert(joined, "HandRounds listens for joiners")(later)
		local deps = HandRounds.defaults(function(id)
			return if id == ME then here elseif id == LATE then later else nil
		end)
		deps.enabled = function()
			return on
		end
		HandRounds.use(deps)

		phase("Round", 0, { ME, LATE })
		for _, skin in { hereSkin, laterSkin } do
			skin:SetAttribute("EquippedSkin", "CapyBaraBa") -- the save loads
		end
		task.wait()
		for _, skin in { hereSkin, laterSkin } do
			skin:SetAttribute("EquippedSkin", "Forge") -- a pick after that
		end
		task.wait()
		phase("Draft", 1, { ME, LATE })
		expect({ character(ME), character(LATE) } :: { any }).toEqual({ "HotSpring", "HotSpring" } :: { any })
		hereSkin:Destroy()
		laterSkin:Destroy()
	end)
end)

describe("HandRounds.defaults", function()
	local function defaults(player: any): any
		return HandRounds.defaults(function(id)
			return if id == ME then player else nil
		end)
	end
	local function wearing(skin: any): any
		return {
			UserId = ME,
			GetAttribute = function(_self: any, name: string): any
				return if name == "EquippedSkin" then skin else nil
			end,
		}
	end

	it("is off with the config's switch", function()
		expect(defaults(nil).enabled()).toBe(false)
	end)

	it("takes the switch for the bots' character cards from BotConfig (#430)", function()
		expect(defaults(nil).botCharacterCards).toBe(BotConfig.CharacterCards)
	end)

	it("reads the character card from the skin the server says the player wears", function()
		expect(defaults(wearing("CapyBaraBa")).characterOf(ME)).toBe("HotSpring")
		expect(defaults(wearing("Forge")).characterOf(ME)).toBe("PaperPlateArmor")
		expect(defaults(wearing("NoSuchSkin")).characterOf(ME)).toBe("") -- known: a skin without a card
	end)

	it("doesn't know the character card before the save has loaded", function()
		expect(defaults(wearing(nil)).characterOf(ME)).toBeNil()
	end)

	it("gives a bot the character card of the skin its next body gets (#430), and none without skins", function()
		local bot = BotConfig.FirstId
		expect(defaults(nil).characterOf(bot)).toBe("")
		local skins, skin = Instance.new("Folder"), Instance.new("Model")
		skins.Name, skin.Name = "Skins", "CapyBaraBa"
		skin:SetAttribute("HeadOffset", 1.6) -- a usable skin (SkinService)
		skin.Parent = skins
		skins.Parent = ReplicatedStorage
		local card, worn = defaults(nil).characterOf(bot), BotSkins.of(bot)
		local gone = defaults(nil).characterOf(ME) -- a player who left the server: no bot, so no skin to settle
		local kept = BotSkins.of(ME)
		skins:Destroy()
		BotSkins.forget(bot)
		expect(card).toBe("HotSpring")
		expect(worn).toBe("CapyBaraBa")
		expect(gone).toBe("")
		expect(kept).toBeNil()
	end)

	it("sees a card weapon already in slot 2, so a bot keeps its own weapon card", function()
		local armedNow = defaults(nil).armed
		expect(armedNow(BOT)).toBe(false)
		WeaponStats.setBuild(BOT, CardBuild.new({ Cards.get("NoodleSniper") :: any })) -- the leaver's
		expect(armedNow(BOT)).toBe(true)
		WeaponStats.forget(BOT)
	end)

	it("deals a player from the deck they saved", function()
		local player = wearing("Forge")
		local saved = { "Zoomies", "ThiccSkin", "ThiccSkin" }
		DataRuntime.use(
			{
				deckFor = function(_self: any, who: any): { string }?
					return if who == player then saved else nil
				end,
			} :: any,
			{} :: any,
			{} :: any
		)
		local deck = defaults(player).deckOf(ME)
		DataRuntime.reset()
		expect(deck).toEqual(saved)
	end)

	it("deals a bot, and a player whose save isn't loaded, a legal Auto Build deck of starter cards", function()
		local owned: { [string]: Types.OwnedCard } = {}
		for _, id in Config.Deck.StarterCards do
			owned[id] = { level = 1, dupes = 0 }
		end
		for _, id in { BotConfig.FirstId, ME } do
			local deck = defaults(wearing(nil)).deckOf(id)
			expect(#deck).toBe(Config.Deck.MinCards)
			expect((DeckRules.check(deck, owned))).toBe(true)
		end
	end)

	it("leaves Bubble Wrap Armor out of a bot's deck (#430), not out of the one a player gets", function()
		local function copies(id: number): number
			local found = 0
			for _ = 1, 20 do
				local deck = defaults(wearing(nil)).deckOf(id)
				expect(#deck).toBe(Config.Deck.MinCards)
				for _, cardId in deck do
					found += if cardId == "BubbleWrapArmor" then 1 else 0
				end
			end
			return found
		end
		expect(copies(BotConfig.FirstId)).toBe(0)
		expect(copies(ME) > 0).toBe(true)
	end)
end)

return nil
