--!strict
-- Card pictures (#17, approved by shakoifish-dotcom 2026-12-14): 11 original icons modelled and rendered in
-- Blender, packed into one sheet so the whole set is a single texture. Cell order is left to right, top to bottom.
-- Sources (the .blend, GLBs and build script) are not in the repo yet; see HANDOFF §3.
-- A card file's own `image` (#10, drawn here since #83) wins over its sheet cell.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Cards)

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

export type Picture = { image: string, offset: Vector2, size: Vector2 }

-- What to draw for a card: its own `image` (#10) uncropped, else its sheet cell, else nil (plain window). The whole
-- sheet never counts as a card's own image, because it would show every other card's picture.
function CardArt.picture(cardId: string, card: { image: string? }?): Picture?
	local own = card and card.image
	if own and own ~= CardArt.SHEET then
		return { image = own, offset = Vector2.zero, size = Vector2.zero }
	end
	local offset = CardArt.rect(cardId)
	if offset == nil or CardArt.SHEET == "" then
		return nil
	end
	return { image = CardArt.SHEET, offset = offset, size = Vector2.new(CardArt.CELL, CardArt.CELL) }
end

-- Per image: loaded, or the windows waiting while it loads. A loaded image is never preloaded again; a failed load
-- forgets its waiting list, so the next redraw tries again.
local loaded: { [string]: boolean } = {}
local waiting: { [string]: { GuiObject } } = {}

local function setPlain(window: GuiObject, plain: boolean)
	window.BackgroundTransparency = if plain then 0 else 1
	for _, edge in window:GetChildren() do
		if edge:IsA("UIStroke") then
			edge.Enabled = plain
		end
	end
end

-- Hides the plain window only if it still shows `image`: windows are reused, and may have moved on to another card.
local function reveal(window: GuiObject, image: string)
	local label = window:FindFirstChild("Art")
	if label and label:IsA("ImageLabel") and label.Image == image then
		setPlain(window, false)
	end
end

-- Load `image` through `label`, then reveal every window waiting on it.
local function fetch(image: string, label: ImageLabel, windows: { GuiObject })
	waiting[image] = windows
	task.spawn(function()
		local ok = false
		-- Pass the label, not the id: preloading the bare id reports Failure for this image (seen in Studio)
		-- pcall: a throw would otherwise leave `waiting` set, and this image would never be tried again
		pcall(ContentProvider.PreloadAsync, ContentProvider, { label }, function(_, status)
			ok = ok or status == Enum.AssetFetchStatus.Success
		end)
		waiting[image] = nil
		loaded[image] = ok
		if ok then
			for _, w in windows do
				reveal(w, image)
			end
		end
	end)
end

-- Show the card's picture in `window` (a UiKit card's ArtWindow), on the "Art" label UiKit already puts there. The
-- window's white fill and outline go away once that picture has loaded, so a slow or failed load still shows the
-- plain window. Returns false, and leaves the window as it was, when the card has no picture.
function CardArt.apply(window: GuiObject, cardId: string): boolean
	local picture = CardArt.picture(cardId, Cards.get(cardId))
	local label = window:FindFirstChild("Art")
	if picture == nil or label == nil or not label:IsA("ImageLabel") then
		return false
	end
	-- Set all three every time: a reused label must not keep the last card's crop.
	label.ImageRectOffset = picture.offset
	label.ImageRectSize = picture.size
	label.Image = picture.image

	local image = picture.image
	setPlain(window, not loaded[image])
	if loaded[image] then
		return true
	end
	if waiting[image] then
		table.insert(waiting[image], window)
		return true
	end
	fetch(image, label, { window })
	return true
end

-- Start loading every card's picture that isn't loaded or loading yet, so a card that appears later (the play
-- effect, #138) shows its picture at once. A downloaded picture still showed a few frames late the first time it was
-- drawn (seen in Studio), so each one is also drawn once, 1 px and nearly clear, for a few seconds. Returns how many
-- loads it started.
function CardArt.preload(): number
	local player = Players.LocalPlayer
	local warm = Instance.new("ScreenGui")
	warm.Name = "CardArtWarm"
	warm.Parent = player and player:FindFirstChildOfClass("PlayerGui") -- none in tests: then it is never drawn
	local started = 0
	for _, card in Cards.all() do
		local picture = CardArt.picture(card.id, card)
		if picture and not loaded[picture.image] and not waiting[picture.image] then
			local label = Instance.new("ImageLabel")
			label.Size = UDim2.fromOffset(1, 1)
			label.BackgroundTransparency = 1
			label.ImageTransparency = 0.99
			label.Image = picture.image
			label.Parent = warm
			fetch(picture.image, label, {})
			started += 1
		end
	end
	-- shortcut: a fixed 10 s, not "after every load and its first draw"; a slower load just warms on first play
	task.delay(10, warm.Destroy, warm)
	return started
end

return table.freeze(CardArt)
