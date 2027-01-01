--!strict
-- The shop's pictures: one Blender scene of our own, cut into the pieces ShopScene moves. The numbers come from the
-- cutter, each piece's place on its sheet in px, then its middle and its size in the scene's units.

local ShopArt = {}

-- Uploaded privately for the group (2026-12-31), 1024 x 1024 each.
ShopArt.SHEETS = {
	back1 = "rbxassetid://107903115245576",
	back2 = "rbxassetid://90266596499765",
	pieces1 = "rbxassetid://108152065221619",
	pieces2 = "rbxassetid://129552807768894",
} :: { [string]: string }

export type Cell = { sheet: string, px: Vector2, size: Vector2, x: number, z: number, w: number, h: number }

-- The room's own colours, past the edges of its picture.
ShopArt.WALL = Color3.fromRGB(101, 191, 195)
ShopArt.COUNTER = Color3.fromRGB(57, 160, 244)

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
ShopArt.TRAY = cell("pieces2", 0, 682, 343, 258, 0, 0, 3.089, 2.319)

-- What flies out of each item in the show after a purchase: its own bits, nothing else, as nothing else was bought.
ShopArt.BITS = table.freeze({
	PopQuiz = { "kernel1", "kernel2", "kernel4", "kernel5" }, -- without the big one, which smiles
	BigCheese = { "bitCheese" },
	Toasted = { "bitToast" },
}) :: { [string]: { string } }

-- The show's other pictures are the home screen's (LunchScene.SHEETS): its star, and Capy raising his fist. His five
-- pictures, pose1 and pose2 too, are cut off where the counter's far edge hides him.
ShopArt.SHOW = table.freeze({
	star = cell("Glow", 2, 2, 593, 377, 0, 0, 6.271, 3.986),
	fistLow = cell("Capy1", 683, 342, 339, 322, 8.077, 6.043, 5.5, 5.224),
	fistMid = cell("Capy1", 342, 342, 339, 322, 8.077, 6.043, 5.5, 5.224),
	fistHigh = cell("Capy1", 683, 1, 339, 322, 8.077, 6.043, 5.5, 5.224),
}) :: { [string]: Cell }

ShopArt.CELLS = table.freeze({
	back1 = cell("back1", 0, 0, 1024, 994, -7.103, 6.103, 14.205, 13.795),
	back2 = cell("back2", 0, 0, 1024, 994, 7.103, 6.103, 14.205, 13.795),
	bell = cell("pieces1", 274, 670, 150, 109, 6.205, 3.647, 1.923, 1.397),
	bitCheese = cell("pieces2", 914, 520, 91, 65, -0.019, 6.019, 1.167, 0.833),
	bitToast = cell("pieces2", 914, 587, 81, 65, 0.006, 6.019, 1.038, 0.833),
	ding = cell("pieces2", 622, 701, 263, 84, 6.237, 4.231, 3.372, 1.077),
	itemBigCheese = cell("pieces2", 345, 701, 275, 201, -7.301, 5.135, 3.526, 2.577),
	itemPopQuiz = cell("pieces2", 145, 377, 224, 303, -2.974, 5.724, 2.872, 3.885),
	itemToasted = cell("pieces1", 0, 516, 272, 266, 2.244, 5.603, 3.487, 3.410),
	kernel1 = cell("pieces2", 914, 370, 72, 74, -4.423, 6.628, 0.923, 0.949),
	kernel2 = cell("pieces2", 914, 654, 74, 64, -1.282, 7.269, 0.949, 0.821),
	kernel3 = cell("pieces1", 274, 516, 139, 152, -1.096, 4.897, 1.782, 1.949),
	kernel4 = cell("pieces2", 914, 446, 70, 72, -4.436, 4.333, 0.897, 0.923),
	kernel5 = cell("pieces1", 426, 707, 66, 63, -2.564, 7.429, 0.846, 0.808),
	lamp = cell("pieces1", 0, 0, 429, 514, -2.071, 9.705, 5.500, 6.590),
	leafCheese = cell("pieces1", 849, 0, 97, 343, -9.571, 5.327, 1.244, 4.397),
	leafPopL = cell("pieces2", 0, 0, 71, 382, -5.250, 5.526, 0.910, 4.897),
	leafPopR = cell("pieces2", 73, 0, 70, 381, 0.128, 5.532, 0.897, 4.885),
	leafToast = cell("pieces1", 849, 345, 91, 343, 4.429, 5.327, 1.167, 4.397),
	pose1 = cell("pieces1", 431, 0, 416, 352, 8.115, 5.692, 5.333, 4.513),
	pose2 = cell("pieces2", 145, 0, 418, 353, 8.128, 5.699, 5.359, 4.526),
	shutCheese = cell("pieces2", 565, 370, 347, 329, -7.237, 5.340, 4.449, 4.218),
	shutPopL = cell("pieces2", 565, 0, 221, 368, -3.904, 5.538, 2.833, 4.718),
	shutPopR = cell("pieces2", 788, 0, 222, 368, -1.205, 5.538, 2.846, 4.718),
	shutToast = cell("pieces1", 431, 376, 337, 329, 2.186, 5.340, 4.321, 4.218),
	trayBigCheese = cell("pieces1", 770, 690, 244, 82, -7.321, 4.064, 3.128, 1.051),
	trayPopQuiz = cell("pieces1", 494, 707, 265, 62, -2.609, 3.859, 3.397, 0.795),
	trayToasted = cell("pieces1", 494, 771, 242, 59, 2.077, 3.891, 3.103, 0.756),
}) :: { [string]: Cell }

return ShopArt
