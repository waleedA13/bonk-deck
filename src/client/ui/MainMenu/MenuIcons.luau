--!strict
-- The menu's 3D icons: nine Blender renders packed into one sheet, so the whole set is a single texture.
-- An icon always sits beside its word, never in place of it.

local SHEET = "rbxassetid://93281243363479"
local CELL, PAD, SIZE = 341, 2, 336 -- a 1024 sheet, three icons a side

-- In sheet order, left to right, top to bottom.
local ORDER = { "Play", "Characters", "Cards", "Store", "Settings", "Home", "Back", "Locked", "Picked" }

local MenuIcons = {}

export type Name = "Play" | "Characters" | "Cards" | "Store" | "Settings" | "Home" | "Back" | "Locked" | "Picked"

-- A square, decorative icon in `parent`; the caller places and sizes it.
function MenuIcons.add(parent: Instance, name: Name): ImageLabel
	local index = (table.find(ORDER, name) :: number) - 1
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Image = SHEET
	icon.ImageRectOffset = Vector2.new(index % 3 * CELL + PAD, index // 3 * CELL + PAD)
	icon.ImageRectSize = Vector2.new(SIZE, SIZE)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	icon.Active = false
	icon.Parent = parent
	return icon
end

return MenuIcons
