--!strict
-- Card pictures (#17, approved by shakoifish-dotcom 2026-12-14): 11 original icons modelled and rendered in
-- Blender, packed into one sheet so the whole set is a single texture. Cell order is left to right, top to bottom.
-- Sources (the .blend, GLBs and build script) are not in the repo yet; see HANDOFF §3.

local CardArt = {}

-- Group-owned Image (Risotto Games); its Decal is 111527096132539. Left empty, cards keep their plain art window.
CardArt.SHEET = "rbxassetid://86616885794762"
CardArt.CELL = 256
CardArt.SHEET_SIZE = Vector2.new(1024, 768)
CardArt.ORDER = table.freeze({
	"Zoomies",
	"ExtraCrispy",
	"BiggerMag",
	"FastHands",
	"MoonShoes",
	"RocketNoodles",
	"SpamClicker",
	"ThiccSkin",
	"TripleJump",
	"VampireFangs",
	"BananaDrop",
})

local COLUMNS = CardArt.SHEET_SIZE.X // CardArt.CELL

-- Where a card's picture starts in the sheet (px), or nil for a card with no picture yet.
function CardArt.rect(cardId: string): Vector2?
	local index = table.find(CardArt.ORDER, cardId)
	if index == nil then
		return nil
	end
	local i = index - 1
	return Vector2.new(i % COLUMNS, i // COLUMNS) * CardArt.CELL
end

-- Put the card's picture in `window` (a UiKit card's ArtWindow), filling it, and hide the window's white fill and
-- outline so the picture sits straight on the tier colour. Returns false, and leaves the window as it was, when
-- there is no sheet or no picture for this card.
function CardArt.apply(window: GuiObject, cardId: string): boolean
	local offset = CardArt.rect(cardId)
	if offset == nil or CardArt.SHEET == "" then
		return false
	end
	local image = Instance.new("ImageLabel")
	image.Name = "Art"
	image.BackgroundTransparency = 1
	image.Image = CardArt.SHEET
	image.ImageRectOffset = offset
	image.ImageRectSize = Vector2.new(CardArt.CELL, CardArt.CELL)
	image.ScaleType = Enum.ScaleType.Fit
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(1, 1)
	image.ZIndex = window.ZIndex + 1
	image.Parent = window
	window.BackgroundTransparency = 1
	for _, edge in window:GetChildren() do
		if edge:IsA("UIStroke") then
			edge.Enabled = false
		end
	end
	return true
end

return table.freeze(CardArt)
