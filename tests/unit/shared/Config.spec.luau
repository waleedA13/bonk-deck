--!strict
-- Round timing and draft rules (#2), as the plan states them (vault Ideas/Bonk Deck Merged Plan.md, "Match format").
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)
local PacksModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Packs.PacksModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("Config", function()
	it("has the plan's round timing", function()
		expect(Config.Round.RoundSeconds).toBe(60)
		expect(Config.Round.StormStartSeconds).toBe(35)
		expect(Config.Round.StormStartSeconds < Config.Round.RoundSeconds).toBe(true)
	end)

	it("gives the match end 10 s of awards and 12 s of map vote (waleedA13, 2026-12-29, after the playtest)", function()
		expect(Config.Round.AwardsSeconds).toBe(10)
		expect(Config.MapVote.Seconds).toBe(12)
	end)

	it("counts down 10 s in the lobby, 32 s between two matches with a vote", function()
		expect(Config.Round.IntermissionSeconds).toBe(10)
		expect(Config.Round.AwardsSeconds + Config.MapVote.Seconds + Config.Round.IntermissionSeconds).toBe(32)
	end)

	it("leaves time for two whole pack openings after a match, the first press 5 s in", function()
		local opening = 0 -- the longest one, as OPEN PACK and VEND AGAIN count it
		while not PacksModel.fits(opening) do
			opening += 0.1
		end
		local matchEnd = Config.Round.AwardsSeconds + Config.MapVote.Seconds
		expect(PacksModel.untilFight("MatchEnd", matchEnd, 5)).toBeGreaterThan(2 * opening)
	end)

	it("has the plan's match rules", function()
		expect(Config.Match.MaxPlayers).toBe(6)
		expect(Config.Match.WinsNeeded).toBe(3)
		expect(Config.Match.MaxRounds).toBe(5) -- hands (#105); 7 with the draft
	end)

	it("has the plan's draft rules", function()
		expect(Config.Draft.Seconds).toBe(12)
		expect(Config.Draft.Offers).toBe(3)
		expect(Config.Draft.Picks).toBe(1)
		expect(Config.Draft.FirstKnockedOutCount).toBe(3)
		expect(Config.Draft.FirstKnockedOutOffers).toBe(4)
		expect(Config.Draft.LastPlacePicks).toBe(2)
	end)

	it("has a draw weight for every rarity and the draft limits (#16, placeholders for #26)", function()
		for _, rarity in CardTypes.Rarities do
			local weight = (Config.Draft.RarityWeights :: any)[rarity]
			local ok = type(weight) == "number" and weight > 0 and weight < math.huge
			expect(`{rarity} ok={ok}`).toBe(`{rarity} ok=true`)
		end
		expect(Config.Draft.RarityWeights.Mid).toBe(60)
		expect(Config.Draft.RarityWeights.Based).toBe(25)
		expect(Config.Draft.RarityWeights.Goated).toBe(11)
		expect(table.isfrozen(Config.Draft.RarityWeights :: any)).toBe(true)
		expect(Config.Draft.MaxCursesPerOffer).toBe(1)
		expect(Config.Draft.PickRequestsPerSecond).toBe(4)
	end)

	it("has the deck rules from the design note (#104)", function()
		expect(Config.Deck.MinCards).toBe(25)
		expect(Config.Deck.MaxAura).toBe(50)
		expect(Config.Deck.MaxCopies).toBe(3)
		expect(Config.Deck.MaxBrainrot).toBe(1)
		expect(Config.Deck.AuraCost).toEqual({ Mid = 1, Based = 2, Goated = 3, AuraFarmer = 5, Brainrot = 7 })
		for _, rarity in CardTypes.Rarities do
			expect(`{rarity} priced={(Config.Deck.AuraCost :: any)[rarity] ~= nil}`).toBe(`{rarity} priced=true`)
		end
		-- the cheapest card costs 1, so no legal deck is longer than MaxAura: the payload cap can't refuse one
		expect(Config.Deck.MaxCards >= Config.Deck.MaxAura).toBe(true)
		expect(Config.Deck.MaxSavedDecks).toBe(1)
		expect(Config.Deck.SaveRequestsPerSecond).toBe(2)
	end)

	it("gives everyone the 15 launch cards and the 2 weapon cards as the starter set, each a real card once", function()
		local Cards = require(ReplicatedStorage.Shared.Cards) :: any
		local seen = {}
		for _, id in Config.Deck.StarterCards do
			expect(`{id} known={Cards.has(id)}`).toBe(`{id} known=true`)
			expect(`{id} repeated={seen[id] == true}`).toBe(`{id} repeated=false`)
			seen[id] = true
		end
		expect(#Config.Deck.StarterCards).toBe(17)
		-- and the 3 character cards (#105) and 6 pack cards (#205, #206, #106), which nobody starts with
		expect(#Cards.all()).toBe(26)
		for _, id in
			{ "SnackBreak", "MainCharacterEnergy", "UnderdogArc", "GravityIsOptional", "BouncyBullets", "MelonHead" }
		do
			expect(`{id} {table.find(Config.Deck.StarterCards, id)}`).toBe(`{id} nil`)
		end
		-- #177: both weapon cards are free for everyone from the first join, never sold and never pack-locked
		expect(table.find(Config.Deck.StarterCards, "ChickenBlaster") ~= nil).toBe(true)
		expect(table.find(Config.Deck.StarterCards, "NoodleSniper") ~= nil).toBe(true)
	end)

	it("has the hand rules from the design note, switched on (#105, #108)", function()
		expect(Config.Hands.Enabled).toBe(true) -- on for #108's playtest
		expect(Config.Hands.FirstDeal).toBe(6)
		expect(Config.Hands.LaterDeal).toBe(3)
		expect(Config.Hands.MaxCards).toBe(10)
		expect(Config.Hands.MaxRounds).toBe(5)
		expect(Config.Hands.CurseRange).toBe(120)
		expect(Config.Hands.CursesPerRound).toBe(2)
	end)

	it("plays today's 7 rounds with hands off, and 5 with them on (#105)", function()
		-- one number for the match rules and the HUD ("ROUND 1/7"), so they can't disagree about the last round
		expect(Config.Match.MaxRounds).toBe(if Config.Hands.Enabled then Config.Hands.MaxRounds else 7)
	end)

	it("gives every rarity pack odds that add up to 100, and the pack and level numbers (#107)", function()
		local packs = Config.Packs
		local sum = 0
		for _, rarity in CardTypes.Rarities do
			local odds = (packs.RarityOdds :: any)[rarity]
			expect(`{rarity} odds={type(odds) == "number" and odds > 0}`).toBe(`{rarity} odds=true`)
			sum += odds
		end
		expect(sum).toBeCloseTo(100, 9)
		expect(table.find(CardTypes.Rarities, packs.PityMinRarity) ~= nil).toBe(true)
		expect(packs.CardsPerPack).toBe(3)
		expect(packs.PityEvery).toBe(10)
		expect(packs.MaxCardLevel).toBe(5)
		expect(packs.LevelBonus).toBe(0.02)
		expect(packs.PacksPerLevel).toBe(1)
		expect(packs.MaxLevelDupeBrainCells > 0 and packs.MaxLevelDupeBrainCells % 1 == 0).toBe(true)
		expect(packs.OpenRequestsPerSecond).toBe(2)
	end)

	it("has the food launcher's numbers from the #84 design, with no knockback in v1", function()
		local f = Config.FoodLauncher
		expect(f.Damage).toBe(25)
		expect(f.HitRadius).toBe(8)
		expect(f.WindUpSeconds).toBe(1)
		expect(f.FlightSeconds).toBe(1.5)
		expect(f.CooldownSeconds).toBe(12)
		expect(f.ArmDelaySeconds).toBe(8)
		expect(f.PlateRadius).toBe(3)
		expect(f.PlateCheckHz).toBe(10)
		expect(f.MinTargetToSpawn).toBe(25)
		expect(f.TargetDistanceMin <= f.TargetDistanceMax).toBe(true)
		expect(f.CreditStepper).toBe(true)
		expect(f.WeaponId).toBe("FoodLauncher")
		-- A push needs #101's launch rules (Server Authority is off, so it would run on the victim's client).
		expect(f.Knockback).toBe(0)
		-- The cooldown starts at the launch, so it must outlast the flight: one jelly in the air per launcher.
		expect(f.CooldownSeconds > f.FlightSeconds).toBe(true)
		-- Enough warning to walk out of the ring from its centre (about 0.5 s at walk speed) at 150 ms ping.
		expect(f.WindUpSeconds + f.FlightSeconds >= 2).toBe(true)
	end)

	it("has the Backyard pieces' numbers from the #101 design", function()
		local t, s, g = Config.Trampoline, Config.Sprinkler, Config.GnomeTurret
		expect({ t.PadRadius, t.DipSeconds, t.Rise, t.Speed }).toEqual({ 4, 0.25, 14, 32 })
		expect({ s.Radius, s.WarnSeconds, s.EverySeconds, s.FirstBurstSeconds, s.Rise, s.Speed }).toEqual({
			8,
			1.5,
			10,
			8,
			5,
			24,
		})
		expect({ g.Damage, g.Range, g.WedgeDegrees, g.WarnSeconds, g.CooldownSeconds, g.ArmDelaySeconds }).toEqual({
			20,
			36,
			20,
			1,
			12,
			8,
		})
		expect(g.WeaponId).toBe("GnomeTurret")
		expect(g.CreditStepper).toBe(true)
	end)

	it("keeps every push under the bots' fling limit (75 across, 112 up) and the 18-stud jump cap", function()
		local function check(speed: number, rise: number)
			expect(speed < 75).toBe(true)
			expect(rise < 18).toBe(true)
			expect(math.sqrt(2 * 196.2 * rise) < 112).toBe(true)
		end
		check(Config.Trampoline.Speed, Config.Trampoline.Rise)
		check(Config.Sprinkler.Speed, Config.Sprinkler.Rise)
	end)

	it("is frozen all the way down, so no code changes the rules at runtime", function()
		expect(table.isfrozen(Config :: any)).toBe(true)
		for name, section in Config :: any do
			if type(section) == "table" then
				expect(`{name} frozen={table.isfrozen(section)}`).toBe(`{name} frozen=true`)
			end
		end
	end)
end)

return nil
