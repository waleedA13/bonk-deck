--!strict
-- Types shared by server and client: the payload of every remote in Remotes.luau. Keep edits small: both the
-- programmer and feel use this file, and changes are posted in Discord before merging (HANDOFF §2).
--
-- STUBS (#2): these are the event names and the smallest payloads feel needs to mock events on day 1. #4 (combat),
-- #13 (rounds and storm) and #16 (draft and Leader) firm them up; change them there, not by guessing here.
-- Payloads name players by id, not by Player or character, because a client may not have that model streamed in
-- (an Instance it can't see arrives as nil).

-- A player's UserId. Bots (a later issue) need ids that never clash with a UserId; that issue decides how.
export type CombatantId = number

-- A key in the weapon config (src/shared/Weapons/), for example the Rubber Chicken Blaster's id.
export type WeaponId = string

-- A key in the card config (src/shared/Cards/).
export type CardId = string

-- Fire, client to server: "I fired a projectile." The server records each shot (id, origin, direction, time) and
-- validates it (fire rate, ammo, origin against its own buffered position) before it counts. Then the server
-- follows the shot itself (#4, #309): no client ever says what a shot hit.
-- Every field comes from the client and is untrusted, `shotId` and `firedAt` included.
export type FirePayload = {
	-- The client's counter for its own shots (1, 2, 3...), echoed in ShotFired and HitLanded. Untrusted: it must
	-- be a bounded integer that increases per player; repeats are dropped.
	shotId: number,
	-- The client's muzzle. A sanity check only: it must be within a few studs of where the server has the shooter's
	-- chest, and the server fires the shot from its own muzzle (ShotFired carries that one).
	origin: Vector3,
	direction: Vector3, -- unit vector
	-- #221: the point under the crosshair. The server's copy of a moving player trails their screen, so it aims at this
	-- point from its own muzzle. nil (bots): it fires along `direction`.
	aim: Vector3?,
	-- workspace:GetServerTimeNow() on the client when it fired. Untrusted: a client can backdate it to widen its
	-- own rewind window, so the server clamps it to its receive time minus a small window sized from ping.
	firedAt: number,
}

-- One turn of a shot off a wall (#206, Bouncy Bullets).
export type ShotBounce = {
	position: Vector3, -- where the middle of the projectile was when it turned, just in front of the wall
	direction: Vector3, -- unit vector, where it flies next
	mark: Vector3, -- the point on the wall it touched
	normal: Vector3, -- the wall's, a unit vector
}

-- ShotFired, server to all clients: a shot the server accepted and where it ended, so every client can draw it. It landed
-- the moment it was fired (#309): a straight line from `origin` to `endPosition`, or through each of its `bounces` on the
-- way there, however long a client takes to draw it.
-- When it did something to a player, HitLanded comes right after; only that one decides the hit marker, number and sound.
export type ShotFiredPayload = {
	shotId: number,
	attacker: CombatantId,
	weaponId: WeaponId,
	origin: Vector3, -- the server's muzzle for this shot
	direction: Vector3, -- unit vector, as it left the muzzle
	endPosition: Vector3, -- where the middle of the projectile stopped (for a wall, up to its own radius off the face)
	-- What to draw at the end. "Player": a body, also one that dodged or has spawn protection. "None": nothing, because
	-- it flew its full range, or a map's unseen barrier stopped it before that (above the Backyard's fence, for example).
	hit: "Player" | "Wall" | "None",
	normal: Vector3?, -- the wall's, a unit vector; nil unless `hit` is "Wall"
	startedAt: number, -- server time the shot left the muzzle (the clamped firedAt)
	-- #12: true on the shot that emptied its magazine when that weapon's last shot does extra damage (the Noodle
	-- Sniper's 2x last noodle), so every client can draw it bigger. nil otherwise.
	boosted: boolean?,
	-- #206: its turns off walls, in order; nil for a shot that flew straight. Clients must draw these, not look for a
	-- wall themselves: they could find another one.
	bounces: { ShotBounce }?,
}

-- HitLanded, server to all clients: a shot hit someone, says the server. Clients play hit feedback.
-- #84, #101: a food launcher's landing and the gnome turret's spray send one per victim too, with `weaponId`
-- "FoodLauncher" or "GnomeTurret" (Config), shotId 0, and `attacker` the player credited (whoever stepped on the
-- plate), or 0 when nobody is (they hit themselves).
export type HitLandedPayload = {
	shotId: number,
	attacker: CombatantId,
	victim: CombatantId,
	weaponId: WeaponId,
	position: Vector3, -- where the hit landed, for effects
	boosted: boolean?, -- #12: the 2x last noodle (see ShotFiredPayload.boosted); nil otherwise
	-- #12: the victim's card shield HP left after this hit, when it had a shield (#15's shield pop); nil otherwise.
	-- A hit the shield takes whole is still a hit.
	shieldLeft: number?,
	-- #114: true when the server judged the hit a headshot (the weapon's headshotMultiplier applied, #115 draws it);
	-- nil otherwise.
	headshot: boolean?,
	-- #115: the damage of the whole hit, for the number a headshot shows: headshot, last shot, cards and Mewing Streak
	-- counted, capped at 99 (#205). The part a shield took and any overkill are in it, so the health lost can be less.
	-- nil for a map piece's hit (food launcher, gnome turret).
	damage: number?,
	-- #158: where the hit came from (the shooter's chest behind the muzzle, or a hazard's landing ring centre), so the victim flinches
	-- away from that side. `position` is checked where the victim was a rewind ago, so it can't give the side.
	from: Vector3?,
	-- #314: the attacker's hits in a row, this one included, and headshots in a row, for #315's sounds and pop-ups. Counted
	-- by the server in a running round (src/server/Combat/Streaks). nil below 2 and for a map piece's hit.
	hitStreak: number?,
	headshotStreak: number?,
}

-- Knockout, server to all clients: a player is out of the round.
export type KnockoutPayload = {
	victim: CombatantId,
	attacker: CombatantId?, -- nil when nobody did it (storm, kill floor; a food launcher hit on its own stepper)
	weaponId: WeaponId?, -- nil when no weapon did it; "FoodLauncher" (#84) and "GnomeTurret" (#101) for a map piece
	-- #314: the attacker's gun knockouts in a row, this one included. They go on over won rounds and end when the
	-- attacker is knocked out or the match ends. nil below 2, and for a knockout by anything but a gun.
	streak: number?,
}

-- PickWeapon, client to server (#12): "I want this weapon." Untrusted: the server checks it is a weapon id in the
-- config and rate limits it. The pick holds the next shot for WeaponConfig.SwapSeconds and never refills a magazine.
export type PickWeaponPayload = {
	weaponId: WeaponId,
}

-- InputDevice, client to server (#309): "I play on this." Untrusted, and only for the hit share in the server's log:
-- nothing may read it for damage, hit checks or aim help.
export type InputDevice = "Touch" | "Gamepad" | "Mouse"
export type InputDevicePayload = {
	device: InputDevice,
}

-- Dodge, client to server (#12): "I dodged this way." The client has already moved its own character; the server
-- only decides whether a charge was spent and opens the i-frame window (shared/Weapons/DodgeRules). Untrusted:
-- `direction` must be a finite Vector3 with some sideways length; it is only echoed for the animation.
export type DodgePayload = {
	direction: Vector3,
}

-- Dodged, server to all clients (#12): a dodge the server accepted, for feel's dodge animation (#18).
export type DodgedPayload = {
	combatantId: CombatantId,
	direction: Vector3, -- flat unit vector, the way the dodger moved
	startedAt: number, -- server time the i-frames started
}

-- The round loop's phases (#13).
export type RoundPhase = "Intermission" | "Round" | "Draft" | "MatchEnd"

-- RoundState, server to all clients: the phase changed. Clients count down to `endsAt` themselves. Sent again to
-- each player who joins (#13), so a late joiner gets the current phase, and to everyone with an earlier `endsAt` when
-- only bots are left in a Round (#332).
-- Order per match: Intermission (round 1) -> Round 1 -> Draft (round 1) -> Round 2 -> ... -> MatchEnd (the last
-- round) -> Intermission (round 1) for the next match.
export type RoundStatePayload = {
	phase: RoundPhase,
	round: number, -- 1 for the first round of the match; a Draft carries the round that just ended
	endsAt: number, -- workspace:GetServerTimeNow() when this phase ends; 0 while `waiting`
	-- #13: true in an Intermission still waiting for Config.Match.MinPlayers (no countdown yet).
	waiting: boolean?,
	-- #13: in a Draft, the winner of the round that just ended; in MatchEnd, the match winner. nil: nobody won.
	winner: CombatantId?,
}

-- StormUpdate, server to all clients: the storm's safe circle (the issue fixes these two fields). #7 draws the wall.
export type StormUpdatePayload = {
	centre: Vector3,
	radius: number, -- studs
}

-- LeaderChanged, server to all clients: who the Leader is now (#17 shows the marker). nil: no Leader yet.
export type LeaderChangedPayload = {
	leader: CombatantId?,
}

-- SetReady, client to server (#135): true when the player presses PLAY (join the match), false when they open the
-- main menu (leave it). Exactly this one key; the server refuses anything else and ignores a repeat. The server's
-- answer is the Player attribute `InMatch`.
export type SetReadyPayload = {
	ready: boolean,
}

-- LauncherFired, server to all clients (#84): someone stood on a food launcher's plate. Server times
-- (workspace:GetServerTimeNow()), so every client draws the wind-up, flight and splat in step. The damage is the
-- server's alone, at `landsAt`, to everyone within `radius` of `landing` on the floor plane.
export type LauncherFiredPayload = {
	launcherId: string, -- the launcher's Name in the loaded map (tag `Interactive`, `Kind = "FoodLauncher"`)
	origin: Vector3, -- where the jelly leaves: the top of the launcher
	landing: Vector3, -- the centre of the landing ring, on the floor
	radius: number, -- the ring's radius in studs (Config.FoodLauncher.HitRadius)
	steppedAt: number, -- the plate went down: the wind-up starts and the ring appears
	firesAt: number, -- the jelly leaves the launcher
	landsAt: number, -- the jelly lands and hits everyone in the ring
	readyAt: number, -- the plate works again (also the launcher's `ReadyAt` attribute)
}

-- The Backyard pieces (#101). Server times throughout; `pieceId` is the piece's Name in the loaded map (tag
-- `Interactive`). The server owns every trigger, push and hit; these only draw them (#102).

-- TrampolineBounced, server to all clients: someone stood on a trampoline, so the mat dips until they fly.
export type TrampolineBouncedPayload = {
	pieceId: string,
	combatantId: CombatantId,
	steppedAt: number,
	launchesAt: number,
}

-- SprinklerBurst, server to all clients, Config.Sprinkler.WarnSeconds before each burst.
export type SprinklerBurstPayload = {
	pieceId: string,
	centre: Vector3, -- the ring's middle, on the floor
	radius: number,
	burstsAt: number,
}

-- GnomeFired, server to all clients: someone stood on the gnome turret's plate. It locked onto `direction` and
-- hits everyone in the wedge, out of tall cover, once at `spraysAt`.
export type GnomeFiredPayload = {
	pieceId: string,
	origin: Vector3, -- the wedge's point: the gnome's base
	direction: Vector3, -- flat unit vector, fixed from here on
	range: number,
	degrees: number, -- the wedge's full width
	steppedAt: number,
	spraysAt: number,
	readyAt: number, -- the plate works again (also the gnome's `ReadyAt` attribute)
}

-- Pushed, server to ONE client: a piece pushes that player's body, and their own client does the move.
export type PushedPayload = {
	at: number, -- when it starts
	speed: number, -- studs a second sideways
	apexY: number, -- the height the root peaks at, so a jump never adds to it
	direction: Vector3?, -- flat unit vector; nil: the way the player is moving at `at`, or straight up standing still
	target: Vector3?, -- #244, the toaster: come down on this floor spot instead; the client works out way and speed
	tray: CFrame?, -- with `target`: the tray it throws from, so a body that left it by now stays where it is
}

-- The Kitchen pieces (#244), for their effects and sound (#102, #181). The spinning plate sends nothing.

-- ToasterFired, server to all clients: the toast popped and threw someone at `target`, where a marker warns people.
-- With lag, the player it threw can have left the tray in time after all: then nobody comes down there.
-- Before the pop, the toaster's attributes say it all: `Tray` ("Ready" lit, "Wait" dim, "Off" dark for the round) and
-- `PopsAt` (server time, 0: nobody on it): the coils glow over the Config.Toaster.StandSeconds before it. `PopsFor` is
-- the id of the player who is next (0: nobody). Another one who is due at that same moment can go instead: nearer to
-- the middle, or because this one dodges or has spawn protection.
export type ToasterFiredPayload = {
	pieceId: string,
	combatantId: CombatantId,
	firedAt: number,
	target: Vector3, -- the middle of the landing spot, on the floor
	landsAt: number,
	readyAt: number, -- the tray works again from here, if a spot is free
}

-- FridgeBlast, server to all clients, Config.Fridge.WarnSeconds before each blast. Everyone it freezes gets their
-- character's `FrozenUntil` attribute (server time); it goes away when they thaw, early on a dodge.
export type FridgeBlastPayload = {
	pieceId: string, -- the tagged part is the cold zone
	warnedAt: number, -- the fans and the frost start
	blastsAt: number,
	freezeSeconds: number,
}

-- MapChosen, server to all clients (#98): the map this match plays. Also on workspace as the `MapId`, `MapName`
-- and `MapIcon` attributes.
export type MapChosenPayload = {
	id: string, -- the map Model's name in ServerStorage.Maps, and its name in Workspace while it plays
	name: string, -- what players read, from the map's `DisplayName` attribute
	icon: string?, -- the map's `Icon` attribute (an rbxassetid), when it has one
}

-- MapVoteOpen, server to all clients (#128): the vote for the next map is open, after the awards. Also sent
-- to a player who joins while it is open.
export type MapVoteOpenPayload = {
	choices: { MapChosenPayload }, -- the two maps, sorted by id; counts[i] is the votes for choices[i]
	endsAt: number, -- workspace:GetServerTimeNow() when voting stops (MatchEnd's own end)
	counts: { number },
}

-- MapVote, client to server (#128): "I vote for this map." Only an offered map, only while the vote is open; a new
-- vote replaces the player's last one. Anything else is dropped.
export type MapVotePayload = {
	mapId: string,
}

-- MapVoteTally, server to all clients (#128): the votes so far, each time they change.
export type MapVoteTallyPayload = {
	counts: { number }, -- in the order of MapVoteOpenPayload.choices
}

-- MapVoteResult, server to all clients (#128): the vote closed. The map loads at the start of the Intermission
-- (MapChosen follows when it is a different map from the one that just played).
export type MapVoteResultPayload = {
	id: string, -- the map the next match plays
	byVote: boolean, -- false: a tie or no votes, so the rotation picked
	counts: { number },
}

-- DraftOffers, server to ONE client only: that player's private offers for this draft.
export type DraftOffersPayload = {
	offers: { CardId },
	picks: number, -- how many of the offers this player may pick
	endsAt: number, -- workspace:GetServerTimeNow() when the draft closes (unpicked slots are auto-picked)
}

-- PickCard, client to server: "I pick this card." The server checks the draft is open, the card is one of this
-- player's own offers and they have picks left. Anything else is dropped.
export type PickCardPayload = {
	cardId: CardId,
}

-- CardPicked, server to clients: a player took a card (enemy cards are visible to everyone). The picker hears at
-- once; at the draft's close, everyone who hasn't had it yet (nobody counter-picks inside the 12 s). A joining player
-- gets one per card that is already public, never a pick still hidden in an open draft (that one comes at the
-- close), so each client hears each pick once.
export type CardPickedPayload = {
	playerId: CombatantId,
	cardId: CardId,
}

-- PlayCard, client to server (#105): "I play this card from my hand." `request`: the client's own count of its plays
-- (1, 2, 3...), a whole number. `target`: who a Curse is thrown at (#106); never sent with an Upgrade.
export type PlayCardPayload = {
	cardId: CardId,
	request: number,
	target: CombatantId?,
}

-- CardPlayed, server to all clients (#105): the same shape as CardPicked, so the same card burst plays from it (#138).
export type CardPlayedPayload = CardPickedPayload

-- HandState, server to ONE client (#105): their whole hand each time, so a client never merges. `cards` is sorted and
-- has one entry per copy; the character card comes apart. `answers`: the `request` this replies to; every later
-- request is still on its way, so its card is still in `cards`. nil on a deal, and when the hand is empty because the
-- match ended or the player left it. `refused`: that play was refused, and why (HandService.Reject); the card is
-- still in the hand.
-- While it waits for an answer the client hides the card it played. It must forget every waiting play when a
-- HandState comes without `answers` (a deal), and any single one after about 2 seconds: a request over the rate limit,
-- or from someone with no hand, never gets an answer, and its card would stay hidden.
export type HandStatePayload = {
	cards: { CardId },
	character: CardId?,
	answers: number?,
	refused: string?,
}

-- CurseState, server to all clients (#16): the whole curse state each time, so a client never merges. Sent when
-- the curse list or its target changes (a round starts, a Butter Fingers use is spent, a draft clears it) and to
-- each joining player. `target` is the cursed Leader (nil for nobody). One entry per running curse effect; feel
-- (#23) reads the card's effects (`Cards.get(cardId)`) for its mark, such as Sauce Trail's trail.
export type CurseStatePayload = {
	target: CombatantId?,
	curses: {
		{
			cardId: CardId,
			endsAt: number, -- workspace:GetServerTimeNow() when it ends (its own seconds, or the round's end)
			usesLeft: number?, -- set for curses counted in reloads (Butter Fingers)
		}
	},
}

-- AimedCurse, server to all clients (#106, hands on): the whole Curse state of ONE player each time, so a client never
-- merges. Sent when a Curse lands on them, a slow reload is used, a bot takes their slot, they leave or the round
-- ends, and to a joining player for everyone cursed or immune. Not sent when a Curse just runs out: `endsAt` says it.
-- A knockout doesn't end a Curse and sends nothing: hide it for someone who is out.
export type AimedCursePayload = {
	target: CombatantId,
	cardId: CardId?, -- the Curse running on them; nil: none
	endsAt: number?, -- workspace:GetServerTimeNow() when it ends by itself
	usesLeft: number?, -- Butter Fingers: slow reloads left
	by: CombatantId?, -- who threw it; only in the message of a throw that landed
	replaced: CardId?, -- the running Curse that throw took the place of; likewise
	immune: boolean, -- no more Curses land on them this round
}

-- Decks (#104) ----------------------------------------------------------------------------------------------------

-- One owned card in the save. `level` 1 is the card as written; #107 raises it from duplicates (`dupes`).
export type OwnedCard = { level: number, dupes: number }

-- A saved deck: card ids, one entry per copy, sorted by id. Never holds a character card.
export type Deck = { cards: { CardId } }

-- Why the server refused a deck. The first seven come from DeckRules (#104 part 1), the last two from the SaveDeck
-- handler (part 2). The card to blame is named for UnknownCard, NotOwned, CharacterCard, TooManyCopies and
-- TooManyBrainrot (`cardId` in DeckSaveResultPayload).
--   TooFewCards      under Config.Deck.MinCards
--   OverAuraCap      total Aura over Config.Deck.MaxAura
--   TooManyCopies    more than Config.Deck.MaxCopies of one card
--   TooManyBrainrot  more than Config.Deck.MaxBrainrot Brainrot cards
--   UnknownCard      not in the card catalog
--   NotOwned         not in the player's owned cards
--   CharacterCard    a character card (each character's card is dealt free, never from the deck)
--   BadPayload       the request wasn't { slot, cards } in the right shape
--   NotLoaded        the player's save isn't loaded, so nothing can be saved
export type DeckRefusal =
	"TooFewCards"
	| "OverAuraCap"
	| "TooManyCopies"
	| "TooManyBrainrot"
	| "UnknownCard"
	| "NotOwned"
	| "CharacterCard"
	| "BadPayload"
	| "NotLoaded"

-- SaveDeck, client to server: "save this deck in this slot". `slot` is 1 to Config.Deck.MaxSavedDecks; `cards` is
-- a list of card ids, one entry per copy (order doesn't matter), at most Config.Deck.MaxCards. Anything else in the
-- table is refused as BadPayload.
export type SaveDeckPayload = {
	slot: number,
	cards: { CardId },
}

-- DeckSaveResult, server to ONE client: the answer to each SaveDeck the rate limit let through. On a refusal the
-- saved deck is unchanged.
export type DeckSaveResultPayload = {
	ok: boolean,
	reason: DeckRefusal?,
	cardId: CardId?, -- the card to blame, when one card is
}

-- DeckState, server to ONE client: the player's owned cards and saved decks, sent when their save loads and after
-- each accepted SaveDeck. For the deck builder (#110).
export type DeckStatePayload = {
	ownedCards: { [CardId]: OwnedCard },
	decks: { Deck },
}

-- Packs (#107) ----------------------------------------------------------------------------------------------------

-- Why the server didn't open a pack.
--   NoPacks     the player has no unopened pack
--   BadPayload  the request carried something; OpenPack carries nothing
--   NotLoaded   the player's save isn't loaded, so nothing can be opened
export type PackRefusal = "NoPacks" | "BadPayload" | "NotLoaded"

-- One card from an opened pack, after it was added. `new`: the player didn't own it before. `level`: its level now.
-- `brainCells`: what a duplicate of a card already at Config.Packs.MaxCardLevel turned into (0 otherwise).
export type PackCard = { cardId: CardId, level: number, new: boolean, brainCells: number }

-- OpenPack, client to server: "open one of my packs". It carries nothing (FireServer with no arguments).

-- PackResult, server to ONE client: the answer to each OpenPack the rate limit let through. `cards` in the order the
-- pack holds them (the pity card first in a pity pack). `packs`: unopened packs left, set whenever the save is
-- loaded. On a refusal nothing changed.
export type PackResultPayload = {
	ok: boolean,
	reason: PackRefusal?,
	cards: { PackCard }?,
	packs: number?,
}

-- PackState, server to ONE client: the player's unopened packs, when their save loads and when a match grants packs.
export type PackStatePayload = { packs: number }

-- Match rewards (#21, #107) -------------------------------------------------------------------------------------

-- One player's reward from one match, with their totals after it: what DataService.awardMatch grants. The awards
-- screen (#25) reads it as the `reward` of MatchSummary.
export type MatchReward = {
	xp: number,
	brainCells: number,
	won: boolean,
	levelsGained: number,
	level: number, -- level after the match
	levelXp: number, -- XP into that level
	xpToNext: number, -- XP that level needs for the next one
	brainCellsTotal: number, -- Brain Cells after the match, the streak bonus included
	-- unopened packs granted: for the levels gained (#107), and one with the account's first paid match (#330), so it
	-- can be 1 with levelsGained 0
	packsGained: number,
	-- #314: Brain Cells for knockouts in a row, on top of `brainCells`. The server always sends it, 0 for none; optional
	-- only so the previews and specs that write a reward by hand don't need it.
	streakBonus: number?,
}

-- One player's or bot's counts in a match (#25). The awards screen picks the awards from these.
export type MatchStatLine = {
	id: CombatantId,
	name: string, -- DisplayName for players, the bot's name for bots
	isBot: boolean,
	left: boolean, -- not in the match at its end
	roundWins: number, -- 0 for a leaver: their wins go with them, or to the bot that took the slot
	knockouts: number, -- knockouts they caused
	knockedOut: number, -- times knocked out, any cause
	selfOuts: number, -- of those, by the storm or the kill floor
	cards: number, -- cards picked, auto-picks included; with hands on (#105), cards played
	shots: number, -- shots the server accepted
	hits: number, -- shots that hit someone
	dodges: number, -- dodges the server accepted
}

-- MatchSummary, server to one client (#25): what happened in the match that just ended.
export type MatchSummaryPayload = {
	matchId: string,
	winner: CombatantId?, -- nil when nobody won the match
	rounds: number, -- rounds played
	players: { MatchStatLine }, -- everyone who played a round, bots and leavers included, sorted by id
	reward: MatchReward?, -- this player's own; nil when nothing was paid (or they joined after the match)
	-- workspace:GetServerTimeNow() when the awards end: the map vote opens then, or MatchEnd ends if no vote follows.
	-- The server always sends it, the same for everyone; a client shows no awards without it.
	awardsEndAt: number?,
}

-- Skins (#182) ------------------------------------------------------------------------------------------------------

-- A skin's id: its model's name in ReplicatedStorage.Skins.
export type SkinId = string

-- EquipSkin, client to server: the skin id to wear from the next spawn on. Untrusted: the server checks it is a
-- string of 1 to 64 bytes, then that the player owns it. The answer is the Player attribute `EquippedSkin` (no reply
-- event); the Player attribute `OwnedSkins` lists the ids the player owns, joined by commas.
export type EquipSkinPayload = SkinId

-- Shop (#450) -------------------------------------------------------------------------------------------------------

-- A shop item's id: a key in the item list (src/shared/Shop/ShopItems.luau), for example "PopQuiz".
export type ShopItemId = string

-- Where an item shows. A player has at most one item equipped in each slot.
--   KnockoutEffect  what a knockout by this player looks like
--   WinCrown        on their head on the awards screen when they win the match
--   KnockoutCard    on the "bonked by" card of whoever they knock out
export type ShopSlot = "KnockoutEffect" | "WinCrown" | "KnockoutCard"

-- What the server knows about one item for one player.
--   Unknown   not known yet: Roblox hasn't answered, or a purchase is being confirmed. The server keeps asking and sends
--             a new ShopState. Never show it as "not owned", and don't offer BUY meanwhile.
--   NotOwned  Roblox said they don't have it (also: a free trial, or an item that isn't for sale here)
export type ShopOwnership = "Unknown" | "Owned" | "NotOwned"

-- ShopState, server to ONE client: the whole state each time, so a client never merges.
export type ShopStatePayload = {
	ownership: { [ShopItemId]: ShopOwnership }, -- every item in the list
	-- Only the filled slots. Can hold an item that is still Unknown: what they saved keeps showing until Roblox says
	-- they don't own it, so a slow check never takes anything away.
	equipped: { [ShopSlot]: ShopItemId },
}

-- EquipShopItem, client to server: put an item they own in its slot (`equip` true, replaces what was there) or take it
-- off (`equip` false). Untrusted: exactly these two fields, a known item and, to equip, one the server knows is Owned.
export type EquipShopItemPayload = {
	itemId: ShopItemId,
	equip: boolean,
}

-- Practice Range (#24) ---------------------------------------------------------------------------------------------

-- Why a teleport to or from the Practice Range won't happen: the range place isn't made yet (NotReady), the player
-- pressed PLAY (InMatch), or Roblox's teleport failed after the server's retries (Failed).
export type RangeTeleportRefusal = "NotReady" | "InMatch" | "Failed"

-- RangeTeleportFailed, server to ONE client. OpenPracticeRange and LeavePracticeRange carry nothing.
export type RangeTeleportFailedPayload = { reason: RangeTeleportRefusal }

return nil
