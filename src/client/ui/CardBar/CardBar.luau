--!strict
-- Draws the hand you hold in a match (#109): the cards stacked in the corner, the selected one lifted with its
-- name and effect, and a key cap for the use key. Every rule is in CardBarModel; the card itself is the draft's
-- drawn card (DraftScreen.card). Motion: UIScale and Position tweens only (phone budget); Reduced Motion skips them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local DraftArt = require(script.Parent.Parent.Draft.DraftArt)
local DraftModel = require(script.Parent.Parent.Draft.DraftModel)
local DraftScreen = require(script.Parent.Parent.Draft.DraftScreen)
local CardBarModel = require(script.Parent.CardBarModel)

local CardBar = {}

local Colors = UiStyle.Colors
local MARGIN = DraftModel.MARGIN / 2
local RISE = TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local BURST = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local KEY = 30 -- px, the use key's cap

export type Bar = {
	gui: ScreenGui,
	stack: Frame,
	lifted: TextButton,
	liftScale: UIScale,
	key: Frame,
	keyText: TextLabel,
	shown: string, -- the hand drawn in the stack, to redraw only on a change
	liftedId: string?,
	reducedMotion: boolean,
	onTap: (place: number) -> (),
}

local function button(name: string, parent: Instance): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = ""
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	b.Parent = parent
	return b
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

	gui.Parent = parent
	return {
		gui = gui,
		stack = stack,
		lifted = lifted,
		liftScale = liftScale,
		key = key,
		keyText = keyText,
		shown = "",
		liftedId = nil,
		reducedMotion = reducedMotion,
		onTap = onTap,
	}
end

-- Show the use key's cap (nil hides it: touch has no key, the card is the button).
function CardBar.setKey(bar: Bar, text: string?)
	bar.key.Visible = text ~= nil
	bar.keyText.Text = text or ""
end

-- Draw `hand`: the stack when its cards changed, then the lifted copy of the selected card.
function CardBar.render(bar: Bar, hand: CardBarModel.Hand)
	local count = math.min(#hand.ids, CardBarModel.MAX_SHOWN)
	local key = table.concat(hand.ids, ",")
	if key ~= bar.shown then
		bar.shown = key
		bar.stack:ClearAllChildren()
		for i = 1, count do
			local holder = button(`Card{i}`, bar.stack)
			DraftScreen.card(holder, hand.ids[i], DraftModel.cardInfo(hand.ids[i], {}), false)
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
	local selected = math.min(hand.selected, count)
	local size, places, lifted = CardBarModel.layout(count, selected, bar.gui.AbsoluteSize)
	for i, place in places do
		local holder = bar.stack:FindFirstChild(`Card{i}`)
		if holder and holder:IsA("TextButton") then
			holder.Position = UDim2.fromOffset(MARGIN + place.position.X, place.position.Y)
			holder.Size = UDim2.fromOffset(size.X, size.Y)
			holder.Rotation = place.rotation
			holder.Visible = i ~= selected -- its bigger copy stands in for it
		end
	end
	local id = hand.ids[selected]
	local stamp = `{id}#{selected}`
	bar.lifted.Position = UDim2.fromOffset(MARGIN + lifted.position.X, lifted.position.Y)
	bar.lifted.Size = UDim2.fromOffset(lifted.size.X, lifted.size.Y)
	-- beside the lifted card's top corner, clear of the stack
	bar.key.Position = UDim2.fromOffset(MARGIN + lifted.position.X + lifted.size.X + 6, lifted.position.Y + KEY + 8)
	if stamp ~= bar.liftedId then
		bar.liftedId = stamp
		local old = bar.lifted:FindFirstChild("Card")
		if old then
			old:Destroy()
		end
		DraftScreen.card(bar.lifted, id, DraftModel.cardInfo(id, {}), true)
		if not bar.reducedMotion then
			bar.liftScale.Scale = 0.8
			TweenService:Create(bar.liftScale, RISE, { Scale = 1 }):Play()
		end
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
end

return CardBar
