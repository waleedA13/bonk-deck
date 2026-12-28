--!strict
-- A pack's card on a small phone (#111), where a usual UiKit card draws what it does smaller than MinText. The draft
-- cards' layout with their name band, in the tier's own frame: picture, name, what it does, then the rank. All shares
-- of the card, so PacksScreen may draw it at any size. It needs no pictures of its own: the frame's big badge is
-- covered with the frame's own paint, and a small one from Emblems takes its place.
-- Spec: tests/unit/client/ui/Packs/PacksPhoneCard.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local DraftArt = require(script.Parent.Parent.Draft.DraftArt)
local UiKit = require(script.Parent.Parent.UiKit)
local PacksArt = require(script.Parent.PacksArt)

local PacksPhoneCard = {}

local Colors = UiStyle.Colors

local FRAME = Vector2.new(512, 720) -- the tiers' frames, in px of their picture
local SCENE = { x = 74, y = 142, w = 364, h = 276 } -- the part of a frame behind the card's own picture
-- A strip of plain paint, rim and all, that every tier's frame has beside its badge; drawn twice, mirrored, over it.
local PAINT = { x = 126, y = 600, w = 38, from = 162, to = 350 }
local BADGE = { Common = 0, Rare = 1, Epic = 2, Legendary = 3, Mythic = 4 } :: { [string]: number }
local SMALLEST = 12 -- px: under MinText, but only a window smaller than any phone gets there (the spec has the sizes)

type Box = { left: number, top: number, right: number, bottom: number }

local function place(object: GuiObject, name: string, parent: Instance, z: number, box: Box)
	object.Name = name
	object.Position = UDim2.fromScale(box.left, box.top)
	object.Size = UDim2.fromScale(box.right - box.left, box.bottom - box.top)
	object.BorderSizePixel = 0
	object.ZIndex = z
	object.Active = false
	object.Interactable = false
	object.Parent = parent
end

local function round(object: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = object
end

local function panel(name: string, parent: Instance, z: number, box: Box, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = color
	place(frame, name, parent, z, box)
	round(frame, UDim.new(0.03, 0))
	return frame
end

-- Round on a card of any shape. `at` is its middle and `width` its share of the card's width.
local function dot(name: string, card: Frame, at: Vector2, width: number, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Position = UDim2.fromScale(at.X, at.Y)
	frame.Size = UDim2.fromScale(width, width)
	frame.SizeConstraint = Enum.SizeConstraint.RelativeXX
	frame.ZIndex = 3
	round(frame, UDim.new(0.5, 0))
	frame.Parent = card
	return frame
end

local function picture(name: string, parent: Instance, z: number, box: Box, id: string): ImageLabel
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Image = id
	place(image, name, parent, z, box)
	return image
end

local function words(name: string, parent: Instance, z: number, box: Box, most: number, text: string): TextLabel
	local label = UiKit.label(name, parent, most)
	place(label, name, parent, z, box)
	label.Text = text
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MinTextSize = SMALLEST
	end
	return label
end

-- Dark words on a light panel: no outline.
local function inked(label: TextLabel)
	label.TextWrapped = true
	label.TextColor3 = Colors.Ink
	local ink = label:FindFirstChildOfClass("UIStroke")
	if ink then
		ink:Destroy()
	end
end

-- The caller sizes and places the card, and puts its picture in ArtWindow (CardArt).
function PacksPhoneCard.new(name: string, parent: Instance, info: UiKit.CardInfo, memeMode: boolean): Frame
	local rarity = UiStyle.rarity(info.tier)
	local card = Instance.new("Frame")
	card.BackgroundColor3 = rarity.color
	place(card, name, parent, 1, { left = 0, top = 0, right = 1, bottom = 1 })
	round(card, UiKit.CARD_RADIUS)
	local edge = Instance.new("UIStroke")
	edge.Color = Colors.Ink
	edge.Thickness = UiStyle.Outline.CardFrame
	edge.Parent = card

	local top = if rarity.tier == "Epic" then 0.072 else 0.046 -- its frame has a crown's points
	local plate = panel("Plate", card, 1, { left = 0.058, top = top, right = 0.942, bottom = 0.857 }, rarity.color)
	local window =
		panel("ArtWindow", card, 2, { left = 0.064, top = top + 0.007, right = 0.936, bottom = 0.42 }, Colors.Text)
	local art = picture("Art", window, 2, { left = 0.02, top = 0, right = 0.98, bottom = 0.92 }, "")
	art.ScaleType = Enum.ScaleType.Fit

	-- shortcut: a tier without a frame (none of its cards exist yet) is a flat card in its colour, as in UiKit. When one
	-- comes, give its longer rank word room too: "Aura Farmer" would touch its four dots on the smallest phone
	local id = UiKit.CARD_PICTURES[rarity.tier]
	if id then
		local frame = picture("Picture", card, 0, { left = 0, top = 0, right = 1, bottom = 1 }, id)
		frame.ImageTransparency = 1 -- unseen until it has loaded, so a slow one leaves the flat card
		local half = (PAINT.to - PAINT.from) / 2
		local paints: { ImageLabel } = {}
		for i, side in { "Left", "Right" } do
			local left = (PAINT.from + half * (i - 1)) / FRAME.X
			local paint = picture(`Paint{side}`, frame, 1, {
				left = left,
				top = PAINT.y / FRAME.Y,
				right = left + half / FRAME.X,
				bottom = 1,
			}, id)
			local mirrored = i == 2
			paint.ImageRectOffset = Vector2.new(PAINT.x + (if mirrored then PAINT.w else 0), PAINT.y)
			paint.ImageRectSize = Vector2.new(if mirrored then -PAINT.w else PAINT.w, FRAME.Y - PAINT.y)
			table.insert(paints, paint)
		end
		local scene = picture("Scene", window, 1, { left = 0, top = 0, right = 1, bottom = 1 }, id)
		scene.ImageRectOffset = Vector2.new(SCENE.x, SCENE.y)
		scene.ImageRectSize = Vector2.new(SCENE.w, SCENE.h)
		round(scene, UDim.new(0.03, 0))
		table.insert(paints, scene)
		for _, paint in paints do
			paint.Visible = false
		end
		task.spawn(function()
			if UiKit.fetch(frame) and frame.Parent then
				frame.ImageTransparency = 0
				card.BackgroundTransparency = 1
				edge.Enabled = false
				plate.BackgroundColor3 = Colors.Ink -- its edge is the line around the picture and the paper
				for _, paint in paints do
					paint.Visible = true
				end
			end
		end)
	end

	panel("Paper", card, 2, { left = 0.064, top = 0.54, right = 0.936, bottom = 0.85 }, UiStyle.World.CreamFloor)
	local effect = string.gsub(info.effect or "", "(%d%%?) (%a)", "%1\u{A0}%2") -- "3 s" stays on one line
	inked(words("Effect", card, 3, { left = 0.068, top = 0.566, right = 0.932, bottom = 0.843 }, 20, effect))
	local band = picture("Band", card, 3, { left = 0, top = 0.368, right = 1, bottom = 0.558 }, "")
	DraftArt.set(band, "banner")
	inked(words("Name", band, 1, { left = 0.05, top = 0.12, right = 0.95, bottom = 0.88 }, 22, info.name))

	dot("Disc", card, Vector2.new(0.1575, 0.906), 0.175, Colors.Ink) -- so a grey cap stands out on a grey card
	local badge = picture("Badge", card, 3, { left = 0.07, top = 0.85, right = 0.245, bottom = 0.96 }, PacksArt.Emblems)
	badge.ScaleType = Enum.ScaleType.Fit
	local cell = BADGE[rarity.tier]
	badge.ImageRectSize = PacksArt.EmblemCell
	badge.ImageRectOffset = PacksArt.EmblemCell * Vector2.new(cell % 3, cell // 3)
	local word = UiStyle.tierName(rarity.tier, memeMode)
	local tier = words("Tier", card, 3, { left = 0.26, top = 0.86, right = 0.72, bottom = 0.95 }, 17, word)
	tier.TextXAlignment = Enum.TextXAlignment.Left

	-- One lit dot per rank step, of three or as many as the rank has.
	local dots = math.max(3, rarity.pips)
	for i = 1, dots do
		local lit = if i <= rarity.pips then Colors.Text else Colors.Panel
		local pip = dot(`Pip{i}`, card, Vector2.new(0.9 - (dots - i) * 0.062, 0.905), 0.044, lit)
		local ring = Instance.new("UIStroke")
		ring.Color = Colors.Ink
		ring.Thickness = 1.5
		ring.Parent = pip
	end
	return card
end

return table.freeze(PacksPhoneCard)
