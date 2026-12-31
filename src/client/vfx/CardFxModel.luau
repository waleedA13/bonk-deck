--!strict
-- The card effects' rules (#138), pure: who holds which card (from the server's CardPicked, or CardPlayed with hands on:
-- the same { playerId, cardId } shape), when a pick or a card from the hand is played, a held card's sounds, a hit far enough for a card, and jumps
-- and landings read from motion. Nothing here changes gameplay: the server already applied the card.
-- Spec: tests/unit/client/vfx/CardFxModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Cards = require(ReplicatedStorage.Shared.Cards)
local PlayerAnimations = require(script.Parent.Parent.Animation.PlayerAnimations)

local CardFxModel = {}

local REVEAL = 1 -- s after a draft's close in which everyone's picks arrive

export type State = { held: { [number]: { [string]: boolean } } }

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function CardFxModel.new(): State
	return { held = {} }
end

-- A card took effect for a player. True when its play should run (a real card, a sane payload). An Upgrade
-- makes the player its holder for the match; a Curse lands on the Leader (CurseFx draws it), so nobody holds it here.
function CardFxModel.onPlayed(state: State, payload: any): boolean
	if typeof(payload) ~= "table" or not finite(payload.playerId) or typeof(payload.cardId) ~= "string" then
		return false
	end
	local card = Cards.get(payload.cardId)
	if card == nil then
		return false
	end
	if card.type ~= "Curse" then
		local held = state.held[payload.playerId] or {}
		held[payload.cardId] = true
		state.held[payload.playerId] = held
	end
	return true
end

function CardFxModel.holds(state: State, playerId: number?, cardId: string): boolean
	local held = if playerId then state.held[playerId] else nil
	return held ~= nil and held[cardId] == true
end

function CardFxModel.remove(state: State, playerId: number)
	state.held[playerId] = nil
end

function CardFxModel.clear(state: State)
	table.clear(state.held)
end

-- Picks wait for the body their player spawns with after the draft closes (Waleed, 21 Dec), so the respawn never cuts
-- them off. They wait on the card pose's own gate (PlayerAnimations.cardDue), one a player, so it starts with the first.
export type Waiting = {
	draft: PlayerAnimations.CardGate, -- the phases so far, with nobody's pick
	picks: { [number]: { gate: PlayerAnimations.CardGate, cards: { string } } },
	seen: { [number]: boolean }, -- who had a body here
}

-- `phase` is the RoundPhase already running.
function CardFxModel.newWaiting(phase: string?): Waiting
	return { draft = PlayerAnimations.newCardGate(phase), picks = {}, seen = {} }
end

function CardFxModel.body(w: Waiting, id: number)
	w.seen[id] = true
end

-- Whether a card heard for `id` is not a pick but a leaver's, sent again under the bot (its id is negative) that takes
-- their slot: the server hands the cards over before that bot's first body (BotTakeover). A knocked-out leaver's bot has
-- none until the next round, so what comes with the draft's close is its own pick.
-- shortcut: a takeover right after a close plays the leaver's cards again; CardPicked would have to say it is one
function CardFxModel.inherits(w: Waiting, id: number, now: number): boolean
	local closedAt = w.draft.closedAt
	return id < 0 and not w.seen[id] and not (closedAt ~= nil and now - closedAt < REVEAL)
end

-- RoundPhase changed at clock time `now`.
function CardFxModel.phase(w: Waiting, phase: string?, now: number)
	PlayerAnimations.cardPhase(w.draft, phase, now)
	for playerId, pick in w.picks do
		PlayerAnimations.cardPhase(pick.gate, phase, now)
		if not pick.gate.picked then
			w.picks[playerId] = nil
		end
	end
end

-- A pick was heard: kept only from a draft seen opening or just after its close, so never a joining player's cards.
function CardFxModel.hold(w: Waiting, playerId: number, cardId: string, now: number)
	local pick = w.picks[playerId] or { gate = table.clone(w.draft), cards = {} }
	PlayerAnimations.cardPick(pick.gate, now)
	if pick.gate.picked then
		table.insert(pick.cards, cardId)
		w.picks[playerId] = pick
	end
end

-- The cards to play now on the body that spawned at `spawnedAt` (nil: none), in the order picked: last place has two.
-- Each comes out once.
function CardFxModel.due(w: Waiting, playerId: number, spawnedAt: number?, now: number): { string }
	local pick = w.picks[playerId]
	if pick == nil or not PlayerAnimations.cardDue(pick.gate, spawnedAt, now) then
		return {}
	end
	w.picks[playerId] = nil
	return pick.cards
end

-- A card from the hand (#109) has worked by the time it is heard of, so it plays at once, and the next one of that player
-- once it has hit. One that would come long after it worked isn't played at all: nil.
CardFxModel.TURN = 0.8 -- s, ViewmodelCard's activate and the slowest hit
CardFxModel.LATE = 2 -- s
function CardFxModel.turn(freeAt: number?, now: number): number?
	local at = math.max(freeAt or now, now)
	return if at - now <= CardFxModel.LATE then at else nil
end

-- Seconds until the look of a card that isn't played lands: once the cards in line have hit, or the last of those would
-- count as the newer one and stay on. Less than a card played right after them needs to land. 0 with nobody in line.
CardFxModel.BEHIND = 0.25
function CardFxModel.behind(freeAt: number?, now: number): number
	return if freeAt and freeAt > now then freeAt - now + CardFxModel.BEHIND else 0
end

-- A held card's sound (#181) and the moment of its holder's it belongs to. "hit": they hit someone, "hurt": they are hit,
-- "play": what the card does as it is played (CardFx, over the CardPlay every card shares).
CardFxModel.SOUNDS = table.freeze({
	play = {
		Zoomies = "ZoomiesPlay",
		RocketNoodles = "RocketNoodlesPlay",
		SpamClicker = "SpamClickerPlay",
		BananaDrop = "BananaDropPlay",
		BubbleWrapArmor = "BubbleWrapArmorPlay",
		ButterFingers = "ButterFingersPlay",
		SauceTrail = "SauceTrailPlay",
		FastHands = "FastHandsPlay",
		MewingStreak = "MewingStreakPlay",
		VampireFangs = "VampireFangsPlay",
		MoonShoes = "MoonShoesPlay",
		TripleJump = "TripleJumpPlay",
		ThiccSkin = "ThiccSkinPlay",
		ExtraCrispy = "ExtraCrispyPlay",
		BiggerMag = "BiggerMagPlay",
		PaperPlateArmor = "PaperPlateArmorPlay",
		MelonHead = "MelonHeadPlay",
		ChickenBlaster = "ChickenBlasterPlay",
		NoodleSniper = "NoodleSniperPlay",
		FingerGuns = "FingerGunsPlay",
		HotSpring = "HotSpringPlay",
		GravityIsOptional = "GravityIsOptionalPlay",
		MainCharacterEnergy = "MainCharacterEnergyPlay",
		SnackBreak = "SnackBreakPlay",
		BouncyBullets = "BouncyBulletsPlay",
		UnderdogArc = "UnderdogArcPlay",
	},
	jump = { MoonShoes = "MoonShoesJump" },
	land = { MoonShoes = "MoonShoesLand" },
	airJump = { TripleJump = "TripleJumpAir" },
	hit = { VampireFangs = "VampireFangsHeal", ExtraCrispy = "ExtraCrispyHit" },
	hurt = { ThiccSkin = "ThiccSkinHurt" },
	reload = { BiggerMag = "BiggerMagReload" },
	heal = { SnackBreak = "SnackBreakHeal" },
	bounce = { BouncyBullets = "BulletBounce" },
	glideOpen = { GravityIsOptional = "GlideOpen" },
	glideClose = { GravityIsOptional = "GlideClose" },
} :: { [string]: { [string]: string } })

function CardFxModel.sounds(state: State, playerId: number, moment: string): { string }
	local names: { string } = {}
	for cardId, name in CardFxModel.SOUNDS[moment] do
		if CardFxModel.holds(state, playerId, cardId) then
			table.insert(names, name)
		end
	end
	return names
end

-- Whether a HitLanded is a hit from beyond `cardId`'s distance (Rocket Noodles, #310). The server measures from its
-- muzzle, but sends the chest behind it. Map pieces send shotId 0, and no card adds to those.
local MUZZLE_FORWARD = 2 -- studs, the server's CombatConfig.MuzzleForward
function CardFxModel.farHit(hit: { shotId: number, position: Vector3, from: Vector3? }, cardId: string): boolean
	local card, from = Cards.get(cardId), hit.from
	if card == nil or from == nil or hit.shotId == 0 then
		return false
	end
	local distance = (hit.position - from).Magnitude - MUZZLE_FORWARD
	for _, effect in card.effects do
		if effect.kind == "farDamage" and distance > (effect :: CardTypes.FarDamageEffect).beyond then
			return true
		end
	end
	return false
end

-- Jumps, air jumps and landings from a character's vertical speed and whether it stands on something: other
-- players' Humanoid states don't replicate, and Triple Jump's air jump sends no event, so every client reads motion.
CardFxModel.JUMP_RISE = 15 -- studs/s gained in one step: a jump (gravity alone only ever lowers the speed)
CardFxModel.LAND_FALL = -12 -- studs/s or faster downward just before touching down: a landing worth showing
CardFxModel.LAND_AIR = 0.25 -- s airborne at least, so stairs and kerbs don't count

export type Motion = { vy: number, grounded: boolean, air: number, gliding: boolean }
export type MotionEvent = "jump" | "airJump" | "land"

function CardFxModel.newMotion(): Motion
	return { vy = 0, grounded = true, air = 0, gliding = false }
end

-- Gravity Is Optional starts or stops slowing a fall: nil while nothing changed.
function CardFxModel.glide(m: Motion, gliding: boolean): string?
	if gliding == m.gliding then
		return nil
	end
	m.gliding = gliding
	return if gliding then "glideOpen" else "glideClose"
end

function CardFxModel.motion(m: Motion, vy: number, grounded: boolean, dt: number): MotionEvent?
	if not finite(vy) or not finite(dt) then
		return nil
	end
	local event: MotionEvent? = nil
	if grounded and not m.grounded then -- touching down also stops the fall: never a jump
		if m.air >= CardFxModel.LAND_AIR and m.vy <= CardFxModel.LAND_FALL then
			event = "land"
		end
	elseif vy > 0 and vy - m.vy >= CardFxModel.JUMP_RISE then
		event = if m.grounded or m.air < 0.1 then "jump" else "airJump"
	end
	m.air = if grounded then 0 else m.air + dt
	m.vy, m.grounded = vy, grounded
	return event
end

return CardFxModel
