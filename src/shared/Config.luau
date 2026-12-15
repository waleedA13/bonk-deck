--!strict
-- Shared constants used by both server and client. Frozen: nothing changes them at runtime.
-- Round timing and draft rules come from the plan (vault Ideas/Bonk Deck Merged Plan.md, "Match format").
-- Timings the plan doesn't give (intermission, match end screen) and the storm's size and damage were added by #13:
-- those are PLACEHOLDERS for the first playtest and the balance pass (#26), not design.
-- Spec: tests/unit/shared/Config.spec.luau

local Config = table.freeze({
	GameName = "BONK DECK",

	Round = table.freeze({
		RoundSeconds = 60, -- a round lasts up to this long; last player standing wins it
		StormStartSeconds = 35, -- seconds into the round when the Brainrot Storm starts shrinking
		IntermissionSeconds = 15, -- PLACEHOLDER (#13): the lobby countdown before round 1, once enough players are in
		MatchEndSeconds = 10, -- PLACEHOLDER (#13): the match end screen before the next intermission (#25 draws it)
		IntermissionRespawnSeconds = 3, -- PLACEHOLDER (#13): respawn delay when knocked out outside a round
	}),

	-- The Brainrot Storm (#13). The safe circle stays full size until Round.StormStartSeconds, then shrinks
	-- steadily to EndRadius as the round ends. All PLACEHOLDERS for the first playtest (#26).
	Storm = table.freeze({
		StartRadius = 140, -- studs: covers all of Cafeteria Clash from any storm point (the farthest corner is 131.6 away)
		EndRadius = 10, -- studs: the last circle, about the 9-stud ring the map's last cover was checked on (#6)
		DamagePerSecond = 10, -- HP a second outside the circle: 10 s outside knocks out a full-health player
		TickSeconds = 0.5, -- how often the server damages players outside and sends the circle to clients
	}),

	Match = table.freeze({
		MaxPlayers = 6, -- one 6-player FFA per server; bots fill empty slots
		MinPlayers = 2, -- players (humans and bots, #22) needed before the intermission counts down to round 1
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
		-- PLACEHOLDER for #26: each rarity tier's share of offers, the GDD's per-tier pack odds (vault Ideas/Bonk Deck
		-- GDD.md, "Rarity System"). Per tier: a tier's cards split its share, so its size doesn't change its odds.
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
