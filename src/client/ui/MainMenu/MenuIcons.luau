--!strict
-- The menu's 3D icons: nine Blender renders packed into one sheet, and the foil pack from the pack screen's (#111).
-- An icon always sits beside its word, never in place of it.

local PacksArt = require(script.Parent.Parent.Packs.PacksArt)

local SHEET = "rbxassetid://93281243363479"
local CELL, PAD, SIZE = 341, 2, 336 -- a 1024 sheet, three icons a side

-- In sheet order, left to right, top to bottom. The Store's bag shows only while the shop is on (ShopModel.ON_HOME).
local ORDER = { "Play", "Characters", "Cards", "Store", "Settings", "Home", "Back", "Locked", "Picked" }

-- The mode cards' pictures: a second sheet, three square cells in a row, in MenuModel.MODES order. It was
-- uploaded at 1536 x 512 and Roblox stores it at 1024 wide, so a cell is a third of 1024.
local MODE_SHEET = "rbxassetid://74085782859044"
local MODE_CELL = 1024 / 3
local MODE_ORDER = { "CafeteriaClash", "WarmUp", "PracticeRange" }

local MenuIcons = {}

export type Name =
	"Play"
	| "Characters"
	| "Cards"
	| "Store"
	| "Settings"
	| "Home"
	| "Back"
	| "Locked"
	| "Picked"
	| "Packs"

-- A square, decorative icon in `parent`; the caller places and sizes it.
function MenuIcons.add(parent: Instance, name: Name): ImageLabel
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	if name == "Packs" then -- the foil pack: the last picture of the pack screen's own sheet
		icon.Image = PacksArt.Emblems
		icon.ImageRectOffset, icon.ImageRectSize = Vector2.new(2, 1) * PacksArt.EmblemCell, PacksArt.EmblemCell
	else
		local index = (table.find(ORDER, name) :: number) - 1
		icon.Image = SHEET
		icon.ImageRectOffset = Vector2.new(index % 3 * CELL + PAD, index // 3 * CELL + PAD)
		icon.ImageRectSize = Vector2.new(SIZE, SIZE)
	end
	icon.ScaleType = Enum.ScaleType.Fit
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	icon.Active = false
	icon.Parent = parent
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
