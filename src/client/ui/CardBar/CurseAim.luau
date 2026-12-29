--!strict
-- Throwing a Curse from the hand (#109): the first use readies it, the second throws it at whoever the gun is aimed at.
-- This says what a press does, which of the three marks stands beside the crosshair, and where. CurseMark draws them.
--   Ready   nobody there: hollow arrows pointing out
--   CanHit  green arrows pointing in at them
--   Cant    a dark X on both sides: too far, or immune
-- The server judges every throw, also its line of sight: a refused card comes back with the reason (Refusals).
-- Pure: no services, no instances.
-- Spec: tests/unit/client/ui/CardBar/CurseAim.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local DraftModel = require(script.Parent.Parent.Draft.DraftModel)
local CardBarModel = require(script.Parent.CardBarModel)

local CurseAim = {}

export type Look = "Ready" | "CanHit" | "Cant"
export type Aimed = { id: number, distance: number, immune: boolean } -- `distance`: root to root, as the server measures
export type Press = { id: string?, target: number?, refused: string? }
export type Body = { x: number, half: number } -- px on screen: its middle, and half its width
export type Box = { min: Vector2, max: Vector2 }
export type Places = { size: number, left: Vector2?, right: Vector2? }

-- px. size: a mark. ready: from the crosshair to its middle. clear: kept free beside a body. near and far: how close to
-- the crosshair and how far from it a mark may stand.
local PHONE = table.freeze({ size = 34, ready = 50, clear = 8, near = 32, far = 110 })
local PC = table.freeze({ size = 44, ready = 83, clear = 13, near = 40, far = 180 }) -- on a window PC_HEIGHT high
local PC_HEIGHT, PC_MOST = 600, 1.6 -- they grow with the window, up to this many times
local BODY = 3 -- studs across, arms too

CurseAim.AGAIN = 0.3 -- s after you use a card before the next one listens: a double press uses one card
CurseAim.SLIDE = 0.06 -- s the green arrows take from their ready place to the body

-- Whether `cardId` is thrown at somebody.
function CurseAim.aims(cardId: string): boolean
	local card = Cards.get(cardId)
	return card ~= nil and card.type == "Curse"
end

-- Why a throw can't land, as the server would say it, or nil when it can.
function CurseAim.refusal(aimed: Aimed?): string?
	if aimed == nil then
		return "NeedsTarget"
	elseif aimed.immune then
		return "Immune"
	end
	return if aimed.distance > Config.Hands.CurseRange then "TooFar" else nil
end

function CurseAim.look(aimed: Aimed?): Look
	if aimed == nil then
		return "Ready"
	end
	return if CurseAim.refusal(aimed) then "Cant" else "CanHit"
end

-- A press on the raised card. `id` comes back when it is played, with a Curse's `target`; `refused` when a throw can't
-- land, and the card stays ready. Neither: a Curse was readied, there is no card, or it is too soon after the last one.
function CurseAim.press(hand: CardBarModel.Hand, aimedAt: () -> Aimed?, now: number): Press
	local id = hand.ids[hand.selected]
	if id == nil or (hand.usedAt and now - hand.usedAt < CurseAim.AGAIN) then
		return {}
	elseif not CurseAim.aims(id) then
		hand.usedAt = now
		return { id = CardBarModel.use(hand) }
	elseif not hand.armed then
		CardBarModel.arm(hand)
		return {}
	end
	local aimed = aimedAt()
	local refused = CurseAim.refusal(aimed)
	if aimed == nil or refused then
		return { refused = refused }
	end
	hand.usedAt = now
	return { id = CardBarModel.use(hand), target = aimed.id }
end

-- Where a body at `offset` from the camera (its own space, -Z ahead) is on a screen `height` px high whose middle is at
-- `middle`.
function CurseAim.body(offset: Vector3, middle: number, height: number, fieldOfView: number): Body
	local scale = height / 2 / math.tan(math.rad(fieldOfView) / 2) / math.max(-offset.Z, 0.1)
	return { x = middle + offset.X * scale, half = BODY / 2 * scale }
end

-- The middles of the two marks on a screen `height` px high, `centre` being the crosshair. One that would touch `hand`
-- (the raised card) moves in beside it, or is left out where that is too near the crosshair. All in the same px space.
function CurseAim.places(look: Look, centre: Vector2, height: number, body: Body?, hand: Box?): Places
	local phone = height < DraftModel.HAND_MIN_HEIGHT
	local set = if phone then PHONE else PC
	local scale = if phone then 1 else math.clamp(height / PC_HEIGHT, 1, PC_MOST)
	local size = set.size * scale
	local left, right = centre.X - set.ready * scale, centre.X + set.ready * scale
	if body and look ~= "Ready" then
		local off = body.half + set.clear * scale + size / 2
		local near, far = set.near * scale, set.far * scale
		left = math.clamp(body.x - off, centre.X - far, centre.X - near)
		right = math.clamp(body.x + off, centre.X + near, centre.X + far)
	end
	local function free(x: number): Vector2?
		local half = size / 2
		local touches = hand ~= nil
			and x + half > hand.min.X
			and x - half < hand.max.X
			and centre.Y + half > hand.min.Y
			and centre.Y - half < hand.max.Y
		if touches and hand then
			x = hand.max.X + half
			return if x <= centre.X - set.near * scale then Vector2.new(x, centre.Y) else nil
		end
		return Vector2.new(x, centre.Y)
	end
	return { size = size, left = free(left), right = free(right) }
end

-- How far the green arrows are from their ready place (0) to the body (1), `t` seconds after they turned green.
function CurseAim.slide(t: number, still: boolean): number
	local left = 1 - math.clamp(t / CurseAim.SLIDE, 0, 1)
	return if still then 1 else 1 - left * left
end

return CurseAim
