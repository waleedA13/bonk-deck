--!strict
-- The menu's 3D icons: nine Blender renders packed into one sheet, so the whole set is a single texture.
-- An icon always sits beside its word, never in place of it.

local SHEET = "rbxassetid://93281243363479"
local CELL, PAD, SIZE = 341, 2, 336 -- a 1024 sheet, three icons a side

-- In sheet order, left to right, top to bottom.
local ORDER = { "Play", "Characters", "Cards", "Store", "Settings", "Home", "Back", "Locked", "Picked" }

-- The Store's item icons: a second sheet, four across and three down in 256 cells (1024 x 768).
local ITEM_SHEET = "rbxassetid://137553696664570"
local ITEM_CELL, ITEM_PAD, ITEM_SIZE = 256, 2, 252
local ITEM_ORDER = {
	"skin_yapsalot_gold",
	"skin_capy_pool",
	"weapon_golden_chicken",
	"weapon_neon_noodle",
	"ko_confetti",
	"ko_rubber_ducks",
	"ko_bruh_cloud",
	"cardback_lunch_tray",
	"cardback_pizza",
	"private_server",
}

-- The mode cards' pictures: a third sheet, three square cells in a row, in MenuModel.MODES order. It was
-- uploaded at 1536 x 512 and Roblox stores it at 1024 wide, so a cell is a third of 1024.
local MODE_SHEET = "rbxassetid://74085782859044"
local MODE_CELL = 1024 / 3
local MODE_ORDER = { "CafeteriaClash", "WarmUp", "PracticeRange" }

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

-- A Store item's square icon in `parent`, by its MenuModel.SHELVES id; the caller places and sizes it.
function MenuIcons.item(parent: Instance, id: string): ImageLabel
	local index = (assert(table.find(ITEM_ORDER, id), id) :: number) - 1
	local icon = MenuIcons.add(parent, "Play")
	icon.Image = ITEM_SHEET
	icon.ImageRectOffset = Vector2.new(index % 4 * ITEM_CELL + ITEM_PAD, index // 4 * ITEM_CELL + ITEM_PAD)
	icon.ImageRectSize = Vector2.new(ITEM_SIZE, ITEM_SIZE)
	return icon
end

-- A mode card's picture in `parent`, by its MenuModel.MODES id; the caller places and sizes it.
function MenuIcons.mode(parent: Instance, id: string): ImageLabel
	local index = (assert(table.find(MODE_ORDER, id), id) :: number) - 1
	local icon = MenuIcons.add(parent, "Play")
	icon.Image = MODE_SHEET
	icon.ImageRectOffset = Vector2.new(index * MODE_CELL, 0)
	icon.ImageRectSize = Vector2.new(MODE_CELL, MODE_CELL)
	return icon
end

-- The Warm-Up card's robot, for a bot's face elsewhere (Fighters.headshot).
MenuIcons.ROBOT = table.freeze({
	image = MODE_SHEET,
	offset = Vector2.new(MODE_CELL, 0),
	size = Vector2.new(MODE_CELL, MODE_CELL),
})

return MenuIcons
