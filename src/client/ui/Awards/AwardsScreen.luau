--!strict
-- The match-end awards screen (#25, mock-up A): the MVP on the left, up to six funny awards in a grid, and this
-- player's XP and Brain Cells along the bottom. It only draws what AwardRules returns for one match summary.
-- Built from UiKit and UiStyle; AwardsFx draws and moves everything behind the words (backdrop, rays, shines,
-- sparkles, confetti), all in code, so phones load no textures for it.
-- Spec for the rules: tests/unit/client/ui/Awards/AwardRules.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local AwardRules = require(script.Parent.AwardRules)
local AwardsFx = require(script.Parent.AwardsFx)

local Colors = UiStyle.Colors
local VIOLET = UiStyle.Rarity.Epic.color
local GOLD = UiStyle.Rarity.Legendary.color
local BLUE = UiStyle.Rarity.Rare.color

type Look = { name: string, icon: string, color: Color3 }

local AWARD_LOOK: { [AwardRules.AwardId]: Look } = {
	MostBonked = { name = "Most Bonked", icon = "💫", color = Colors.Danger },
	CardGoblin = { name = "Card Goblin", icon = "🃏", color = VIOLET },
	BonkMachine = { name = "Bonk Machine", icon = "🔨", color = GOLD },
	StormSnack = { name = "Storm Snack", icon = "🌪️", color = UiStyle.World.SkyTable },
	SprayAndPray = { name = "Spray and Pray", icon = "🎯", color = UiStyle.World.BerryMilk },
	Slippery = { name = "Slippery", icon = "💨", color = BLUE },
}

local TILE_RADIUS = UDim.new(0.12, 0)

local AwardsScreen = {}
AwardsScreen.__index = AwardsScreen

-- Each award's 3D render (rbxassetid) once it is uploaded; while one is empty, that award shows its emoji.
AwardsScreen.Images = {
	Mvp = "",
	MostBonked = "",
	CardGoblin = "",
	BonkMachine = "",
	StormSnack = "",
	SprayAndPray = "",
	Slippery = "",
} :: { [string]: string }

export type AwardsScreen = typeof(setmetatable(
	{} :: {
		gui: ScreenGui,
		reducedMotion: boolean,
		_backdrop: ScreenGui, -- its own gui: it runs under the top bar and notches, the content stays clear of them
		_fx: AwardsFx.AwardsFx,
		_mvp: Frame,
		_mvpScale: UIScale,
		_grid: Frame,
		_footer: Frame,
		_continue: TextButton,
		_endsAt: number,
		_shown: number, -- bumps on every show/hide, so an old reveal or countdown stops
	},
	AwardsScreen
))

local function place(object: GuiObject, x: number, y: number, w: number, h: number)
	object.Position = UDim2.fromScale(x, y)
	object.Size = UDim2.fromScale(w, h)
end

local function round(object: GuiObject, radius: UDim)
	local corner = object:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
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

-- A solid panel lit from the top in one colour, instead of the kit's see-through navy.
local function colorPanel(panel: Frame, color: Color3, radius: UDim)
	panel.BackgroundTransparency = 0
	panel.BackgroundColor3 = Color3.new(1, 1, 1)
	round(panel, radius)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.12), color:Lerp(Colors.Ink, 0.55))
	gradient.Rotation = 90
	gradient.Parent = panel
end

-- The award's art: its 3D render, or the emoji until that is uploaded. No text stroke: it would ring the emoji.
local function art(parent: Instance, icon: string, image: string): GuiObject
	local object: GuiObject
	if image ~= "" then
		local picture = Instance.new("ImageLabel")
		picture.Image = image
		object = picture
	else
		local glyph = Instance.new("TextLabel")
		glyph.Text = icon
		glyph.TextScaled = true
		object = glyph
	end
	object.Name = "Art"
	object.BackgroundTransparency = 1
	object.AnchorPoint = Vector2.new(0.5, 0.5)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = object
	object.Parent = parent
	return object
end

function AwardsScreen.new(parent: Instance, reducedMotion: boolean): AwardsScreen
	local backdrop = Instance.new("ScreenGui")
	backdrop.Name = "AwardsBackdrop"
	backdrop.ResetOnSpawn = false
	backdrop.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	backdrop.ScreenInsets = Enum.ScreenInsets.None
	backdrop.DisplayOrder = 19
	backdrop.Enabled = false

	local gui = Instance.new("ScreenGui")
	gui.Name = "Awards"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 20 -- over the HUD
	gui.Enabled = false

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	place(root, 0.02, 0.03, 0.96, 0.94)
	root.Parent = gui

	local mvp = UiKit.panel("Mvp", root)
	place(mvp, 0, 0, 0.36, 0.78)
	colorPanel(mvp, VIOLET, UDim.new(0.07, 0))
	outline(mvp, Colors.Action, 5)
	local mvpScale = Instance.new("UIScale")
	mvpScale.Parent = mvp

	local grid = Instance.new("Frame")
	grid.Name = "Awards"
	grid.BackgroundTransparency = 1
	place(grid, 0.39, 0, 0.61, 0.78)
	grid.Parent = root
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromScale(0.315, 0.47)
	layout.CellPadding = UDim2.fromScale(0.0275, 0.06)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = grid

	local footer = UiKit.panel("Rewards", root)
	place(footer, 0, 0.83, 0.76, 0.17)
	colorPanel(footer, BLUE, UDim.new(0.25, 0))
	outline(footer, Colors.Ink, UiStyle.Outline.Ui)

	local self = setmetatable({
		gui = gui,
		reducedMotion = reducedMotion,
		_backdrop = backdrop,
		_fx = AwardsFx.new(reducedMotion),
		_mvp = mvp,
		_mvpScale = mvpScale,
		_grid = grid,
		_footer = footer,
		_continue = nil :: any,
		_endsAt = 0,
		_shown = 0,
	}, AwardsScreen)

	local continue = UiKit.button("Continue", root, "CONTINUE", "Primary", function()
		self:hide()
	end)
	place(continue, 0.79, 0.83, 0.21, 0.17)
	local inset = continue:FindFirstChildOfClass("UIPadding")
	if inset then -- the countdown makes the label long; keep it off the edges on phones
		inset.PaddingLeft = UDim.new(0.06, 0)
		inset.PaddingRight = UDim.new(0.06, 0)
	end
	self._continue = continue

	backdrop.Parent = parent
	gui.Parent = parent
	return self
end

-- Long names stay on one line and end in "..." instead of wrapping over the stat below.
local function oneLine(label: TextLabel)
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
end

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- The gold MVP ribbon: two darker tails behind a tilted banner with a running shine.
local function ribbon(parent: Frame, fx: AwardsFx.AwardsFx)
	local holder = Instance.new("Frame")
	holder.Name = "Ribbon"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	place(holder, 0.5, 0.035, 0.62, 0.15)
	holder.Rotation = -3
	holder.Parent = parent
	for _, side in { -1, 1 } do
		local tail = Instance.new("Frame")
		tail.Name = "Tail"
		tail.AnchorPoint = Vector2.new(0.5, 0.5)
		tail.BackgroundColor3 = GOLD:Lerp(Colors.Danger, 0.45)
		place(tail, 0.5 + side * 0.46, 0.64, 0.26, 0.78)
		tail.Rotation = side * 9
		round(tail, UDim.new(0.12, 0))
		outline(tail, Colors.Ink, UiStyle.Outline.Ui)
		tail.Parent = holder
	end
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.AnchorPoint = Vector2.new(0.5, 0)
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	face.ZIndex = 2
	place(face, 0.5, 0, 0.86, 1)
	round(face, UDim.new(0.2, 0))
	outline(face, Colors.Ink, UiStyle.Outline.Ui)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Colors.Action, GOLD:Lerp(Colors.Danger, 0.25))
	gradient.Rotation = 90
	gradient.Parent = face
	face.Parent = holder
	fx:shine(face, 0)
	local word = UiKit.label("Word", face, 52)
	word.ZIndex = 3
	place(word, 0.06, 0.04, 0.88, 0.92)
	word.Text = "MVP"
end

local function fillMvp(frame: Frame, mvp: AwardRules.StatLine?, localId: number, fx: AwardsFx.AwardsFx)
	clear(frame)
	local centre = UDim2.fromScale(0.5, 0.47)
	fx:rays(frame, centre, 1, Colors.Action, 0.45, 10)
	fx:sparkles(frame, Colors.Action, 8)

	local portrait = Instance.new("ImageLabel")
	portrait.Name = "Portrait"
	portrait.AnchorPoint = Vector2.new(0.5, 0.5)
	portrait.Position = centre
	portrait.Size = UDim2.fromScale(0.8, 0.46)
	portrait.BackgroundColor3 = UiStyle.World.ButterWall
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = portrait
	round(portrait, UDim.new(0.5, 0))
	outline(portrait, Colors.Action, 5)
	portrait.Parent = frame
	ribbon(frame, fx)

	local name = UiKit.label("Name", frame, 40)
	oneLine(name)
	place(name, 0.05, 0.735, 0.9, 0.13)
	local stat = UiKit.label("Stat", frame, 22)
	stat.TextColor3 = Colors.Action
	place(stat, 0.05, 0.865, 0.9, 0.09)

	if mvp then
		name.Text = AwardRules.nameOf(mvp, localId)
		local wins = mvp.roundWins
		stat.Text = `{wins} round {if wins == 1 then "win" else "wins"} · {AwardRules.statText(
			"BonkMachine",
			mvp.knockouts,
			true
		)}`
		if not mvp.isBot and mvp.id > 0 then
			portrait.Image = `rbxthumb://type=AvatarHeadShot&id={mvp.id}&w=420&h=420`
		else
			place(art(portrait, "🤖", ""), 0.5, 0.5, 0.7, 0.7)
		end
		if AwardsScreen.Images.Mvp ~= "" then
			local crown = art(frame, "", AwardsScreen.Images.Mvp)
			place(crown, 0.8, 0.62, 0.34, 0.26)
			fx:bob(crown, 0)
		end
	else
		name.Text = "No MVP"
		stat.Text = "Nobody won a round"
		place(art(portrait, "🤷", ""), 0.5, 0.5, 0.7, 0.7)
	end
end

local function awardTile(
	grid: Frame,
	award: AwardRules.Award,
	order: number,
	winner: number?,
	localId: number,
	fx: AwardsFx.AwardsFx
): Frame
	local look = AWARD_LOOK[award.id]
	local light = look.color:Lerp(Color3.new(1, 1, 1), 0.55)
	local tile = UiKit.panel(award.id, grid)
	tile.LayoutOrder = order
	colorPanel(tile, look.color, TILE_RADIUS)
	if award.player.id == localId then
		fx:pulse(outline(tile, Colors.Text, 5))
	else
		outline(tile, Colors.Ink, UiStyle.Outline.Ui)
	end
	fx:rays(tile, UDim2.fromScale(0.5, 0.25), 0.62, light, 0.4, 6)
	fx:sparkles(tile, light, 4)
	fx:shine(tile, order * 0.25)

	local picture = art(tile, look.icon, AwardsScreen.Images[award.id] or "")
	place(picture, 0.5, 0.235, 0.5, 0.42)
	fx:bob(picture, order)
	local title = UiKit.label("Title", tile, 30)
	place(title, 0.04, 0.43, 0.92, 0.18)
	title.Text = look.name
	local who = UiKit.label("Player", tile, 22)
	oneLine(who)
	who.TextColor3 = Colors.Action
	place(who, 0.04, 0.61, 0.92, 0.15)
	who.Text = AwardRules.nameOf(award.player, localId)

	local pill = Instance.new("Frame")
	pill.Name = "StatPill"
	pill.BackgroundColor3 = Colors.Ink
	pill.BackgroundTransparency = 0.25
	place(pill, 0.04, 0.77, 0.92, 0.18)
	round(pill, UDim.new(0.5, 0))
	pill.Parent = tile
	local stat = UiKit.label("Stat", pill, 20)
	place(stat, 0.03, 0.04, 0.94, 0.92)
	stat.Text = AwardRules.statText(award.id, award.value, winner == nil or award.player.id == winner)
	return tile
end

-- Returns the XP bar's fill, or nil when nothing was paid.
local function fillFooter(frame: Frame, reward: AwardRules.Reward?): Frame?
	clear(frame)
	if not reward then
		local none = UiKit.label("NoReward", frame, 28)
		place(none, 0.04, 0.2, 0.92, 0.6)
		none.Text = "No XP or Brain Cells this match"
		return nil
	end
	local xp = UiKit.label("Xp", frame, 30)
	xp.TextColor3 = Colors.Action
	place(xp, 0.02, 0.2, 0.17, 0.6)
	xp.Text = `+{reward.xp} XP`

	local bar = Instance.new("Frame")
	bar.Name = "XpBar"
	bar.BackgroundColor3 = Colors.Ink
	place(bar, 0.2, 0.32, 0.42, 0.36)
	round(bar, UDim.new(0.5, 0))
	outline(bar, Colors.Ink, UiStyle.Outline.Ui)
	bar.Parent = frame
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Colors.Action
	fill.Size = UDim2.fromScale(0, 1)
	round(fill, UDim.new(0.5, 0))
	fill.Parent = bar

	local level = UiKit.label("Level", frame, 30)
	place(level, 0.63, 0.2, 0.15, 0.6)
	level.Text = if reward.levelsGained > 0 then `Lv {reward.level}!` else `Lv {reward.level}`
	local cells = UiKit.label("BrainCells", frame, 30)
	cells.TextColor3 = Colors.Action
	place(cells, 0.79, 0.2, 0.19, 0.6)
	cells.Text = `🧠 +{reward.brainCells}`
	return fill
end

local function tween(object: Instance, seconds: number, style: Enum.EasingStyle, goal: { [string]: any })
	TweenService:Create(object, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), goal):Play()
end

local function countdown(self: AwardsScreen, shown: number)
	while self._shown == shown do
		local left = math.max(0, math.ceil(self._endsAt - Workspace:GetServerTimeNow()))
		self._continue.Text = if self._endsAt > 0 then `CONTINUE {left}` else "CONTINUE"
		if self._endsAt > 0 and left <= 0 then
			self:hide()
			return
		end
		task.wait(0.25)
	end
end

-- Shows one match summary. `localId`: this player's UserId (marks "YOU"). `endsAt`: server time MatchEnd ends
-- (RoundState), 0 for no countdown; AwardRules.window says when the screen closes itself. A player who comes late sees
-- the finished screen at once, or nothing once that time has passed.
function AwardsScreen.show(self: AwardsScreen, summary: AwardRules.Summary, localId: number, endsAt: number)
	local now = Workspace:GetServerTimeNow()
	local closesAt, late = AwardRules.window(now, endsAt)
	if closesAt > 0 and now >= closesAt then
		self:hide() -- opening for one frame would take the gamepad selection from the map vote
		return
	end
	self._shown += 1
	local shown = self._shown
	self._endsAt = closesAt
	local result = AwardRules.compute(summary)

	local fx = self._fx
	fx:stop()
	fx.reduced = self.reducedMotion
	clear(self._backdrop)
	fx:backdrop(self._backdrop)
	fillMvp(self._mvp, result.mvp, localId, fx)
	clear(self._grid)
	local tiles: { Frame } = {}
	for i, award in result.awards do
		table.insert(tiles, awardTile(self._grid, award, i, summary.winner, localId, fx))
	end
	local fill = fillFooter(self._footer, summary.reward)
	local fraction = if summary.reward
		then AwardRules.xpFraction(summary.reward.levelXp, summary.reward.xpToNext)
		else 0
	self._backdrop.Enabled = true
	self.gui.Enabled = true
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = self._continue
	end
	task.spawn(countdown, self, shown)
	if self._shown ~= shown then
		return -- the countdown had already run out and closed the screen
	end

	if self.reducedMotion or late then
		if fill then
			fill.Size = UDim2.fromScale(fraction, 1)
		end
		if not self.reducedMotion then
			fx:start()
		end
		return
	end

	-- The reveal: the MVP slams in, then each award a beat apart with a ring, then the XP bar fills.
	fx:start()
	self._mvpScale.Scale = 0.3
	tween(self._mvpScale, 0.45, Enum.EasingStyle.Back, { Scale = 1 })
	fx:ring(self._mvp, Colors.Action)
	local scales: { UIScale } = {}
	for _, tile in tiles do
		local scale = Instance.new("UIScale")
		scale.Scale = 0
		scale.Parent = tile
		table.insert(scales, scale)
	end
	task.delay(0.5, function()
		for i, scale in scales do
			if self._shown ~= shown then
				return
			end
			tween(scale, 0.35, Enum.EasingStyle.Back, { Scale = 1 })
			fx:ring(tiles[i], Colors.Text)
			task.wait(0.18)
		end
		if fill and self._shown == shown then
			tween(fill, 0.8, Enum.EasingStyle.Quad, { Size = UDim2.fromScale(fraction, 1) })
		end
	end)
end

function AwardsScreen.hide(self: AwardsScreen)
	self._shown += 1
	self._fx:stop()
	if GuiService.SelectedObject == self._continue then
		GuiService.SelectedObject = nil
	end
	self.gui.Enabled = false
	self._backdrop.Enabled = false
end

return AwardsScreen
