--!strict
-- The draft screen's drawn parts (#17, look approved by shakoifish-dotcom 2026-12-16, after Friends vs Friends):
-- card rim, comic burst, name banner, tier badges, curse badge, picked tick, hanging sign and timer, packed into one
-- 1024 x 1024 sheet so the whole screen is a single texture. The rim and the burst are neutral grey: tint them.
-- Spec: tests/unit/client/ui/Draft/DraftArt.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local DraftArt = {}

DraftArt.SHEET = "rbxassetid://98423339868489" -- group-owned Image (Risotto Games)
DraftArt.SHEET_SIZE = Vector2.new(1024, 1024)

local function part(x: number, y: number, width: number, height: number): Rect
	return Rect.new(x, y, x + width, y + height)
end

-- Where each part sits in the sheet, px.
DraftArt.PARTS = table.freeze({
	frame = part(2, 2, 394, 567),
	burst = part(402, 2, 328, 352),
	sign = part(2, 575, 400, 181),
	banner = part(408, 575, 400, 80),
	tray = part(2, 762, 128, 128),
	star = part(134, 762, 128, 128),
	goat = part(266, 762, 128, 128),
	crown = part(398, 762, 128, 128),
	brain = part(530, 762, 128, 128),
	tick = part(662, 762, 128, 128),
	curse = part(794, 762, 128, 128),
	holder = part(2, 896, 512, 45),
	fill = part(2, 947, 512, 30),
}) :: { [string]: Rect }

local BADGES: { [UiStyle.Tier]: string } = table.freeze({
	Common = "tray",
	Rare = "star",
	Epic = "goat",
	Legendary = "crown",
	Mythic = "brain",
})

-- The part that says a card's tier by shape.
function DraftArt.badge(tier: UiStyle.Tier): string
	return BADGES[tier]
end

function DraftArt.set(label: ImageLabel, name: string)
	local rect = assert(DraftArt.PARTS[name], name)
	label.Image = DraftArt.SHEET
	label.ImageRectOffset = rect.Min
	label.ImageRectSize = rect.Max - rect.Min
end

function DraftArt.label(name: string, parent: Instance, partName: string): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	DraftArt.set(label, partName)
	label.Parent = parent
	return label
end

return table.freeze(DraftArt)
