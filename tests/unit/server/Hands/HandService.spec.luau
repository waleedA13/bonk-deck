--!strict
-- HandService (#105): who may play which card, with hand-built hands and fakes for everything outside it.
-- What a play does to a real body: tests/integration/PlayCard.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AimedCurses = require(ServerScriptService.Server.Combat.AimedCurses)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Config = require(ReplicatedStorage.Shared.Config)
local HandRules = require(ServerScriptService.Server.Hands.HandRules)
local HandService = require(ServerScriptService.Server.Hands.HandService)
local Types = require(ReplicatedStorage.Shared.Types)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local ME, OTHER, THIRD, BOT, JOINER = 1, 2, 3, -4, 5

local clock = 100
local enabled = true
local inRound: { [number]: boolean } = {}
local alive: { [number]: boolean } = {}
local held: { [number]: string } = {}
local behind: { [number]: number } = {} -- round wins behind the Leader
local levels: { [number]: { [string]: number } } = {}
local builds: { { id: number, build: CardBuild.Build, atOnce: boolean? } } = {}
local states: { { id: number, payload: Types.HandStatePayload } } = {}
local plays: { Types.CardPlayedPayload } = {}
local order: { string } = {}
local toOne: { { to: number, payload: Types.CardPlayedPayload } } = {} -- CardPlayed for one joining player
local request = 0 -- the client numbers its requests
local fakeCards: { [string]: Cards.Card } = {} -- cards the catalog doesn't have
local cleared = 0 -- kept card weapons taken away
local counted: { number } = {} -- plays counted for the match summary (#25)
local blocked: any = nil -- what the range and sight check answers (#106)
local roundLeft = 60 -- seconds until the round's end time
local curses: { Types.AimedCursePayload } = {} -- AimedCurse for everyone
local cursesToOne: { { to: number, payload: Types.AimedCursePayload } } = {}
local refreshed: { number } = {} -- whose reload time combat published again

-- Started once, as on a server, with the player events in the specs' hands.
local handlers: { [string]: (player: any) -> () } = {}
local function signal(name: string): any
	return {
		Connect = function(_self: any, handler: (player: any) -> ())
			handlers[name] = handler
		end,
	}
end
HandService.start({ PlayerAdded = signal("added"), PlayerRemoving = signal("removing") })

local function player(id: number): any
	return { UserId = id }
end

local function hand(cards: { string }, character: string?): HandRules.Hand
	return { deck = table.clone(cards), pile = {}, cards = table.clone(cards), character = character }
end

local function lastState(): Types.HandStatePayload
	return states[#states].payload
end

-- Every card `id` was sent as part of a hand so far, each once, sorted.
local function seenBy(id: number): { string }
	local seen: { [string]: boolean } = {}
	for _, state in states do
		if state.id == id then
			for _, cardId in state.payload.cards do
				seen[cardId] = true
			end
			if state.payload.character then
				seen[state.payload.character] = true
			end
		end
	end
	local list = {}
	for cardId in seen do
		table.insert(list, cardId)
	end
	table.sort(list)
	return list
end

-- What the client's request does, one second after the last one unless `same` (the same frame).
local function ask(id: number, payload: any, same: boolean?): (boolean, string?)
	if not same then
		clock += 1
	end
	return HandService.playCard(player(id), payload)
end

local function play(id: number, cardId: string, same: boolean?): (boolean, string?)
	request += 1
	return ask(id, { cardId = cardId, request = request }, same)
end

local function throw(id: number, cardId: string, target: any, same: boolean?): (boolean, string?)
	request += 1
	return ask(id, { cardId = cardId, request = request, target = target }, same)
end

-- What everyone heard last about the Curse on `id`.
local function lastCurse(id: number): Types.AimedCursePayload?
	for i = #curses, 1, -1 do
		if curses[i].target == id then
			return curses[i]
		end
	end
	return nil
end

beforeEach(function()
	AimedCurses.clear() -- what a failed spec left behind
	clock += 100
	enabled = true
	blocked, roundLeft = nil, 60
	request, cleared = 0, 0
	inRound, alive = {}, {}
	for _, id in { ME, OTHER, THIRD, BOT } do
		inRound[id], alive[id] = true, true
	end
	local lists: { any } = { fakeCards, held, behind, levels, builds, states, plays, order, counted, toOne }
	for _, list in lists do
		table.clear(list)
	end
	for _, list in { curses, cursesToOne, refreshed } :: { any } do
		table.clear(list)
	end
	HandService.use({
		enabled = function()
			return enabled
		end,
		clock = function()
			return clock
		end,
		inRound = function(id)
			return inRound[id] == true
		end,
		alive = function(id)
			return alive[id] == true
		end,
		cardOf = function(cardId)
			return fakeCards[cardId] or Cards.get(cardId)
		end,
		cardWeapon = function(id)
			return held[id]
		end,
		winsBehind = function(id)
			return behind[id] or 0
		end,
		levelsOf = function(id)
			return levels[id]
		end,
		setBuild = function(id, build, _now, atOnce)
			table.insert(order, "build")
			table.insert(builds, { id = id, build = build, atOnce = atOnce })
			held[id] = CardBuild.weapon(build) or held[id]
		end,
		clearKept = function()
			cleared += 1
		end,
		sendHand = function(id, payload)
			table.insert(order, "hand")
			table.insert(states, { id = id, payload = payload })
		end,
		sendPlayed = function(payload, to)
			if to then
				table.insert(toOne, { to = to, payload = payload })
				return
			end
			table.insert(order, "played")
			table.insert(plays, payload)
		end,
		countPlay = function(id)
			table.insert(counted, id)
		end,
		throwCheck = function(from, to, now)
			expect(now).toBe(clock)
			expect(from).never.toBe(to)
			return blocked
		end,
		roundEndsAt = function()
			return clock + roundLeft
		end,
		refreshHeld = function(id)
			table.insert(refreshed, id)
		end,
		sendCurse = function(payload, to)
			if to then
				table.insert(cursesToOne, { to = to, payload = payload })
			else
				table.insert(curses, payload)
			end
		end,
		log = function() end,
	})
end)

afterEach(function()
	for _, id in { ME, OTHER, THIRD, BOT } do
		HandService.forget(id)
	end
	expect(HandService.trackedCount()).toBe(0)
	expect(AimedCurses.targets()).toEqual({})
end)

describe("HandService hands", function()
	it("sends a hand to its owner only: sorted, with the character card apart", function()
		HandService.give(ME, hand({ "Zoomies", "BiggerMag", "Zoomies" }, "HotSpring"))
		expect(#states).toBe(1)
		expect(states[1]).toEqual({
			id = ME,
			payload = { cards = { "BiggerMag", "Zoomies", "Zoomies" }, character = "HotSpring" },
		})
	end)

	it("never sends anyone another player's hand, whatever happens in the round (waleedA13, 2026-12-31)", function()
		HandService.give(ME, hand({ "Zoomies", "ButterFingers", "SauceTrail" }, "HotSpring"))
		HandService.give(OTHER, hand({ "BiggerMag", "ThiccSkin" }, "PaperPlateArmor"))
		expect((play(ME, "Zoomies"))).toBe(true)
		expect((throw(ME, "ButterFingers", OTHER))).toBe(true)
		expect((play(ME, "BiggerMag"))).toBe(false)
		expect((play(OTHER, "ThiccSkin"))).toBe(true)
		HandService.endRound()
		HandService.clear()
		expect(seenBy(ME)).toEqual({ "ButterFingers", "HotSpring", "SauceTrail", "Zoomies" })
		expect(seenBy(OTHER)).toEqual({ "BiggerMag", "PaperPlateArmor", "ThiccSkin" })
		expect(seenBy(THIRD)).toEqual({})
	end)
end)

describe("HandService playing a card", function()
	it("takes one copy out, builds it in at once, tells the owner the hand and everyone the card", function()
		HandService.give(ME, hand({ "Zoomies", "Zoomies", "BiggerMag" }))
		table.clear(states)
		table.clear(order)
		expect((play(ME, "Zoomies"))).toBe(true)
		expect(lastState()).toEqual({ cards = { "BiggerMag", "Zoomies" }, answers = 1 })
		expect(plays).toEqual({ { playerId = ME, cardId = "Zoomies" } })
		expect(#builds).toBe(1)
		expect(builds[1].id).toBe(ME)
		expect(builds[1].atOnce).toBe(true)
		expect(CardBuild.stat(builds[1].build, "MoveSpeed", 16)).toBeCloseTo(19.2, 5)
		expect(order).toEqual({ "build", "hand", "played" })
	end)

	it("plays the character card once", function()
		HandService.give(ME, hand({}, "PaperPlateArmor"))
		expect((play(ME, "PaperPlateArmor"))).toBe(true)
		expect(lastState()).toEqual({ cards = {}, answers = 1 })
		expect({ play(ME, "PaperPlateArmor") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
	end)

	it("adds every card played this round to the build, copies under the stacking rule", function()
		HandService.give(ME, hand({ "ThiccSkin", "ThiccSkin", "ThiccSkin", "Zoomies" }))
		for _, id in { "ThiccSkin", "Zoomies", "ThiccSkin", "ThiccSkin" } do
			expect((play(ME, id))).toBe(true)
		end
		local build = builds[4].build
		expect(CardBuild.stat(build, "MaxHealth", 100)).toBeCloseTo(100 + 15 + 15 + 7.5, 5)
		expect(CardBuild.stat(build, "MoveSpeed", 16)).toBeCloseTo(19.2, 5)
	end)

	it("counts cards at the player's levels, fixed at their first play of the round", function()
		levels[ME] = { ThiccSkin = 5 }
		HandService.give(ME, hand({ "ThiccSkin", "Zoomies" }))
		play(ME, "ThiccSkin")
		expect(CardBuild.stat(builds[1].build, "MaxHealth", 100)).toBeCloseTo(116.2, 5)
		levels[ME] = { ThiccSkin = 1 }
		play(ME, "Zoomies")
		expect(CardBuild.stat(builds[2].build, "MaxHealth", 100)).toBeCloseTo(116.2, 5)
	end)

	it("keeps players apart: one hand never pays for another", function()
		HandService.give(ME, hand({ "Zoomies" }))
		HandService.give(OTHER, hand({ "BiggerMag" }))
		expect({ play(OTHER, "Zoomies") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect((play(ME, "Zoomies"))).toBe(true)
		expect(#builds).toBe(1)
	end)

	it("empties the round's cards from every build at the round's end and keeps unplayed cards", function()
		HandService.give(ME, hand({ "ThiccSkin", "Zoomies" }))
		play(ME, "ThiccSkin")
		HandService.endRound()
		expect(CardBuild.stat(builds[2].build, "MaxHealth", 100)).toBe(100)
		expect(builds[2].atOnce).toBeNil() -- the body keeps its health until the next one, as in the draft
		play(ME, "Zoomies")
		expect(CardBuild.stat(builds[3].build, "MaxHealth", 100)).toBe(100)
	end)

	it("takes away the card weapons kept through MENU when the round ends, with or without a hand (#177)", function()
		HandService.endRound()
		expect(cleared).toBe(1)
	end)
end)

describe("HandService answers (two quick plays)", function()
	it("numbers each reply with the request it answers, also for two copies of one card", function()
		HandService.give(ME, hand({ "Zoomies", "Zoomies", "BiggerMag" }))
		expect(lastState().answers).toBeNil() -- a deal answers nothing
		table.clear(states)
		clock += 1
		for i, cardId in { "Zoomies", "Zoomies", "Nope", "BiggerMag" } do
			ask(ME, { cardId = cardId, request = 40 + i }, true)
		end
		local heard: { string } = {}
		for _, s in states do
			table.insert(heard, `{s.payload.answers}: {#s.payload.cards} left, {s.payload.refused or "played"}`)
		end
		expect(heard).toEqual({
			"41: 2 left, played",
			"42: 1 left, played",
			"43: 1 left, NotHeld",
			"44: 0 left, played",
		})
	end)

	it("tells nobody else the number", function()
		HandService.give(ME, hand({ "Zoomies" }))
		play(ME, "Zoomies")
		expect(plays).toEqual({ { playerId = ME, cardId = "Zoomies" } })
	end)
end)

describe("HandService refusals: the card stays and nothing else happens", function()
	-- Asks, then checks that no build, broadcast or hand change came of it.
	local function refused(payload: any, reason: string)
		local answers = if reason == "BadPayload" then nil else payload.request
		HandService.give(ME, hand({ "ButterFingers", "ChickenBlaster", "Zoomies" }, "HotSpring"))
		table.clear(states)
		table.clear(curses)
		expect({ ask(ME, payload) } :: { any }).toEqual({ false, reason } :: { any })
		expect(#builds).toBe(0)
		expect(#plays).toBe(0)
		expect(#curses).toBe(0)
		expect(#counted).toBe(0)
		expect(#states).toBe(1) -- the client took the card out of its bar already, so it hears what it holds
		expect(states[1]).toEqual({
			id = ME,
			payload = {
				cards = { "ButterFingers", "ChickenBlaster", "Zoomies" },
				character = "HotSpring",
				refused = reason,
				answers = answers,
			},
		} :: any)
	end

	it("anything but exactly { cardId = a short string, request = a whole number }", function()
		local bad: { any } = {
			false,
			5,
			0 / 0,
			math.huge,
			"Zoomies",
			Vector3.zero,
			{},
			{ "Zoomies" },
			{ request = 1 },
			{ cardId = 5, request = 1 },
			{ cardId = 0 / 0, request = 1 },
			{ cardId = { "Zoomies" }, request = 1 },
			{ cardId = "Zoomies", request = 1, playerId = OTHER },
			{ cardId = string.rep("Z", 65), request = 1 },
			{ cardId = string.rep("Z", 200000), request = 1 },
			{ cardId = "\255\254", request = 1 },
			-- the request number: whole, from 1, small enough to stay exact
			{ cardId = "Zoomies" },
			{ cardId = "Zoomies", request = "1" },
			{ cardId = "Zoomies", request = 0 },
			{ cardId = "Zoomies", request = -1 },
			{ cardId = "Zoomies", request = 1.5 },
			{ cardId = "Zoomies", request = 0 / 0 },
			{ cardId = "Zoomies", request = math.huge },
			{ cardId = "Zoomies", request = 2 ^ 31 },
			{ cardId = "Zoomies", request = { 1 } },
			-- the target: a whole number a UserId or a bot's id can be
			{ cardId = "ButterFingers", request = 1, target = 0 / 0 },
			{ cardId = "ButterFingers", request = 1, target = math.huge },
			{ cardId = "ButterFingers", request = 1, target = -math.huge },
			{ cardId = "ButterFingers", request = 1, target = 1.5 },
			{ cardId = "ButterFingers", request = 1, target = "2" },
			{ cardId = "ButterFingers", request = 1, target = {} },
			{ cardId = "ButterFingers", request = 1, target = 2 ^ 53 + 2 },
			{ cardId = "ButterFingers", request = 1, target = -2 ^ 53 - 2 },
			setmetatable({}, {
				__index = function()
					error("a metamethod ran")
				end,
			}),
			setmetatable({ cardId = "Zoomies", request = 1 }, {}),
		}
		for _, payload in bad do
			refused(payload, "BadPayload")
		end
		clock += 1
		HandService.give(ME, hand({ "Zoomies" }))
		expect({ HandService.playCard(player(ME), nil) } :: { any }).toEqual({ false, "BadPayload" } :: { any })
	end)

	it("a card not in the hand, real or not", function()
		refused({ cardId = "ThiccSkin", request = 7 }, "NotHeld")
		refused({ cardId = "FingerGuns", request = 7 }, "NotHeld") -- another character's card
		refused({ cardId = "FreeWin", request = 7 }, "NotHeld")
		refused({ cardId = "", request = 7 }, "NotHeld")
	end)

	it("between rounds, and for someone who isn't in this round", function()
		inRound[ME] = nil
		refused({ cardId = "Zoomies", request = 7 }, "NotInRound")
	end)

	it("a knocked-out player", function()
		alive[ME] = nil
		refused({ cardId = "Zoomies", request = 7 }, "NotAlive")
	end)

	it("a Curse with no target, or at someone it can't land on, for the first reason that fits (#106)", function()
		local function at(target: number?, reason: string)
			refused({ cardId = "ButterFingers", request = 7, target = target }, reason)
		end
		for _ = 1, 2 do
			AimedCurses.land(OTHER, Cards.get("SauceTrail") :: Cards.Card, THIRD, clock, clock + 60)
		end
		inRound[OTHER], alive[OTHER], blocked = nil, nil, "TooFar"
		at(nil, "NeedsTarget")
		at(ME, "BadTarget")
		at(OTHER, "BadTarget")
		inRound[OTHER] = true
		at(OTHER, "TargetDown")
		alive[OTHER] = true
		at(OTHER, "Immune")
		AimedCurses.clear()
		at(OTHER, "TooFar")
		blocked = "NoSight"
		at(OTHER, "NoSight")
		expect(AimedCurses.targets()).toEqual({})
	end)

	it("a Curse once the round's time is up, though the next phase hasn't started yet (#106)", function()
		roundLeft = 0
		refused({ cardId = "ButterFingers", request = 7, target = OTHER }, "NotInRound")
		expect(AimedCurses.targets()).toEqual({})
	end)

	it("an Upgrade with a target, whoever it is (#106)", function()
		refused({ cardId = "Zoomies", request = 7, target = OTHER }, "BadTarget")
		refused({ cardId = "Zoomies", request = 7, target = ME }, "BadTarget")
		refused({ cardId = "HotSpring", request = 7, target = OTHER }, "BadTarget")
	end)

	it("a weapon card for the weapon already held (#177)", function()
		held[ME] = "ChickenBlaster"
		refused({ cardId = "ChickenBlaster", request = 7 }, "WeaponHeld")
	end)

	it("a card that would add nothing: 2nd Banana Drop, 3rd Triple Jump (hatimthegoat-ui, 2026-12-23)", function()
		for cardId: string, useful: number in { BananaDrop = 1, TripleJump = 2 } :: { [string]: number } do
			HandService.give(ME, hand({ cardId, cardId, cardId }))
			for _ = 1, useful do
				expect((play(ME, cardId))).toBe(true)
			end
			local built, shown = #builds, #plays
			expect({ play(ME, cardId) } :: { any }).toEqual({ false, "AddsNothing" } :: { any })
			expect(#builds).toBe(built)
			expect(#plays).toBe(shown)
			expect(lastState()).toEqual({
				cards = table.create(3 - useful, cardId),
				refused = "AddsNothing",
				answers = request,
			})
			-- the next round it counts again
			HandService.endRound()
			expect((play(ME, cardId))).toBe(true)
		end
	end)

	it("an Underdog Arc while level with the Leader; one win behind it plays (#205)", function()
		HandService.give(ME, hand({ "UnderdogArc" }))
		expect({ play(ME, "UnderdogArc") } :: { any }).toEqual({ false, "AddsNothing" } :: { any })
		expect(lastState().cards).toEqual({ "UnderdogArc" })
		expect(#counted).toBe(0)
		behind[ME] = 1
		expect((play(ME, "UnderdogArc"))).toBe(true)
	end)

	it("a player with no hand: no reply either", function()
		expect({ play(ME, "Zoomies") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect(#states).toBe(0)
	end)
end)

describe("HandService throwing a Curse (#106)", function()
	it("throws a Curse: it leaves the hand, stays out of the thrower's build, everyone hears it", function()
		HandService.give(ME, hand({ "SauceTrail", "Zoomies" }))
		expect((throw(ME, "SauceTrail", OTHER))).toBe(true)
		expect(#builds).toBe(0)
		expect(lastState()).toEqual({ cards = { "Zoomies" }, answers = request })
		expect(plays).toEqual({ { playerId = ME, cardId = "SauceTrail" } })
		expect(counted).toEqual({ ME })
		expect(refreshed).toEqual({ OTHER })
		expect(curses).toEqual({
			{ target = OTHER, cardId = "SauceTrail", endsAt = clock + 10, by = ME, immune = false },
		})
		expect((play(ME, "Zoomies"))).toBe(true) -- a Curse in the build would throw here
		expect(CardBuild.stat(builds[1].build, "MoveSpeed", 16)).toBeCloseTo(19.2, 5)
	end)

	it("says which running Curse a throw replaced", function()
		HandService.give(ME, hand({ "SauceTrail", "ButterFingers" }))
		throw(ME, "SauceTrail", OTHER)
		throw(ME, "ButterFingers", OTHER)
		expect(curses[2]).toEqual({
			target = OTHER,
			cardId = "ButterFingers",
			endsAt = clock + 60,
			usesLeft = 2,
			by = ME,
			replaced = "SauceTrail",
			immune = true,
		})
	end)

	it("lands the 2nd and refuses the 3rd in a round, and takes them again next round", function()
		HandService.give(ME, hand(table.create(4, "SauceTrail")))
		expect((throw(ME, "SauceTrail", OTHER))).toBe(true)
		expect((throw(ME, "SauceTrail", OTHER))).toBe(true)
		expect({ throw(ME, "SauceTrail", OTHER) } :: { any }).toEqual({ false, "Immune" } :: { any })
		expect((throw(ME, "SauceTrail", THIRD))).toBe(true)
		HandService.endRound()
		HandService.give(ME, hand({ "SauceTrail" }))
		expect((throw(ME, "SauceTrail", OTHER))).toBe(true)
	end)

	it("two throws in one frame at a player with 1 this round: one lands, the other keeps the card", function()
		HandService.give(ME, hand({ "SauceTrail", "SauceTrail" }))
		HandService.give(THIRD, hand({ "ButterFingers" }))
		throw(ME, "SauceTrail", OTHER)
		expect((throw(ME, "SauceTrail", OTHER))).toBe(true)
		expect({ throw(THIRD, "ButterFingers", OTHER, true) } :: { any }).toEqual({ false, "Immune" } :: { any })
		expect((HandService.handOf(THIRD) :: HandRules.Hand).cards).toEqual({ "ButterFingers" })
		expect(AimedCurses.running(OTHER, clock)).toBe("SauceTrail")
	end)

	it("a leaver's bot stays cursed and keeps the count", function()
		HandService.give(ME, hand({ "ButterFingers", "SauceTrail", "SauceTrail" }))
		HandService.give(OTHER, hand({}))
		throw(ME, "ButterFingers", OTHER)
		table.clear(curses)
		HandService.adopt(OTHER, BOT)
		HandService.forget(OTHER)
		expect(curses).toEqual({
			{ target = OTHER, immune = false },
			{ target = BOT, cardId = "ButterFingers", endsAt = clock + 60, usesLeft = 2, immune = false },
		})
		expect((throw(ME, "SauceTrail", BOT))).toBe(true)
		expect({ throw(ME, "SauceTrail", BOT) } :: { any }).toEqual({ false, "Immune" } :: { any })
	end)

	it("tells a joining player, and only them, about every cursed or immune player", function()
		HandService.give(ME, hand({ "SauceTrail", "SauceTrail", "SauceTrail", "ButterFingers" }))
		throw(ME, "SauceTrail", BOT)
		throw(ME, "SauceTrail", THIRD)
		throw(ME, "SauceTrail", THIRD)
		clock += 20 -- all three have run out
		throw(ME, "ButterFingers", OTHER)
		table.clear(curses)
		HandService.join(JOINER)
		expect(cursesToOne).toEqual({
			{
				to = JOINER,
				payload = {
					target = OTHER,
					cardId = "ButterFingers",
					endsAt = clock + 60,
					usesLeft = 2,
					immune = false,
				},
			},
			{ to = JOINER, payload = { target = THIRD, immune = true } },
		} :: { any })
		expect(#curses).toBe(0)
	end)

	it("leaves no icon behind", function()
		HandService.give(ME, hand({ "ButterFingers", "ButterFingers", "SauceTrail" }))
		throw(ME, "ButterFingers", OTHER)
		AimedCurses.spend(OTHER, "ReloadTime", clock)
		expect(lastCurse(OTHER)).toEqual({
			target = OTHER,
			cardId = "ButterFingers",
			endsAt = clock + 60,
			usesLeft = 1,
			immune = false,
		})
		AimedCurses.spend(OTHER, "ReloadTime", clock)
		expect(lastCurse(OTHER)).toEqual({ target = OTHER, immune = false })

		throw(ME, "ButterFingers", OTHER)
		HandService.endRound()
		expect(lastCurse(OTHER)).toEqual({ target = OTHER, immune = false })

		throw(ME, "SauceTrail", OTHER)
		expect((lastCurse(OTHER) :: any).cardId).toBe("SauceTrail")
		HandService.forget(OTHER) -- left, and no bot took the slot
		expect(lastCurse(OTHER)).toEqual({ target = OTHER, immune = false })
	end)
end)

describe("HandService takes every copy that still adds something", function()
	it("a 3rd copy at half: stats, shield, streak, heal and lifesteal below 100%", function()
		for _, cardId in
			{ "ThiccSkin", "BubbleWrapArmor", "MewingStreak", "HotSpring", "MoonShoes", "BiggerMag", "VampireFangs" }
		do
			HandService.give(ME, hand({ cardId, cardId, cardId }))
			for _ = 1, 3 do
				expect(`{cardId} {play(ME, cardId)}`).toBe(`{cardId} true`)
			end
		end
	end)

	it("counts the copies played, not the ones held or what others played", function()
		HandService.give(OTHER, hand({ "BananaDrop" }))
		expect((play(OTHER, "BananaDrop"))).toBe(true)
		HandService.give(ME, hand({ "BananaDrop", "BananaDrop", "BananaDrop" }))
		expect((play(ME, "BananaDrop"))).toBe(true)
	end)

	it("a card with several effects while any one of them adds something", function()
		local mixed: any = {
			id = "Mixed",
			name = "Mixed",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			effects = {
				{ kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 }, -- nothing from the 2nd copy on
				{ kind = "stat", stat = "MoveSpeed", mul = 1.1 },
			} :: { any },
		}
		fakeCards.Mixed = mixed
		HandService.give(ME, hand({ "Mixed", "Mixed", "Mixed" }))
		for _ = 1, 3 do
			expect((play(ME, "Mixed"))).toBe(true)
		end
		mixed.effects[2] = nil
		HandService.give(ME, hand({ "Mixed", "Mixed" }))
		expect((play(ME, "Mixed"))).toBe(true)
		expect({ play(ME, "Mixed") } :: { any }).toEqual({ false, "AddsNothing" } :: { any })
	end)
end)

describe("HandService weapon cards (#177)", function()
	it("takes the other weapon, then the first one again: only the one in slot 2 is refused", function()
		HandService.give(ME, hand({ "ChickenBlaster", "ChickenBlaster", "NoodleSniper" }))
		expect((play(ME, "ChickenBlaster"))).toBe(true)
		expect({ play(ME, "ChickenBlaster") } :: { any }).toEqual({ false, "WeaponHeld" } :: { any })
		expect((play(ME, "NoodleSniper"))).toBe(true)
		expect(CardBuild.weapon(builds[2].build)).toBe("NoodleSniper")
		expect((play(ME, "ChickenBlaster"))).toBe(true)
		expect(CardBuild.weapon(builds[3].build)).toBe("ChickenBlaster")
		expect(lastState().cards).toEqual({})
	end)
end)

describe("HandService under abuse", function()
	it("plays one copy once when it is asked for twice in the same frame", function()
		HandService.give(ME, hand({ "Zoomies", "BiggerMag" }))
		expect((play(ME, "Zoomies"))).toBe(true)
		expect({ play(ME, "Zoomies", true) } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect(#plays).toBe(1)
	end)

	it("answers no more than the limit in a second, whatever is sent, and starts again after it", function()
		local limit = Config.Hands.PlayRequestsPerSecond
		HandService.give(ME, hand({ "Zoomies" }))
		table.clear(states)
		clock += 1
		for i = 1, 500 do
			ask(ME, if i % 2 == 0 then { cardId = "Nope", request = i } else "junk", true)
		end
		expect(#states).toBe(limit)
		expect({ play(ME, "Zoomies", true) } :: { any }).toEqual({ false, "RateLimited" } :: { any })
		expect(#builds).toBe(0)
		expect((play(ME, "Zoomies"))).toBe(true)
	end)

	it("lets an honest player empty a full hand in one second", function()
		local cards = table.create(Config.Hands.MaxCards, "Zoomies")
		HandService.give(ME, hand(cards, "HotSpring"))
		clock += 1
		for _ = 1, Config.Hands.MaxCards do
			expect((play(ME, "Zoomies", true))).toBe(true)
		end
		expect((play(ME, "HotSpring", true))).toBe(true)
	end)

	it("limits each player on their own", function()
		HandService.give(OTHER, hand({ "Zoomies" }))
		clock += 1
		for _ = 1, 100 do
			ask(ME, "junk", true)
		end
		expect((play(OTHER, "Zoomies", true))).toBe(true)
	end)

	it("plays nothing for a player who has left", function()
		HandService.give(ME, hand({ "Zoomies" }))
		HandService.forget(ME)
		table.clear(states)
		expect({ play(ME, "Zoomies") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect(#builds + #plays + #states).toBe(0)
	end)

	it("does nothing at all while hands are off", function()
		HandService.give(ME, hand({ "Zoomies" }))
		table.clear(states)
		enabled = false
		expect({ play(ME, "Zoomies") } :: { any }).toEqual({ false, "Off" } :: { any })
		expect(#builds + #plays + #states).toBe(0)
	end)
end)

describe("HandService counts for the match summary (#25)", function()
	it("counts each play that stands once, and never a refused one", function()
		HandService.give(ME, hand({ "Zoomies", "BananaDrop", "BananaDrop", "ButterFingers" }, "HotSpring"))
		play(ME, "Zoomies")
		play(ME, "HotSpring")
		play(ME, "BananaDrop")
		for _, id in { "BananaDrop", "ButterFingers", "ThiccSkin" } do -- AddsNothing, NeedsTarget, NotHeld
			expect((play(ME, id))).toBe(false)
		end
		alive[ME] = nil
		play(ME, "BananaDrop")
		ask(ME, "junk")
		expect(counted).toEqual({ ME, ME, ME })
	end)

	it("doesn't count a leaver's cards again for the bot that takes the slot", function()
		HandService.give(ME, hand({ "Zoomies" }))
		play(ME, "Zoomies")
		HandService.adopt(ME, OTHER)
		expect(counted).toEqual({ ME })
	end)
end)

describe("HandService.adopt (#22)", function()
	it("moves the hand and this round's cards to the bot, builds them in, and shows them under the bot", function()
		levels[ME] = { ThiccSkin = 5 }
		HandService.give(ME, hand({ "ThiccSkin", "Zoomies" }, "HotSpring"))
		play(ME, "ThiccSkin")
		table.clear(builds)
		table.clear(plays)
		HandService.adopt(ME, OTHER)
		expect(HandService.handOf(ME)).toBeNil()
		expect((HandService.handOf(OTHER) :: HandRules.Hand).cards).toEqual({ "Zoomies" })
		expect((HandService.handOf(OTHER) :: HandRules.Hand).character).toBe("HotSpring")
		expect(#builds).toBe(1)
		expect(builds[1].id).toBe(OTHER)
		expect(CardBuild.stat(builds[1].build, "MaxHealth", 100)).toBeCloseTo(115, 5) -- a bot has no card levels
		expect(plays).toEqual({ { playerId = OTHER, cardId = "ThiccSkin" } })
		expect((play(OTHER, "Zoomies"))).toBe(true)
		expect(CardBuild.stat(builds[2].build, "MaxHealth", 100)).toBeCloseTo(115, 5)
	end)

	it("leaves the leaver nothing to play", function()
		HandService.give(ME, hand({ "Zoomies" }))
		HandService.adopt(ME, OTHER)
		expect({ play(ME, "Zoomies") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
	end)

	it("sends the leaver nothing of the bot's hand, in the menu or back in the match with their own", function()
		HandService.give(ME, hand({ "ThiccSkin", "Zoomies", "BiggerMag" }, "HotSpring"))
		HandService.adopt(ME, BOT)
		HandService.forget(ME)
		table.clear(states)
		expect((play(BOT, "ThiccSkin"))).toBe(true)
		expect(seenBy(ME)).toEqual({})
		HandService.give(ME, hand({ "FastHands" }))
		expect((play(BOT, "Zoomies"))).toBe(true)
		expect(seenBy(ME)).toEqual({ "FastHands" })
	end)

	it("does nothing for someone with no hand", function()
		HandService.adopt(ME, OTHER)
		expect(#builds).toBe(0)
		expect(HandService.trackedCount()).toBe(0)
	end)
end)

describe("HandService clearing up", function()
	it("empties the hand on the client of someone who goes to the menu, also after a bot took it", function()
		HandService.give(ME, hand({ "Zoomies" }, "HotSpring"))
		HandService.adopt(ME, OTHER)
		table.clear(states)
		HandService.forget(ME)
		expect(states).toEqual({ { id = ME, payload = { cards = {} } } })
	end)

	it("clears every hand at once at the match end and tells the owners", function()
		HandService.give(ME, hand({ "Zoomies" }))
		HandService.give(OTHER, hand({ "BiggerMag" }))
		table.clear(states)
		HandService.clear()
		expect(#states).toBe(2)
		expect(states[1].payload).toEqual({ cards = {} })
		expect(HandService.trackedCount()).toBe(0)
	end)

	it("sends nothing while hands are off, and leaves the weapon the draft keeps through MENU (#162)", function()
		enabled = false
		HandService.endRound()
		HandService.forget(ME)
		HandService.clear()
		expect(cleared).toBe(0)
		expect(#states).toBe(0)
	end)
end)

describe("HandService.join", function()
	it("tells a joining player, and only them, the cards already played this round, and no hand", function()
		HandService.give(OTHER, hand({ "Zoomies", "BiggerMag" }))
		play(OTHER, "Zoomies")
		table.clear(states)
		HandService.join(ME)
		expect(states).toEqual({})
		expect(toOne).toEqual({ { to = ME, payload = { playerId = OTHER, cardId = "Zoomies" } } })
		HandService.endRound()
		HandService.join(ME)
		expect(#toOne).toBe(1)
	end)
end)

describe("HandService.start", function()
	it("forgets someone who leaves the server a step later, so a bot can take the hand first (#22)", function()
		HandService.give(ME, hand({ "Zoomies" }))
		HandService.give(OTHER, hand({ "BiggerMag" }))
		handlers.removing({ UserId = ME })
		expect(HandService.handOf(ME)).never.toBeNil()
		task.wait()
		expect(HandService.handOf(ME)).toBeNil()
		expect(HandService.handOf(OTHER)).never.toBeNil()
		play(OTHER, "BiggerMag")
		handlers.added({ UserId = ME })
		expect(#toOne).toBe(1)
	end)
end)

describe("Config.Hands", function()
	it("is still off, with a play limit that fits a full hand", function()
		expect(Config.Hands.Enabled).toBe(false)
		expect(Config.Hands.PlayRequestsPerSecond > Config.Hands.MaxCards + 1).toBe(true)
	end)
end)

return nil
