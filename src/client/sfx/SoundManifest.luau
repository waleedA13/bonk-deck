--!strict
-- Hit sounds (#23): every id here came back from a Studio Creator Store search (Roblox-licensed audio) and carries a
-- `source` line; never guess an id (lihfolk-sfx rules, HANDOFF rule 8). Pure data plus a check and a take picker.
-- Each sound has several takes, played round robin with small pitch jitter so 4 hits a second never grate.
-- A sound can stack extra `layers` (#181: the BONK's pan ring, hollow bonk and thump), each its own round robin,
-- started together (or `delay` s later). A `rare` sound (a weapon swap, a card play) may ship with one take.
-- Sounds built from many layers have their own files: PackSounds and CardPlaySounds, in the short form of SoundRecipe
-- (#181), CardHitSounds (#138) and AwardSounds (#25).
-- Spec: tests/unit/client/sfx/SoundManifest.spec.luau

local CardHitSounds = require(script.Parent.CardHitSounds)
local AwardSounds = require(script.Parent.AwardSounds)
local CardPlaySounds = require(script.Parent.CardPlaySounds)
local PackSounds = require(script.Parent.PackSounds)
local SoundRecipe = require(script.Parent.SoundRecipe)

local SoundManifest = {}

SoundManifest.MIN_TAKES = 3
SoundManifest.MAX_GAIN = 10 -- AudioPlayer.Volume stops at 10
SoundManifest.WHOLE_TAKE = 60000 -- s, the end of a new AudioPlayer's PlaybackRegion: plays to the end of the file

export type Sound = SoundRecipe.Sound

local Sounds: { [string]: Sound } = {
	-- Rubber Chicken Blaster: a squeaky rubber toy hit, light and fast.
	ChickenHit = {
		ids = {
			"rbxassetid://9125994313",
			"rbxassetid://9125994570",
			"rbxassetid://9125994773",
			"rbxassetid://9125994778",
			"rbxassetid://9125994785",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Squeeze Toy Squeaky Rubber With Noisemaker Hits 2, 10, 11, 12, 13 (SFX), 0.5 to 0.6 s; found by search 2026-12-15 (#23)",
		volume = 0.5,
		pitch = { 0.95, 1.06 },
	},
	-- Pool Noodle Sniper: a heavy wet splat, cut short so it never smears into the next shot.
	NoodleHit = {
		ids = {
			"rbxassetid://9113663566",
			"rbxassetid://9113663393",
			"rbxassetid://9113663473",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Cake Wet Splats 2, 3, 4 (SFX), 0.9 to 1.5 s; found by search 2026-12-15 (#23)",
		volume = 0.7,
		pitch = { 0.96, 1.03 },
		maxLength = 0.6,
	},
	-- Foam Popper (#309), a hit: a comic pop, with a ping-pong ball's tick on top. The tick has the same pitch in all four
	-- takes and nothing varies by itself, so hits in a row can climb one semitone each (#315).
	PopperHit = {
		ids = {
			"rbxassetid://9117183621",
			"rbxassetid://9117183624",
			"rbxassetid://9117183939",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Pacifier 2, 1, 4 (SFX), 0.4 to 0.5 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.5,
		starts = { 0, 0, 0.007 },
		layers = {
			{
				ids = {
					"rbxassetid://9117374240",
					"rbxassetid://9117374405",
					"rbxassetid://9117374562",
					"rbxassetid://9117374754",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ping Pong Ball Bouncing On Wood Table 1, 3, 5, 9 (SFX), 0.6 to 1.7 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.42,
				maxLength = 0.2,
				gains = { 1.2, 1.15, 0.95, 0.95 },
			},
		} :: { Sound },
	},
	-- You knocked someone out, only you hear it: a bicycle bell's quick double ring, at a pitch no hit uses. Always the same
	-- ring, so players learn it. Listed twice, so a second knockout doesn't cut off the first ring.
	KnockoutConfirm = {
		ids = {
			"rbxassetid://9125390321",
			"rbxassetid://9125390321",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Bicycle Bell Ringing Single Double One Deepe (SFX), 4.1 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 1,
		maxLength = 1.2,
		starts = { 0.13, 0.13 },
		rare = true,
	},
	-- Knockouts in a row, with the pop-up (#315): a toy train whistle, one toot from 2 in a row.
	StreakSting = {
		ids = { "rbxassetid://9120223923" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Toy Train Whistle 21 (SFX), 0.7 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.9,
		starts = { 0.028 },
		gains = { 1.7 },
		rare = true,
	},
	-- From 3 in a row: a higher, fuller toot.
	StreakSting3 = {
		ids = { "rbxassetid://9120224341" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Toy Train Whistle 28 (SFX), 0.7 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.65,
		starts = { 0.011 },
		rare = true,
	},
	-- From 5 in a row: two toots.
	StreakSting5 = {
		ids = { "rbxassetid://9120224034" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Toy Train Whistle 23 (SFX), 1.2 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.65,
		starts = { 0.253 },
		rare = true,
	},
	-- Food launcher (#157), the jelly lands: a low, heavy wet splat.
	LauncherSplat = {
		ids = {
			"rbxassetid://9113663566",
			"rbxassetid://9113663393",
			"rbxassetid://9113663473",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Cake Wet Splats 2, 3, 4 (SFX), 0.9 to 1.5 s, the NoodleHit takes played lower and in full; picked by shakoifish-dotcom 2026-12-20 (#157)",
		volume = 0.8,
		pitch = { 0.8, 0.88 },
	},
	-- Trampoline (#101), the mat throws you: a rubber raft slapped for the mat, and a hollow cartoon tube answers.
	TrampolineBoing = {
		ids = {
			"rbxassetid://9113864447",
			"rbxassetid://9113864676",
			"rbxassetid://9113864832",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Comic Tube Doink 7, 9, 11 (SFX), 1.3 to 1.6 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 1,
		pitch = { 0.97, 1.03 },
		maxLength = 0.45,
		starts = { 0.283, 0.275, 0.289 },
		layers = {
			{
				ids = {
					"rbxassetid://9118736013",
					"rbxassetid://9118736782",
					"rbxassetid://9118736997",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Rubber Raft Slapping Punching 1, 8, 9 (SFX), 0.4 to 2.4 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.5,
				pitch = { 0.97, 1.03 },
				maxLength = 0.25,
				starts = { 0.005, 0.423, 0.004 },
				gains = { 3.4, 1.3, 1 },
			},
		} :: { Sound },
	},
	-- Sprinkler (#101), the warning: a hose under pressure. Skips the squeal and starts where the hiss builds up, so it is
	-- loudest as the water bursts. One take is enough: a sprinkler bursts every 10 s.
	SprinklerHiss = {
		ids = { "rbxassetid://9114828285" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Hose Stress Faucet Under Pressure Thin 2 (SFX), 4.0 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.5,
		pitch = { 1, 1 },
		maxLength = 1.5,
		starts = { 1.8 },
		rare = true,
	},
	-- Sprinkler, the water throws you: a wet blast with spray that dies away. Every 10 s, so two takes are enough.
	SprinklerBurst = {
		ids = {
			"rbxassetid://9120502958",
			"rbxassetid://9120502978",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Water Burst Boom Blast Hissing Spray 1, 2 (SFX), 3.4 to 3.6 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.6,
		pitch = { 0.97, 1.03 },
		starts = { 0.38, 0.68 },
		rare = true,
	},
	-- Garden gnome (#101), it takes aim: a plastic toy wound up twice while rubber stretches with its foam bubble.
	GnomeLock = {
		ids = {
			"rbxassetid://9120225040",
			"rbxassetid://9120224646",
			"rbxassetid://9120224811",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Toy Wind Up 9, 2, 5 (SFX), 0.9 to 1.1 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.7,
		pitch = { 0.98, 1.04 },
		maxLength = 0.48,
		starts = { 0.233, 0.18, 0.107 },
		layers = {
			{
				ids = {
					"rbxassetid://9120225040",
					"rbxassetid://9120224646",
					"rbxassetid://9120224811",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Toy Wind Up 9, 2, 5 (SFX), 0.9 to 1.1 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.7,
				pitch = { 0.98, 1.04 },
				maxLength = 0.48,
				starts = { 0.233, 0.18, 0.107 },
				delay = 0.5,
			},
			{
				ids = {
					"rbxassetid://9118745995",
					"rbxassetid://9118745348",
					"rbxassetid://9118746214",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Rubber Stretch 16, 10, 19 (SFX), 0.9 to 2.2 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.85,
				pitch = { 1, 1 },
				maxLength = 1,
				starts = { 0.5, 0.28, 0.11 },
				gains = { 1, 1.2, 0.9 },
			},
		} :: { Sound },
	},
	-- Garden gnome, the foam hits: shaving cream, thick and sputtery.
	GnomeSpray = {
		ids = {
			"rbxassetid://9119063324",
			"rbxassetid://9119063139",
			"rbxassetid://9119063322",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Shaving Cream 5, 3, 4 (SFX), 1.6 to 2.5 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.75,
		pitch = { 0.97, 1.03 },
		maxLength = 0.6,
		starts = { 0.722, 0.375, 0.78 },
		gains = { 1, 1.15, 0.82 },
	},
	-- Map vote (#129), a tap on a card: a small wet cartoon pop.
	VoteTap = {
		ids = {
			"rbxassetid://9113537810",
			"rbxassetid://9113537815",
			"rbxassetid://9113537940",
			"rbxassetid://9113537936",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Boink Wet Suction Pop Blip Hollow 2, 3, 4, 5 (SFX), about 1 s; found by search 2026-12-17 (#129)",
		volume = 0.5,
		pitch = { 0.96, 1.05 },
		maxLength = 0.5,
	},
	-- Map vote (#129), the winning map: a cheeky brass sting. Fixed pitch, it is a tune.
	VoteWin = {
		ids = {
			"rbxassetid://1841485292",
			"rbxassetid://1841484983",
			"rbxassetid://9039636793",
		},
		source = "Creator Store, Roblox-licensed (APM Music, uploaded by APMOfficial): Mexican Chase Sting c, High Roller Mambo Sting c, Stargazing (sting c); found by search 2026-12-17 (#129)",
		volume = 0.5,
		maxLength = 2,
	},
	-- The awards screen (#25), in its own file: many layers each.
	AwardsLand = AwardSounds.AwardsLand,
	AwardsWin = AwardSounds.AwardsWin,
	AwardsDeal = AwardSounds.AwardsDeal,
	AwardsMine = AwardSounds.AwardsMine,
	AwardsXp = AwardSounds.AwardsXp,
	AwardsLevel = AwardSounds.AwardsLevel,
	AwardsBrain = AwardSounds.AwardsBrain,
	-- A played card as it lands (#138), in its own file too.
	CardSlam = CardHitSounds.CardSlam,
	CardSlap = CardHitSounds.CardSlap,
	BubblePop = CardHitSounds.BubblePop,
	VampireFangsPlay = CardHitSounds.VampireFangsPlay,
	MoonShoesPlay = CardHitSounds.MoonShoesPlay,
	TripleJumpPlay = CardHitSounds.TripleJumpPlay,
	ThiccSkinPlay = CardHitSounds.ThiccSkinPlay,
	ExtraCrispyPlay = CardHitSounds.ExtraCrispyPlay,
	BiggerMagPlay = CardHitSounds.BiggerMagPlay,
	PaperPlateArmorPlay = CardHitSounds.PaperPlateArmorPlay,
	MelonHeadPlay = CardHitSounds.MelonHeadPlay,
	ChickenBlasterPlay = CardHitSounds.ChickenBlasterPlay,
	NoodleSniperPlay = CardHitSounds.NoodleSniperPlay,
	FingerGunsPlay = CardHitSounds.FingerGunsPlay,
	HotSpringPlay = CardHitSounds.HotSpringPlay,
	GravityIsOptionalPlay = CardHitSounds.GravityIsOptionalPlay,
	MainCharacterEnergyPlay = CardHitSounds.MainCharacterEnergyPlay,
	SnackBreakPlay = CardHitSounds.SnackBreakPlay,
	BouncyBulletsPlay = CardHitSounds.BouncyBulletsPlay,
	UnderdogArcPlay = CardHitSounds.UnderdogArcPlay,
	-- BONK! headshot (#115), over the weapon's own hit: a pan ring, a hollow bonk and a low thump at once. The bonk is
	-- the loudest layer and sits where phone speakers can play it; the thump is for headphones.
	BonkHeadshot = {
		ids = {
			"rbxassetid://9125782351",
			"rbxassetid://9125782023",
			"rbxassetid://9125781216",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Pot Clank Hit Metal Pan Some Ring Handle Stove, 3 takes (SFX), 1.7 to 1.9 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.5,
		pitch = { 0.97, 1.03 },
		maxLength = 0.45,
		starts = { 0, 0, 0.03 },
		gains = { 1, 2, 1 },
		layers = {
			{
				ids = {
					"rbxassetid://9120917438",
					"rbxassetid://9120917609",
					"rbxassetid://9120917604",
					"rbxassetid://9120917605",
					"rbxassetid://9120917794",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Wood Impacts Soft Impacts On Temple Blocks 1, 2, 3, 4, 5 (SFX), 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.9,
				pitch = { 0.97, 1.03 },
				gains = { 2, 1.55, 1.25, 1.25, 1.55 },
			},
			{
				ids = {
					"rbxassetid://9113564874",
					"rbxassetid://9113574140",
					"rbxassetid://9113568839",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Boxing Hits 6, 17, 20 (SFX), 0.6 to 0.7 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.45,
				pitch = { 0.97, 1.03 },
				starts = { 0.02, 0, 0 },
			},
		} :: { Sound },
	},
	-- Starter pistol (#178), one foam dart: a toy pop gun. The takes were recorded up to 12 dB apart.
	PistolFire = {
		ids = {
			"rbxassetid://9119669380",
			"rbxassetid://9119669532",
			"rbxassetid://9119669618",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Suction Pop 4, 5, 6 (SFX), 0.3 to 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.8,
		pitch = { 0.96, 1.05 },
		starts = { 0.013, 0.008, 0.011 },
		gains = { 1, 1.4, 3.9 },
	},
	-- Starter pistol (#178), the reload: small clunky toy clicks.
	PistolReload = {
		ids = {
			"rbxassetid://9118138684",
			"rbxassetid://9118138693",
			"rbxassetid://9118139174",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Relay Clicks 14, 15, 20 (SFX), 0.4 to 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.7,
		pitch = { 0.97, 1.03 },
		gains = { 1, 1, 1.2 },
	},
	-- Weapon swap (#178): a quick plastic grab. The take is close to silent for its first 0.2 s, and quiet after it.
	WeaponSwap = {
		ids = { "rbxassetid://9114633396" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Grab Phone Small Plastic Rattly Grab Toss 14 (SFX), 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.8,
		pitch = { 0.97, 1.03 },
		maxLength = 0.27,
		starts = { 0.2 },
		gains = { 4 },
		rare = true,
	},
	-- Card play (#138): a whoosh, a cardboard slap 0.13 s later and a comic pop at 0.18 s (feel's timing).
	CardPlay = {
		ids = { "rbxassetid://9126047581" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Synth Air Whoosh Cheesy Karate Style Swishes 13 (SFX), 0.3 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.75,
		pitch = { 0.97, 1.03 },
		gains = { 4 },
		rare = true,
		layers = {
			{
				ids = { "rbxassetid://9113562288" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Box Grab Department Store Type 1 (SFX), 0.3 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.5,
				pitch = { 0.97, 1.03 },
				delay = 0.13,
			},
			{
				ids = { "rbxassetid://9113263649" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Balloon Pop 3 (SFX), 0.4 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.3,
				pitch = { 0.97, 1.03 },
				delay = 0.18,
			},
		} :: { Sound },
	},
	-- Food launcher (#157), the wind-up: one ratchet turn for each of the three pulls that press the jelly down.
	LauncherCrank = {
		ids = {
			"rbxassetid://9118043063",
			"rbxassetid://9118043348",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ratchet Comic 1, 2 (SFX), 0.7 to 1.0 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.4,
		pitch = { 0.97, 1.03 },
		maxLength = 0.28,
		starts = { 0.09, 0.05 },
		rare = true,
		layers = {
			{
				ids = {
					"rbxassetid://9118043063",
					"rbxassetid://9118043348",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ratchet Comic 1, 2 (SFX), 0.7 to 1.0 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.4,
				pitch = { 0.97, 1.03 },
				maxLength = 0.28,
				starts = { 0.09, 0.05 },
				delay = 0.29,
			},
			{
				ids = {
					"rbxassetid://9118043063",
					"rbxassetid://9118043348",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ratchet Comic 1, 2 (SFX), 0.7 to 1.0 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.4,
				pitch = { 0.97, 1.03 },
				maxLength = 0.28,
				starts = { 0.09, 0.05 },
				delay = 0.59,
			},
		} :: { Sound },
	},
	-- Food launcher, the jelly springs off the arm: a deep hollow pipe thump with a rubbery bounce, played lower, on top.
	LauncherThump = {
		ids = {
			"rbxassetid://9114578351",
			"rbxassetid://9114578152",
			"rbxassetid://9114578275",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Giant Pvc Pipe Big Rubber Mallet Hits 6, 3, 4 (SFX), 1.3 to 2.2 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.6,
		pitch = { 0.97, 1.03 },
		maxLength = 0.45,
		layers = {
			{
				ids = {
					"rbxassetid://9113863528",
					"rbxassetid://9113863785",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Comic Tube Bounce 2, 8 (SFX), 0.5 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.45,
				pitch = { 0.78, 0.84 },
				starts = { 0.03, 0.005 },
			},
		} :: { Sound },
	},
	-- Food launcher, the flight: a slide whistle falling the whole way, slowed so its fall lasts the 1.5 s flight.
	-- Listed twice, so a second launcher fired within the flight gets its own player and cuts nothing off.
	LauncherWhistle = {
		ids = {
			"rbxassetid://9119198140",
			"rbxassetid://9119198140",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Slide Whistle 4 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.8,
		pitch = { 0.55, 0.55 },
		maxLength = 0.825,
		starts = { 0.08, 0.08 },
		gains = { 4, 4 },
		rare = true,
	},
	-- Toaster (#244), you stand on the tray: the lever clunks and a hum climbs, loudest as the toast pops 0.6 s later.
	-- One toaster and one rider at a time, so the hum needs one take.
	ToasterCoils = {
		ids = {
			"rbxassetid://9116259834",
			"rbxassetid://9116260150",
			"rbxassetid://9116260154",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Lever Two Large Metal Pulls 1, 3, 2 (SFX), 0.9 to 1.5 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.5,
		pitch = { 0.97, 1.03 },
		maxLength = 0.4,
		starts = { 0.08, 0.04, 0.07 },
		gains = { 1.05, 1, 1.45 },
		layers = {
			{
				ids = { "rbxassetid://9116993621" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Motor Wind Up 1 (SFX), 1.7 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.85,
				pitch = { 0.96, 1.04 },
				maxLength = 0.64,
				starts = { 0.1 },
			},
		} :: { Sound },
	},
	-- Toaster, the toast pops and throws you: a spring clanks, then a small cooking timer dings.
	ToasterPop = {
		ids = {
			"rbxassetid://9114497488",
			"rbxassetid://9114497821",
			"rbxassetid://9114497592",
			"rbxassetid://9114497683",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Floppy Disk Drawer 1, 7, 3, 5 (SFX), 0.6 to 1.6 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 1,
		pitch = { 0.97, 1.03 },
		maxLength = 0.4,
		starts = { 0.061, 0.107, 0.196, 0.568 },
		gains = { 1, 1.05, 1.2, 1 },
		layers = {
			{
				ids = {
					"rbxassetid://9126101846",
					"rbxassetid://9126102076",
					"rbxassetid://9126102242",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Timer Bell Small Cooking Timer With Ring Off (SFX), 7.3 to 9.1 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.6,
				pitch = { 1, 1 },
				maxLength = 1.2,
				starts = { 0.243, 0.329, 0.405 },
				gains = { 1, 0.9, 1.1 },
				delay = 0.1,
			},
		} :: { Sound },
	},
	-- Fridge (#244), the warning: fans wind up while the frost crackles, loudest as the cold bursts out 2.5 s later. If the
	-- warning gets shorter, move `starts` later and cut `maxLength` by as much, so the end still meets the blast.
	FridgeFans = {
		ids = {
			"rbxassetid://9116993085",
			"rbxassetid://9116993235",
			"rbxassetid://9116993445",
			"rbxassetid://9116993437",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Motor Wind Up 2, 3, 6, 7 (SFX), 3.7 to 4.3 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.95,
		pitch = { 1, 1 },
		maxLength = 2.5,
		starts = { 0, 0.4, 0, 0.3 },
		layers = {
			{
				ids = {
					"rbxassetid://9114858761",
					"rbxassetid://9114858775",
					"rbxassetid://9114858767",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ice Cracks 2, 3, 1 (SFX), 6.0 to 7.9 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.27,
				pitch = { 1, 1 },
				maxLength = 2.5,
				starts = { 0.1, 0, 1.5 },
				gains = { 1, 1.05, 2.2 },
			},
		} :: { Sound },
	},
	-- Fridge, the cold bursts out and freezes feet: a blast of compressed air, with something freezing under it for the
	-- 0.75 s that feet stay frozen.
	FridgeBlast = {
		ids = {
			"rbxassetid://9113865022",
			"rbxassetid://9113865387",
			"rbxassetid://9113865463",
			"rbxassetid://9113865125",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Compressed Air Bursts Short Blasts 3, 5 (SFX), 2.0 to 3.8 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 1,
		pitch = { 0.97, 1.03 },
		maxLength = 0.5,
		starts = { 0.209, 0.2, 0.26, 0.169 },
		gains = { 1.1, 1.1, 1.15, 0.95 },
		layers = {
			{
				ids = {
					"rbxassetid://9125611419",
					"rbxassetid://9125611312",
					"rbxassetid://9125611291",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ice Freeze Large Piece Crackles Liquid Nitro (SFX), 2.5 to 6.3 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
				volume = 0.3,
				pitch = { 1, 1 },
				maxLength = 0.75,
				starts = { 0.3, 0.3, 0.8 },
			},
		} :: { Sound },
	},
	-- Fridge, your feet come free: a few ice cubes drop. Several players can break free together, so it stays light.
	IceBreak = {
		ids = {
			"rbxassetid://9125610930",
			"rbxassetid://9125611268",
			"rbxassetid://9125610927",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ice Cubes Drop Falling To Floor Few At A Tim (SFX), 0.9 to 1.1 s; picked by shakoifish-dotcom 2026-12-26 (#181)",
		volume = 0.75,
		pitch = { 0.96, 1.05 },
		starts = { 0.013, 0.019, 0.03 },
	},
	-- Vampire Fangs, your hit heals you: toy teeth snap once, then one toy piano key twice, the second a third higher.
	VampireFangsHeal = {
		ids = {
			"rbxassetid://9119055161",
			"rbxassetid://9119055963",
			"rbxassetid://9119056218",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Shark Bite Smaller Teeth Snaps 4, 7, 10 (SFX), 0.3 to 0.5 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.4,
		pitch = { 0.97, 1.05 },
		starts = { 0.015, 0.011, 0.01 },
		layers = {
			{
				ids = { "rbxassetid://9120218320" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Toy Piano Grand Hitting Each Key 6 (SFX), 4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.9,
				pitch = { 1, 1 },
				maxLength = 0.22,
				gains = { 1.5 },
				delay = 0.08,
			},
			{
				ids = { "rbxassetid://9120218320" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Toy Piano Grand Hitting Each Key 6 (SFX), 4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.9,
				pitch = { 1.26, 1.26 },
				maxLength = 0.4,
				gains = { 1.5 },
				delay = 0.18,
			},
		} :: { Sound },
	},
	-- Thicc Skin, you are hit: a slap on a rubber raft, with a quiet wobble just behind it.
	ThiccSkinHurt = {
		ids = {
			"rbxassetid://9118736023",
			"rbxassetid://9118736388",
			"rbxassetid://9118736375",
			"rbxassetid://9118736386",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Rubber Raft Slapping Punching 2, 4, 5, 3 (SFX), 1.7 to 2.4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.8,
		pitch = { 0.95, 1.03 },
		maxLength = 0.25,
		starts = { 0.013, 0.366, 0.426, 0.361 },
		gains = { 1.25, 1.2, 1.1, 0.75 },
		layers = {
			{
				ids = {
					"rbxassetid://9112752667",
					"rbxassetid://9112752910",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Bubble Wobble Comic Bloops Slight Rhythm 2, 4 (SFX), 0.7 to 1.3 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.25,
				pitch = { 0.97, 1.03 },
				maxLength = 0.18,
				starts = { 0.125, 0.064 },
				gains = { 0.6, 1 },
				delay = 0.05,
			},
		} :: { Sound },
	},
	-- Extra Crispy, over your own hit: one celery crunch for the fried chicken bite, with a hint of sizzle.
	ExtraCrispyHit = {
		ids = {
			"rbxassetid://9113734831",
			"rbxassetid://9113734737",
			"rbxassetid://9113734745",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Celery Breaks 2, 1, 3 (SFX), 1.3 to 2.2 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.75,
		pitch = { 0.97, 1.03 },
		maxLength = 0.16,
		starts = { 0.503, 0.473, 0.443 },
		gains = { 1, 1.8, 1 },
		layers = {
			{
				ids = {
					"rbxassetid://9119166425",
					"rbxassetid://9119165650",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Sizzle Short And Explosive Sear 13, 4 (SFX), 1.4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.12,
				pitch = { 0.97, 1.03 },
				maxLength = 0.2,
				starts = { 0.102, 0.207 },
			},
		} :: { Sound },
	},
	-- Moon Shoes, the jump: a hollow boink that bends up. The same takes as VoteTap, which only plays on the map vote.
	MoonShoesJump = {
		ids = {
			"rbxassetid://9113537810",
			"rbxassetid://9113537940",
			"rbxassetid://9113537936",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Boink Wet Suction Pop Blip Hollow 2, 4, 5 (SFX), 1.0 to 1.2 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.45,
		pitch = { 0.97, 1.04 },
		maxLength = 0.3,
		starts = { 0.055, 0.067, 0.354 },
	},
	-- Moon Shoes, the landing: a springy boink that bends down into a soft sofa thud.
	MoonShoesLand = {
		ids = {
			"rbxassetid://9113854411",
			"rbxassetid://9113854234",
			"rbxassetid://9113854527",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Comic Boinks 2, 1, 5 (SFX), 0.7 to 1.0 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.9,
		pitch = { 0.97, 1.03 },
		maxLength = 0.3,
		starts = { 0.009, 0.013, 0.014 },
		gains = { 1.2, 1.1, 1 },
		layers = {
			{
				ids = { "rbxassetid://9114457494" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Fist Hit Sofa 1 (SFX), 0.4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 0.45,
				pitch = { 0.95, 1.02 },
				maxLength = 0.2,
				delay = 0.05,
			},
		} :: { Sound },
	},
	-- Triple Jump, a jump in the air: a mouth-blown puff.
	TripleJumpAir = {
		ids = {
			"rbxassetid://9117017471",
			"rbxassetid://9117017335",
			"rbxassetid://9117019318",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Mouth Poof Blowing A Burst Of Air 2, 1, 10 (SFX), 0.7 to 1.0 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.65,
		pitch = { 0.97, 1.04 },
		maxLength = 0.28,
		starts = { 0.011, 0.035, 0.004 },
		gains = { 1.9, 1.9, 1.5 },
	},
	-- Bigger Mag, the reload ends: a hollow plastic lid snaps shut, then one button click three times, a step higher each.
	BiggerMagReload = {
		ids = { "rbxassetid://9117531572" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Plastic Ice Chest 2 (SFX), 0.8 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 0.4,
		pitch = { 0.97, 1.03 },
		maxLength = 0.27,
		rare = true,
		layers = {
			{
				ids = { "rbxassetid://9119716036" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Switch Cassette Deck Dbx Buttons Clicks 9 (SFX), 0.4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 1,
				pitch = { 1, 1 },
				maxLength = 0.1,
				starts = { 0.049 },
				delay = 0.1,
			},
			{
				ids = { "rbxassetid://9119716036" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Switch Cassette Deck Dbx Buttons Clicks 9 (SFX), 0.4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 1,
				pitch = { 1.12, 1.12 },
				maxLength = 0.1,
				starts = { 0.049 },
				delay = 0.18,
			},
			{
				ids = { "rbxassetid://9119716036" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Switch Cassette Deck Dbx Buttons Clicks 9 (SFX), 0.4 s; picked by shakoifish-dotcom 2026-12-23 (#181)",
				volume = 1,
				pitch = { 1.26, 1.26 },
				maxLength = 0.1,
				starts = { 0.049 },
				delay = 0.26,
			},
		} :: { Sound },
	},
	-- Snack Break (#207): each bite of the biscuit.
	SnackBite = {
		ids = { "rbxassetid://9113660664", "rbxassetid://9113660777", "rbxassetid://9113138343" },
		starts = { 0.03, 0.063, 0.93 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Cactus Crunches 1, 3; Apple Chew 1 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.54,
		pitch = { 1.018, 1.082 },
		maxLength = 0.315,
	},
	-- Snack Break (#207): the heart pops up.
	SnackBreakHeal = {
		ids = { "rbxassetid://9119834248", "rbxassetid://9119834424", "rbxassetid://9119833793" },
		starts = { 0, 0, 0.046 },
		gains = { 1, 1, 0.4 }, -- the third take peaked three times as high as the others
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Synth Sparkle Tone High Pitch Tone Burst 4, 5, 4 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.66,
		pitch = { 0.97, 1.03 },
		maxLength = 0.7,
	},
	-- Main Character Energy (#207): the white flash.
	MainCharacterFlash = {
		ids = { "rbxassetid://9116384799", "rbxassetid://9116385056", "rbxassetid://9116385087" },
		starts = { 0.047, 0.045, 0.043 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Magic Burst 2, 3, 5 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.71,
		pitch = { 0.97, 1.03 },
		maxLength = 1.1,
	},
	-- Main Character Energy (#207): the cape snaps open.
	MainCharacterCape = {
		ids = {
			"rbxassetid://9113819357",
			"rbxassetid://9113819190",
			"rbxassetid://9113819586",
			"rbxassetid://9113819700",
			"rbxassetid://9113819353",
		},
		starts = { 0.065, 0.056, 0.039, 0.064, 0.044 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Cloth Flap 5, 1, 11, 14, 3 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.86,
		pitch = { 0.825, 0.875 },
		maxLength = 0.34,
	},
	-- Main Character Energy (#207): the cape is gone.
	MainCharacterEnd = {
		ids = { "rbxassetid://9116406610", "rbxassetid://9116406643", "rbxassetid://9116407225" },
		starts = { 0, 0.055, 0.067 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Magic Poofs Thumpy Wheezy Exhale 1, 2, 2 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.65,
		pitch = { 1.067, 1.133 },
		maxLength = 0.44,
	},
	-- Gravity Is Optional (#207): the parachute opens.
	GlideOpen = {
		ids = {
			"rbxassetid://9113819357",
			"rbxassetid://9113819190",
			"rbxassetid://9113819586",
			"rbxassetid://9113819700",
			"rbxassetid://9113819353",
		},
		starts = { 0.065, 0.056, 0.039, 0.064, 0.044 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Cloth Flap 5, 1, 11, 14, 3 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.91,
		pitch = { 0.776, 0.824 },
		maxLength = 0.32,
		layers = {
			{
				ids = { "rbxassetid://9116406610", "rbxassetid://9116406643", "rbxassetid://9116407225" },
				starts = { 0, 0.055, 0.067 },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Magic Poofs Thumpy Wheezy Exhale 1, 2, 2 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
				volume = 0.45,
				pitch = { 0.873, 0.927 },
				maxLength = 0.45,
				delay = 0.02,
			},
		} :: { Sound },
	},
	-- Gravity Is Optional (#207): the parachute folds.
	GlideClose = {
		ids = { "rbxassetid://9116406610", "rbxassetid://9116406643", "rbxassetid://9116407225" },
		starts = { 0, 0.055, 0.067 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Magic Poofs Thumpy Wheezy Exhale 1, 2, 2 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.65,
		pitch = { 1.115, 1.184 },
		maxLength = 0.46,
	},
	-- Underdog Arc (#207): the fin comes up, and dives at the end.
	UnderdogFin = {
		ids = { "rbxassetid://9125702697", "rbxassetid://9125702803", "rbxassetid://9125702439" },
		starts = { 0.051, 0, 0 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Mud Puddle Splash Shallow Water Impacts Hits (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 1,
		pitch = { 0.97, 1.03 },
		maxLength = 0.7,
	},
	-- Underdog Arc (#207): the jaws bite.
	UnderdogBite = {
		ids = { "rbxassetid://9119055727", "rbxassetid://9119055501", "rbxassetid://9119057428" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Shark Bite Smaller Teeth Snaps 2, 1, 20 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.52,
		pitch = { 0.97, 1.03 },
		maxLength = 0.3,
	},
	-- Perfect Dodge (#207): the first ice charge.
	PerfectDodgeCharge = {
		ids = { "rbxassetid://9116223893", "rbxassetid://9116224467", "rbxassetid://9116223567" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Large Metal Triangle Single Ringing Hits 6, 12, 3 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.56,
		pitch = { 0.97, 1.03 },
		maxLength = 0.6,
	},
	-- Perfect Dodge (#207): the second ice charge.
	PerfectDodgeFull = {
		ids = { "rbxassetid://9116223893", "rbxassetid://9116224467", "rbxassetid://9116223567" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Large Metal Triangle Single Ringing Hits 6, 12, 3 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.64,
		pitch = { 1.222, 1.298 },
		maxLength = 0.756,
		layers = {
			{
				ids = { "rbxassetid://9116223893", "rbxassetid://9116224467", "rbxassetid://9116223567" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Large Metal Triangle Single Ringing Hits 6, 12, 3 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
				volume = 0.64,
				pitch = { 1.455, 1.545 },
				maxLength = 1.2,
				delay = 0.08,
			},
		} :: { Sound },
	},
	-- Perfect Dodge (#207): the dodge itself.
	PerfectDodge = {
		ids = { "rbxassetid://9116904355", "rbxassetid://9116904685", "rbxassetid://9116904242" },
		starts = { 0.02, 0.032, 0.024 },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Metal Tube Swishes Single And Multiple 10, 13, 8 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 1,
		pitch = { 0.97, 1.03 },
		maxLength = 0.3,
		layers = {
			{
				ids = {
					"rbxassetid://9114865628",
					"rbxassetid://9114865174",
					"rbxassetid://9114865191",
					"rbxassetid://9114864974",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ice Hammer Hitting Large Chunks 10, 4, 5, 3 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
				volume = 0.41,
				pitch = { 1.261, 1.339 },
				maxLength = 0.52,
				delay = 0.03,
			},
		} :: { Sound },
	},
	-- Perfect Dodge (#207): a charged hit.
	PerfectDodgeHit = {
		ids = {
			"rbxassetid://9114865628",
			"rbxassetid://9114865174",
			"rbxassetid://9114865191",
			"rbxassetid://9114864974",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Ice Hammer Hitting Large Chunks 10, 4, 5, 3 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 0.95,
		pitch = { 0.97, 1.03 },
		maxLength = 0.6,
	},
	-- Bouncy Bullets (#207): a bullet springs off a wall.
	BulletBounce = {
		ids = { "rbxassetid://9113863445", "rbxassetid://9113863640", "rbxassetid://9113863766" },
		starts = { 0.022, 0, 0 },
		gains = { 1, 0.4, 1 }, -- the second take peaked three times as high as the others
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Comic Tube Bounce 4, 6, 7 (SFX); picked by shakoifish-dotcom 2026-12-22 (#207)",
		volume = 1,
		pitch = { 1.018, 1.082 },
		maxLength = 0.315,
	},
	-- Deck page (#110), a card goes in: a playing card flicked, with a quiet hollow plastic tap under it.
	DeckAdd = {
		ids = {
			"rbxassetid://9114035590",
			"rbxassetid://9114035348",
			"rbxassetid://9114035710",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6, 2, 9 (SFX), 1.2 to 2.4 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.5,
		pitch = { 0.97, 1.03 },
		maxLength = 0.15,
		starts = { 0.455, 0.595, 0.165 },
		gains = { 4, 8.4, 9 },
		layers = {
			{
				ids = {
					"rbxassetid://9117558895",
					"rbxassetid://9117577553",
					"rbxassetid://9117556699",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Plastic Impacts Dish Shaped Planter 1, 7, 3 (SFX), 0.4 to 0.7 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.2,
				pitch = { 0.97, 1.03 },
				maxLength = 0.15,
				starts = { 0, 0, 0.03 },
				gains = { 1.4, 2.85, 1.25 },
			},
		} :: { Sound },
	},
	-- Deck page, a card comes out: a cardboard record sleeve, softer and duller than the flick.
	DeckRemove = {
		ids = {
			"rbxassetid://9118104432",
			"rbxassetid://9118108368",
			"rbxassetid://9118107443",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Record Sleeve Pulled Out Back In 22, 29, 16 (SFX), 0.5 to 0.7 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.5,
		pitch = { 0.97, 1.03 },
		maxLength = 0.2,
		starts = { 0.14, 0.21, 0.15 },
		gains = { 4.3, 9.6, 9.3 },
	},
	-- Deck page, the card can't go in: a rubber traffic cone bumped. Two takes, as picked.
	DeckBlocked = {
		ids = {
			"rbxassetid://9113895904",
			"rbxassetid://9113895969",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Construction Cone Impact 16, 17 (SFX), 0.3 to 0.4 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.8,
		pitch = { 0.97, 1.03 },
		maxLength = 0.18,
		gains = { 1.45, 1.85 },
		rare = true,
	},
	-- Deck page, AUTO BUILD: DeckAdd's card flick seven times, faster and faster, ending on DeckAdd's hollow tap.
	DeckAutoBuild = {
		ids = { "rbxassetid://9114035590" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.25,
		pitch = { 1, 1 },
		maxLength = 0.12,
		starts = { 0.455 },
		gains = { 4 },
		rare = true,
		layers = {
			{
				ids = { "rbxassetid://9114035590" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.28,
				pitch = { 1, 1 },
				maxLength = 0.12,
				starts = { 0.455 },
				gains = { 4 },
				delay = 0.14,
			},
			{
				ids = { "rbxassetid://9114035590" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.31,
				pitch = { 1, 1 },
				maxLength = 0.12,
				starts = { 0.455 },
				gains = { 4 },
				delay = 0.26,
			},
			{
				ids = { "rbxassetid://9114035590" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.35,
				pitch = { 1, 1 },
				maxLength = 0.12,
				starts = { 0.455 },
				gains = { 4 },
				delay = 0.36,
			},
			{
				ids = { "rbxassetid://9114035590" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.4,
				pitch = { 1, 1 },
				maxLength = 0.12,
				starts = { 0.455 },
				gains = { 4 },
				delay = 0.44,
			},
			{
				ids = { "rbxassetid://9114035590" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.45,
				pitch = { 1, 1 },
				maxLength = 0.12,
				starts = { 0.455 },
				gains = { 4 },
				delay = 0.51,
			},
			{
				ids = { "rbxassetid://9114035590" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Deck Of Cards 6 (SFX), 1.3 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.5,
				pitch = { 1, 1 },
				maxLength = 0.12,
				starts = { 0.455 },
				gains = { 4 },
				delay = 0.57,
			},
			{
				ids = { "rbxassetid://9117558895" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Plastic Impacts Dish Shaped Planter 1 (SFX), 0.4 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.4,
				pitch = { 1, 1 },
				maxLength = 0.15,
				delay = 0.62,
			},
		} :: { Sound },
	},
	-- Deck page, the server saved the deck: a deep office stamp, cut before it lifts off the paper, then one music box note
	-- twice, the second a major third higher.
	DeckSaved = {
		ids = { "rbxassetid://9125482360" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Date Stamp Big Office Impact Squeak Reverber (SFX), 2.1 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.6,
		pitch = { 1, 1 },
		maxLength = 0.25,
		starts = { 0.385 },
		rare = true,
		layers = {
			{
				ids = { "rbxassetid://9117042092" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Music Box Swan Lake Single Notes 3 (SFX), 2.4 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.7,
				pitch = { 1, 1 },
				maxLength = 0.4,
				starts = { 0.185 },
				delay = 0.16,
			},
			{
				ids = { "rbxassetid://9117042092" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Music Box Swan Lake Single Notes 3 (SFX), 2.4 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.7,
				pitch = { 1.26, 1.26 },
				maxLength = 0.45,
				starts = { 0.185 },
				delay = 0.3,
			},
		} :: { Sound },
	},
	-- Deck page, the server turned the deck down: two low, friendly knocks on a big wooden beam, the second a little lower.
	DeckRefused = {
		ids = {
			"rbxassetid://9126267420",
			"rbxassetid://9126267607",
			"rbxassetid://9120885468",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Wood Hit Giant Wood Beam Dull Thuds Knocks 1 (two takes) and Knocks 7 (SFX), 0.7 to 0.9 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.75,
		pitch = { 1, 1 },
		maxLength = 0.17,
		rare = true,
		layers = {
			{
				ids = { "rbxassetid://9126267420" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Wood Hit Giant Wood Beam Dull Thuds Knocks 1 (SFX), 0.8 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
				volume = 0.75,
				pitch = { 0.9, 0.9 },
				maxLength = 0.2,
				delay = 0.17,
			},
		} :: { Sound },
	},
	-- Any menu button (#52): a soft, low mouth pop.
	MenuPress = {
		ids = {
			"rbxassetid://9117848037",
			"rbxassetid://9117848338",
			"rbxassetid://9117848644",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Pops Mouth Popping Multiple Versions 5, 4, 7 (SFX), 0.6 to 0.8 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.5,
		pitch = { 0.97, 1.03 },
		maxLength = 0.12,
		starts = { 0.185, 0.16, 0.14 },
	},
	-- Pointing at a menu button: a tiny cardboard tick, very quiet because it plays all the time. Two takes, as picked.
	MenuHover = {
		ids = {
			"rbxassetid://9113563366",
			"rbxassetid://9113563538",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Box Grab Department Store Type 18, 19 (SFX), 0.2 s; picked by shakoifish-dotcom 2026-12-24 (#181)",
		volume = 0.1,
		pitch = { 0.97, 1.03 },
		maxLength = 0.06,
		gains = { 1.1, 0.75 },
		rare = true,
	},
}

SoundManifest.Sounds = table.freeze(SoundRecipe.join(Sounds, PackSounds, CardPlaySounds))

local function checkPart(problems: { string }, label: string, sound: Sound, minTakes: number)
	for i, id in sound.ids do
		if string.match(id, "^rbxassetid://%d+$") == nil then
			table.insert(problems, `{label}: id {i} is not rbxassetid://<number>`)
		end
	end
	if #sound.ids < minTakes then
		table.insert(problems, `{label}: needs at least {minTakes} take{if minTakes == 1 then "" else "s"}`)
	end
	if sound.source == nil or sound.source == "" then
		table.insert(problems, `{label}: real ids with no source`)
	end
	if not (sound.volume >= 0 and sound.volume <= 1) then
		table.insert(problems, `{label}: volume must be 0..1`)
	end
	local starts = sound.starts
	if starts then
		if #starts ~= #sound.ids then
			table.insert(problems, `{label}: needs one start per take`)
		end
		for i, start in starts do
			if not (start >= 0) then
				table.insert(problems, `{label}: start {i} must be 0 or more`)
			end
		end
	end
	local gains = sound.gains
	if gains then
		if #gains ~= #sound.ids then
			table.insert(problems, `{label}: needs one gain per take`)
		end
		for i, gain in gains do
			if not (gain > 0 and gain <= SoundManifest.MAX_GAIN) then
				table.insert(problems, `{label}: gain {i} must be above 0 and at most {SoundManifest.MAX_GAIN}`)
			end
		end
	end
end

-- Problems with the list, one line each, sorted; empty when everything is fine.
function SoundManifest.check(sounds: { [string]: Sound }): { string }
	local problems = {}
	for name, sound in sounds do
		checkPart(problems, name, sound, if sound.rare then 1 else SoundManifest.MIN_TAKES)
		if sound.delay ~= nil then
			table.insert(problems, `{name}: only an extra layer can have a delay`)
		end
		local layers: { Sound } = sound.layers or {}
		for i, layer in layers do
			local label = `{name} layer {i + 1}`
			checkPart(problems, label, layer, 1)
			local delay = layer.delay
			if delay ~= nil and not (delay >= 0) then
				table.insert(problems, `{label}: delay must be 0 or more`)
			end
			if layer.layers ~= nil then
				table.insert(problems, `{label}: a layer can't have layers`)
			end
		end
	end
	table.sort(problems)
	return problems
end

-- The sound, then its extra layers in order: everything one play starts.
function SoundManifest.parts(sound: Sound): { Sound }
	local parts = { sound }
	local layers: { Sound } = sound.layers or {}
	for _, layer in layers do
		table.insert(parts, layer)
	end
	return parts
end

-- The part of take `i` to play (s in the file) and how loud, before the caller's scale.
function SoundManifest.playback(sound: Sound, i: number): (NumberRange, number)
	local starts, gains, maxLength = sound.starts, sound.gains, sound.maxLength
	local from = if starts then starts[i] else 0
	local to = if maxLength then from + maxLength else SoundManifest.WHOLE_TAKE
	return NumberRange.new(from, to), sound.volume * (if gains then gains[i] else 1)
end

export type Bag = { order: { number }, last: number }

function SoundManifest.newBag(): Bag
	return { order = {}, last = 0 }
end

-- Shuffled rounds: every take once per round, never the same take twice in a row (across rounds too).
function SoundManifest.nextTake(bag: Bag, count: number, rng: Random): number
	if count <= 1 then
		return 1
	end
	if #bag.order == 0 then
		for i = 1, count do
			bag.order[i] = i
		end
		for i = count, 2, -1 do
			local j = rng:NextInteger(1, i)
			bag.order[i], bag.order[j] = bag.order[j], bag.order[i]
		end
		if bag.order[#bag.order] == bag.last then
			bag.order[1], bag.order[#bag.order] = bag.order[#bag.order], bag.order[1]
		end
	end
	local take = table.remove(bag.order) :: number
	bag.last = take
	return take
end

return SoundManifest
