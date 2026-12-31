--!strict
-- The shop's own pictures: the three items on one sheet, 1024 x 772. Original art, drawn for the School Lockers page.

local ShopArt = {}

ShopArt.SHEET = "" -- not uploaded yet: until then the lockers show no item

export type Cell = { x: number, y: number, w: number, h: number }

ShopArt.CELLS = table.freeze({
	PopQuiz = { x = 2, y = 2, w = 600, h = 716 },
	BigCheese = { x = 606, y = 2, w = 400, h = 372 },
	Toasted = { x = 606, y = 378, w = 400, h = 390 },
}) :: { [string]: Cell }

-- The yellow burst behind the big item: the shaded spikes the Characters page draws, white, tinted by whoever draws it.
ShopArt.BURST = "rbxassetid://120250045766161"

-- Item `id`'s picture in `parent`, whole, as big as its box allows.
function ShopArt.add(parent: Instance, id: string): ImageLabel
	local cell = ShopArt.CELLS[id]
	local image = Instance.new("ImageLabel")
	image.Name = "Item"
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(1, 1)
	image.Image = ShopArt.SHEET
	image.ImageRectOffset = Vector2.new(cell.x, cell.y)
	image.ImageRectSize = Vector2.new(cell.w, cell.h)
	image.ScaleType = Enum.ScaleType.Fit
	image.Active = false
	image.Parent = parent
	return image
end

return ShopArt
