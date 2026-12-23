--!strict
-- Win-spread simulation for the balance pass (#26). Not a spec: run it in Studio on a place built from
-- test.project.json (it sits at ReplicatedStorage.Tests.balance.WinSpread), for example from the command bar:
--   print(require(game.ReplicatedStorage.Tests.balance.WinSpread).report({ matches = 2000, seed = 1 }))
--
-- Six players play whole matches with the real match rules (MatchRules: first to WinsNeeded, at most MaxRounds,
-- the Leader), the real draft rules (DraftRules: who gets 4 offers, last place picks 2), the real offer draw (Offers,
-- with Config's rarity weights) and Curses landing on the Leader for one round. A round is a string of fights
-- between random pairs of players still standing (CardPower.fight) until one is left. The winner carries on at full
-- health but keeps what they spent: shield left, Butter Fingers reloads used, time unhit, ammo left. (A fight that ends
-- mid-reload hands on a full magazine, so that rare winner skips the rest of the reload; the curse use still counts.)
-- Each player has their own aim, so better players can be set up.
--
-- What it can't see is listed in CardPower: movement, cover, the storm, third parties joining a fight. Use it to
-- compare rule and card changes with each other, not as the real win rates. The plan's snowball check (vault
-- Ideas/Bonk Deck Merged Plan.md, "Win-spread check"): any player winning 40%+ of their matches, or the Leader after
-- round 2 winning over 60% of matches.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local CardPower = require(ReplicatedStorage.Shared.Cards.CardPower)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local DraftRules = require(ServerScriptService.Server.Draft.DraftRules)
local DraftService = require(ServerScriptService.Server.Draft.DraftService)
local MatchRules = require(ServerScriptService.Server.Rounds.MatchRules)
local Offers = require(ServerScriptService.Server.Draft.Offers)

export type Setup = {
	matches: number,
	seed: number,
	aims: { number }?, -- each player's hit chance, 6 entries (default: everyone 0.5)
	weapons: { string }?, -- each player's weapon (default: Chicken Blaster for all; the duel favours it)
	draft: boolean?, -- false: no cards at all (the baseline)
	curses: boolean?, -- false: nobody picks Curses
	values: { [string]: number }?, -- how much players want each card (default: measured with CardPower)
}

export type Result = {
	matches: number,
	wins: { number }, -- matches won, by player 1..6
	round2Leaders: number, -- matches with a Leader after round 2
	round2LeaderWon: number, -- ...that the same player went on to win
	round2LeaderOnTwo: number, -- matches where one player won both of the first two rounds
	round2LeaderOnTwoWon: number,
	rounds: number, -- rounds played, all matches
	picks: { [string]: number }, -- cards picked, by id
}

local WinSpread = {}

local PLAYERS = 6
local IDS = { 1, 2, 3, 4, 5, 6 }

-- How much a player wants each card: its duel value; Curses by what they take off the Leader; cards the duel can't
-- see get a small value by tier so they still get picked.
local function measuredValues(rng: Random): { [string]: number }
	local guess = { Mid = 0.04, Based = 0.06, Goated = 0.1, AuraFarmer = 0.14, Brainrot = 0.18 }
	local values = {}
	for _, card in Cards.all() do
		local value = CardPower.cardValue(card.id, rng, 400)
		if value == nil then
			value = (guess :: any)[card.rarity] or 0.04
		end
		values[card.id] = math.abs(value :: number)
	end
	return values
end

local function pickBest(offers: { string }, count: number, values: { [string]: number }): { string }
	local ranked = table.clone(offers)
	table.sort(ranked, function(a, b)
		return (values[a] or 0) > (values[b] or 0)
	end)
	local picked = {}
	for i = 1, math.min(count, #ranked) do
		table.insert(picked, ranked[i])
	end
	return picked
end

-- One round: returns the winner and the knockout order (first out first).
local function playRound(
	fighters: { [number]: CardPower.Fighter },
	rng: Random,
	kills: { [number]: number }
): (number, { number })
	local alive = table.clone(IDS)
	local order = {}
	for _, id in IDS do
		fighters[id].carry = nil -- a new round: everyone spawns fresh
	end
	while #alive > 1 do
		local i = rng:NextInteger(1, #alive)
		local j = rng:NextInteger(1, #alive - 1)
		if j >= i then
			j += 1
		end
		local a, b = alive[i], alive[j]
		local share, leftA, leftB = CardPower.fight(fighters[a], fighters[b], rng)
		fighters[a].carry, fighters[b].carry = leftA, leftB
		local aWins = if share == 0.5 then rng:NextNumber() < 0.5 else share == 1
		local winner, loser = if aWins then a else b, if aWins then b else a
		kills[winner] = (kills[winner] or 0) + 1
		table.remove(alive, table.find(alive, loser) :: number)
		table.insert(order, loser)
	end
	return alive[1], order
end

function WinSpread.run(setup: Setup): Result
	local rng = Random.new(setup.seed)
	local values = setup.values or measuredValues(Random.new(setup.seed + 1))
	local pool = DraftService.starterPool(Cards.all())
	local result: Result = {
		matches = setup.matches,
		wins = { 0, 0, 0, 0, 0, 0 },
		round2Leaders = 0,
		round2LeaderWon = 0,
		round2LeaderOnTwo = 0,
		round2LeaderOnTwoWon = 0,
		rounds = 0,
		picks = {},
	}
	for _ = 1, setup.matches do
		local match = MatchRules.newMatch()
		local fighters: { [number]: CardPower.Fighter } = {}
		local owned: { [number]: { [string]: number } } = {}
		for _, id in IDS do
			fighters[id] = {
				weapon = if setup.weapons then setup.weapons[id] else "ChickenBlaster",
				cards = {},
				hitChance = if setup.aims then setup.aims[id] else 0.5,
			}
			owned[id] = {}
		end
		local kills: { [number]: number } = {}
		local pendingCurses: { string } = {}
		local round2Leader: number? = nil
		local onTwo = false
		while true do
			local leader = MatchRules.leader(match)
			for _, id in IDS do
				fighters[id].curses = if id == leader and #pendingCurses > 0 then pendingCurses else nil
			end
			pendingCurses = {}
			local winner, order = playRound(fighters, rng, kills)
			MatchRules.recordRound(match, winner)
			result.rounds += 1
			if match.round == 2 then
				round2Leader = MatchRules.leader(match)
				onTwo = round2Leader ~= nil and match.wins[round2Leader :: number] == 2
			end
			local over, matchWinner = MatchRules.matchOver(match)
			if over then
				if matchWinner then
					result.wins[matchWinner] += 1
				end
				if round2Leader then
					result.round2Leaders += 1
					if matchWinner == round2Leader then
						result.round2LeaderWon += 1
					end
					if onTwo then
						result.round2LeaderOnTwo += 1
						if matchWinner == round2Leader then
							result.round2LeaderOnTwoWon += 1
						end
					end
				end
				break
			end
			if setup.draft ~= false then
				local standing: DraftRules.Standing =
					{ participants = IDS, wins = match.wins, knockoutOrder = order, kills = kills }
				local last = DraftRules.lastPlace(standing, rng)
				local newLeader = MatchRules.leader(match)
				for _, id in IDS do
					local count = DraftRules.offerCount(standing, id)
					local offers = Offers.generate({
						pool = pool,
						owned = owned[id],
						count = count,
						allowCurses = setup.curses ~= false and newLeader ~= nil and id ~= newLeader,
						weights = Config.Draft.RarityWeights,
						maxCurses = Config.Draft.MaxCursesPerOffer,
					}, rng)
					for _, cardId in pickBest(offers, DraftRules.pickCount(id, last, #offers), values) do
						result.picks[cardId] = (result.picks[cardId] or 0) + 1
						if (Cards.get(cardId) :: any).type == "Curse" then
							table.insert(pendingCurses, cardId)
						else
							table.insert(fighters[id].cards, cardId)
							owned[id][cardId] = (owned[id][cardId] or 0) + 1
						end
					end
				end
			end
		end
	end
	return result
end

local function percent(part: number, whole: number): string
	return if whole > 0 then string.format("%.1f%%", 100 * part / whole) else "-"
end

-- One readable block: match wins by player, the two snowball numbers, rounds per match and the pick counts.
function WinSpread.report(setup: Setup): string
	local r = WinSpread.run(setup)
	local wins = {}
	local top = 0
	for i = 1, PLAYERS do
		table.insert(wins, percent(r.wins[i], r.matches))
		top = math.max(top, r.wins[i])
	end
	local picks = {}
	for id, n in r.picks do
		table.insert(picks, { id = id, n = n })
	end
	table.sort(picks, function(a, b)
		return a.n > b.n
	end)
	local pickText = {}
	for _, p in picks do
		table.insert(pickText, `{p.id} {p.n}`)
	end
	return table.concat({
		`matches {r.matches}, rounds per match {string.format("%.2f", r.rounds / r.matches)}`,
		`match wins by player: {table.concat(wins, " ")} (top {percent(top, r.matches)}; check: under 40%)`,
		`round-2 Leader won the match: {percent(r.round2LeaderWon, r.round2Leaders)} (check: 60% or less)`,
		`  when they won both of the first two rounds: {percent(r.round2LeaderOnTwoWon, r.round2LeaderOnTwo)} of {r.round2LeaderOnTwo}`,
		`picks: {table.concat(pickText, ", ")}`,
	}, "\n")
end

return WinSpread
