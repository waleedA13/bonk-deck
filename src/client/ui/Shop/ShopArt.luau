--!strict
-- The shop's pictures: one Blender scene of our own, cut into the pieces ShopScene moves. The numbers come from the
-- cutter, each piece's place on its sheet in px, then its middle and its size in the scene's units.

local ShopArt = {}

-- Not uploaded yet: until then the page shows only its wall, counter, names and buttons. The trays and the bits of
-- cheese and toast are cut out of their items' pictures until the scene is rendered once more, each on its own.
ShopArt.SHEETS = {
	back1 = "",
	back2 = "",
	pieces1 = "",
	pieces2 = "",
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
ShopArt.TRAY = cell("pieces2", 420, 701, 343, 258, 0, 0, 3.089, 2.319)

-- What flies out of each item in the show after a purchase: its own bits, nothing else, as nothing else was bought.
ShopArt.BITS = table.freeze({
	PopQuiz = { "kernel1", "kernel2", "kernel4", "kernel5" }, -- without the big one, which smiles
	BigCheese = { "bitCheese" },
	Toasted = { "bitToast" },
}) :: { [string]: { string } }

-- The show's other pictures are the home screen's (LunchScene.SHEETS): its star, and Capy raising his fist.
ShopArt.SHOW = table.freeze({
	star = cell("Glow", 2, 2, 593, 377, 0, 0, 6.271, 3.986),
	fistLow = cell("Capy1", 683, 342, 339, 339, 8.077, 5.905, 5.5, 5.5),
	fistMid = cell("Capy1", 342, 342, 339, 339, 8.077, 5.905, 5.5, 5.5),
	fistHigh = cell("Capy1", 683, 1, 339, 339, 8.077, 5.905, 5.5, 5.5),
}) :: { [string]: Cell }

ShopArt.CELLS = table.freeze({
	back1 = cell("back1", 0, 0, 1024, 994, -7.103, 6.103, 14.205, 13.795),
	back2 = cell("back2", 0, 0, 1024, 994, 7.103, 6.103, 14.205, 13.795),
	bitCheese = cell("pieces1", 836, 700, 60, 60, 0, 0, 0.769, 0.769),
	bitToast = cell("pieces1", 60, 520, 60, 40, 0, 0, 0.769, 0.513),
	bell = cell("pieces1", 246, 518, 150, 109, 6.205, 3.647, 1.923, 1.397),
	ding = cell("pieces2", 0, 707, 263, 84, 6.237, 4.231, 3.372, 1.077),
	itemBigCheese = cell("pieces1", 774, 690, 246, 224, -7.359, 4.974, 3.154, 2.872),
	itemPopQuiz = cell("pieces2", 145, 377, 273, 328, -2.660, 5.564, 3.500, 4.205),
	itemToasted = cell("pieces1", 0, 518, 244, 281, 2.269, 5.340, 3.128, 3.603),
	kernel1 = cell("pieces2", 914, 453, 72, 74, -4.423, 6.628, 0.923, 0.949),
	kernel2 = cell("pieces2", 914, 370, 76, 81, -1.282, 7.237, 0.974, 1.038),
	kernel3 = cell("pieces2", 914, 603, 63, 65, -0.865, 5.776, 0.808, 0.833),
	kernel4 = cell("pieces2", 914, 529, 70, 72, -4.436, 4.333, 0.897, 0.923),
	kernel5 = cell("pieces1", 246, 629, 67, 64, -2.558, 7.436, 0.859, 0.821),
	lamp = cell("pieces1", 0, 0, 433, 516, -2.045, 9.692, 5.551, 6.615),
	leafCheese = cell("pieces1", 853, 0, 97, 343, -9.571, 5.327, 1.244, 4.397),
	leafPopL = cell("pieces2", 0, 0, 71, 382, -5.250, 5.526, 0.910, 4.897),
	leafPopR = cell("pieces2", 73, 0, 70, 381, 0.128, 5.532, 0.897, 4.885),
	leafToast = cell("pieces1", 853, 345, 91, 343, 4.429, 5.327, 1.167, 4.397),
	pose1 = cell("pieces1", 435, 0, 416, 374, 8.115, 5.551, 5.333, 4.795),
	pose2 = cell("pieces2", 145, 0, 418, 375, 8.128, 5.558, 5.359, 4.808),
	shutCheese = cell("pieces2", 565, 370, 347, 329, -7.237, 5.340, 4.449, 4.218),
	shutPopL = cell("pieces2", 565, 0, 221, 368, -3.904, 5.538, 2.833, 4.718),
	shutPopR = cell("pieces2", 788, 0, 222, 368, -1.205, 5.538, 2.846, 4.718),
	shutToast = cell("pieces1", 435, 376, 337, 329, 2.186, 5.340, 4.321, 4.218),
	trayBigCheese = cell("pieces1", 774, 840, 246, 74, -7.359, 4.012, 3.154, 0.949),
	trayPopQuiz = cell("pieces2", 145, 641, 273, 64, -2.660, 3.872, 3.500, 0.821),
	trayToasted = cell("pieces1", 0, 725, 244, 74, 2.269, 4.013, 3.128, 0.949),
}) :: { [string]: Cell }

return ShopArt
