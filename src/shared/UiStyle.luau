--!strict
-- The shared style sheet in code (#7): colours, outlines, font and rarity colours that the UI, VFX and models
-- follow. The values are the agreed style sheet, vault Design/Bonk Deck Art Direction.md, section "Chosen" (#3):
-- option A's palette, reserved colours, rarity tiers and font, with the comic card frames. Panel colours are the
-- house UI kit's (vault Design/UI Kit.md). A new colour, font or frame style goes through the feel owner first.
-- Pure data plus two lookups, frozen. Spec: tests/unit/shared/UiStyle.spec.luau

local hex = Color3.fromHex

local Colors = table.freeze({
	Ink = hex("#1A1A2E"), -- every outline, text stroke and dark underside
	Panel = hex("#191928"), -- dark navy: panels and the HUD pill (UI kit)
	PanelLight = hex("#3C3C5C"), -- secondary buttons (UI kit)
	Text = hex("#FFFFFF"), -- all text is white with an ink stroke
	Disabled = Color3.fromRGB(96, 96, 108), -- grey means it can't be used (UI kit)
	DisabledText = Color3.fromRGB(176, 176, 186),
	-- Reserved (vault Signature Colour Language): each means one thing everywhere, never on big world surfaces.
	Action = hex("#FFDC5A"), -- HUD yellow: the main action and rewards
	Danger = hex("#FF5532"), -- storm wall, kill floor, knocked out, close buttons
	Curse = hex("#8BE33B"), -- Curse ribbon, Leader curse icon, Sauce Trail
})

-- World palette for models and props (#6, #8, #20). VFX may borrow these for confetti; never red.
local World = table.freeze({
	CreamFloor = hex("#F3E3C3"),
	SlateCheck = hex("#7E8CB8"),
	ButterWall = hex("#FFE9A8"),
	SkyTable = hex("#5BC0F8"),
	Steel = hex("#B8C4D6"),
	BerryMilk = hex("#FF7EB6"),
	Ink = hex("#1A1A2E"),
	RubberYellow = hex("#FFF1B5"), -- the Rubber Chicken Blaster's body
})

-- A pressable thing's two colours: its face, and the darker lip along its bottom edge (UiKit.paint, a gradient, which
-- can only darken: no channel of a lip may be higher than its face's).
export type Paint = { face: Color3, lip: Color3 }

local function paint(face: string, lip: string): Paint
	return table.freeze({ face = hex(face), lip = hex(lip) })
end

-- The main menu's own colours (#52, "serving trays"): every page of it, the Settings window and the leave box take
-- theirs from here. Clear and cool, like the kitchen behind them: no cream, tan or brown, and no film over the kitchen.
local Menu = table.freeze({
	Panel = hex("#E8F8FF"), -- a window, a card's inside and the well behind a picture
	Row = hex("#C4E7FB"), -- a strip sunk into a panel
	Well = hex("#7FB2DC"), -- a slot sunk into a strip
	Paint = table.freeze({
		White = paint("#FFFFFF", "#83CCFF"), -- every button
		Yellow = paint("#FFDC5A", "#F9A91C"), -- the chosen one (Colors.Action)
		Green = paint("#94EF46", "#54BC2D"), -- go: PLAY, as on the home screen's tray, PICK, SAVE and STAY
		Red = paint("#FF5532", "#C82F32"), -- close and leave (Colors.Danger)
		Blue = paint("#38ABFF", "#1467C6"), -- trays, as on the home screen
		Pink = paint("#FF509E", "#BD2169"),
		Teal = paint("#39DAD0", "#008BAA"), -- with Purple and Orange: only so every character has its own
		Purple = paint("#8975FF", "#5032BB"),
		Orange = paint("#FF8A3D", "#DB521C"),
	}) :: { [string]: Paint },
})

local Outline = table.freeze({
	Ui = 3, -- px, buttons and panels (UI kit slab)
	CardFrame = 4, -- px, the card's outer frame
	ArtWindow = 3, -- px, the white art window inside a card
	TextStroke = 2.5, -- px, ink stroke on every text, Bevel joins
})

export type Tier = "Common" | "Rare" | "Epic" | "Legendary" | "Mythic"

export type Rarity = {
	tier: Tier,
	name: string, -- the Meme Mode name, shown by default
	color: Color3, -- flat card fill; for Brainrot the base the rainbow gradient multiplies over
	rainbow: ColorSequence?, -- Brainrot only: a slowly rotating UIGradient (the wobble)
	pips: number, -- 1 to 5, so a tier never relies on colour alone
}

local function rarity(tier: Tier, name: string, color: Color3, pips: number, rainbow: ColorSequence?): Rarity
	return table.freeze({ tier = tier, name = name, color = color, pips = pips, rainbow = rainbow })
end

local RAINBOW = { "#FF4D4D", "#FF9A2E", "#FFE03D", "#4CD964", "#3B8CFF", "#A24CFF" }
local rainbowKeys: { ColorSequenceKeypoint } = {}
for i, value in RAINBOW do
	table.insert(rainbowKeys, ColorSequenceKeypoint.new((i - 1) / (#RAINBOW - 1), hex(value)))
end

local Rarity: { [string]: Rarity } = table.freeze({
	Common = rarity("Common", "Mid", hex("#9AA3AD"), 1),
	Rare = rarity("Rare", "Based", hex("#3B8CFF"), 2),
	Epic = rarity("Epic", "Goated", hex("#A24CFF"), 3),
	Legendary = rarity("Legendary", "Aura Farmer", hex("#FFB020"), 4),
	Mythic = rarity("Mythic", "Brainrot", hex("#FFFFFF"), 5, ColorSequence.new(rainbowKeys)),
})

local RarityOrder: { Tier } = { "Common", "Rare", "Epic", "Legendary", "Mythic" }

local UiStyle = {
	Colors = Colors,
	World = World,
	Menu = Menu,
	Outline = Outline,
	Rarity = Rarity,
	RarityOrder = table.freeze(RarityOrder),
	Font = Font.fromEnum(Enum.Font.FredokaOne), -- one family for all UI text
	MinTouch = 44, -- px, smallest tap target
	MinText = 14, -- px, smallest drawn text on a phone
	PanelTransparency = 0.25,
	BrainrotSpinSeconds = 6, -- one turn of the Brainrot rainbow ("slowly rotating"); off under reduced motion
}

-- The tier's look; an unknown tier falls back to the lowest, so a bad id never breaks a card.
function UiStyle.rarity(tier: string): Rarity
	return Rarity[tier] or Rarity.Common
end

-- Meme Mode on (the default) shows Mid..Brainrot; off shows the plain Common..Mythic.
function UiStyle.tierName(tier: string, memeMode: boolean): string
	local r = UiStyle.rarity(tier)
	return if memeMode then r.name else r.tier
end

return table.freeze(UiStyle)
