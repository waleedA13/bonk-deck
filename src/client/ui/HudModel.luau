--!strict
-- The HUD's numbers and layout math (#7). Pure: no services, no instances, so every rule here has a spec and
-- Hud.luau only draws what these return.
-- Sizes are design units at a 720 px short side; one UIScale (scale) fits them to the screen.
-- Spec: tests/unit/client/ui/HudModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)
local TouchLayout = require(script.Parent.Parent.Input.TouchLayout)

local HudModel = {}

HudModel.DESIGN_SHORT_SIDE = 720
HudModel.MIN_SCALE = 0.75 -- smallest phones: every design text size below still draws at 14 px or more
HudModel.MAX_SCALE = 1.3 -- big monitors: stop growing so the HUD stays out of the clip
HudModel.LOW_HEALTH = 0.3 -- at or below this share of max HP, the bar's heart beats
HudModel.FAN_MAX_TILT = 12 -- degrees, the outermost card in the owned-card fan
HudModel.POP_SECONDS = 1 -- the card pop stays about a second (style sheet)
-- The most cards one match can deal a player: a draft after every round but the last, at last place's picks.
HudModel.FAN_MAX_CARDS = (Config.Match.MaxRounds - 1) * Config.Draft.LastPlacePicks

-- Design text sizes. The spec checks each one still draws at UiStyle.MinText at MIN_SCALE.
local TextSizes: { [string]: number } = {
	Round = 20,
	Clock = 40,
	Star = 24,
	Storm = 20,
	Hp = 30,
	Warning = 22,
}
HudModel.TextSizes = table.freeze(TextSizes)

-- Design sizes (px at scale 1).
HudModel.Sizes = table.freeze({
	Pill = Vector2.new(260, 124), -- the timer sticker, its round ribbon, win stars, storm tag and the faces row
	Face = 28, -- one player's headshot under the timer
	Vitals = Vector2.new(300, 42), -- the HP bar with its heart and number inside, its sticker border and its shadow
	Fan = Vector2.new(180, 76),
	FanCard = Vector2.new(46, 64),
	Pop = Vector2.new(150, 210),
	Margin = 8,
	PopSide = 0.09, -- of the screen's width, from the crosshair to the card pop's left edge: past the crosshair box (0.08)
})

HudModel.PHONE_HEIGHT = 480 -- px; a shorter safe area is a phone (DraftModel.HAND_MIN_HEIGHT, which requires this file)
-- With hands on (#109) the health bar sits beside the hand on a computer, so it is shorter, and the cards you played
-- this round stand in one straight row.
HudModel.HANDS_VITALS = 228
HudModel.PLAYED_MAX = Config.Hands.MaxCards + 1 -- a full hand and the character card
local PLAYED_PHONE = Vector2.new(35, 48)
local PLAYED_STEP = 0.86 -- of a card's width, where there is room
HudModel.PLAYED_GAP = 5 -- between the health bar on top and the row under it

HudModel.HP_SHADOW = 3 -- px, the hard ink shadow, down and right
HudModel.HP_BORDER = 7 -- px, ink, white, ink: the die-cut border of the phone buttons
HudModel.HP_TAG = 63 -- px, the heart and two digits
local HP_GAP = 7 -- px, between them and the end of the fill

local HEALTH_STOPS = {
	{ share = 1, color = Color3.fromHex("#61ED65") },
	{ share = 0.7, color = Color3.fromHex("#FFDB28") },
	{ share = 0.45, color = Color3.fromHex("#FF9127") },
	{ share = 0.3, color = Color3.fromHex("#FF5E2D") },
	{ share = 0.2, color = Color3.fromHex("#FF393E") },
	{ share = 0.05, color = Color3.fromHex("#F52239") },
}

local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- "m:ss", rounded up, never negative: 0:00 means the phase is over.
function HudModel.clock(seconds: number): string
	if not finite(seconds) or seconds <= 0 then
		return "0:00"
	end
	local whole = math.ceil(seconds)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- #135: how many of these players pressed PLAY. The ones in the main menu are in the server, not in the match.
function HudModel.matchCount(players: { Instance }): number
	local n = 0
	for _, player in players do
		if player:GetAttribute("InMatch") == true then
			n += 1
		end
	end
	return n
end

-- "1/2": players in the match out of Config.Match.MinPlayers, while the intermission waits for enough.
function HudModel.waitingText(players: number): string
	local need = Config.Match.MinPlayers
	return `{math.clamp(players, 0, need)}/{need}`
end

function HudModel.roundText(round: number): string
	local max = Config.Match.MaxRounds
	local n = if finite(round) then math.clamp(math.floor(round), 1, max) else 1
	return `ROUND {n}/{max}`
end

-- Seconds until the storm starts shrinking, from the Round phase's end time (RoundState.endsAt). The round
-- started RoundSeconds before it ends; the storm starts StormStartSeconds into it. Zero or less: shrinking.
function HudModel.stormIn(endsAt: number, now: number): number
	local stormAt = endsAt - Config.Round.RoundSeconds + Config.Round.StormStartSeconds
	return stormAt - now
end

-- The storm chip's seconds: only during a round (the storm belongs to it), nil otherwise or when broken.
function HudModel.stormCountdown(phase: string, endsAt: number, now: number): number?
	if phase ~= "Round" or not finite(endsAt) or not finite(now) then
		return nil
	end
	return HudModel.stormIn(endsAt, now)
end

-- Whether the storm starts closing in now: the seconds on its chip went from `before` to `after`. Not when you come in
-- while it already runs (`before` is -1 until the chip has shown something), and not once you are out: with only bots
-- left the round skips ahead (Config.Round.BotsOnlySeconds), so the storm starts a second after every knockout.
function HudModel.stormBreaks(before: number?, after: number?, inRound: boolean): boolean
	return inRound and after == 0 and before ~= nil and before > 0
end

-- Whether the storm just hurt you: your health fell while you are outside its circle. The server sends no hit for it.
-- Not the loss that knocks you out, that one has its own sound.
function HudModel.stormHurts(before: number, after: number, inStorm: boolean): boolean
	return inStorm and after > 0 and after < before
end

HudModel.CARD_NAME_MAX = 24

-- A picked card the card config does not know, shown by its id at the lowest tier (never an empty or huge name).
function HudModel.cardStandIn(cardId: string): { name: string, tier: string, effect: string? }
	local name = if cardId == "" then "?" else string.sub(cardId, 1, HudModel.CARD_NAME_MAX)
	return { name = name, tier = "Common" }
end

-- The card config's rarity (#5) as the style sheet's tier.
local TIER_OF_RARITY: { [CardTypes.Rarity]: string } = table.freeze({
	Mid = "Common",
	Based = "Rare",
	Goated = "Epic",
	AuraFarmer = "Legendary",
	Brainrot = "Mythic",
})

-- What the fan and the pop show for a picked card: its name, tier and the effect line of the copy just picked
-- (`copy` = how many of this card the player now holds, so the 3rd copy shows its half value). `card` is
-- Cards.get(cardId); nil falls back to the stand-in.
function HudModel.cardInfo(
	cardId: string,
	card: CardTypes.Card?,
	copy: number
): { name: string, tier: string, effect: string? }
	if card == nil then
		return HudModel.cardStandIn(cardId)
	end
	return {
		name = string.sub(card.name, 1, HudModel.CARD_NAME_MAX),
		tier = TIER_OF_RARITY[card.rarity] or "Common",
		effect = CardText.effectLine(card, copy),
	}
end

-- Whether a CardPicked payload is the local player's own pick (only those join this HUD's fan; other players'
-- picks show over their heads, #16).
function HudModel.ownPick(payload: any, localUserId: number): boolean
	return typeof(payload) == "table" and payload.playerId == localUserId and typeof(payload.cardId) == "string"
end

-- Whether a RoundState starts a new match, so the hand empties: a change into round 1 (the first state seen, or
-- from a later round), or the round number going down. A repeated round-1 state (draft 1 after round 1, or the
-- server resending for a joiner) keeps the hand. #13 confirms which RoundState sequence opens a match.
function HudModel.clearsHand(lastRound: number?, round: number): boolean
	if lastRound == nil then
		return round == 1
	end
	return round < lastRound
end

-- #135: whether a player's hand (the HUD fan) and card build (CardIcons) go, read from their `InMatch` attribute.
-- Out of the match (MENU) the server hands the cards to a bot or ends them, and a PLAY again starts with none.
function HudModel.dropsHand(inMatch: unknown): boolean
	return inMatch ~= true
end

-- Whether a picked card joins your own hand (the fan and the copy count). A Curse goes on the Leader, so it is
-- not yours; an id the config does not know still shows, as itself.
function HudModel.joinsHand(card: CardTypes.Card?): boolean
	return card == nil or card.type ~= "Curse"
end

-- The HP bar's fill share (0..1) and whether HP is low.
function HudModel.health(current: number, max: number): (number, boolean)
	if not finite(current) or not finite(max) or max <= 0 then
		return 0, true
	end
	local share = math.clamp(current / max, 0, 1)
	return share, share <= HudModel.LOW_HEALTH
end

-- The bar's fill, green to yellow to orange to red (RIVALS' bar, our colours).
function HudModel.healthColor(share: number): Color3
	local above = HEALTH_STOPS[1]
	for _, below in HEALTH_STOPS do
		if share >= below.share then
			local t = if above == below then 0 else (above.share - share) / (above.share - below.share)
			return above.color:Lerp(below.color, t)
		end
		above = below
	end
	return above.color
end

-- The shortest bar that holds the heart and the number at every health, beside the fill or in it (hpRight).
local SHORTEST_BAR = 2 * HudModel.HP_TAG + 3 * HP_GAP + 2 * HudModel.HP_BORDER + HudModel.HP_SHADOW

-- The room between the left margin and a scope's glass, less a margin, in design px. The glass is round, so up where the
-- bar is there is room for the shortest one on every phone and tablet, but not on a nearly square screen (a foldable).
function HudModel.beside(safeArea: Vector2, glass: number): number
	return math.max(math.floor(glass / HudModel.scale(safeArea)) - 2 * HudModel.Sizes.Margin, SHORTEST_BAR)
end

-- How long the bar is, in design px: shorter on a narrow phone, where it would run into the round timer, and beside
-- the hand on a computer (`hands`). `glass`: where a scope's glass starts on touch, in px from the safe area's left.
function HudModel.vitalsWidth(safeArea: Vector2, hands: boolean?, glass: number?): number
	local room = safeArea.X / HudModel.scale(safeArea) / 2 - HudModel.Sizes.Pill.X / 2 - 2 * HudModel.Sizes.Margin
	local most = if hands and safeArea.Y >= HudModel.PHONE_HEIGHT
		then HudModel.HANDS_VITALS
		else HudModel.Sizes.Vitals.X
	local width = math.clamp(math.floor(room), 200, most)
	return if glass then math.min(width, HudModel.beside(safeArea, glass)) else width
end

-- The row of played cards, in design px: a card's size and the step to the next one, so that all PLAYED_MAX end left
-- of the round timer.
function HudModel.playedRow(safeArea: Vector2): (Vector2, number)
	local card = if safeArea.Y < HudModel.PHONE_HEIGHT then PLAYED_PHONE else HudModel.Sizes.FanCard
	local timer = safeArea.X / HudModel.scale(safeArea) / 2 - HudModel.Sizes.Pill.X / 2
	local room = timer - 2 * HudModel.Sizes.Margin - card.X
	return card, math.min(card.X * PLAYED_STEP, room / (HudModel.PLAYED_MAX - 1))
end

-- Where that row ends on touch, under the health bar: px from the safe area's top.
function HudModel.playedBottom(safeArea: Vector2): number
	local sizes = HudModel.Sizes
	local card = HudModel.playedRow(safeArea)
	return (sizes.Margin + sizes.Vitals.Y + HudModel.PLAYED_GAP + card.Y) * HudModel.scale(safeArea)
end

-- The coloured part of a bar that long: inside the border, beside the shadow.
function HudModel.trackSize(width: number): Vector2
	local edges = HudModel.HP_SHADOW + 2 * HudModel.HP_BORDER
	return Vector2.new(width - edges, HudModel.Sizes.Vitals.Y - edges)
end

-- Where the heart and number end, in px from the track's left: inside the end of the fill, or beside it on the empty
-- part once they don't fit, so they never cover how much is left.
function HudModel.hpRight(share: number, track: number): number
	local fillEnd = math.round(share * track)
	local room = HudModel.HP_TAG + HP_GAP
	return if fillEnd >= room + HP_GAP then fillEnd - HP_GAP else fillEnd + room
end

-- The health the readout shows. Real health only for this round's body: between fights, and while the body left
-- from the last fight is still the one in the world (`stale`), it shows full, never that knocked-out body's 0.
function HudModel.shownHealth(phase: string, current: number, max: number, stale: boolean): number
	return if phase ~= "Round" or stale then max else current
end

-- Whole HP, rounded up, so a player with a sliver left never reads 0.
function HudModel.hpText(current: number): string
	if not finite(current) or current <= 0 then
		return "0"
	end
	return tostring(math.ceil(current))
end

-- One pip per round win the match needs, filled for each win.
function HudModel.wins(wins: number): { boolean }
	local pips = {}
	for i = 1, Config.Match.WinsNeeded do
		pips[i] = finite(wins) and i <= wins
	end
	return pips
end

export type RosterEntry = { id: number, out: boolean }

-- The faces under the timer: everyone who started this round, those still in first (in the order they joined the
-- round), then those knocked out or gone. Capped at a full server. `inRound` is each player's InRound attribute.
function HudModel.roster(order: { number }, inRound: { [number]: boolean }): { RosterEntry }
	local list: { RosterEntry } = {}
	local out: { RosterEntry } = {}
	for _, id in order do
		local still = inRound[id] == true
		table.insert(if still then list else out, { id = id, out = not still })
	end
	table.move(out, 1, #out, #list + 1, list)
	for i = #list, Config.Match.MaxPlayers + 1, -1 do
		list[i] = nil
	end
	return list
end

-- The HUD's UIScale for a safe area of this size.
function HudModel.scale(safeArea: Vector2): number
	local short = math.min(safeArea.X, safeArea.Y)
	if not finite(short) or short <= 0 then
		return HudModel.MIN_SCALE
	end
	return math.clamp(short / HudModel.DESIGN_SHORT_SIDE, HudModel.MIN_SCALE, HudModel.MAX_SCALE)
end

-- Where the pieces round the timer sticker sit, in design px from the pill's top middle: the storm tag's middle, the
-- win stars' left middle and the middle of the faces row. `face`: one headshot's size. `timer`: the sticker's height,
-- its tilt, and how far down its digits sit from the middle.
export type PillLayout = {
	storm: Vector2,
	wins: Vector2,
	faces: Vector2,
	face: number,
	timer: { height: number, tilt: number, digits: number },
}

local PILL: PillLayout = {
	storm = Vector2.new(64, 76),
	wins = Vector2.new(-78, 76),
	faces = Vector2.new(0, 108),
	face = HudModel.Sizes.Face,
	timer = { height = 58, tilt = -3, digits = 0 },
}
-- A 568 x 320 phone: the storm tag beside the round ribbon, the faces and the stars on one line. The stars go right:
-- the draft's cards, which hide the left end, come when the faces are gone and the stars still count. The sticker is
-- shorter and straighter, so its shadow stays off the faces; its digits keep their size and place.
local PILL_SHORT: PillLayout = {
	storm = Vector2.new(68, 8),
	wins = Vector2.new(50, 83), -- the font draws a star 3 px low in its line
	faces = Vector2.new(-43, 86),
	face = 24,
	timer = { height = 47, tilt = -1, digits = 6 },
}

HudModel.CROSSHAIR_ROOM = 21 -- px free above the screen's middle: half the phone crosshair (12.5) and 8 of air

-- `middle`: the screen's middle, where the crosshair is, in px from the safe area's top.
function HudModel.pillLayout(middle: number, scale: number): PillLayout
	local bottom = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y) * scale
	return if bottom > middle - HudModel.CROSSHAIR_ROOM then PILL_SHORT else PILL
end

local POP_MIN = 141 -- px: the card pop's shortest, so its text boxes (a tenth of it, UiKit.card) hold MinText

-- Where the card pop draws, in px of the safe area: beside the crosshair, level with it. A phone has no room there
-- (it covered the round timer and the weapon strip), so it goes top right, beside the timer and above DODGE, over
-- the kill feed for its second: shorter, but as wide as before, so the effect line still fits. shortcut: on a 568x320 phone it still touches
-- the rim of DODGE and the sniper's aim button (#313) by 6 px; shorter would cut its words.
function HudModel.popBox(safeArea: Vector2): Rect
	local s, sizes = HudModel.scale(safeArea), HudModel.Sizes
	local margin, width, height = sizes.Margin * s, sizes.Pop.X * s, sizes.Pop.Y * s
	local x, y = safeArea.X * (0.5 + sizes.PopSide), (safeArea.Y - height) / 2
	local buttons = TouchLayout.compute(safeArea, { left = 0, top = 0, right = 0, bottom = 0 })
	local aim = buttons.Aim
	if x + width > aim.center.X - aim.size / 2 then
		y = math.min(y, aim.center.Y - aim.size / 2 - height) -- a small tablet: higher, off the aim button
	end
	if y < sizes.Pill.Y * s + 2 * margin then
		local floor = buttons.Dodge.center.Y - buttons.Dodge.size / 2
		local highest = TouchLayout.highest(buttons)
		local wall = highest.center.X - highest.size / 2
		height = math.clamp(floor - margin, POP_MIN, height)
		x = math.min((safeArea.X + sizes.Pill.X * s) / 2 + margin, wall - width)
		y = math.clamp(floor - height, 0, margin)
	end
	return Rect.new(x, y, x + width, y + height)
end

export type FanSlot = { x: number, rotation: number }

-- Left offsets and tilts for `count` owned cards. They spread across the fan's width and overlap more as they
-- pile up, so the fan never grows past Sizes.Fan.X, or `width` if that is less; the middle card stands upright.
function HudModel.fan(count: number, width: number?): { FanSlot }
	local slots: { FanSlot } = {}
	if count <= 0 then
		return slots
	end
	local card = HudModel.Sizes.FanCard.X
	local room = math.min(HudModel.Sizes.Fan.X, width or math.huge) - card
	local step = if count > 1 then math.min(card * 0.7, room / (count - 1)) else 0
	local tiltStep = if count > 1 then HudModel.FAN_MAX_TILT * 2 / (count - 1) else 0
	for i = 1, count do
		table.insert(slots, {
			x = math.floor((i - 1) * step + 0.5), -- whole pixels: UDim offsets are integers
			rotation = if count > 1 then -HudModel.FAN_MAX_TILT + (i - 1) * tiltStep else 0,
		})
	end
	return slots
end

return HudModel
