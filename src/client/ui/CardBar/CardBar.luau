--!strict
-- Draws the hand you hold in a match (#109): the cards stacked in the corner, the selected one lifted with its
-- name and effect, and a key cap for the use key. A phone's rests as a small deck and lifts that card under a tap
-- (CardBarModel.Shape). Every rule is in CardBarModel; the card itself is the draft's drawn card (DraftScreen.card).
-- Motion: UIScale and Position tweens only (phone budget); Reduced Motion skips them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CurseArt = require(script.Parent.Parent.CurseArt)
local UiKit = require(script.Parent.Parent.UiKit)
local DraftArt = require(script.Parent.Parent.Draft.DraftArt)
local DraftModel = require(script.Parent.Parent.Draft.DraftModel)
local DraftScreen = require(script.Parent.Parent.Draft.DraftScreen)
local CardBarModel = require(script.Parent.CardBarModel)
local CurseAim = require(script.Parent.CurseAim)

local CardBar = {}

local Colors = UiStyle.Colors
local MARGIN = CardBarModel.MARGIN
local RISE = TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local READY = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) -- a Curse you ready goes up
local FOLD = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) -- a phone's cards leave the deck, or go back
local COUNT_TEXT, BADGE_TEXT = 28, 17 -- px, how many cards you hold: beside the hand, and in a phone's badge
local VALUE = 15 -- px, a card's number is never lower than this: the smallest text
local RIM = 4 -- px, the green rim round it
local PEEK_SHIFT = 5 -- px, a card behind on a phone: its picture moves right, and each next value up
local BACK, BACK_PHONE = 26, 20 -- px, the arrow on the line of a card that came back
local UNDER = 60 -- px under the screen's safe edge, where dealt cards come from
local DEALT = 60 -- px to the right of their places too, so they fly in from the middle
local TILT = 12 -- degrees they lean on the way
local LEAVE = 0.16 -- s a used card gets to leave before the next one stands up
local BURST = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local KEY = 30 -- px, the use key's cap
local SHAKE = TweenInfo.new(0.2, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
local SHAKE_ANGLE = 4 -- degrees
local REASON_SECONDS = 1.6
local HINT, HINT_TEXT = 28, 18 -- px, the line over the raised card: two rows of the smallest text, for a longer language
local SHADE = 0.4 -- transparency of the ink over cards you can't play now, as the draft dims a card
local PORTRAIT = 0.4 -- of the card's width, the character card's portrait corner

export type Bar = {
	gui: ScreenGui,
	reasonGui: ScreenGui,
	stack: Frame,
	lifted: TextButton,
	liftScale: UIScale,
	rim: Frame, -- round the lifted card while it is a Curse ready to throw
	hint: TextLabel, -- "Tap to play" over the lifted card (CardBarModel.tapHint)
	key: Frame,
	keyText: TextLabel,
	count: TextLabel,
	shown: string, -- the hand drawn in the stack, to redraw only on a change
	shape: CardBarModel.Shape?, -- as it was drawn last
	liftedId: string?,
	reason: Frame,
	reasonText: TextLabel,
	reasonBack: ImageLabel, -- the server gave the card back
	reasonId: number, -- counts the lines, so an old one's timer can't hide a newer one
	blocked: boolean, -- no card can be played now: they are dimmed
	reducedMotion: boolean,
	deal: Deal?, -- while new cards fly in
	tweens: { Tween }, -- their flights
	onTap: (place: number) -> (),
}
type Deal = { at: number, places: { number }, hand: string } -- os.clock(), and the hand (`handKey`) those places are in

local function button(name: string, parent: Instance): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = ""
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	b.Parent = parent
	return b
end

-- The character card's mark: a round portrait on the card's top right corner, in the ink ring.
-- shortcut: shows the player's avatar headshot, upgrade to the skin's own portrait when the skins have one (#30).
local function portrait(card: Instance, inStack: boolean)
	local image = Instance.new("ImageLabel")
	image.Name = "Portrait"
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	-- in the stack only a card's left strip shows, so the portrait sits there, under the tier badge (a phone's resting
	-- deck shows the right side: no portrait until it opens, it would hide the picture)
	image.Position = if inStack then UDim2.fromScale(0.16, 0.3) else UDim2.fromScale(0.9, 0.08)
	image.Size = UDim2.fromScale(PORTRAIT, 1)
	Instance.new("UIAspectRatioConstraint").Parent = image -- round on a card of any shape
	image.BackgroundColor3 = UiStyle.World.CreamFloor
	image.Image = `rbxthumb://type=AvatarHeadShot&id={Players.LocalPlayer.UserId}&w=150&h=150`
	image.ZIndex = 6
	image.Parent = card
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = image
	local ring = Instance.new("UIStroke")
	ring.Color = Colors.Ink
	ring.Thickness = 2
	ring.Parent = image
end

-- Ink over a card that can't be played now.
local function shade(card: Instance)
	local cover = Instance.new("Frame")
	cover.Name = "Shade"
	cover.AnchorPoint = Vector2.new(0.5, 0.5)
	cover.Position = UDim2.fromScale(0.5, 0.5)
	cover.Size = UDim2.fromScale(0.98, 0.98)
	cover.BackgroundColor3 = Colors.Ink
	cover.BackgroundTransparency = SHADE
	cover.ZIndex = 7 -- over the portrait
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.09, 0) -- follows the rim's cut corners
	round.Parent = cover
	cover.Parent = card
end

function CardBar.new(parent: Instance, onTap: (place: number) -> (), reducedMotion: boolean): Bar
	local gui = Instance.new("ScreenGui")
	gui.Name = "CardBar"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 5 -- under the draft (20) and the menus
	gui.Enabled = false

	local stack = Instance.new("Frame")
	stack.Name = "Stack"
	stack.BackgroundTransparency = 1
	stack.Size = UDim2.fromScale(1, 1)
	stack.Parent = gui

	local lifted = button("Lifted", gui)
	lifted.ZIndex = 2
	local liftScale = Instance.new("UIScale")
	liftScale.Parent = lifted

	local rim = Instance.new("Frame")
	rim.Name = "Rim"
	rim.BackgroundTransparency = 1
	rim.Size = UDim2.fromScale(1, 1)
	rim.ZIndex = 8 -- over the card and its shade
	rim.Visible = false
	rim.Parent = lifted
	local rimRound = Instance.new("UICorner")
	rimRound.CornerRadius = UDim.new(0.09, 0) -- follows the card's cut corners
	rimRound.Parent = rim
	local rimEdge = Instance.new("UIStroke")
	rimEdge.Color = Colors.Curse
	rimEdge.Thickness = RIM
	rimEdge.Parent = rim

	local hint = UiKit.label("Hint", lifted, HINT_TEXT)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Size = UDim2.new(1, 2 * MARGIN, 0, HINT)
	hint.TextYAlignment = Enum.TextYAlignment.Bottom
	hint.TextColor3 = Colors.Action
	hint.Text = "Tap to play"
	hint.Visible = false

	-- The use key, as a key cap: a letter, not a word, so it needs no translation.
	local key = Instance.new("Frame")
	key.Name = "UseKey"
	key.AnchorPoint = Vector2.new(0, 1)
	key.Size = UDim2.fromOffset(KEY, KEY)
	key.BackgroundColor3 = Colors.Ink
	key.ZIndex = 3
	key.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.25, 0)
	round.Parent = key
	local edge = Instance.new("UIStroke")
	edge.Color = Colors.Action
	edge.Thickness = 2
	edge.Parent = key
	local keyText = UiKit.label("Text", key, 20)
	keyText.Size = UDim2.fromScale(1, 1)
	keyText.ZIndex = 3

	-- How many cards you hold: a number in the ink outline.
	local count = UiKit.number("Count", gui, COUNT_TEXT)
	count.AnchorPoint = Vector2.new(0, 0)
	count.ZIndex = 3
	count.BackgroundColor3 = Colors.Ink -- a phone's badge
	Instance.new("UICorner", count).CornerRadius = UDim.new(0.5, 0)

	-- Why a card can't be played, for a moment. In a gui of its own: on a phone it lies over the HUD's played cards.
	local reasonGui = Instance.new("ScreenGui")
	reasonGui.Name = "CardReason"
	reasonGui.ResetOnSpawn = false
	reasonGui.ScreenInsets = gui.ScreenInsets
	reasonGui.DisplayOrder = 13 -- over the HUD (10), the knockout card (11) and the pop-up words (12)
	reasonGui.Enabled = false
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		reasonGui.Enabled = gui.Enabled
	end)
	local reason = Instance.new("Frame")
	reason.Name = "Reason"
	reason.BackgroundColor3 = Colors.Ink
	reason.Visible = false
	reason.Parent = reasonGui
	local reasonRound = Instance.new("UICorner")
	reasonRound.CornerRadius = UDim.new(0.25, 0)
	reasonRound.Parent = reason
	local reasonText = UiKit.label("Text", reason, 18)
	reasonText.AnchorPoint = Vector2.new(0.5, 0.5)
	reasonText.Position = UDim2.fromScale(0.5, 0.5)
	reasonText.Size = UDim2.new(1, -12, 1, -4)
	local reasonBack = CurseArt.label("Back", reason, "back")
	reasonBack.AnchorPoint = Vector2.new(0, 0.5)
	reasonBack.Position = UDim2.new(0, 6, 0.5, 0)
	reasonBack.Visible = false

	gui.Parent = parent
	reasonGui.Parent = parent
	return {
		gui = gui,
		reasonGui = reasonGui,
		stack = stack,
		lifted = lifted,
		liftScale = liftScale,
		rim = rim,
		hint = hint,
		key = key,
		keyText = keyText,
		count = count,
		shown = "",
		shape = nil,
		liftedId = nil,
		reason = reason,
		reasonText = reasonText,
		reasonBack = reasonBack,
		reasonId = 0,
		blocked = false,
		reducedMotion = reducedMotion,
		deal = nil,
		tweens = {},
		onTap = onTap,
	}
end

-- Show the use key's cap (nil hides it: touch has no key, the card is the button).
function CardBar.setKey(bar: Bar, text: string?)
	bar.key.Visible = text ~= nil
	bar.keyText.Text = text or ""
end

local function handKey(hand: CardBarModel.Hand): string
	return `{hand.character}:{table.concat(hand.ids, ",")}`
end

-- The cards at `places` were just dealt: from the next `render` on they fly in, one after the other.
function CardBar.deal(bar: Bar, hand: CardBarModel.Hand, places: { number })
	if #places > 0 and not bar.reducedMotion then
		bar.deal = { at = os.clock(), places = places, hand = handKey(hand) }
	end
end

-- Puts the dealt cards back on their way after a redraw, which happens as the round starts and as you switch cards.
local function fly(bar: Bar, hand: CardBarModel.Hand)
	local deal = bar.deal
	if deal == nil then
		return
	end
	local flying = false
	local seconds = CardBarModel.DEAL_SECONDS
	for n, place in deal.places do
		local left = deal.at + CardBarModel.dealStart(n, #deal.places) + seconds - os.clock()
		local card = if place == hand.selected then bar.lifted else bar.stack:FindFirstChild(`Card{place}`)
		if left <= 0 or deal.hand ~= handKey(hand) or not (card and card:IsA("TextButton")) then
			continue
		end
		flying = true
		local home = card.Position
		local under = UDim2.fromOffset(home.X.Offset + DEALT, bar.gui.AbsoluteSize.Y + UNDER)
		local done = math.max(1 - left / seconds, 0) -- 0: not started yet
		local way = TweenService:GetValue(done, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local angle = card.Rotation
		card.Position = under:Lerp(home, way)
		card.Rotation = angle + TILT * (1 - way)
		local info = TweenInfo.new(
			math.min(left, seconds),
			Enum.EasingStyle.Back,
			Enum.EasingDirection.Out,
			0,
			false,
			math.max(left - seconds, 0)
		)
		local tween = TweenService:Create(card, info, { Position = home, Rotation = angle })
		tween:Play()
		table.insert(bar.tweens, tween)
	end
	if not flying then
		bar.deal = nil
	end
end

-- Draw `hand`: the stack when its cards changed, then the lifted copy of the selected card. `edge` and `shape`: see
-- CardBarModel.layout.
function CardBar.render(bar: Bar, hand: CardBarModel.Hand, edge: boolean?, shape: CardBarModel.Shape?)
	for _, tween in bar.tweens do
		tween:Cancel()
	end
	table.clear(bar.tweens)
	bar.lifted.Rotation = 0 -- a deal cut short leaves it leaning
	local deal = bar.deal
	if deal then
		local last = CardBarModel.dealStart(#deal.places, #deal.places) + CardBarModel.DEAL_SECONDS
		if os.clock() > deal.at + last then
			bar.deal = nil
		end
	end
	local count = #hand.ids -- the model caps it
	local used = #bar.stack:GetChildren() > count
	local folded, phone = shape == "Folded", CardBarModel.isPhone(bar.gui.AbsoluteSize)
	local key = `{phone}:{bar.blocked}:{handKey(hand)}`
	local moves = bar.shape ~= shape and bar.shape ~= nil and key == bar.shown and not (bar.reducedMotion or bar.deal)
	local rises = bar.shape == "Folded" and not folded
	bar.shape = shape
	if key ~= bar.shown then
		bar.shown = key
		bar.stack:ClearAllChildren()
		for i = 1, count do
			local holder = button(`Card{i}`, bar.stack)
			local info = DraftModel.cardInfo(hand.ids[i], {})
			local card = DraftScreen.card(holder, hand.ids[i], info, false)
			-- its exact value under the picture, so the hand reads without raising each card
			local value = UiKit.label("Value", card, 18)
			value.AnchorPoint = Vector2.new(0, 1)
			value:SetAttribute("Full", CardBarModel.value(info.effect))
			value.ZIndex = 5
			if CardBarModel.isCharacter(hand, i) then
				portrait(card, true)
			end
			if phone and CurseAim.aims(hand.ids[i]) then -- the green skull is lost on its green card that small
				local skull = card:FindFirstChild("Badge") :: ImageLabel
				skull.BackgroundColor3, skull.BackgroundTransparency = Colors.Ink, 0
				Instance.new("UICorner", skull).CornerRadius = UDim.new(0.5, 0)
			end
			if bar.blocked then
				shade(card)
			end
			holder.Activated:Connect(function()
				bar.onTap(i)
			end)
		end
		bar.liftedId = nil
	end
	bar.gui.Enabled = count > 0
	if count == 0 then
		return
	end
	local selected = hand.selected
	local size, places, lifted, pile = CardBarModel.layout(count, selected, bar.gui.AbsoluteSize, edge, shape)
	for i, place in places do
		local holder = bar.stack:FindFirstChild(`Card{i}`)
		if holder and holder:IsA("TextButton") then
			local goal = {
				Position = UDim2.fromOffset(MARGIN + place.position.X, place.position.Y),
				Rotation = place.rotation,
				Size = UDim2.fromOffset(size.X, size.Y),
			}
			if moves and i ~= selected then
				local tween = TweenService:Create(holder, FOLD, goal)
				tween:Play()
				table.insert(bar.tweens, tween)
			else
				holder.Position, holder.Rotation, holder.Size = goal.Position, goal.Rotation, goal.Size
			end
			holder.ZIndex = place.order
			holder.Visible = folded or i ~= selected -- its bigger copy stands in for it
			local value = holder:FindFirstChild("Value", true)
			if value and value:IsA("TextLabel") then
				-- on the strip that peeks out from under the next card: its left, or its right in a phone's resting deck
				local peek = place.peek
				local strip = peek or pile.strip
				local up = (count - place.order - 1) * PEEK_SHIFT -- or two numbers side by side read as one
				value.Text = CardBarModel.stripValue(value:GetAttribute("Full") :: string, strip)
				value.Size = UDim2.fromOffset(strip - CardBarModel.VALUE_PAD, math.max(0.24 * size.Y, VALUE))
				value.Position = if peek then UDim2.new(1, -strip, 0.95, -up) else UDim2.new(0, 2, 0.95, 0)
				value.TextXAlignment = if peek then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
				local picture = holder:FindFirstChild("Art", true) :: ImageLabel
				picture.Position = UDim2.fromOffset(if peek then PEEK_SHIFT else 0, 0)
			end
		end
	end
	bar.lifted.Visible = not folded
	bar.count.Text = tostring(count)
	bar.count.Visible = count > 1 and pile.count ~= nil -- one card needs no count, and it would sit on the card
	if pile.count then
		bar.count.Position = UDim2.fromOffset(MARGIN + pile.count.X, pile.count.Y)
		bar.count.BackgroundTransparency = if phone then 0 else 1
		bar.count.TextSize = if phone then BADGE_TEXT else COUNT_TEXT
		bar.count.TextXAlignment = if phone then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
		bar.count.Size = if phone
			then UDim2.fromOffset(CardBarModel.BADGE + (if count > 9 then 6 else 0), CardBarModel.BADGE)
			else UDim2.fromOffset(40, CardBarModel.COUNT_HEIGHT)
	end
	local reason = CardBarModel.reasonPlace(count, selected, bar.gui.AbsoluteSize, edge)
	bar.reason.Position = UDim2.fromOffset(reason.position.X, reason.position.Y)
	bar.reason.Size = UDim2.fromOffset(reason.size.X, reason.size.Y)
	local back = if phone then BACK_PHONE else BACK
	bar.reasonBack.Size = UDim2.fromOffset(back, back)
	local id = hand.ids[selected]
	local stamp = `{id}#{selected}#{hand.character}`
	local up = if hand.armed then lifted.rise else 0
	local position = UDim2.fromOffset(MARGIN + lifted.position.X, lifted.position.Y - up)
	if bar.rim.Visible ~= hand.armed and stamp == bar.liftedId and not (bar.reducedMotion or bar.deal) then
		local tween = TweenService:Create(bar.lifted, READY, { Position = position })
		tween:Play()
		table.insert(bar.tweens, tween)
	else
		bar.lifted.Position = position
	end
	bar.rim.Visible = hand.armed
	bar.hint.Position = UDim2.new(0.5, 0, 0, -lifted.rise - CardBarModel.REASON_GAP) -- where the reason line ends
	bar.lifted.Size = UDim2.fromOffset(lifted.size.X, lifted.size.Y)
	-- beside the lifted card's top corner, clear of the stack
	bar.key.Position =
		UDim2.fromOffset(MARGIN + lifted.position.X + lifted.size.X + KEY / 2, lifted.position.Y + KEY + 8)
	local info = DraftModel.cardInfo(id, {})
	info.effect = CardBarModel.line(info.effect or "", bar.gui.AbsoluteSize)
	local function pop()
		bar.liftScale.Scale = 0.8
		TweenService:Create(bar.liftScale, RISE, { Scale = 1 }):Play()
	end
	if stamp ~= bar.liftedId then
		bar.liftedId = stamp
		bar.reason.Visible = false -- it was about the card before
		local old = bar.lifted:FindFirstChild("Card")
		if old then
			old:Destroy()
		end
		local card = DraftScreen.card(bar.lifted, id, info, true)
		if CardBarModel.isCharacter(hand, selected) then
			portrait(card, false)
		end
		if bar.blocked then
			shade(card)
		end
		if not bar.reducedMotion then
			local function stand()
				if card.Parent then
					card.Visible = true
					pop()
				end
			end
			if used then
				card.Visible = false -- the button under it takes taps meanwhile
				task.delay(LEAVE, stand)
			else
				stand()
			end
		end
	elseif rises and not bar.reducedMotion then
		pop()
	end
	local raised = bar.lifted:FindFirstChild("Card")
	if raised and raised:IsA("Frame") then -- again on every redraw: the window may have changed size
		local face = CardBarModel.face(info.name, DraftModel.cardText(info), lifted.size, bar.gui.AbsoluteSize)
		DraftScreen.setFace(raised, face, lifted.size)
	end
	fly(bar, hand)
end

-- Say why the raised card can't be played, and shake it. `back`: it was played and came back.
function CardBar.say(bar: Bar, text: string, back: boolean?)
	bar.reasonId += 1
	local id = bar.reasonId
	bar.reasonText.Text = text
	bar.reasonBack.Visible = back == true
	-- the arrow takes its width off both sides, so the words stay in the middle
	bar.reasonText.Size = UDim2.new(1, if back then -2 * (bar.reasonBack.Size.X.Offset + 8) else -12, 1, -4)
	bar.reason.Visible = true
	task.delay(REASON_SECONDS, function()
		if bar.reasonId == id then
			bar.reason.Visible = false
		end
	end)
	if not bar.reducedMotion then
		bar.lifted.Rotation = SHAKE_ANGLE
		TweenService:Create(bar.lifted, SHAKE, { Rotation = 0 }):Play()
	end
end

-- The shared play burst (#109 task 4): the comic burst pops out from where the card was and fades.
function CardBar.playBurst(bar: Bar)
	if bar.reducedMotion then
		return
	end
	-- its own gui: the bar's turns off when the last card is used
	local layer = Instance.new("ScreenGui")
	layer.Name = "CardPlayBurst"
	layer.ResetOnSpawn = false
	layer.ScreenInsets = bar.gui.ScreenInsets
	layer.DisplayOrder = bar.gui.DisplayOrder
	layer.Parent = bar.gui.Parent
	local burst = DraftArt.label("PlayBurst", layer, "burst")
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	local at, size = bar.lifted.AbsolutePosition - bar.gui.AbsolutePosition, bar.lifted.AbsoluteSize
	burst.Position = UDim2.fromOffset(at.X + size.X / 2, at.Y + size.Y / 2)
	burst.Size = UDim2.fromOffset(size.X, size.X)
	burst.ImageColor3 = Colors.Action
	burst.ZIndex = 4
	local round = Instance.new("UICorner") -- the picture is a square, and for a moment no card covers it
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = burst
	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = burst
	TweenService:Create(scale, BURST, { Scale = 1.8 }):Play()
	TweenService:Create(burst, BURST, { ImageTransparency = 1 }):Play()
	task.delay(BURST.Time, function()
		layer:Destroy()
	end)
end

function CardBar.destroy(bar: Bar)
	bar.gui:Destroy()
	bar.reasonGui:Destroy()
end

return CardBar
