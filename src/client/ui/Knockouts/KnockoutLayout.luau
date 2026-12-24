--!strict
-- Where the knockout pop-up and the "bonked by" card go in the safe area, pure: the free box beside everything they
-- must not hide, taken from the modules that place those things. The art's spikes may stick out of it a little; faces
-- and words stay inside. Spec: tests/unit/client/ui/Knockouts/KnockoutLayout.spec.luau

local SpectateRules = require(script.Parent.Parent.Parent.Camera.SpectateRules)
local CalloutRules = require(script.Parent.Parent.Callouts.CalloutRules)
local CardBarModel = require(script.Parent.Parent.CardBar.CardBarModel)
local DraftModel = require(script.Parent.Parent.Draft.DraftModel)
local HudModel = require(script.Parent.Parent.HudModel)

local KnockoutLayout = {}

export type Box = { position: Vector2, size: Vector2 } -- px, from the safe area's top left

local GAP = 4
local STICK_RIGHT = 103 -- px from the safe edge: the ring of Roblox's DynamicThumbstick at rest on a phone
local STRIP_HEIGHT = 92 -- design px, WeaponBar.SIZE.Y (that module builds instances, so it isn't required here)
local POP_UP = Vector2.new(320, 150) -- design px where there is room

-- Whole pixels, rounded inwards: UDim offsets can't hold half of one.
local function box(left: number, top: number, right: number, bottom: number): Box
	local position = Vector2.new(math.ceil(left), math.ceil(top))
	return {
		position = position,
		size = (Vector2.new(math.floor(right), math.floor(bottom)) - position):Max(Vector2.zero),
	}
end

-- On a phone: under the hand, above the weapon strip, between the move stick and the crosshair. Anywhere else: above
-- the hand in the bottom left.
function KnockoutLayout.popUp(safe: Vector2): Box
	local scale = HudModel.scale(safe)
	local _, _, hand = CardBarModel.layout(1, 1, safe)
	if safe.Y < DraftModel.HAND_MIN_HEIGHT then
		return box(
			STICK_RIGHT + 2 * GAP,
			hand.position.Y + hand.size.Y + GAP,
			safe.X / 2 - CalloutRules.CROSSHAIR_CLEAR,
			safe.Y - (HudModel.Sizes.Margin + STRIP_HEIGHT) * scale - GAP
		)
	end
	local bottom = hand.position.Y - 2 * GAP
	local size = POP_UP * scale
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
		(safe.X + sizes.Pill.X * scale) / 2,
		safe.Y - spectate.barOffset - spectate.barHeight - SpectateRules.CARD_GAP
	)
end

return table.freeze(KnockoutLayout)
