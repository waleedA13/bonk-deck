--!strict
-- Where the knockout pop-up and the "bonked by" card go in the safe area, pure: the free box beside everything they
-- must not hide, taken from the modules that place those things. The art's spikes may stick out of it a little; faces
-- and words stay inside. Then where every piece goes in that box. Spec: tests/unit/client/ui/Knockouts/KnockoutLayout.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local SpectateRules = require(script.Parent.Parent.Parent.Camera.SpectateRules)
local TouchLayout = require(script.Parent.Parent.Parent.Input.TouchLayout)
local CalloutRules = require(script.Parent.Parent.Callouts.CalloutRules)
local CardBarModel = require(script.Parent.Parent.CardBar.CardBarModel)
local DraftModel = require(script.Parent.Parent.Draft.DraftModel)
local HudModel = require(script.Parent.Parent.HudModel)
local WeaponBarModel = require(script.Parent.Parent.WeaponBarModel)

local KnockoutLayout = {}

export type Box = { position: Vector2, size: Vector2 } -- px, from the safe area's top left
export type Parts = { [string]: Box } -- px, from the top left of the pop-up's or card's own box

local GAP = 4
local STICK_RIGHT = 103 -- px from the safe edge: the ring of Roblox's DynamicThumbstick at rest on a phone
local STRIP_HEIGHT = 92 -- design px: the weapon slots and the room above them on touch (WeaponBar)
local POP_UP = Vector2.new(320, 150) -- design px where there is room
local SHARE = table.freeze({ Bonk = 0.76, Head = 0.86, Double = 1 }) -- of the box, where there is room
local READABLE = 130 -- px: narrower than this its words get too small
local FULL_HEIGHT = 48 -- px: a pop-up is never drawn lower than this, so on a phone all three are the same size
local STRIP_BELOW = 150 -- px: a card box lower than this holds the flat strip
local STRIP_MAX = 84 -- px, the strip's tallest
local CARD_WIDTH = 1040 -- px, the big card's widest
local CARD_SHAPE = 3.4 -- its width over its height

local LEAN = 4 -- degrees: the card
local POP_UP_LEAN = 6
local LEAN_FROM = 120 -- px: a lower box stays level, its corners would lean out over the crosshair's side or the timer

KnockoutLayout.LETTER = 0.53 -- a FredokaOne letter's width over the text size: 0.52 in capitals
local WIDE = 1.9 -- letters: how much an M, a W or a Chinese, Japanese or Korean character takes

-- Whole pixels, rounded inwards: UDim offsets can't hold half of one.
local function box(left: number, top: number, right: number, bottom: number): Box
	local position = Vector2.new(math.ceil(left), math.ceil(top))
	return {
		position = position,
		size = (Vector2.new(math.floor(right), math.floor(bottom)) - position):Max(Vector2.zero),
	}
end

-- On a phone: under the hand, above the weapon slots and left of the reload box and the Butter Fingers icon beside it
-- (#347), between the move stick and the crosshair. Anywhere else: above the hand in the bottom left.
-- With `hands` on (#109) a phone's hand hangs lower, with the shield and streak icons under it, so the pop-up goes
-- between the round timer and the thumb buttons, over the kill feed for its moment.
-- `crosshair` is its x in the safe area: where the camera looks, not the middle when a notch takes one side (#259).
function KnockoutLayout.popUp(safe: Vector2, crosshair: number, hands: boolean?): Box
	local scale = HudModel.scale(safe)
	if safe.Y < DraftModel.HAND_MIN_HEIGHT and hands then
		local top = TouchLayout.highest(TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 }))
		local left = (safe.X + HudModel.Sizes.Pill.X * scale) / 2 + 2 * GAP
		local floor = top.center.Y - top.size / 2 - GAP
		local width = math.min(POP_UP.X * scale, safe.X - left - GAP)
		local height = math.min(floor - GAP, POP_UP.Y * scale)
		return box(left, floor - height, left + width, floor)
	elseif safe.Y < DraftModel.HAND_MIN_HEIGHT then
		local left = STICK_RIGHT + GAP
		local right = math.max(WeaponBarModel.curseLeft(safe.X, scale) - GAP, left + READABLE)
		return box(
			left,
			safe.Y / 2 + GAP,
			math.min(crosshair - CalloutRules.CROSSHAIR_CLEAR, right),
			safe.Y - (HudModel.Sizes.Margin + STRIP_HEIGHT) * scale - GAP
		)
	end
	local _, _, hand = CardBarModel.layout(1, 1, safe)
	local size = POP_UP * scale
	-- Its leaning left end hangs, and the slam makes it bigger than its box for a moment.
	local bottom = hand.position.Y - 5 * GAP - size.X / 2 * math.sin(math.rad(POP_UP_LEAN))
	return box(DraftModel.MARGIN, bottom - size.Y, DraftModel.MARGIN + size.X, bottom)
end

-- From the left edge to where the round timer ends (the kill feed is beside it), between the timer and the tag on the
-- spectating bar. A phone has only a flat strip there.
function KnockoutLayout.card(safe: Vector2): Box
	local scale = HudModel.scale(safe)
	local sizes = HudModel.Sizes
	local spectate = SpectateRules.layout(safe)
	return box(
		0,
		(sizes.Margin + sizes.Pill.Y) * scale,
		(safe.X + sizes.Pill.X * scale) / 2 - 3 * GAP, -- the feed's lines start right there on a phone
		safe.Y - spectate.barOffset - spectate.barHeight - SpectateRules.CARD_GAP
	)
end

-- Shares of `scale` from `origin`: left, top, right, bottom.
local function part(origin: Vector2, scale: Vector2, left: number, top: number, right: number, bottom: number): Box
	return { position = origin + scale * Vector2.new(left, top), size = scale * Vector2.new(right - left, bottom - top) }
end

-- A plate's inside, clear of its slanted ends.
local function inset(plate: Box, side: number?): Box
	local edge = Vector2.new(plate.size.Y * (side or 0.2), plate.size.Y * 0.04)
	return { position = plate.position + edge, size = (plate.size - 2 * edge):Max(Vector2.zero) }
end

-- The pop-up in a box of `size`: a burst behind the face, the words on a dark slab, the name on a tag under it. A
-- double has two faces and no name.
function KnockoutLayout.popUpParts(kind: string, size: Vector2): Parts
	local height = size.Y * math.max(SHARE[kind] or 1, math.min(1, FULL_HEIGHT / size.Y))
	local width = math.min(size.X, height * 2.9)
	local origin = Vector2.new(0, size.Y - height)
	local square = Vector2.one * height
	-- From `left` heights to the pop-up's right end.
	local function plate(left: number, top: number, bottom: number, short: number): Box
		return part(origin, square, left, top, width / height - short, bottom)
	end
	if kind == "Double" then
		local slab = plate(0.24, 0.5, 0.96, 0)
		return {
			Burst = part(origin, square, -0.08, -0.06, 1.92, 0.94),
			Face1 = part(origin, square, 0.72, 0, 1.38, 0.66), -- their chins are behind the slab
			Face2 = part(origin, square, 0.1, 0.02, 0.72, 0.64),
			Slab = slab,
			Words = inset(slab, 0.3), -- or the "!" touches the slanted end
			Slashes = plate(1.3, 0.9, 1.04, -0.02),
			Star = part(origin, square, 1.5, -0.04, 1.74, 0.2),
			Star2 = part(origin, square, -0.04, 0.02, 0.1, 0.16),
			Sparkle = part(origin, square, 1.76, 0.22, 1.9, 0.38),
		}
	end
	local head = kind == "Head"
	local slab, tag = plate(0.8, 0.08, 0.56, 0), plate(0.88, 0.55, 0.97, 0.08)
	return {
		Burst = if head then part(origin, square, -0.1, -0.06, 1.25, 1.02) else part(origin, square, -0.06, 0, 1.09, 1),
		Face1 = part(origin, square, 0, 0, 1, 1),
		Slab = slab,
		Words = inset(slab, 0.3), -- or the "!" touches the slanted end
		Tag = tag,
		Name = inset(tag),
		Slashes = plate(1.1, -0.12, 0.1, 0.2),
		Star = part(origin, square, 0.02, -0.02, 0.24, 0.2),
		Star2 = part(origin, square, 0.68, -0.06, 0.82, 0.08),
		Sparkle = part(origin, square, 0.86, 0.88, 1, 1.04),
	}
end

-- The big card: the character bursts out of a star at the left end of a torn plate, in front of a slab that starts at
-- their side with their gun on its end. Anywhere low, a flat strip.
function KnockoutLayout.cardParts(size: Vector2): Parts
	if size.Y >= STRIP_BELOW then
		local width = math.min(size.X, size.Y * CARD_SHAPE, CARD_WIDTH)
		local scale = Vector2.new(width, width / CARD_SHAPE)
		-- At the bottom, over the spectating bar, raised by what the leaning left end and the burst's spikes hang down.
		local hang = width / 2 * math.sin(math.rad(LEAN)) + scale.Y * 0.04
		local origin = Vector2.new(0, size.Y - scale.Y - hang)
		local tag, gunPlate = part(origin, scale, 0.4, 0.09, 0.63, 0.31), part(origin, scale, 0.36, 0.74, 0.92, 0.97)
		return {
			Lines = part(origin, scale, -0.06, 0.19, 0.42, 0.7), -- its flat end runs off the screen
			Plate = part(origin, scale, 0.13, 0.18, 1, 0.82),
			Burst = part(origin, scale, 0.05, -0.02, 0.36, 1.03),
			Face1 = part(origin, scale, 0.02, -0.04, 0.45, 0.94),
			Tag = tag,
			Words = inset(tag),
			Name = part(origin, scale, 0.4, 0.32, 0.92, 0.71),
			GunPlate = gunPlate,
			Gun = part(origin, scale, 0.3, 0.72, 0.45, 1),
			GunName = part(origin, scale, 0.47, 0.765, 0.89, 0.945),
			Star = part(origin, scale, 0.33, 0.12, 0.38, 0.29),
			Sparkle = part(origin, scale, 0.83, 0.24, 0.87, 0.4),
		}
	end
	local height = math.min(size.Y, STRIP_MAX)
	local origin = Vector2.new(0, (size.Y - height) / 2)
	local square = Vector2.one * height
	local ends = size.X / height -- the strip's length in heights
	-- How high the tag, the name, the gun's plate and the gun are. In a very low strip they fill it, and in the lowest
	-- the face is a speck: it goes, the name says who it was.
	local tag, name, gunPlate, gun = 0.58, 0.74, 0.74, 0.62
	local faceless = height < 22
	if faceless then
		tag, name, gunPlate, gun = 1, 0.82, 1, 0.94
	elseif height < 30 then
		tag, name, gunPlate, gun = 0.9, 0.78, 0.96, 0.88
	end
	local function row(left: number, share: number, right: number): Box
		return part(origin, square, left, (1 - share) / 2, right, (1 + share) / 2)
	end
	local parts: Parts = {
		Plate = part(origin, square, 0.45, 0.04, ends, 0.96),
		Burst = part(origin, square, -0.05, -0.08, 1.1, 1.08),
	}
	if not faceless then
		parts.Face1 = part(origin, square, 0.08, 0.04, 1, 0.96)
	end
	local gunRight = ends - 0.27 -- on the torn end
	local gunLeft = gunRight - 2 * gunPlate - 0.02 -- twice its height: room for both slanted ends
	local middle = (gunLeft + gunRight) / 2
	parts.Gun = row(middle - 0.79 * gun, gun, middle + 0.79 * gun)
	parts.GunPlate = row(gunLeft, gunPlate, gunRight)
	if height < 50 then -- one row
		local left = if faceless then 0.5 else 1.08 -- the burst stays behind the tag
		local right = left + 92 / height -- room for the words at 14 px
		parts.Tag = row(left, tag, right)
		parts.Name = row(right + 0.1, name, gunLeft - 0.01)
	else
		parts.Tag = part(origin, square, 1.12, 0.06, 1.12 + 92 / height, 0.42)
		parts.Name = part(origin, square, 1.12, 0.42, gunLeft - 0.01, 0.88)
	end
	parts.Words = inset(parts.Tag)
	return parts
end

-- Degrees the whole thing leans, round its box's centre.
function KnockoutLayout.tilt(kind: string, size: Vector2): number
	return if size.Y < LEAN_FROM then 0 elseif kind == "Card" then -LEAN else -POP_UP_LEAN
end

-- The text size that fits `text` in one line of `into`, never under UiStyle.MinText.
function KnockoutLayout.textSize(text: string, into: Box): number
	local letters = 0
	if utf8.len(text) then
		for _, code in utf8.codes(text) do
			letters += if code > 0x2E7F or string.find("MWmw", utf8.char(code), 1, true) then WIDE else 1
		end
	else
		letters = #text
	end
	letters = math.max(letters, 1)
	return math.floor(math.max(math.min(into.size.Y, into.size.X / letters / KnockoutLayout.LETTER), UiStyle.MinText))
end

return table.freeze(KnockoutLayout)
