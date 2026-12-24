--!strict
-- The HUD's numbers and layout math (#7). Pure: no services, no instances, so every rule here has a spec and
-- Hud.luau only draws what these return.
-- Sizes are design units at a 720 px short side; one UIScale (scale) fits them to the screen.
-- Spec: tests/unit/client/ui/HudModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)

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
	PopGap = 48, -- from the screen centre (the crosshair) to the card pop's left edge
})

HudModel.HP_SHADOW = 3 -- px, the hard ink shadow, down and right
HudModel.HP_BORDER = 7 -- px, ink, white, ink: the die-cut border of the phone buttons
HudModel.HP_MIN_RIGHT = 70 -- px, where the heart and number stop, with room for two digits

export type HealthColors = { fill: Color3, empty: Color3 }

local function healthStop(share: number, fill: string, empty: string)
	return { share = share, colors = { fill = Color3.fromHex(fill), empty = Color3.fromHex(empty) } }
end
local HEALTH_STOPS = {
	healthStop(1, "#61ED65", "#195939"),
	healthStop(0.7, "#FFDB28", "#76561A"),
	healthStop(0.45, "#FF9127", "#833A1F"),
	healthStop(0.3, "#FF5E2D", "#802327"),
	healthStop(0.2, "#FF393E", "#7C1D30"),
	healthStop(0.05, "#F52239", "#621526"),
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

-- "1/2": players in the server out of Config.Match.MinPlayers, while the intermission waits for enough.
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

-- Whether a picked card joins your own hand (the fan and the copy count). A Curse goes on the Leader, so it pops
-- but is not yours; an id the config does not know still shows, as itself.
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

-- The bar's fill and its empty part, green to yellow to orange to red (RIVALS' bar, our colours).
function HudModel.healthColors(share: number): HealthColors
	local above = HEALTH_STOPS[1]
	for _, below in HEALTH_STOPS do
		if share >= below.share then
			local t = if above == below then 0 else (above.share - share) / (above.share - below.share)
			local a, b = above.colors, below.colors
			return { fill = a.fill:Lerp(b.fill, t), empty = a.empty:Lerp(b.empty, t) }
		end
		above = below
	end
	return above.colors
end

-- How long the bar is, in design px: shorter on a narrow phone, where it would run into the round timer.
function HudModel.vitalsWidth(safeArea: Vector2): number
	local room = safeArea.X / HudModel.scale(safeArea) / 2 - HudModel.Sizes.Pill.X / 2 - 2 * HudModel.Sizes.Margin
	return math.clamp(math.floor(room), 200, HudModel.Sizes.Vitals.X)
end

-- The coloured part of a bar that long: inside the border, beside the shadow.
function HudModel.trackSize(width: number): Vector2
	local edges = HudModel.HP_SHADOW + 2 * HudModel.HP_BORDER
	return Vector2.new(width - edges, HudModel.Sizes.Vitals.Y - edges)
end

-- Where the heart and number end, in px from the track's left: inside the end of the fill, until they would run out.
function HudModel.hpRight(share: number, track: number): number
	return math.max(math.round(share * track) - 7, HudModel.HP_MIN_RIGHT)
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

export type FanSlot = { x: number, rotation: number }

-- Left offsets and tilts for `count` owned cards. They spread across the fan's width and overlap more as they
-- pile up, so the fan never grows past Sizes.Fan.X; the middle card stands upright.
function HudModel.fan(count: number): { FanSlot }
	local slots: { FanSlot } = {}
	if count <= 0 then
		return slots
	end
	local card = HudModel.Sizes.FanCard.X
	local room = HudModel.Sizes.Fan.X - card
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
