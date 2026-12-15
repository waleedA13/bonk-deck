--!strict
-- Card pictures (#17, approved by shakoifish-dotcom 2026-12-14): 11 original icons modelled and rendered in
-- Blender, packed into one sheet so the whole set is a single texture. Cell order is left to right, top to bottom.
-- Sources (the .blend, GLBs and build script) are not in the repo yet; see HANDOFF §3.

local ContentProvider = game:GetService("ContentProvider")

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

local sheetReady = false

local function hideWindow(window: GuiObject)
	window.BackgroundTransparency = 1
	for _, edge in window:GetChildren() do
		if edge:IsA("UIStroke") then
			edge.Enabled = false
		end
	end
end

-- Show the card's picture in `window` (a UiKit card's ArtWindow), on the "Art" label UiKit already puts there. The
-- window's white fill and outline go away once the picture has loaded, so a slow or failed load still shows the plain
-- window. Returns false, and leaves the window as it was, when there is no sheet or no picture for this card.
function CardArt.apply(window: GuiObject, cardId: string): boolean
	local offset = CardArt.rect(cardId)
	local image = window:FindFirstChild("Art")
	if offset == nil or CardArt.SHEET == "" or image == nil or not image:IsA("ImageLabel") then
		return false
	end
	image.ImageRectOffset = offset
	image.ImageRectSize = Vector2.new(CardArt.CELL, CardArt.CELL)
	image.Image = CardArt.SHEET

	if sheetReady then
		hideWindow(window)
	else
		task.spawn(function()
			-- Pass the label, not the id: preloading the bare id reports Failure for this image (seen in Studio)
			ContentProvider:PreloadAsync({ image }, function(_, status)
				sheetReady = sheetReady or status == Enum.AssetFetchStatus.Success
			end)
			if sheetReady then
				hideWindow(window)
			end
		end)
	end
	return true
end

return table.freeze(CardArt)
