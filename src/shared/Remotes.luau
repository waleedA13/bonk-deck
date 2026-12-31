--!strict
-- Every RemoteEvent in the game, defined in one place. The server creates them; clients wait for them.
-- Each entry says who fires it and what it carries; the payload types are in Types.luau.
-- The server validates everything a client sends: type, size and finiteness of every field, then the game rules.
-- Changes here go through their own PR and are posted in Discord before merging (HANDOFF §2).
-- Spec: tests/unit/shared/Remotes.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"
local IS_SERVER = RunService:IsServer()

local function assertFolder(instance: Instance): Folder
	assert(instance:IsA("Folder"), `Remotes: ReplicatedStorage.{FOLDER_NAME} is a {instance.ClassName}, not a Folder`)
	return instance
end

local folder: Folder
if IS_SERVER then
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing then
		folder = assertFolder(existing)
	else
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
else
	folder = assertFolder(ReplicatedStorage:WaitForChild(FOLDER_NAME))
end

local function remoteEvent(name: string): RemoteEvent
	if IS_SERVER then
		local existing = folder:FindFirstChild(name)
		if existing then
			assert(existing:IsA("RemoteEvent"), `Remotes: {name} is a {existing.ClassName}, not a RemoteEvent`)
			return existing
		end
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(name) :: RemoteEvent
end

return table.freeze({
	-- Combat (#4) ------------------------------------------------------------------------------------------------

	-- Client to server: (Types.FirePayload). "I fired": shot id, origin, direction, aimed point, time. The server rate limits it,
	-- checks every field is the right type and finite, then fire rate, ammo and the origin against its own
	-- buffered position before it records the shot. Hits never come from the client: the server simulates every
	-- accepted shot itself (server/Combat). `shotId` and `firedAt` are the client's own claims and untrusted (see
	-- Types.FirePayload).
	Fire = remoteEvent("Fire"),

	-- Server to all clients: (Types.ShotFiredPayload). The server accepted a shot, so every client can draw it
	-- (the shooter's own client already drew it and skips its own). Clients never fire it.
	ShotFired = remoteEvent("ShotFired"),

	-- Server to all clients: (Types.HitLandedPayload). A shot the server accepted hit someone, so play the hit
	-- feedback. Clients never fire it.
	HitLanded = remoteEvent("HitLanded"),

	-- Server to all clients: (Types.KnockoutPayload). Someone is out of the round: victim, attacker (nil for the
	-- storm or kill floor) and weaponId. Clients never fire it.
	Knockout = remoteEvent("Knockout"),

	-- Client to server: (Types.PickWeaponPayload). "Swap to this weapon" (#12, #177). The server rate limits it, checks
	-- the id is in the weapon config and is one the player holds (the starter pistol, their weapon card's weapon, or
	-- any in the Practice Range; anything else is refused with `NotHeld`), then shows that weapon's own magazine
	-- (`Weapon`, `Ammo` attributes). A swap never refills a magazine and holds the next shot for a moment.
	PickWeapon = remoteEvent("PickWeapon"),

	-- Client to server: nothing. "Reload my gun" (#351: R, gamepad X). The server rate limits it
	-- (CombatConfig.MaxReloadsPerSecond), refuses anything sent with it and looks up the held weapon itself. It starts a
	-- reload only for a player who is alive, with shots missing and no reload running. The answer is the Player attribute
	-- `ReloadEndsAt`; a refusal sends nothing back.
	Reload = remoteEvent("Reload"),
	-- Client to server: (Types.InputDevicePayload). "I play on touch, a gamepad or a mouse" (#309), before the first shot
	-- and before a shot after it changed. Only for the hit share per device in the server's log: it is the client's own
	-- word, so nothing may use it for damage, hit checks or aim help. The server rate limits it
	-- (CombatConfig.MaxDevicesPerSecond) and parses it strictly (exactly { device }, one of the three). No reply.
	InputDevice = remoteEvent("InputDevice"),

	-- Client to server: (Types.DodgePayload). "I dodged" (#12). The server rate limits it, checks the payload and
	-- that the player is alive, then spends a charge (`DodgeCharges`, `DodgeRechargeAt` attributes) and opens the
	-- i-frame window. The client moves its own character; the server never trusts that for anything.
	Dodge = remoteEvent("Dodge"),

	-- Server to all clients: (Types.DodgedPayload). A dodge the server accepted, for the dodge animation (#18).
	-- Clients never fire it.
	Dodged = remoteEvent("Dodged"),

	-- Rounds (#13) -----------------------------------------------------------------------------------------------

	-- Server to all clients: (Types.RoundStatePayload). The phase changed (intermission, round, draft, match end),
	-- with the round number and the server time it ends. Clients never fire it.
	RoundState = remoteEvent("RoundState"),

	-- Server to all clients: (Types.StormUpdatePayload). The storm's safe circle: centre and radius. Clients never
	-- fire it.
	StormUpdate = remoteEvent("StormUpdate"),

	-- Server to all clients: (Types.LeaderChangedPayload). Who the Leader is now, nil for nobody. Clients never
	-- fire it.
	LeaderChanged = remoteEvent("LeaderChanged"),

	-- Client to server: (Types.SetReadyPayload). "I pressed PLAY" ({ ready = true }) or "I opened the main menu"
	-- ({ ready = false }) (#135). A player who joins is not in the match until PLAY: no spawn, no draft offers, not
	-- counted for the Intermission, bots or rewards. The server rate limits it (MatchEntry.RequestsPerSecond),
	-- parses it strictly (exactly { ready = boolean }) and ignores a repeat. PLAY joins like a late joiner (now in
	-- the Intermission, else from the next round); the menu leaves like a leaver (out for the round, a bot may take
	-- the slot, the character is removed). The server's answer is the Player attribute `InMatch`. No reply event.
	SetReady = remoteEvent("SetReady"),

	-- Match end (#25) --------------------------------------------------------------------------------------------

	-- Server to ONE client: (Types.MatchSummaryPayload). Everyone's counts for the match that just ended and this
	-- player's own reward, for the awards screen. Sent once per match to every player in the server, in the menu too,
	-- right after MatchEnd's RoundState; and, with no reward, to a player who joins during MatchEnd. Clients never
	-- fire it.
	MatchSummary = remoteEvent("MatchSummary"),

	-- Maps (#98) -------------------------------------------------------------------------------------------------

	-- Server to all clients: (Types.MapChosenPayload). The map now playing, sent when the server loads a different
	-- map (at the start of a match's Intermission; a place with one map loads it once) and to each joining player, so
	-- the menu and loading screen can name it. The workspace attributes `MapId`, `MapName` and `MapIcon` always hold
	-- the same. The server alone picks the map (a rotation). Clients never fire it.
	MapChosen = remoteEvent("MapChosen"),

	-- Server to all clients: (Types.MapVoteOpenPayload). The vote for the next map opens when the awards end
	-- (#128; #129 draws it): two maps, when voting stops and the votes so far. Also sent to a player who joins while
	-- it is open. Clients never fire it.
	MapVoteOpen = remoteEvent("MapVoteOpen"),

	-- Client to server: (Types.MapVotePayload). "I vote for this map." The server rate limits it
	-- (Config.MapVote.RequestsPerSecond), parses it strictly (exactly { mapId }, a short string), then takes it only
	-- while the vote is open and only for one of the two maps on offer. One live vote per player: a new one replaces
	-- it. Bots don't vote. A refusal sends nothing back.
	MapVote = remoteEvent("MapVote"),

	-- Server to all clients: (Types.MapVoteTallyPayload). The votes so far, each time they change. Clients never
	-- fire it.
	MapVoteTally = remoteEvent("MapVoteTally"),

	-- Server to all clients: (Types.MapVoteResultPayload). The vote closed: the map the next match plays and whether
	-- the votes picked it (a tie or no votes: the rotation). MapChosen follows when that map loads. Clients never
	-- fire it.
	MapVoteResult = remoteEvent("MapVoteResult"),

	-- Food launchers (#84) ---------------------------------------------------------------------------------------

	-- Server to all clients: (Types.LauncherFiredPayload). Someone stood on a food launcher's plate: which launcher,
	-- where the jelly leaves and lands, the ring's radius, and the server times of the wind-up, launch, landing and
	-- the plate's next ready time, so feel draws the wind-up, the ring, the arc and the splat. There is no client to
	-- server launcher remote: the server finds who stands on a plate from positions it already has. Each launcher's
	-- `ReadyAt` attribute (server time; 0 outside a round) carries the ready state between events. Clients never
	-- fire it.
	LauncherFired = remoteEvent("LauncherFired"),

	-- Backyard pieces (#101) -------------------------------------------------------------------------------------
	-- No client to server remote: the server triggers every piece from positions it already has. Clients never fire
	-- any of these.

	-- Server to all clients: (Types.TrampolineBouncedPayload). A trampoline's mat dips under someone, then throws them.
	TrampolineBounced = remoteEvent("TrampolineBounced"),

	-- Server to all clients: (Types.SprinklerBurstPayload). The sprinkler's warning: its ring and when it bursts.
	SprinklerBurst = remoteEvent("SprinklerBurst"),

	-- Server to all clients: (Types.GnomeFiredPayload). The gnome turret locked on: its wedge and when it sprays.
	GnomeFired = remoteEvent("GnomeFired"),

	-- Server to ONE client: (Types.PushedPayload). A piece pushes that player. Server Authority is off, so their own
	-- client moves the body; nothing the server judges depends on it doing so.
	Pushed = remoteEvent("Pushed"),

	-- Server to all clients: (Types.ToasterFiredPayload). The Kitchen's toaster threw someone: who, where to and when.
	ToasterFired = remoteEvent("ToasterFired"),

	-- Server to all clients: (Types.FridgeBlastPayload). The fridge's warning: when it freezes everyone in the cold.
	FridgeBlast = remoteEvent("FridgeBlast"),

	-- Draft (#16) ------------------------------------------------------------------------------------------------

	-- Server to ONE client: (Types.DraftOffersPayload). That player's private offers, how many they may pick and
	-- when the draft closes. Never fired to all clients: offers are private. Clients never fire it.
	DraftOffers = remoteEvent("DraftOffers"),

	-- Client to server: (Types.PickCardPayload). "I pick this card." The server rate limits it and checks the
	-- card id is a string, the draft is open, the card is one of this player's own offers and they have picks
	-- left. Not in the issue's list: added so the draft screen has an event to send (#2).
	PickCard = remoteEvent("PickCard"),

	-- Server to clients: (Types.CardPickedPayload). A player took a card, so clients can show it over them (enemy
	-- cards are visible). The picker hears at once; at the draft's close, everyone who hasn't had it yet, so nobody
	-- counter-picks inside the 12 s. A joining player gets one per card that is already public, never a pick still
	-- hidden in an open draft (that one comes at the close). Each client hears each pick once. Clients never fire it.
	CardPicked = remoteEvent("CardPicked"),

	-- Server to all clients: (Types.CurseStatePayload). The cursed Leader and their running curses, sent whole when
	-- they change (round start, a Butter Fingers use spent, cleared) and to each joining player. Feel (#23) draws
	-- Sauce Trail's trail and the slow-reload icon from it. No client names a target. Clients never fire it.
	CurseState = remoteEvent("CurseState"),

	-- Decks (#104) -----------------------------------------------------------------------------------------------

	-- Client to server: (Types.SaveDeckPayload). "Save this deck in this slot." The server rate limits it
	-- (Config.Deck.SaveRequestsPerSecond), parses it strictly (exactly { slot, cards }, a whole slot in range, at
	-- most Config.Deck.MaxCards short string ids), then checks the deck with DeckRules against the player's own
	-- owned cards before it replaces the saved one. Every request under the limit gets a DeckSaveResult.
	SaveDeck = remoteEvent("SaveDeck"),

	-- Server to ONE client: (Types.DeckSaveResultPayload). The answer to that player's SaveDeck: ok, or the refusal
	-- reason and the card to blame. Clients never fire it.
	DeckSaveResult = remoteEvent("DeckSaveResult"),

	-- Server to ONE client: (Types.DeckStatePayload). That player's owned cards and saved decks, when their save
	-- loads and after each accepted SaveDeck, for the deck builder (#110). Clients never fire it.
	DeckState = remoteEvent("DeckState"),

	-- Packs (#107) -----------------------------------------------------------------------------------------------

	-- Client to server: nothing. "Open one of my packs." The server rate limits it (Config.Packs.OpenRequestsPerSecond),
	-- refuses anything sent with it, checks the save is loaded and has an unopened pack, rolls the pack with its own
	-- Random (PackRoller), adds the cards, saves, then answers with PackResult. Packs are earned only, never sold.
	OpenPack = remoteEvent("OpenPack"),

	-- Server to ONE client: (Types.PackResultPayload). The answer to that player's OpenPack: the cards and their new
	-- levels, or the refusal, and the packs left. Clients never fire it.
	PackResult = remoteEvent("PackResult"),

	-- Server to ONE client: (Types.PackStatePayload). That player's unopened packs, when their save loads and when a
	-- match grants packs. Clients never fire it.
	PackState = remoteEvent("PackState"),

	-- Skins (#182) -----------------------------------------------------------------------------------------------

	-- Client to server: (Types.EquipSkinPayload). "I want to wear this skin" (the skin picker, #30, and the main
	-- menu's Characters page). The server rate limits it (4 a second), checks it is a short string, then that the
	-- player owns that skin (the Player attribute `OwnedSkins`) and that their save is loaded. It saves the pick and
	-- sets the Player attribute `EquippedSkin`; the player spawns in it from their next spawn on, never mid-round. A
	-- refused pick changes nothing and gets no reply, so the picker snaps back to `EquippedSkin`.
	EquipSkin = remoteEvent("EquipSkin"),

	-- Shop (#450) ------------------------------------------------------------------------------------------------

	-- Server to ONE client: (Types.ShopStatePayload). Which shop items that player owns ("Unknown" while Roblox hasn't
	-- answered) and which are equipped. Sent when their save has loaded, and from then on each time an item's state
	-- changes and as the answer to every EquipShopItem under the rate limit. Before the first one, nothing is known: the
	-- page waits.
	-- After a purchase prompt: bought sends "Unknown" at once, then the result once Roblox confirms it. Cancelled sends
	-- nothing, unless Roblox says they own it already. So on PromptGamePassPurchaseFinished with true the page takes BUY
	-- away itself and goes by the next ShopState; with false it leaves everything as it was.
	-- What the others see comes from Player attributes instead (Shop.ShopItems.equippedBy). Clients never fire it.
	ShopState = remoteEvent("ShopState"),

	-- Client to server: (Types.EquipShopItemPayload). "Equip this item" or "take it off". The server rate limits it (4 a
	-- second), parses it strictly (exactly { itemId, equip }), then checks the item is in the list, that the save is
	-- loaded and, to equip, that the player owns it by its own check with Roblox. It saves the pick, sets the slot's
	-- Player attribute and answers with ShopState, a refusal too, so the page always shows what the server holds. No
	-- answer to a request over the limit or before the save has loaded: the page keeps showing the last ShopState.
	-- Buying has no remote: the page opens Roblox's own prompt, and the server confirms the purchase with Roblox.
	EquipShopItem = remoteEvent("EquipShopItem"),

	-- Practice Range (#24) --------------------------------------------------------------------------------------

	-- Client to server: nothing. "Take me to the Practice Range" (the main menu's Practice Range card,
	-- Range.RangeEntry.open). The server allows two a second, refuses anything sent with it, ignores it while a
	-- teleport is on its way, and refuses it while the range place isn't made (NotReady) or the player pressed PLAY
	-- (InMatch: in the match or waiting for a seat). Then it teleports the player alone to a new reserved range
	-- server. Only the main place listens.
	OpenPracticeRange = remoteEvent("OpenPracticeRange"),

	-- Client to server: nothing. "Take me back to the main menu" (the range's exit pad, Range.RangeEntry.leave). The
	-- same checks, then a teleport to the experience's start place. Only the range place listens.
	LeavePracticeRange = remoteEvent("LeavePracticeRange"),

	-- Server to ONE client: (Types.RangeTeleportFailedPayload). The teleport that player asked for won't happen:
	-- refused (NotReady, InMatch) or failed after the server's retries (Failed). The main menu opens again (unless
	-- the player is in a match by then); in the range the player stays and can use the exit again. Spam, bad payloads
	-- and repeats while a teleport is on its way get no answer. Clients never fire it.
	RangeTeleportFailed = remoteEvent("RangeTeleportFailed"),

	-- Hands (#105) -----------------------------------------------------------------------------------------------

	-- Client to server: (Types.PlayCardPayload). "I play this card from my hand." The server drops it while
	-- Config.Hands.Enabled is false, rate limits it (Config.Hands.PlayRequestsPerSecond), parses it strictly (exactly
	-- { cardId, request }, and `target` for a Curse), then checks that a round is running, the player is alive in it,
	-- the card is in their hand and it would add something. A Curse's target (#106) must be someone else alive in the
	-- round, not immune, in range and in sight.
	PlayCard = remoteEvent("PlayCard"),

	-- Server to ONE client: (Types.HandStatePayload). That player's whole hand after a deal, a play and a refused
	-- play, and an empty one when the match ends or they leave it. Deals come as round 1 starts and as each phase
	-- between rounds starts; for someone who joins or comes back mid-match, as their next round starts. Never fired to
	-- all clients: hands are private. Clients never fire it.
	HandState = remoteEvent("HandState"),

	-- Server to all clients: (Types.CardPlayedPayload). A player played a card, so clients can show it over them.
	-- It lasts until the round ends. Sent again under a bot's id when it takes the player's slot, and to a player who
	-- joins the server for each card already played this round. Clients never fire it.
	CardPlayed = remoteEvent("CardPlayed"),

	-- Server to all clients: (Types.AimedCursePayload). The Curse running on one player and whether they are immune
	-- (#106), after each change, and to a player who joins the server for everyone cursed or immune. Clients never
	-- fire it.
	AimedCurse = remoteEvent("AimedCurse"),
})
