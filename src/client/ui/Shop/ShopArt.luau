--!strict
-- The shop's pictures: one Blender scene of our own, cut into the pieces ShopScene moves. The numbers come from the
-- cutter, each piece's place on its sheet in px, then its middle and its size in the scene's units.

local ShopArt = {}

-- Not uploaded yet: until then the page shows only its wall, counter, names and buttons.
ShopArt.SHEETS = {
	back1 = "",
	back2 = "",
	pieces1 = "",
	pieces2 = "",
} :: { [string]: string }

export type Cell = { sheet: string, px: Vector2, size: Vector2, x: number, z: number, w: number, h: number }

-- The room's own colours, past the edges of its picture.
ShopArt.WALL = Color3.fromRGB(121, 221, 217)
ShopArt.COUNTER = Color3.fromRGB(47, 160, 245)

ShopArt.DOORS = table.freeze({
	{ name = "PopL", hinge = "Left" },
	{ name = "PopR", hinge = "Right" },
	{ name = "Cheese", hinge = "Left" },
	{ name = "Toast", hinge = "Right" },
})

local function cell(
	sheet: string,
	left: number,
	top: number,
	wide: number,
	tall: number,
	x: number,
	z: number,
	w: number,
	h: number
): Cell
	return { sheet = sheet, px = Vector2.new(left, top), size = Vector2.new(wide, tall), x = x, z = z, w = w, h = h }
end

-- SHOP's tray on the home screen (LunchScene): the lunch trays' own picture in purple.
ShopArt.TRAY = cell("pieces1", 0, 0, 8, 8, 0, 0, 3.089, 2.319)

ShopArt.CELLS = table.freeze({
	back1 = cell("back1", 0, 0, 8, 8, -7.1, 6.1, 14.2, 13.8),
	back2 = cell("back2", 0, 0, 8, 8, 7.1, 6.1, 14.2, 13.8),
	bell = cell("pieces1", 0, 0, 8, 8, 6.2, 3.7, 1.8, 1.2),
	ding = cell("pieces1", 0, 0, 8, 8, 6.2, 4.6, 2.8, 1.4),
	itemBigCheese = cell("pieces1", 0, 0, 8, 8, -7.6, 5.4, 2.6, 3),
	itemPopQuiz = cell("pieces1", 0, 0, 8, 8, -2.55, 6, 3.2, 4.2),
	itemToasted = cell("pieces1", 0, 0, 8, 8, 2.2, 5.6, 2.9, 3.4),
	kernel1 = cell("pieces1", 0, 0, 8, 8, -4.1, 7.2, 0.9, 0.9),
	kernel2 = cell("pieces1", 0, 0, 8, 8, -0.7, 7.4, 0.9, 0.9),
	kernel3 = cell("pieces1", 0, 0, 8, 8, -0.6, 5.9, 0.9, 0.9),
	kernel4 = cell("pieces1", 0, 0, 8, 8, -4.2, 5, 0.9, 0.9),
	kernel5 = cell("pieces1", 0, 0, 8, 8, -1.9, 7.9, 0.9, 0.9),
	lamp = cell("pieces1", 0, 0, 8, 8, -2.4, 9, 3, 8),
	leafCheese = cell("pieces1", 0, 0, 8, 8, -9.7, 5.3, 1, 4.4),
	leafPopL = cell("pieces1", 0, 0, 8, 8, -5.4, 5.5, 1, 4.9),
	leafPopR = cell("pieces1", 0, 0, 8, 8, 0.5, 5.5, 1, 4.9),
	leafToast = cell("pieces1", 0, 0, 8, 8, 4.6, 5.3, 1, 4.4),
	pose1 = cell("pieces1", 0, 0, 8, 8, 8, 5.3, 6, 5.5),
	pose2 = cell("pieces1", 0, 0, 8, 8, 8, 5.2, 6, 5.3),
	shutCheese = cell("pieces1", 0, 0, 8, 8, -7.1, 5.35, 4.1, 4),
	shutPopL = cell("pieces1", 0, 0, 8, 8, -3.75, 5.55, 2.5, 4.4),
	shutPopR = cell("pieces1", 0, 0, 8, 8, -1.25, 5.55, 2.5, 4.4),
	shutToast = cell("pieces1", 0, 0, 8, 8, 2.1, 5.35, 4.1, 4),
}) :: { [string]: Cell }

return ShopArt
