--!strict
-- The marks of a Curse thrown from the hand (#109): beside the crosshair (CurseMark), on the line that says why a card
-- came back (CardBar) and over heads (CardIcons). One 512 x 256 sheet, drawn by tools/art/hud/curse_marks.py.
-- Spec: tests/unit/client/ui/CardBar/CurseMark.spec.luau

local CurseArt = {}

CurseArt.SHEET = "rbxassetid://104168319814926" -- BonkDeck_CurseMarks (third_party/LICENSES.md)
CurseArt.SHEET_SIZE = Vector2.new(512, 256)
CurseArt.CELL = 128

-- The top left corner of each mark in the sheet, px.
CurseArt.PARTS = table.freeze({
	ready = Vector2.new(0, 0), -- hollow arrow
	hit = Vector2.new(128, 0), -- green arrow
	cant = Vector2.new(256, 0), -- dark X
	back = Vector2.new(384, 0), -- the card came back
	cursed = Vector2.new(0, 128), -- slime skull
	immune = Vector2.new(128, 128), -- the skull crossed out
}) :: { [string]: Vector2 }

-- The arrows are drawn pointing right; `flipped` turns one round.
function CurseArt.set(label: ImageLabel, part: string, flipped: boolean?)
	local corner = assert(CurseArt.PARTS[part], part)
	local cell = CurseArt.CELL
	label.Image = CurseArt.SHEET
	label.ImageRectOffset = if flipped then corner + Vector2.new(cell, 0) else corner
	label.ImageRectSize = Vector2.new(if flipped then -cell else cell, cell)
end

function CurseArt.label(name: string, parent: Instance, part: string): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	CurseArt.set(label, part)
	label.Parent = parent
	return label
end

return table.freeze(CurseArt)
