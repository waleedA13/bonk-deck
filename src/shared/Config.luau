--!strict
-- Shared constants used by both server and client. Frozen: nothing changes them at runtime.
-- Round timing and draft rules come from the plan (vault Ideas/Bonk Deck Merged Plan.md, "Match format").
-- Timings the plan doesn't give (intermission, match end screen) are added by #13 when it builds the loop.
-- Spec: tests/unit/shared/Config.spec.luau

local Config = table.freeze({
	GameName = "BONK DECK",

	Round = table.freeze({
		RoundSeconds = 60, -- a round lasts up to this long; last player standing wins it
		StormStartSeconds = 35, -- seconds into the round when the Brainrot Storm starts shrinking
	}),

	Match = table.freeze({
		MaxPlayers = 6, -- one 6-player FFA per server; bots fill empty slots
		WinsNeeded = 3, -- first to this many round wins takes the match
		MaxRounds = 7, -- if nobody has WinsNeeded after this many rounds, most round wins takes it
	}),

	Draft = table.freeze({
		Seconds = 12, -- the draft between rounds; everyone picks at the same time from private offers
		Offers = 3, -- cards each player is offered
		Picks = 1, -- cards each player picks
		FirstKnockedOutCount = 3, -- the players knocked out first this round...
		FirstKnockedOutOffers = 4, -- ...are offered this many cards instead of Offers
		LastPlacePicks = 2, -- last place (fewest round wins) picks this many instead of Picks
		-- PLACEHOLDER for #26: each card's draw weight by rarity, from the GDD's tier odds (vault Ideas/Bonk Deck
		-- GDD.md, "Rarity System"). Per card, so a tier with more cards comes up more often.
		RarityWeights = table.freeze({ Mid = 60, Based = 25, Goated = 11, AuraFarmer = 3.5, Brainrot = 0.5 }),
		MaxCursesPerOffer = 1, -- PLACEHOLDER for #26: Curses in one offer set, so every set has a real Upgrade
		PickRequestsPerSecond = 4, -- PLACEHOLDER for #26: PickCard rate limit (an honest client sends at most 2)
	}),

	-- The two experiences (HANDOFF §2), by universe id (game.GameId).
	Experiences = table.freeze({
		TestUniverseId = 10786303950, -- BONK DECK Test
		LiveUniverseId = 10786307630, -- BONK DECK Live
	}),

	-- First person only (#60, owner decision 2026-12-14). Turn this on only on your own branch to test in third
	-- person: it works in Studio and BONK DECK Test, never in Live. Ship it false (CameraPolicy spec).
	Camera = table.freeze({
		ThirdPersonForTesting = false,
	}),
})

return Config
