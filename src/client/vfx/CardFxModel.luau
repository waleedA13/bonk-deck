--!strict
-- Card play and active effects' rules (#138), pure. Who holds which card (from the server's CardPicked today, its
-- week 2 play event later: same { playerId, cardId } shape), the burst tint, and which card
-- effects a hit or a run sets off. Nothing here changes gameplay: the server already applied the card.
-- Spec: tests/unit/client/vfx/CardFxModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local PlayerAnimations = require(script.Parent.Parent.Animation.PlayerAnimations)

local CardFxModel = {}

-- Cards whose "while active" look lives here. The rest already have one: Butter Fingers and Sauce Trail (CurseFx),
-- Bubble Wrap Armor (ShieldPopFx), Mewing Streak (StreakGlowFx), Banana Drop (the server's peel), Fast Hands (Viewmodel).
CardFxModel.ACTIVE = table.freeze({
	Zoomies = true,
	MoonShoes = true,
	TripleJump = true,
	VampireFangs = true,
	ExtraCrispy = true,
	RocketNoodles = true,
	SpamClicker = true,
	BiggerMag = true,
	ThiccSkin = true,
} :: { [string]: boolean })

-- Zoomies' speed lines: on at ZOOM_ON of the player's own walk speed, off below ZOOM_OFF, so they never flicker.
CardFxModel.ZOOM_ON = 0.9
CardFxModel.ZOOM_OFF = 0.6

local TIER: { [string]: string } = {
	Mid = "Common",
	Based = "Rare",
	Goated = "Epic",
	AuraFarmer = "Legendary",
	Brainrot = "Mythic",
}

export type State = { held: { [number]: { [string]: boolean } } }
export type HitFx = { fangs: boolean, crispy: boolean, thicc: boolean }

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function CardFxModel.new(): State
	return { held = {} }
end

-- A card took effect for a player. True when its play burst should run (a real card, a sane payload). An Upgrade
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
-- them off. They wait on the card pose's own gate (PlayerAnimations.cardDue), one a player, so both start together.
export type Waiting = {
	draft: PlayerAnimations.CardGate, -- the phases so far, with nobody's pick
	picks: { [number]: { gate: PlayerAnimations.CardGate, cards: { string } } },
}

-- `phase` is the RoundPhase already running.
function CardFxModel.newWaiting(phase: string?): Waiting
	return { draft = PlayerAnimations.newCardGate(phase), picks = {} }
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

-- The UiStyle tier of a card rarity (Mid..Brainrot); unknown falls back to Common.
function CardFxModel.tier(rarity: string): string
	return TIER[rarity] or "Common"
end

-- The burst body colour: the card's rarity colour (never a reserved HUD, danger or curse colour).
function CardFxModel.tint(rarity: string): Color3
	return UiStyle.rarity(CardFxModel.tier(rarity)).color
end

function CardFxModel.onHit(state: State, payload: { attacker: number, victim: number }): HitFx
	return {
		fangs = CardFxModel.holds(state, payload.attacker, "VampireFangs"),
		crispy = CardFxModel.holds(state, payload.attacker, "ExtraCrispy"),
		thicc = CardFxModel.holds(state, payload.victim, "ThiccSkin"),
	}
end

-- A held card's sound (#181) and the moment of its holder's it belongs to. "hit": they hit someone, "hurt": they are hit.
CardFxModel.SOUNDS = table.freeze({
	jump = { MoonShoes = "MoonShoesJump" },
	land = { MoonShoes = "MoonShoesLand" },
	airJump = { TripleJump = "TripleJumpAir" },
	hit = { VampireFangs = "VampireFangsHeal", ExtraCrispy = "ExtraCrispyHit" },
	hurt = { ThiccSkin = "ThiccSkinHurt" },
	reload = { BiggerMag = "BiggerMagReload" },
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

-- Whether Zoomies' speed lines show: running near full speed on the ground. `wasOn` gives the gap between the on
-- and off lines.
function CardFxModel.zooming(wasOn: boolean, speed: number, walkSpeed: number, grounded: boolean): boolean
	if not grounded or not finite(speed) or not finite(walkSpeed) or walkSpeed <= 0 then
		return false
	end
	local share = speed / walkSpeed
	return share >= (if wasOn then CardFxModel.ZOOM_OFF else CardFxModel.ZOOM_ON)
end

-- Jumps, air jumps and landings from a character's vertical speed and whether it stands on something: other
-- players' Humanoid states don't replicate, and Triple Jump's air jump sends no event, so every client reads motion.
CardFxModel.JUMP_RISE = 15 -- studs/s gained in one step: a jump (gravity alone only ever lowers the speed)
CardFxModel.LAND_FALL = -12 -- studs/s or faster downward just before touching down: a landing worth showing
CardFxModel.LAND_AIR = 0.25 -- s airborne at least, so stairs and kerbs don't count

export type Motion = { vy: number, grounded: boolean, air: number }
export type MotionEvent = "jump" | "airJump" | "land"

function CardFxModel.newMotion(): Motion
	return { vy = 0, grounded = true, air = 0 }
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

-- Playback pace. The timing data counts frames; playing them at 24 a second, each one held (no tweening between),
-- is what makes a 16-frame effect last two thirds of a second and read as drawn animation instead of a flash.
CardFxModel.FPS = 24

-- Cards that change the weapon: their play moment sends its charge into the gun. Every other card's goes to the wrist.
CardFxModel.GUN_CARDS = table.freeze({
	VampireFangs = true,
	ExtraCrispy = true,
	RocketNoodles = true,
	SpamClicker = true,
	BiggerMag = true,
	FastHands = true,
} :: { [string]: boolean })

-- The timing file's easings, 0..1 to 0..1.
function CardFxModel.ease(kind: string, t: number): number
	t = math.clamp(t, 0, 1)
	if kind == "quad_in" then
		return t * t
	elseif kind == "quad_out" then
		return 1 - (1 - t) * (1 - t)
	elseif kind == "sine_in_out" then
		return 0.5 - 0.5 * math.cos(math.pi * t)
	elseif kind == "back_out" then
		return 1 + 2.70158 * (t - 1) ^ 3 + 1.70158 * (t - 1) ^ 2
	end
	return t
end

-- One CardFxTiming layer at `frame` of its clock. Sizes and offsets stay in the file's unit (viewport or avatar
-- heights). `u` is the eased share of its life, `t` the plain one. Nil while the layer is hidden: frames are inclusive.
export type Sprite = {
	w: number,
	h: number,
	x: number,
	y: number,
	angle: number,
	alpha: number,
	u: number,
	t: number,
}

function CardFxModel.sprite(layer: any, frame: number, out: Sprite?): Sprite?
	if not finite(frame) or frame < layer.f0 or frame >= layer.f1 + 1 then
		return nil
	end
	local t = if layer.f1 > layer.f0 then math.min((frame - layer.f0) / (layer.f1 - layer.f0), 1) else 0
	local u = CardFxModel.ease(layer.ease, t)
	local s: Sprite = out or ({} :: any)
	s.w = layer.s0[1] + (layer.s1[1] - layer.s0[1]) * u
	s.h = layer.s0[2] + (layer.s1[2] - layer.s0[2]) * u
	s.x = layer.p0[1] + (layer.p1[1] - layer.p0[1]) * u
	s.y = layer.p0[2] + (layer.p1[2] - layer.p0[2]) * u
	if layer.arc then -- thrown bits: a hop over the straight line
		s.y -= layer.arc * 4 * t * (1 - t)
	end
	s.angle = layer.r0 + (layer.r1 - layer.r0) * u
	s.alpha = layer.o0 + (layer.o1 - layer.o0) * u
	s.u, s.t = u, t
	return s
end

-- Which of a 2 x 2 flipbook's cells (0..3) shows `tick` frames into a layer whose cells last `ticks` frames each;
-- the last cell holds.
function CardFxModel.cell(ticks: { number }, tick: number): number
	local passed = 0
	for i, n in ticks do
		passed += n
		if tick < passed then
			return i - 1
		end
	end
	return #ticks - 1
end

-- A layer drawn between two anchors a and b (px): the path is a quadratic curve whose control point is the middle
-- pushed by `bend` (in `unit` px). "travel" layers ride it (`progress`), "stretch" layers lie along the part of it
-- that `span` covers. Returns the centre, the path's angle there (degrees, clockwise) and, for a stretch, its length.
function CardFxModel.line(
	layer: any,
	u: number,
	ax: number,
	ay: number,
	bx: number,
	by: number,
	unit: number
): (number, number, number, number?)
	local bend = layer.bend or { 0, 0 }
	local cx, cy = (ax + bx) / 2 + bend[1] * unit, (ay + by) / 2 + bend[2] * unit
	local function at(k: number): (number, number)
		local i = 1 - k
		return i * i * ax + 2 * i * k * cx + k * k * bx, i * i * ay + 2 * i * k * cy + k * k * by
	end
	if layer.line == "stretch" then
		local span = layer.span
		local x0, y0 = at(span[1] + (span[3] - span[1]) * u)
		local x1, y1 = at(span[2] + (span[4] - span[2]) * u)
		local length = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
		if layer.maxLength then
			length = math.min(length, layer.maxLength * unit)
		end
		return (x0 + x1) / 2, (y0 + y1) / 2, math.deg(math.atan2(y1 - y0, x1 - x0)), length
	end
	local progress = layer.progress or { 0, 1 }
	local k = progress[1] + (progress[2] - progress[1]) * u
	local x, y = at(k)
	local i = 1 - k
	local dx, dy = 2 * i * (cx - ax) + 2 * k * (bx - cx), 2 * i * (cy - ay) + 2 * k * (by - cy)
	return x, y, math.deg(math.atan2(dy, dx)), nil
end

-- The played card in your off hand, at `frame` of the play moment: it rises from below the screen, is held up
-- beside the aim, then burns away as its charge leaves for the gun. x, y: its centre in screen heights from the
-- aim; height in screen heights; stretch: its height's squash; fade: 0 solid to 1 gone. Nil once it is gone.
CardFxModel.CARD_FRAMES = 43
export type HeldCard = { x: number, y: number, height: number, angle: number, stretch: number, fade: number }

function CardFxModel.heldCard(frame: number): HeldCard?
	if not finite(frame) or frame < 0 or frame >= CardFxModel.CARD_FRAMES then
		return nil
	end
	local card: HeldCard = { x = -0.48, y = -0.03, height = 0.46, angle = -14, stretch = 1, fade = 0 }
	if frame < 7 then
		local u = CardFxModel.ease("quad_out", frame / 6)
		card.y = 0.85 + (-0.03 - 0.85) * u
		card.angle = -22
		card.stretch = if frame >= 3 and frame < 5 then 1.12 else 1
	elseif frame < 10 then
		card.angle = -22 + 8 * (frame - 7) / 2
		card.angle = math.min(card.angle, -14)
	elseif frame >= 32 then
		card.fade = CardFxModel.ease("quad_in", (frame - 32) / 6)
		card.height = 0.46 * (1 + 0.1 * (frame - 32) / 10)
	end
	return card
end

return CardFxModel
