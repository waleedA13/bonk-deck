--!strict
-- Tuning for the bots (#22). All PLACEHOLDERS until the first 6-player playtest: bots should land shots and pick
-- readable builds but lose to a player who dodges and uses cover.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

return table.freeze({
	MaxPlayers = Config.Match.MaxPlayers, -- bots fill a server up to this many players
	FillAfterSeconds = 5, -- a player alone waits at most this long for bots, time in the menu included (#330)
	-- Bot combatant ids count down from here. Real UserIds are positive and Studio's test players are -1 to -8,
	-- so these never clash with a player.
	FirstId = -1001,
	ThinkHz = 10, -- how often each bot decides where to go and whether to shoot
	Aim = table.freeze({
		ReactionMin = 0.45, -- seconds from seeing a new target to the first shot (a normal human is 0.2 to 0.3)
		ReactionMax = 0.7,
		StartErrorDeg = 9, -- the aim error cone on a new target
		FloorErrorDeg = 2.5, -- the narrowest it gets while the bot keeps the target
		HalfLifeSeconds = 1.2, -- the error halves its distance to the floor this often
		UnderNeck = 0.15, -- studs under the target's head zone that bots aim at, so their shots are body shots
		OverCover = 0.9, -- studs above the target's root that bots aim at when cover hides the body and not the head
		CoverMargin = 0.5, -- studs of room a shot at the body needs over cover: bots' shots are never perfect
		HitErrorDeg = 7, -- being hit throws the aim back out to this
		TrackingLagSeconds = 0.2, -- bots aim where the target was this long ago, so strafing works
		-- Studs per second each gun's shot flew at before shots landed at once (#309). The time that took is added to the
		-- delay above (BotAim.trackingLag), so bots hit someone who moves as often as they did. Kept here because
		-- the guns have no speed of their own any more (#310).
		LostFlightSpeed = table.freeze({ StarterPistol = 140, ChickenBlaster = 120, NoodleSniper = 90 }) :: {
			[string]: number,
		},
		HistorySamples = 32, -- positions kept per target: enough for the longest delay, a noodle at ViewRange (1.4 s)
		ViewRange = 110, -- studs: farther targets are ignored
		ViewDot = 0.3, -- a target must be within about 72 degrees of where the bot faces to be noticed
		HearRange = 25, -- studs: a bot notices someone this close whichever way it faces
		KeepTargetFactor = 0.6, -- the current target's distance counts as this fraction, so only someone much closer wins
	}),
	-- Used instead of the same numbers in Aim while the target is a player in their first match (#332), so a new player
	-- can win a fight. A bot's aim at everyone else stays as it is.
	FirstMatchAim = table.freeze({
		ReactionMin = 0.9,
		ReactionMax = 1.4,
		StartErrorDeg = 16,
		FloorErrorDeg = 8, -- a steady aim here is about as wide as a bot's first shot at anyone else
		HitErrorDeg = 13,
	}),
	-- Hands only (#430): whether bots play the character card they hold, also the one of a leaver's hand they took over.
	-- Off (waleedA13): on most of our skins it is +40 health, and then the starter pistol takes 4 s for one bot.
	CharacterCards = false,
	-- Cards bots leave alone (#430): not in the deck a bot starts with, never picked, never played from a leaver's
	-- cards. Players keep them. Bubble Wrap Armor (waleedA13): its 30 shield costs the starter pistol a reload, as the
	-- +40 health did.
	SkipCards = table.freeze({ BubbleWrapArmor = true }) :: { [string]: boolean },
	Curse = table.freeze({ -- hands only (#106)
		DelayMin = 2, -- seconds a bot waits before each Curse it throws, from its new body or its last throw
		DelayMax = 5,
	}),
	Jump = table.freeze({ -- in a fight (#430); not while a player in their first match still stands
		EveryMin = 2, -- seconds from one jump to the next
		EveryMax = 6,
	}),
	Move = table.freeze({
		ReachStuds = 4, -- a node counts as reached this close
		StuckSeconds = 2.5, -- no progress for this long: pick another route
		CoverWhenHealthBelow = 0.4, -- of max health: head for cover out of the shooter's sight
		FightRange = 45, -- studs: with a target farther than this, close in; nearer, strafe between nodes
		StormMargin = 8, -- studs inside the storm circle a bot keeps to (a quarter of the circle once it is smaller)
	}),
	Names = table.freeze({
		"NoodleNinja",
		"TrayRunner",
		"SoggyFries",
		"MeatballMax",
		"PuddingPal",
		"GravyGoblin",
		"LunchLad",
		"CrunchyCrouton",
		"MysteryMeat",
		"SporkSniper",
	}),
})
