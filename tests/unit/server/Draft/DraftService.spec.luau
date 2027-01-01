--!strict
-- DraftService (#16): the draft between rounds, driven through `phase` with hand-built round snapshots and fake
-- sends, so nothing waits and no Player is needed. Ids 1 to 3 are humans, -1 is a bot.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local LeaderCurses = require(ServerScriptService.Server.Cards.LeaderCurses)
local DraftService = require(ServerScriptService.Server.Draft.DraftService)
local MatchStats = require(ServerScriptService.Server.Rounds.MatchStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach

local function card(id: string): Cards.Card
	local found = Cards.get(id)
	assert(found, `{id} is missing from the catalog`)
	return found
end

local THICC, MAG, HANDS, BUTTER, SAUCE =
	card("ThiccSkin"), card("BiggerMag"), card("FastHands"), card("ButterFingers"), card("SauceTrail")
local BOT = -1
local DRAFT_ENDS = 112
local ROUND_ENDS = 172

type Picked = { to: number, id: number, cardId: string }

local clock = 100
local humans: { number } = {}
local offers: { [number]: { offers: { string }, picks: number, endsAt: number } } = {}
local offerSends = 0
local picked: { Picked } = {}
local curseSends: { { to: number?, target: number?, count: number } } = {}
local builds: { [number]: CardBuild.Build } = {}
local newMatches = 0 -- #177: match resets passed to combat (kept card weapons cleared)
local refreshed: { number } = {}
local logs: { string } = {}
local levels: { [number]: { [string]: number } } = {} -- each human's card levels (#107); bots have none

local handsOn = false -- #105
local ownPicks: { number } = {} -- #331: who the analytics were told picked a card

local function use(pool: { Cards.Card })
	DraftService.use({
		rng = Random.new(16),
		clock = function()
			return clock
		end,
		pool = pool,
		humans = function()
			return humans
		end,
		sendOffers = function(id, payload)
			offerSends += 1
			offers[id] = payload
		end,
		sendPicked = function(to, payload)
			table.insert(picked, { to = to, id = payload.playerId, cardId = payload.cardId })
		end,
		sendCurses = function(to, payload)
			table.insert(curseSends, { to = to, target = payload.target, count = #payload.curses })
		end,
		setBuild = function(id, build)
			builds[id] = build
		end,
		refreshHeld = function(id)
			table.insert(refreshed, id)
		end,
		log = function(line)
			table.insert(logs, line)
		end,
		levelsOf = function(id)
			return levels[id]
		end,
		newMatch = function()
			newMatches += 1
		end,
		handsOn = function()
			return handsOn
		end,
		countPick = function(id)
			table.insert(ownPicks, id)
		end,
	})
end

local function snap(phase: any, fields: { [string]: any }?): any
	local s = {
		phase = phase,
		endsAt = if phase == "Draft" then DRAFT_ENDS else ROUND_ENDS,
		round = 1,
		winner = nil,
		wins = {},
		leader = nil,
		knockoutOrder = {},
		participants = { BOT, 1, 2, 3 },
	}
	local given: { [string]: any } = fields or {}
	for key, value in given do
		s[key] = value
	end
	return s
end

-- A round with everyone in it, then the draft after it.
local function draft(fields: { [string]: any }?)
	DraftService.phase("Round", snap("Round", { participants = (fields and fields.participants) or { BOT, 1, 2, 3 } }))
	DraftService.phase("Draft", snap("Draft", fields))
end

local function sentTo(to: number): { Picked }
	local list = {}
	for _, p in picked do
		if p.to == to then
			table.insert(list, p)
		end
	end
	return list
end

local function maxHealth(id: number): number
	local build = builds[id]
	return if build then CardBuild.stat(build, "MaxHealth", 100) else 100
end

beforeEach(function()
	DraftService.phase("Intermission", snap("Intermission"))
	LeaderCurses.reset()
	clock = 100
	handsOn = false
	humans = { 1, 2, 3 }
	table.clear(offers)
	offerSends = 0
	table.clear(picked)
	table.clear(curseSends)
	table.clear(builds)
	table.clear(refreshed)
	table.clear(logs)
	table.clear(ownPicks)
	table.clear(levels)
	use({ THICC, MAG, HANDS })
end)

describe("DraftService.open", function()
	it("sends each human exactly its own offers, picks and end time, and seats bots without a send", function()
		draft({ wins = { [1] = 1, [2] = 1, [3] = 1 } }) -- the bot is last place
		expect(offerSends).toBe(3)
		for _, id in { 1, 2, 3 } do
			expect(offers[id].offers).toEqual(DraftService.offersFor(id))
			expect(#offers[id].offers).toBe(Config.Draft.Offers)
			expect(offers[id].picks).toBe(Config.Draft.Picks)
			expect(offers[id].endsAt).toBe(DRAFT_ENDS)
		end
		expect(offers[BOT]).toBeNil()
		expect(#(DraftService.offersFor(BOT) :: { string })).toBe(Config.Draft.Offers)
	end)

	it("offers no Curse to the Leader, and none to anyone while there is no Leader", function()
		use({ BUTTER })
		draft({ leader = 2 })
		expect(offers[1].offers).toEqual({ "ButterFingers" })
		expect(offers[2].offers).toEqual({})
		DraftService.phase("Intermission", snap("Intermission"))
		draft()
		expect(offers[1].offers).toEqual({})
	end)

	it(
		"gives the first knocked out 4 offers and last place 2 picks, counting only players who were in the round",
		function()
			use(Cards.all())
			humans = { 1, 2, 3, 4 }
			DraftService.phase("Round", snap("Round", { participants = { 1, 2, 3 } }))
			-- 4 joined mid-round: 0 wins and no knockout, yet not last place
			DraftService.phase(
				"Draft",
				snap("Draft", { participants = { 1, 2, 3, 4 }, wins = { [1] = 1 }, knockoutOrder = { 3 } })
			)
			expect(#offers[3].offers).toBe(Config.Draft.FirstKnockedOutOffers)
			expect(offers[3].picks).toBe(Config.Draft.LastPlacePicks)
			expect(#offers[2].offers).toBe(Config.Draft.Offers)
			expect(offers[2].picks).toBe(Config.Draft.Picks)
			expect(offers[4].picks).toBe(Config.Draft.Picks)
		end
	)

	it("deals from every starter card and nothing else in a real match (#205)", function()
		local ids = {}
		for _, c in DraftService.Defaults.pool do
			table.insert(ids, c.id)
		end
		local starters = table.clone(Config.Deck.StarterCards) :: { string }
		table.sort(starters)
		expect(ids).toEqual(starters)
	end)

	it("never deals to someone who joins mid-draft", function()
		draft()
		humans = { 1, 2, 3, 4 }
		DraftService.join(4)
		expect(#(DraftService.offersFor(1) :: { string })).toBe(Config.Draft.Offers) -- the draft is open and dealt
		expect(offers[4]).toBeNil()
		expect(DraftService.offersFor(4)).toBeNil()
		expect((DraftService.pick(4, "ThiccSkin"))).toBe(false)
	end)
end)

describe("DraftService.pick", function()
	it(
		"tells only the picker at once and builds the Upgrade at the close, so nothing replicated shows it early",
		function()
			use({ THICC })
			draft()
			expect((DraftService.pick(1, "ThiccSkin"))).toBe(true)
			expect(#picked).toBe(1)
			expect(picked[1]).toEqual({ to = 1, id = 1, cardId = "ThiccSkin" })
			-- combat publishes weapon stats as Player attributes every client can read, so no build during the draft
			expect(builds[1]).toBeNil()
			DraftService.phase("Round", snap("Round"))
			expect(maxHealth(1)).toBe(115)
		end
	)

	it("keeps a Curse out of the build", function()
		use({ BUTTER })
		draft({ leader = 3 })
		expect((DraftService.pick(1, "ButterFingers"))).toBe(true)
		expect(builds[1]).toBeNil()
		expect(#DraftService.cardsOf(1)).toBe(1)
	end)

	it("refuses a pick with no draft, a card not offered and a pick past the end time", function()
		use({ THICC })
		expect(select(2, DraftService.pick(1, "ThiccSkin"))).toBe("NoDraft")
		draft()
		expect(select(2, DraftService.pick(1, "BiggerMag"))).toBe("NotOffered")
		expect(select(2, DraftService.pick(1, "ThiccSkin", DRAFT_ENDS + 0.01))).toBe("Closed")
		expect(#picked).toBe(0)
	end)

	it("drops the request past the limit before reading its payload, and sends nothing on a refusal", function()
		use({ THICC })
		draft()
		local player = { UserId = 1 } :: any
		for _ = 1, Config.Draft.PickRequestsPerSecond do
			expect(select(2, DraftService.pickCard(player, { cardId = 5 }))).toBe("BadPayload")
		end
		expect(select(2, DraftService.pickCard(player, { cardId = "ThiccSkin" }))).toBe("RateLimited")
		expect(#picked).toBe(0)
		clock += 1
		expect((DraftService.pickCard(player, { cardId = "ThiccSkin" }))).toBe(true)
		expect(#picked).toBe(1)
	end)
end)

describe("DraftService close", function()
	it("auto-picks unpicked seats at the close and shows each pick to every human once", function()
		use({ THICC })
		draft()
		DraftService.pick(1, "ThiccSkin")
		DraftService.phase("Round", snap("Round"))
		expect(maxHealth(2)).toBe(115)
		expect(maxHealth(BOT)).toBe(115)
		for _, to in { 1, 2, 3 } do
			local got = sentTo(to)
			expect(#got).toBe(4) -- one per seat, the bot's included
			local own = 0
			for _, p in got do
				if p.id == to then
					own += 1
				end
			end
			expect(own).toBe(1)
		end
	end)

	it("puts the picked Curses on the Leader for the next round, one entry per card", function()
		use({ BUTTER })
		draft({ leader = 3 })
		DraftService.pick(1, "ButterFingers")
		DraftService.phase("Round", snap("Round", { leader = 3 }))
		-- three seats took Butter Fingers (one by hand, two at the close): one entry
		expect(LeaderCurses.state(ROUND_ENDS - Config.Round.RoundSeconds)).toEqual({
			target = 3,
			curses = { { cardId = "ButterFingers", endsAt = ROUND_ENDS, usesLeft = 2 } },
		})
	end)

	it("starts a Curse at the round's start, not at the pick", function()
		use({ SAUCE })
		draft({ leader = 3 })
		DraftService.phase("Round", snap("Round", { leader = 3 }))
		local start = ROUND_ENDS - Config.Round.RoundSeconds
		expect(LeaderCurses.state(start).curses[1].endsAt).toBe(start + 10)
	end)

	it("lets the Curses fizzle when nobody leads at the close, and logs it", function()
		use({ BUTTER })
		draft({ leader = 3 })
		DraftService.phase("Round", snap("Round", { leader = nil }))
		expect(LeaderCurses.state(150).target).toBeNil()
		expect(table.find(logs, "[Draft] curse round=2 target=none cards=ButterFingers,ButterFingers,ButterFingers")).never.toBeNil()
	end)

	it(
		"lets the Curses fizzle when the Leader changed during the draft, so nobody is cursed by their own pick",
		function()
			use({ BUTTER })
			draft({ leader = 3 })
			DraftService.pick(2, "ButterFingers")
			-- 3 left mid-draft and 2, who picked a Curse against 3, leads now
			DraftService.phase("Round", snap("Round", { leader = 2, participants = { BOT, 1, 2 } }))
			expect(LeaderCurses.state(150).target).toBeNil()
		end
	)

	it("tells the analytics about a player's own pick, never an automatic one or a bot's (#331)", function()
		use({ THICC })
		draft()
		DraftService.pick(1, "ThiccSkin")
		DraftService.pick(BOT, "ThiccSkin")
		expect(ownPicks).toEqual({ 1 })
		DraftService.phase("Round", snap("Round", { round = 2 })) -- 2 and 3 let the timer run out
		expect(ownPicks).toEqual({ 1 })
	end)

	it("shows and builds nothing more when the match ends during a draft", function()
		use({ THICC })
		draft()
		DraftService.pick(1, "ThiccSkin")
		table.clear(picked)
		DraftService.phase("MatchEnd", snap("MatchEnd"))
		expect(#picked).toBe(0) -- no auto-picks, no reveal: the cards are cleared in the Intermission anyway
		expect(builds[1]).toBeNil()
		expect(builds[2]).toBeNil()
	end)

	it("counts each card in the match summary once the round starts, not one from a draft cut short (#25)", function()
		MatchStats.matchStarted()
		MatchStats.roundStarted({ { id = 1, name = "Ana", isBot = false }, { id = BOT, name = "Bot", isBot = true } })
		local function cardsOf(id: number): number
			for _, line in MatchStats.lines({ 1, BOT }, {}) do
				if line.id == id then
					return line.cards
				end
			end
			error("no line")
		end
		use({ THICC, MAG, HANDS })
		draft({ participants = { BOT, 1 } })
		DraftService.pick(1, offers[1].offers[1])
		expect(cardsOf(1)).toBe(0) -- still hidden
		DraftService.phase("Round", snap("Round", { participants = { BOT, 1 } }))
		local first, botCards = cardsOf(1), cardsOf(BOT)
		expect(first >= 1).toBe(true)
		expect(first).toBe(#DraftService.cardsOf(1))
		expect(botCards >= 1).toBe(true) -- auto-picked at the close
		expect(botCards).toBe(#DraftService.cardsOf(BOT))

		DraftService.phase("Draft", snap("Draft", { round = 2, participants = { BOT, 1 } }))
		DraftService.pick(1, offers[1].offers[1])
		DraftService.phase("MatchEnd", snap("MatchEnd", { round = 2, participants = { BOT, 1 } }))
		expect(cardsOf(1)).toBe(first)
		MatchStats.matchStarted()
	end)

	it("refuses a pick after the close, and sets no curse at the match end", function()
		use({ BUTTER, THICC })
		draft({ leader = 3 })
		DraftService.phase("MatchEnd", snap("MatchEnd", { leader = 3 }))
		expect(select(2, DraftService.pick(1, "ThiccSkin", DRAFT_ENDS - 1))).toBe("Closed")
		expect(LeaderCurses.state(150).target).toBeNil()
	end)
end)

describe("DraftService match lifecycle", function()
	it("empties every build and the curse list in the Intermission", function()
		use({ THICC })
		draft()
		DraftService.phase("Round", snap("Round", { leader = 2 }))
		LeaderCurses.set(2, { BUTTER }, 100, ROUND_ENDS)
		DraftService.phase("Intermission", snap("Intermission"))
		expect(maxHealth(1)).toBe(100)
		expect(#DraftService.cardsOf(1)).toBe(0)
		expect(LeaderCurses.state(150).target).toBeNil()
	end)

	it("drops a leaver's seat and open picks, so nobody sees them and their Curse never lands", function()
		use({ BUTTER, THICC })
		-- the Leader (3) is last place with only Thicc Skin; 2 and the bot auto-pick Thicc Skin (Upgrades first)
		draft({ leader = 3, wins = { [1] = 1, [2] = 1, [BOT] = 1, [3] = 0 } })
		DraftService.pick(1, "ButterFingers")
		DraftService.forget(1)
		table.clear(picked)
		humans = { 2, 3 }
		DraftService.phase("Round", snap("Round", { leader = 3, participants = { BOT, 2, 3 } }))
		expect(#picked).toBe(6)
		for _, p in picked do
			expect(p.to == 1 or p.id == 1).toBe(false)
		end
		expect(LeaderCurses.state(150).target).toBeNil()
		expect(DraftService.offersFor(1)).toBeNil()
	end)

	it("prunes the cards of an id missing from the next snapshot", function()
		use({ THICC })
		draft()
		DraftService.phase("Round", snap("Round", { participants = { 1, 2, 3 } }))
		expect(#DraftService.cardsOf(BOT)).toBe(0)
		expect(#DraftService.cardsOf(1)).toBe(1)
	end)

	it("moves a leaver's cards to the bot that takes the slot, rebuilds, and shows them under the bot", function()
		use({ THICC })
		draft()
		DraftService.phase("Round", snap("Round"))
		table.clear(picked)
		humans = { 2, 3 }
		DraftService.adopt(1, -2)
		expect(#DraftService.cardsOf(1)).toBe(0)
		expect(#DraftService.cardsOf(-2)).toBe(1)
		expect(maxHealth(-2)).toBe(115)
		expect(sentTo(2)).toEqual({ { to = 2, id = -2, cardId = "ThiccSkin" } })
		expect(sentTo(3)).toEqual({ { to = 3, id = -2, cardId = "ThiccSkin" } })
	end)

	it("keeps the draft's Curses on the Leader's slot when a bot takes it mid-draft", function()
		use({ BUTTER })
		draft({ leader = 3 })
		DraftService.pick(2, "ButterFingers")
		DraftService.adopt(3, -3) -- the Leader left; the bot has their wins, so it leads now
		DraftService.phase("Round", snap("Round", { leader = -3, participants = { BOT, 1, 2, -3 } }))
		expect(LeaderCurses.state(150).target).toBe(-3)
	end)

	it("moves the running Curses to the bot that takes the Leader's slot", function()
		use({ BUTTER })
		draft({ leader = 3 })
		DraftService.phase("Round", snap("Round", { leader = 3 }))
		expect(LeaderCurses.state(150).target).toBe(3)
		DraftService.adopt(3, -3)
		expect(LeaderCurses.state(150).target).toBe(-3)
		expect(#LeaderCurses.state(150).curses > 0).toBe(true)
	end)

	it("never sends a joiner the cards of someone who already left", function()
		use({ THICC })
		draft()
		DraftService.phase("Round", snap("Round"))
		DraftService.forget(1)
		table.clear(picked)
		DraftService.join(9)
		expect(#sentTo(9)).toBe(3)
		for _, p in sentTo(9) do
			expect(p.id).never.toBe(1)
		end
	end)

	it("starts a player who went back to the menu and pressed PLAY again with no cards (#135)", function()
		use({ THICC })
		draft()
		DraftService.phase("Round", snap("Round"))
		DraftService.forget(1) -- opened the menu mid-match and no bot took the slot
		expect(#DraftService.cardsOf(1)).toBe(1) -- kept until the next phase change, in case a bot adopts them
		table.clear(picked)
		DraftService.enter(1) -- PLAY again before that phase change
		expect(#DraftService.cardsOf(1)).toBe(0)
		expect(#picked).toBe(0) -- clients already have everything public; nothing is sent again
		-- still in the next snapshot, yet the old cards don't come back
		DraftService.phase("Draft", snap("Draft"))
		expect(#DraftService.cardsOf(1)).toBe(0)
	end)

	it("counts kills for the tie-break only during a round", function()
		DraftService.knockout(9, 1) -- in the Intermission (beforeEach)
		DraftService.knockout(9, 1)
		DraftService.phase("Round", snap("Round"))
		DraftService.knockout(3, 2)
		DraftService.phase("Draft", snap("Draft", { participants = { 1, 2 }, wins = {} }))
		expect(offers[1].picks).toBe(Config.Draft.LastPlacePicks) -- 0 round kills against 1
		expect(offers[2].picks).toBe(Config.Draft.Picks)
	end)

	it("counts no kill for a knockout nobody is credited with (a food launcher hit on its own stepper, #84)", function()
		DraftService.phase("Round", snap("Round"))
		DraftService.knockout(1, nil) -- must not count (nor fail on a nil key)
		DraftService.knockout(3, 2)
		DraftService.phase("Draft", snap("Draft", { participants = { 1, 2 }, wins = {} }))
		expect(offers[1].picks).toBe(Config.Draft.LastPlacePicks) -- 0 round kills against 1
		expect(offers[2].picks).toBe(Config.Draft.Picks)
	end)

	it("sends a joiner every public card and the curse state, never a pick still hidden in an open draft", function()
		use({ THICC })
		draft()
		DraftService.phase("Round", snap("Round"))
		DraftService.phase("Draft", snap("Draft", { round = 2 }))
		DraftService.pick(2, "ThiccSkin")
		table.clear(picked)
		DraftService.join(9)
		expect(#sentTo(9)).toBe(4) -- last draft's 4 picks, not 2's new one
		expect(curseSends[#curseSends].to).toBe(9)
	end)

	it("breaks a last-place tie on fewest kills this match when the tied players weren't knocked out", function()
		DraftService.phase("Round", snap("Round"))
		DraftService.knockout(2, 1)
		DraftService.knockout(3, 2)
		DraftService.knockout(BOT, 2)
		DraftService.phase("Draft", snap("Draft", { participants = { 1, 2 }, wins = {} }))
		expect(offers[1].picks).toBe(Config.Draft.LastPlacePicks)
		expect(offers[2].picks).toBe(Config.Draft.Picks)
	end)

	it("logs each pick, each curse and the win spread with the Leader after round 2", function()
		use({ BUTTER })
		draft({ leader = 3, round = 2, wins = { [1] = 1, [3] = 1, [BOT] = 1 } }) -- 2 is last place
		DraftService.pick(1, "ButterFingers")
		DraftService.phase("Round", snap("Round", { leader = 3, round = 2 }))
		DraftService.phase("MatchEnd", snap("MatchEnd", { winner = 3, round = 3 }))
		expect(logs[1]).toBe(
			"[Draft] pick round=2 id=1 card=ButterFingers auto=false offers=ButterFingers picks=1 lastPlace=false"
		)
		expect(table.find(logs, "[Draft] curse round=3 target=3 cards=ButterFingers,ButterFingers,ButterFingers")).never.toBeNil()
		expect(logs[#logs]).toBe("[Draft] winspread round2Leader=3 winner=3 rounds=3 humans=3 bots=1")
	end)

	it("republishes the old and new target and sends the whole curse state when the curses change", function()
		LeaderCurses.onChanged(DraftService.cursesChanged)
		LeaderCurses.set(2, { BUTTER }, 100, ROUND_ENDS)
		LeaderCurses.set(3, { BUTTER }, 100, ROUND_ENDS)
		expect(refreshed).toEqual({ 2, 2, 3 })
		expect(curseSends[#curseSends]).toEqual({ to = nil, target = 3, count = 1 })
	end)
end)

describe("DraftService card levels (#107)", function()
	it("builds each human's cards at that human's levels and every bot's at level 1", function()
		use({ THICC })
		levels[1] = { ThiccSkin = 5 }
		levels[2] = { ThiccSkin = 3 }
		draft()
		DraftService.phase("Round", snap("Round"))
		expect(maxHealth(1)).toBeCloseTo(100 + 15 * 1.08, 6)
		expect(maxHealth(2)).toBeCloseTo(100 + 15 * 1.04, 6)
		expect(maxHealth(3)).toBe(115)
		expect(maxHealth(BOT)).toBe(115)
	end)
end)

describe("DraftService while hands are on (#105)", function()
	it("offers nothing, takes no pick and picks nothing by itself", function()
		handsOn = true
		draft({ leader = 2 })
		expect(offerSends).toBe(0)
		expect(DraftService.offersFor(BOT)).toBeNil()
		expect((DraftService.pick(1, "ThiccSkin"))).toBe(false)
		DraftService.phase("Round", snap("Round", { round = 1 }))
		expect(#picked).toBe(0)
		expect((next(builds))).toBeNil()
		expect(#DraftService.cardsOf(1)).toBe(0)
	end)

	it("still starts a new match clean", function()
		handsOn = true
		local before = newMatches
		DraftService.phase("Intermission", snap("Intermission"))
		expect(newMatches).toBe(before + 1)
	end)

	it("gives a real match to hands (#108)", function()
		expect((DraftService.Defaults.handsOn :: () -> boolean)()).toBe(true)
	end)
end)

describe("DraftService weapon cards (#177, the draft path)", function()
	it("builds a picked weapon card into combat at the close, so it gives the weapon for the match", function()
		use({ card("NoodleSniper") })
		draft()
		expect((DraftService.pick(1, "NoodleSniper"))).toBe(true)
		expect(builds[1]).toBeNil() -- nothing replicated shows it during the draft
		DraftService.phase("Round", snap("Round"))
		expect(CardBuild.weapon(builds[1])).toBe("NoodleSniper")
		-- the next draft keeps it in the build: it lasts the match
		use({ THICC })
		draft()
		DraftService.pick(1, "ThiccSkin")
		DraftService.phase("Round", snap("Round", { round = 2 }))
		expect(CardBuild.weapon(builds[1])).toBe("NoodleSniper")
		-- a new match takes it away
		DraftService.phase("Intermission", snap("Intermission"))
		expect(CardBuild.weapon(builds[1])).toBe(nil)
	end)

	it("never offers a 2nd copy of the weapon card a player already holds", function()
		use({ card("NoodleSniper") })
		draft()
		DraftService.pick(1, "NoodleSniper")
		DraftService.phase("Round", snap("Round"))
		draft()
		expect(DraftService.offersFor(1)).toEqual({})
		expect(DraftService.offersFor(2)).toEqual({}) -- the close auto-picked it for 2 and 3 too
	end)
end)

describe("DraftService weapon cards through MENU (#177, kept by hatimthegoat-ui on 2026-12-21)", function()
	it("hands the leaver's weapon card to the takeover bot with the slot", function()
		use({ card("NoodleSniper") })
		draft()
		DraftService.pick(1, "NoodleSniper")
		DraftService.phase("Round", snap("Round"))
		DraftService.forget(1) -- MENU
		DraftService.adopt(1, BOT)
		expect(CardBuild.weapon(builds[BOT])).toBe("NoodleSniper")
	end)

	it("tells combat a new match started, even when nobody holds cards", function()
		newMatches = 0
		DraftService.phase("Intermission", snap("Intermission"))
		expect(newMatches).toBe(1)
	end)
end)

return nil
