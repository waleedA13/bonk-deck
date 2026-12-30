--!strict
-- Shared constants used by both server and client. Frozen: nothing changes them at runtime.
-- Round timing and draft rules come from the plan (vault Ideas/Bonk Deck Merged Plan.md, "Match format").
-- The numbers marked PLACEHOLDER (some timings, the storm's size and damage; added by #13 and later) are not design:
-- they wait for the first playtest and the balance pass (#26).
-- Spec: tests/unit/shared/Config.spec.luau

-- #105: matches play from hands instead of the draft. On for the hands playtest (#108); false brings the draft back.
local HANDS_ON = true
local HANDS_MAX_ROUNDS = 5

local Config = table.freeze({
	GameName = "BONK DECK",

	Round = table.freeze({
		RoundSeconds = 60, -- a round lasts up to this long; last player standing wins it
		StormStartSeconds = 35, -- seconds into the round when the Brainrot Storm starts shrinking
		BotsOnlySeconds = 10, -- PLACEHOLDER (#332): once no player is standing, the round skips to its last this many seconds
		-- the lobby countdown before round 1, once enough players are in (waleedA13, 2026-12-26; 15 before)
		IntermissionSeconds = 10,
		-- #25: the awards, which open the match end. The map vote follows with its own MapVote.Seconds; with no vote the
		-- match end is over with them. The awards screen counts back from their end by the same 10 (AwardRules.SHOW_SECONDS).
		-- 10 and the vote's 12 are waleedA13's (2026-12-29, after the playtest; 6 and 10 before): time to open two packs.
		AwardsSeconds = 10,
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
		-- if nobody has WinsNeeded after this many rounds, most round wins takes it. The match rules and the HUD
		-- both read this one, so it follows the hands switch here (#105).
		MaxRounds = if HANDS_ON then HANDS_MAX_ROUNDS else 7,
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

	-- Decks (#104; design: vault Ideas/Bonk Deck Hands, Decks and Character Cards.md, owner approved 2026-12-16).
	-- The deck rules are Friends vs Friends' numbers; copies and Brainrot are the note's own call. Checked by
	-- shared/Decks/DeckRules on the server for every save, and again whenever a saved deck is used.
	Deck = table.freeze({
		MinCards = 25,
		MaxAura = 50, -- total Aura cost of the deck
		MaxCopies = 3, -- of any one card
		MaxBrainrot = 1, -- Brainrot cards in a deck, copies included
		AuraCost = table.freeze({ Mid = 1, Based = 2, Goated = 3, AuraFarmer = 5, Brainrot = 7 }), -- the GDD's costs
		MaxCards = 50, -- SaveDeck payload cap: the cheapest card costs 1, so no legal deck is longer than MaxAura
		MaxSavedDecks = 1, -- saved deck slots per player; #110 may raise it
		SaveRequestsPerSecond = 2, -- SaveDeck rate limit; the builder sends one save and waits for the reply
		-- Owned by every player from the first join, so a new player can build a full deck. The cheapest legal
		-- deck from them (every Mid x3 and 4 Based) is 29 Aura, so Auto Build always fits.
		-- #177: the two weapon cards (ChickenBlaster, NoodleSniper) are starter cards too: never sold, never
		-- pack-locked. Older saves get them on their next load (ProfileSchema step 3 -> 4).
		StarterCards = table.freeze({
			"BananaDrop",
			"BiggerMag",
			"BubbleWrapArmor",
			"ButterFingers",
			"ChickenBlaster",
			"ExtraCrispy",
			"FastHands",
			"MewingStreak",
			"MoonShoes",
			"NoodleSniper",
			"RocketNoodles",
			"SauceTrail",
			"SpamClicker",
			"ThiccSkin",
			"TripleJump",
			"VampireFangs",
			"Zoomies",
		}),
		StarterSeed = 104, -- Auto Build seed for the starter deck, so every new player starts with the same deck
	}),

	-- Hands (#105; design: vault Ideas/Bonk Deck Hands, Decks and Character Cards.md, owner approved 2026-12-16).
	-- Off: matches run the old draft. Dealt by server/Hands/HandRounds.
	Hands = table.freeze({
		Enabled = HANDS_ON,
		FirstDeal = 6, -- cards dealt from the deck in round 1
		LaterDeal = 3, -- cards dealt in each later round, added to the ones kept
		MaxCards = 10, -- deck cards held at most; the character card comes on top (owner, PR #148)
		MaxRounds = HANDS_MAX_ROUNDS, -- Match.MaxRounds while hands are on
		PlayRequestsPerSecond = 15, -- PLACEHOLDER: PlayCard rate limit (an honest client empties a full hand: 11)
		CurseRange = 120, -- PLACEHOLDER for #26: studs a Curse can be thrown
		CursesPerRound = 2, -- PLACEHOLDER for #26: Curses that land on one player per round, then they are immune
	}),

	-- Earned card packs and card levels (#107; design: vault Ideas/Bonk Deck Hands, Decks and Character Cards.md).
	-- Packs come only from playing (each level, and an account's first paid match, #330): never sold, and no Robux
	-- product, pass or boost touches packs, cards or XP.
	-- The client reads RarityOdds through shared/Cards/PackOdds to show the same odds the server rolls.
	Packs = table.freeze({
		-- PLACEHOLDER for #26: each rarity's share of a pack slot, the GDD's pack odds (vault Ideas/Bonk Deck GDD.md,
		-- "Rarity System"). A rarity with no card that can drop shares its odds out over the others (PackOdds).
		RarityOdds = table.freeze({ Mid = 60, Based = 25, Goated = 11, AuraFarmer = 3.5, Brainrot = 0.5 }),
		CardsPerPack = 3, -- agent's call: no card twice in one pack
		PacksPerLevel = 1, -- unopened packs granted for each level gained
		PityEvery = 10, -- every 10th pack holds a PityMinRarity-or-better card the player doesn't own
		PityMinRarity = "Goated",
		MaxCardLevel = 5, -- a duplicate adds a level up to this
		LevelBonus = 0.02, -- each level past 1 adds this share of the card's own effect (level 5: +8%)
		MaxLevelDupeBrainCells = 25, -- PLACEHOLDER for #26: Brain Cells for a duplicate of a card at MaxCardLevel
		OpenRequestsPerSecond = 2, -- OpenPack rate limit; the pack screen opens one and waits for the reply
		-- At most one save for opened packs every this many seconds per player; opens inside the wait share one
		-- held save, and the leave and shutdown saves write anything still held. 6 s is the old one-write-per-key
		-- pacing: 10 saves a minute per player at most, against 120 when every open (2 a second) saved.
		SaveEverySeconds = 6,
	}),

	-- Food launchers (#84; design: the hatimthegoat-ui comment on #84, approved by the owner 2026-12-19). A player or
	-- bot standing on a launcher's plate fires a jelly at a fixed ring across the hall; everyone in the ring when it
	-- lands takes a flat Damage. All numbers are placeholders for the first playtest (#26). Read by server/Interactives (LauncherRules, FoodLauncherService);
	-- the feel hand-off reads the visual ones (ArcApexStuds, MaxPhoneParticles, SplatSeconds).
	FoodLauncher = table.freeze({
		Damage = 25, -- HP per hit, once, to everyone in the ring at landing (100 HP baseline); no card changes it
		HitRadius = 8, -- studs: the landing ring's radius on the floor plane (height ignored, as with the storm)
		WindUpSeconds = 1.0, -- plate stepped on, until the launch
		FlightSeconds = 1.5, -- launch until landing (a picture only: nothing hits or blocks the jelly in the air)
		CooldownSeconds = 12, -- per launcher, from the launch
		ArmDelaySeconds = 8, -- after the round starts, before a plate works (nobody is hit off spawn)
		PlateRadius = 3, -- studs: a root this close to the plate centre on the floor plane is on it
		PlateMaxHeight = 6, -- agent's call: a root more than this above the plate (a perch, a jump) is not on it
		PlateCheckHz = 10, -- server plate checks a second, during rounds only
		ArcApexStuds = 18, -- height of the drawn arc (visual only; the soffit is at 29.2)
		TargetDistanceMin = 40, -- studs from the launcher: a guide for placing `Target`; outside it only warns
		TargetDistanceMax = 50,
		MinTargetToSpawn = 25, -- studs on the floor plane: a launcher whose ring centre is closer to a Spawn stays off
		Knockback = 0, -- off in v1: a push would run on the victim's own client (Server Authority off); #101 decides
		MaxPhoneParticles = 30, -- live particles per launch on touch (feel)
		SplatSeconds = 3, -- how long the floor splat stays (cosmetic, feel)
		-- Design question 2: the knockout goes to whoever stepped on the plate (never to yourself). false: nobody.
		CreditStepper = true,
		WeaponId = "FoodLauncher", -- in HitLanded and Knockout, for the kill feed icon and the round report
		-- Until the art hand-off adds `Plate` and `Target` to the stand-ins: the target this far from the launcher
		-- (Cafeteria Clash's stand-ins at x +-28, z -30 land at z 15 on the table rows) and the plate this far in
		-- front of the launcher, toward its target, on its floor.
		FallbackTargetOffset = Vector3.new(0, 0, 45),
		FallbackPlateDistance = 5,
	}),

	-- Pushes from map pieces (#101). The server decides them, the body's own client (or the server, for a bot) does
	-- the move: shared/Movement/PushBody. MaxForce and the hold rules are measured in Studio, not balance.
	Push = table.freeze({
		StandHeight = 3, -- studs from the floor to a standing root; a push peaks at the piece + this + its Rise
		MaxForce = 4000, -- holds the speed against a player steering back; 40000 pinned bodies to walls
		GraceSeconds = 0.1, -- before a landing or a block can end the hold
		BlockedShare = 0.5, -- under this share of the push's speed, something is in the way: let go
		MaxSeconds = 2.5, -- the hold never outlasts this
	}),

	-- Grandma's Backyard's pieces (#101; design: the hatimthegoat-ui comment on #101, approved by the owner
	-- 2026-12-22). All starting values for the first playtest (#26). Read by server/Interactives (BackyardRules,
	-- BackyardService); the effects (#102) read them too.
	Trampoline = table.freeze({
		PadRadius = 4, -- studs: a standing root this close to the middle on the floor plane is on the mat
		DipSeconds = 0.25, -- the mat sinks this long before the throw: the warning, and it hides the network delay
		Rise = 14, -- studs, whatever the player's cards
		Speed = 32, -- studs a second the way the player is moving; at walk speed nobody clears a 9-stud hedge
		RebounceSeconds = 0.5, -- after take-off, before the same body, seen in the air, can go again (0.75 in the air)
	}),
	Sprinkler = table.freeze({
		Radius = 8, -- studs on the floor plane
		WarnSeconds = 1.5,
		EverySeconds = 10,
		FirstBurstSeconds = 8, -- after the round starts, like the food launchers
		Rise = 5, -- studs
		Speed = 24, -- studs a second, straight away from the middle: about 11 studs
		EffectRange = 30, -- studs: a client farther away skips the effect (#102)
	}),
	GnomeTurret = table.freeze({
		Damage = 20, -- HP, once, to everyone in the wedge; no card changes it
		Range = 36, -- studs; the nearest spawn pad is about 40 away
		WedgeDegrees = 20, -- the wedge's full width
		WarnSeconds = 1, -- from the lock to the spray; the direction doesn't follow anyone
		CooldownSeconds = 12, -- from the spray
		ArmDelaySeconds = 8, -- after the round starts, before the plate works
		PlateCheckHz = 10, -- the plate's size and height rules are the food launcher's (LauncherRules.stepperOn)
		SightHeight = 5, -- studs up: over Low cover (at most 3.5), into Full cover (at least 7.5)
		CreditStepper = true, -- the knockout goes to whoever stepped on the plate, never to themself
		WeaponId = "GnomeTurret", -- in HitLanded and Knockout, for the kill feed icon and the round report
	}),

	-- The Microwave Kitchen's pieces (#244; design: the hatimthegoat-ui comment on #244, approved by the owner
	-- 2026-12-24). None does damage. All starting values for the first playtest (#26). Read by server/Interactives
	-- (KitchenRules, KitchenService) and the plate by every client (PlateController).
	SpinningPlate = table.freeze({
		-- 4 turns a minute: 5.2 studs a second at the rim, about a third of walk speed. Negative is clockwise seen from
		-- above, the way the arrows painted on the plate point (waleedA13, 2026-12-26).
		DegreesPerSecond = -24,
	}),
	Toaster = table.freeze({
		TraySize = 8, -- studs: the tray is a square this wide round the `Plate` attachment
		StandSeconds = 0.6, -- on the tray before the toast pops; running straight across takes 0.5
		Rise = 14, -- studs, like the trampolines: 3 under the top of the microwave's opening
		CooldownSeconds = 4, -- from one throw until the tray is ready again
		ArmDelaySeconds = 8, -- after the round starts, like the food launchers
		SpotClearRadius = 4, -- studs: anyone this close to a landing spot has taken it
		StormMarginSeconds = 2, -- no throw to a spot the storm reaches within this long after landing
	}),
	Fridge = table.freeze({
		BlastsBeforeEnd = table.freeze({ 45, 31, 17, 3 }), -- seconds before the round ends
		SafeStartSeconds = 8, -- no blast in a round's first seconds, however short the round
		-- The frost creeps out this long before the blast. waleedA13 (2026-12-25): 2.5, because 2 left only about 0.5 s
		-- to react in the back corner. The phone test checks it again.
		WarnSeconds = 2.5,
		FreezeSeconds = 0.75, -- feet frozen: 4 Chicken Blaster hits (80 HP), where 1 s would be 5 (a knockout)
	}),

	-- The vote for the next map (#128). It opens when the awards end (Round.AwardsSeconds) and closes with the match
	-- end; the winner loads at the start of the Intermission.
	MapVote = table.freeze({
		Seconds = 12, -- read two cards and tap, and open packs meanwhile (see Round.AwardsSeconds)
		RequestsPerSecond = 4, -- MapVote rate limit; a player changing their mind taps at most about twice a second
		TallyEverySeconds = 0.25, -- MapVoteTally goes to everyone at most this often; changes in between are batched
	}),
})

return Config
