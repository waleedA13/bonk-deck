--!strict
-- The map vote screen (#129, layout A "Duel", chosen by shakoifish-dotcom): two lunch tray cards facing off over a
-- blue and purple wash on the world, a ketchup and mustard VS burst between them and a round countdown on top. Each
-- card shows its map's picture, its name and its vote count; this player's pick wears their own headshot. When the
-- vote closes the winner grows with a gold outline and a NEXT! banner, and the other card dims. Every state is
-- drawn, never only heard.
-- A waiting pack stands beside the cards with OPEN PACK, or SAVED IN PACKS once no opening fits before the fight.
-- Images are MapVoteArt's; the rays and rings are AwardsFx's (plain frames, off under Reduced Motion). It only draws
-- what MapVoteModel holds; MapVoteController feeds it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local AwardsFx = require(script.Parent.Parent.Awards.AwardsFx)
local MapVoteArt = require(script.Parent.MapVoteArt)
local MapVoteModel = require(script.Parent.MapVoteModel)

local Colors = UiStyle.Colors
local GOLD = Colors.Action
local CENTRE = Vector2.new(0.5, 0.5)
local TILT = MapVoteModel.TILT
local PUNCH, ROSE = Color3.fromRGB(224, 32, 122), Color3.fromRGB(255, 126, 182) -- OPEN PACK, as on the awards' bar
local PACK_TALL = 1.16 -- the pack over its button, as a share of their width
local PACK_TILT = 8
local CARD_RADIUS = UDim.new(0.115, 0) -- the tray art's own corner

-- All player-facing words in one place for translation; map names come from the map's `DisplayName`.
local WORDS = table.freeze({
	title = "NEXT MAP?",
	decided = "NEXT MAP",
	tie = "TIE!",
	versus = "VS",
	next = "NEXT!",
	Open = "OPEN\nPACK",
	Saved = "SAVED IN\nPACKS",
})

export type Card = {
	button: TextButton,
	tray: ImageLabel,
	picture: ImageLabel,
	name: TextLabel,
	scale: UIScale,
	stroke: UIStroke,
	count: TextLabel,
	countScale: UIScale,
	you: GuiObject,
	dim: Frame,
}

export type Pack = {
	holder: Frame, -- the only piece to place: the rest is a share of it
	button: TextButton,
	art: ImageButton, -- a press on the pack itself counts too
	words: TextLabel,
	count: TextLabel,
	sway: Tween,
	state: MapVoteModel.Pack?,
}

export type Screen = {
	gui: ScreenGui,
	backdrop: ScreenGui, -- its own gui: the dim runs under the top bar and notches, the cards stay clear of them
	cards: { Card },
	title: TextLabel,
	timer: TextLabel,
	clock: GuiObject,
	versus: GuiObject,
	stamp: GuiObject,
	pack: Pack,
	grow: number, -- the winner's scale
	reducedMotion: boolean,
	fx: AwardsFx.AwardsFx,
}

local MapVoteScreen = {}

MapVoteScreen.LAYER = 18 -- over the HUD (10) and the pop-ups (12), under the main menu (20)

local function place(object: GuiObject, x: number, y: number, w: number, h: number)
	object.AnchorPoint = CENTRE
	object.Position = UDim2.fromScale(x, y)
	object.Size = UDim2.fromScale(w, h)
end

local function round(object: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = object
end

local function outline(object: GuiObject, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = object
	return s
end

local function tween(object: Instance, seconds: number, style: Enum.EasingStyle, goal: { [string]: any })
	TweenService:Create(object, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), goal):Play()
end

local function image(name: string, parent: Instance, id: string): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Active = false
	label.Image = id
	label.ScaleType = Enum.ScaleType.Fit
	label.Parent = parent
	return label
end

-- A picture with a word the game writes over its blank middle.
local function badge(name: string, parent: Instance, id: string, word: string, size: number): ImageLabel
	local picture = image(name, parent, id)
	local label = UiKit.label("Word", picture, size)
	place(label, 0.5, 0.5, 0.6, 0.45)
	label.Text = word
	return picture
end

-- Ink words on something light: no outline.
function MapVoteScreen.inkLabel(name: string, parent: Instance, size: number): TextLabel
	local label = UiKit.label(name, parent, size)
	label.TextColor3 = Colors.Ink
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Enabled = false
	end
	return label
end

local function newCard(parent: Instance, slot: number, onTap: (slot: number) -> ()): Card
	local button = Instance.new("TextButton")
	button.Name = `Map{slot}`
	button.Text = ""
	button.AutoButtonColor = false
	button.Selectable = true
	button.BackgroundTransparency = 1
	button.Rotation = if slot == 1 then -TILT else TILT
	Instance.new("UIAspectRatioConstraint").Parent = button -- the tray art is square
	round(button, CARD_RADIUS)
	local stroke = outline(button, Colors.Ink, 5)
	local scale = Instance.new("UIScale")
	scale.Parent = button

	-- Back to front: the map's picture, then the tray whose clear window frames it, then the words.
	local picture = image("Picture", button, "")
	picture.ScaleType = Enum.ScaleType.Crop
	picture.BackgroundTransparency = 0
	place(picture, 0.5, 0.322, 0.87, 0.51)
	round(picture, UDim.new(0.14, 0))
	local tray = image("Tray", button, MapVoteArt.CardFrame)
	tray.Size = UDim2.fromScale(1, 1)
	tray.ZIndex = 2

	local name = MapVoteScreen.inkLabel("Name", button, 40) -- white was hard to read on the cream tray
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.ZIndex = 3
	place(name, 0.5, 0.7, 0.82, 0.1)

	local votes = Instance.new("Frame") -- sits in the tray's bottom pocket
	votes.Name = "Votes"
	votes.BackgroundTransparency = 1
	votes.Active = false
	votes.ZIndex = 3
	place(votes, 0.5, 0.876, 0.46, 0.15)
	votes.Parent = button
	local countScale = Instance.new("UIScale")
	countScale.Parent = votes
	local count = UiKit.label("Count", votes, 60) -- white: gold vanished on the tan tray
	count.Size = UDim2.fromScale(0.46, 1)
	count.TextXAlignment = Enum.TextXAlignment.Right
	local token = image("Token", votes, MapVoteArt.VoteToken)
	token.Position = UDim2.fromScale(0.55, 0)
	token.Size = UDim2.fromScale(0.24, 1) -- clear of the pocket's ink ring

	-- This player's own face on the card they picked: no word to translate.
	local face, you = UiKit.sticker("You", button, UiStyle.Rarity.Rare.color, UDim.new(0.5, 0))
	place(you, 0.9, 0.1, 0.24, 0.24)
	you.ZIndex = 4
	you.Visible = false
	local localPlayer = Players.LocalPlayer
	local head = image("Head", face, `rbxthumb://type=AvatarHeadShot&id={localPlayer.UserId}&w=150&h=150`)
	head.Size = UDim2.fromScale(1, 1)
	round(head, UDim.new(0.5, 0))

	local dim = Instance.new("Frame") -- over the losing card when the vote closes
	dim.Name = "Dim"
	dim.BackgroundColor3 = Colors.Ink
	dim.BackgroundTransparency = 0.45
	dim.Active = false
	dim.Size = UDim2.fromScale(1, 1)
	dim.ZIndex = 5
	dim.Visible = false
	round(dim, CARD_RADIUS)
	dim.Parent = button

	button.Parent = parent
	button.Activated:Connect(function()
		onTap(slot)
	end)
	return {
		button = button,
		tray = tray,
		picture = picture,
		name = name,
		scale = scale,
		stroke = stroke,
		count = count,
		countScale = countScale,
		you = you,
		dim = dim,
	}
end

-- The pack and its button, hidden until setPack.
function MapVoteScreen.newPack(parent: Instance, onPress: () -> ()): Pack
	local holder = Instance.new("Frame")
	holder.Name = "Pack"
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Visible = false

	local art = Instance.new("ImageButton")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Selectable = false -- a gamepad has the button
	art.Image = MapVoteArt.PackSheet
	art.ImageRectOffset, art.ImageRectSize = Vector2.new(40, 0), Vector2.new(176, 256) -- a pack fills its cell's middle
	art.ScaleType = Enum.ScaleType.Fit
	art.Rotation = PACK_TILT
	place(art, 0.5, 0.31, 0.5, 0.62)
	art.Activated:Connect(onPress)
	art.Parent = holder

	local button = UiKit.button("OpenPack", holder, "", "Secondary", onPress, true) -- quiet: the pack machine has its own sound
	place(button, 0.5, 0.785, 1, 0.43)
	button.ZIndex = 2
	local words = UiKit.label("Words", button, 40)
	words.Size = UDim2.fromScale(1, 1)

	local dot, dotHolder = UiKit.sticker("Badge", holder, Colors.Danger, UDim.new(0.5, 0))
	place(dotHolder, 0.75, 0.12, 0.25, 0.25 / PACK_TALL)
	dotHolder.ZIndex = 3
	local count = UiKit.label("Count", dot, 40)
	count.Size = UDim2.fromScale(1, 1)

	holder.Parent = parent
	return {
		holder = holder,
		button = button,
		art = art,
		words = words,
		count = count,
		sway = TweenService:Create(
			art,
			TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Rotation = PACK_TILT - 10, Position = UDim2.fromScale(0.5, 0.27) }
		),
		state = nil,
	}
end

function MapVoteScreen.new(
	parent: Instance,
	onTap: (slot: number) -> (),
	onPack: () -> (),
	reducedMotion: boolean
): Screen
	local backdrop = Instance.new("ScreenGui")
	backdrop.Name = "MapVoteBackdrop"
	backdrop.ResetOnSpawn = false
	backdrop.ScreenInsets = Enum.ScreenInsets.None
	backdrop.DisplayOrder = MapVoteScreen.LAYER - 1
	backdrop.Enabled = false
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.BackgroundColor3 = Color3.new(1, 1, 1) -- the gradient's colours show as they are
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.Active = true -- swallows taps meant for the world under it
	local wash = Instance.new("UIGradient") -- blue into purple, so the rays and cards don't sit on grey
	wash.Color = ColorSequence.new(
		UiStyle.Rarity.Rare.color:Lerp(Colors.Ink, 0.45),
		UiStyle.Rarity.Epic.color:Lerp(Colors.Ink, 0.45)
	)
	wash.Rotation = 25
	wash.Parent = dim
	dim.Parent = backdrop

	local gui = Instance.new("ScreenGui")
	gui.Name = "MapVote"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = MapVoteScreen.LAYER
	gui.Enabled = false

	local title = UiKit.label("Title", gui, 64)
	title.TextColor3 = GOLD

	local clock, clockHolder = UiKit.sticker("Timer", gui, Color3.new(1, 1, 1), UDim.new(0.5, 0))
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = clockHolder
	local timer = MapVoteScreen.inkLabel("Seconds", clock, 56)
	timer.Size = UDim2.fromScale(1, 1)

	local cards = {}
	for slot = 1, MapVoteModel.CHOICES do
		cards[slot] = newCard(gui, slot, onTap)
	end
	cards[1].button.NextSelectionRight = cards[2].button
	cards[2].button.NextSelectionLeft = cards[1].button

	local versus = badge("Versus", gui, MapVoteArt.VsBurst, WORDS.versus, 56)
	versus.ZIndex = 2
	local stamp = badge("Next", gui, MapVoteArt.NextBanner, WORDS.next, 64)
	place(stamp, 0.5, 0.3, 0.3, 0.2)
	stamp.Rotation = -6
	stamp.ZIndex = 3
	stamp.Visible = false
	local stampWord = stamp:FindFirstChild("Word")
	if stampWord and stampWord:IsA("GuiObject") then
		stampWord.Rotation = -6 -- the banner's own lean
	end

	backdrop.Parent = parent
	gui.Parent = parent
	local screen: Screen = {
		gui = gui,
		backdrop = backdrop,
		cards = cards,
		title = title,
		timer = timer,
		clock = clockHolder,
		versus = versus,
		stamp = stamp,
		pack = MapVoteScreen.newPack(gui, onPack),
		grow = 1,
		reducedMotion = reducedMotion,
		fx = AwardsFx.new(reducedMotion),
	}
	MapVoteScreen.follow(screen)
	return screen
end

-- Every picture a vote can show, once each, for the controller to get ready ahead. A map with its own `Icon` isn't
-- known until the vote opens.
function MapVoteScreen.pictures(screen: Screen): { string }
	local pictures: { string } = {}
	for _, object in screen.gui:GetDescendants() do
		if
			(object:IsA("ImageLabel") or object:IsA("ImageButton"))
			and object.Image ~= ""
			and not table.find(pictures, object.Image)
		then
			table.insert(pictures, object.Image)
		end
	end
	for _, id in MapVoteArt.Maps do
		if not table.find(pictures, id) then -- a card still holds the last vote's
			table.insert(pictures, id)
		end
	end
	return pictures
end

-- Puts everything where it goes on a safe area of this size: a phone's own layout, or the PC's.
function MapVoteScreen.arrange(screen: Screen, area: Vector2)
	if area.X <= 0 or area.Y <= 0 then
		return -- not laid out yet: the size's change signal comes back here
	end
	local function placePx(object: GuiObject, x: number, y: number, w: number, h: number)
		place(object, x / area.X, y / area.Y, w / area.X, h / area.Y)
	end
	local packed, spot = screen.pack.holder.Visible, MapVoteModel.packSpot(area)
	placePx(screen.pack.holder, spot.x, spot.y, spot.width, PACK_TALL * spot.width)
	local layout = MapVoteModel.layout(area, if packed then MapVoteModel.PACK_STRIP else nil)
	if layout == nil then
		local wide, shift = MapVoteModel.WIDE, if packed then spot.shift / area.X else 0
		place(screen.title, 0.5, 0.07, 0.6, 0.1)
		place(screen.clock, 0.5, 0.18, 0.12, 0.12)
		place(screen.versus, 0.5 - shift, 0.58, 0.2, 0.26)
		for slot, card in screen.cards do
			place(card.button, (if slot == 1 then wide.left else wide.right) - shift, wide.y, wide.width, wide.height)
		end
		screen.title.TextXAlignment = Enum.TextXAlignment.Center
		screen.grow = wide.grow
		return
	end
	local row, clock = MapVoteModel.TITLE_ROW, 32
	local clockX = area.X / 2 + 67 -- the title's words and the countdown look centred together
	placePx(screen.clock, clockX, row / 2, clock, clock)
	local words = 220 -- NEXT MAP? takes 126; it ends beside the countdown, so a translation grows to the left
	placePx(screen.title, clockX - clock / 2 - 8 - words / 2, row / 2, words, 26)
	screen.title.TextXAlignment = Enum.TextXAlignment.Right
	for slot, card in screen.cards do
		placePx(card.button, if slot == 1 then layout.left else layout.right, layout.y, layout.size, layout.size)
	end
	placePx(screen.versus, (layout.left + layout.right) / 2, layout.y - 0.12 * layout.size, 58, 58) -- above the names
	screen.grow = 1 -- the cards already fill the screen
end

-- Lays the vote out again whenever the screen's size changes, its first one included.
function MapVoteScreen.follow(screen: Screen)
	screen.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not screen.stamp.Visible then -- the result keeps its own places; the next vote lays out again
			MapVoteScreen.arrange(screen, screen.gui.AbsoluteSize)
		end
	end)
end

-- The pack button, with how many packs wait: see MapVoteModel.pack. The cards make room as it comes and goes, but never
-- under the result.
function MapVoteScreen.setPack(screen: Screen, state: MapVoteModel.Pack?, count: number)
	local pack = screen.pack
	pack.count.Text = tostring(math.min(count, 99))
	local shown = state ~= nil
	local comes = shown ~= pack.holder.Visible
	if state == pack.state or (comes and screen.stamp.Visible) then
		return
	end
	pack.state = state
	local open, button = state == "Open", pack.button
	if state then
		pack.words.Text = WORDS[state]
	end
	pack.words.TextColor3 = if open then Colors.Text else Colors.DisabledText
	button.BackgroundColor3 = if open then PUNCH else Colors.Panel
	if not open and GuiService.SelectedObject == button then
		GuiService.SelectedObject = nil -- not a card: the A meant for the pack would vote for it
	end
	button.Interactable, pack.art.Interactable = open, open
	local edge = button:FindFirstChildOfClass("UIStroke")
	if edge then
		edge.Color = if open then ROSE else Colors.Ink
	end
	local slab = button:FindFirstChildOfClass("UIGradient")
	if slab then
		slab.Enabled = open -- flat means it can't be pressed, as in UiKit.setEnabled
	end
	local card = screen.cards[2].button
	button.NextSelectionLeft = card
	card.NextSelectionRight = (if open then button else nil) :: any -- nil is fine, its type says otherwise
	button.Selectable = open
	if open and not screen.reducedMotion then
		pack.sway:Play()
	else
		pack.sway:Cancel()
		pack.art.Rotation, pack.art.Position = PACK_TILT, UDim2.fromScale(0.5, 0.31)
	end
	if comes then
		pack.holder.Visible = shown
		MapVoteScreen.arrange(screen, screen.gui.AbsoluteSize)
	end
end

-- Draws a fresh vote: both maps, the counts, nobody's pick yet. Pops the cards in unless motion is reduced.
function MapVoteScreen.show(screen: Screen, vote: MapVoteModel.Vote)
	local fx = screen.fx
	fx:stop()
	fx.reduced = screen.reducedMotion
	for _, child in screen.backdrop:GetChildren() do
		if child.Name == "RayClip" then
			child:Destroy()
		end
	end
	-- Phones get fewer bars: they are the biggest blended area on the screen.
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	fx:rays(screen.backdrop, UDim2.fromScale(0.5, 0.55), 1.6, Colors.Text, 0.9, if touch then 6 else 10)
	for slot, card in screen.cards do
		local shine = card.button:FindFirstChild("Shine") -- the last winner's, AwardsFx never removes it
		if shine then
			shine:Destroy()
		end
		local choice = vote.choices[slot]
		local look = MapVoteModel.look(choice.id, slot)
		card.tray.ImageColor3 = look.color
		card.picture.BackgroundColor3 = look.color
		card.picture.Image = choice.icon or MapVoteArt.Maps[choice.id] or ""
		card.name.Text = choice.name
		card.stroke.Color = Colors.Ink
		card.stroke.Thickness = 5
		card.dim.Visible = false
		card.you.Visible = false
		card.scale.Scale = if screen.reducedMotion then 1 else 0.3
		card.button.Interactable = true
		if not screen.reducedMotion then
			tween(card.scale, 0.45 + slot * 0.08, Enum.EasingStyle.Back, { Scale = 1 })
		end
	end
	screen.title.Text = WORDS.title
	screen.clock.Visible = true
	screen.versus.Visible = true
	screen.stamp.Visible = false
	MapVoteScreen.counts(screen, vote, false)
	screen.backdrop.Enabled = true
	screen.gui.Enabled = true
	MapVoteScreen.arrange(screen, screen.gui.AbsoluteSize)
	fx:start()
end

-- The vote counts; `pop` bumps each number that changed.
function MapVoteScreen.counts(screen: Screen, vote: MapVoteModel.Vote, pop: boolean)
	for slot, card in screen.cards do
		local text = tostring(vote.counts[slot] or 0)
		if card.count.Text ~= text and pop and not screen.reducedMotion then
			card.countScale.Scale = 1.35
			tween(card.countScale, 0.3, Enum.EasingStyle.Back, { Scale = 1 })
		end
		card.count.Text = text
	end
end

-- This player's pick: their headshot moves to it, with a squash and a ring.
function MapVoteScreen.mark(screen: Screen, vote: MapVoteModel.Vote)
	for slot, card in screen.cards do
		local mine = vote.mine == slot
		card.you.Visible = mine
		card.stroke.Color = if mine then Colors.Text else Colors.Ink
		if mine and not screen.reducedMotion then
			card.scale.Scale = 0.92
			tween(card.scale, 0.3, Enum.EasingStyle.Back, { Scale = 1 })
			screen.fx:ring(card.button, Colors.Text)
		end
	end
end

function MapVoteScreen.seconds(screen: Screen, left: number)
	screen.timer.Text = tostring(left)
end

-- The vote closed: the winner grows in gold with the NEXT! banner, the other card dims, and the title says when it
-- was a tie (else the winner has no more votes than the card beside it, with no reason given).
function MapVoteScreen.reveal(screen: Screen, vote: MapVoteModel.Vote)
	MapVoteScreen.counts(screen, vote, true)
	screen.title.Text = if MapVoteModel.tied(vote) then WORDS.tie else WORDS.decided
	screen.title.Position = UDim2.fromScale(0.5, screen.title.Position.Y.Scale) -- a phone's sat beside the countdown
	screen.title.TextXAlignment = Enum.TextXAlignment.Center
	screen.clock.Visible = false
	screen.versus.Visible = false
	for slot, card in screen.cards do
		card.button.Interactable = false
		local won = vote.winner == slot
		card.dim.Visible = not won
		if won then
			card.you.Visible = false -- the banner lands where the face sits
			card.stroke.Color = GOLD
			card.stroke.Thickness = 9
			screen.stamp.Position = UDim2.fromScale(card.button.Position.X.Scale + 0.06, 0.26)
			screen.stamp.Visible = true
			if screen.reducedMotion then
				card.scale.Scale = screen.grow
			else
				card.scale.Scale = screen.grow - 0.06 -- so it pops on a phone too
				tween(card.scale, 0.4, Enum.EasingStyle.Back, { Scale = screen.grow })
				screen.fx:ring(card.button, GOLD)
				screen.fx:shine(card.button, 0)
			end
		end
	end
end

function MapVoteScreen.hide(screen: Screen)
	screen.fx:stop()
	screen.gui.Enabled = false
	screen.backdrop.Enabled = false
end

return MapVoteScreen
