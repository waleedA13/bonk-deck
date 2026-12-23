--!strict
-- The match-end awards screen (#25, "Order Up"): the lunch menu's cafeteria with the winner standing in the hatch,
-- their name and two big numbers on signs, up to six award trays on the belt below, and this player's XP and Brain
-- Cells along the bottom next to CONTINUE. AwardRules says who gets what, AwardsLayout says where it goes; this
-- draws it. The set is LunchScene's; the trays, signs and belt are plain frames until their pictures exist.
-- Specs: tests/unit/client/ui/Awards/

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local LunchScene = require(script.Parent.Parent.MainMenu.LunchScene)
local UiKit = require(script.Parent.Parent.UiKit)
local AwardRules = require(script.Parent.AwardRules)
local AwardsFx = require(script.Parent.AwardsFx)
local AwardsLayout = require(script.Parent.AwardsLayout)

local Colors = UiStyle.Colors
local CREAM = UiStyle.World.CreamFloor
local PINK = UiStyle.World.BerryMilk
local TRAY = UiStyle.Rarity.Rare.color
local CENTRE = Vector2.new(0.5, 0.5)
local ROUND = UDim.new(0.5, 0)

local SOLO_SECONDS = 0.5 -- each award alone on a phone: six take half of AwardRules.SHOW_SECONDS
local ROW_SECONDS = 0.18 -- between two trays where all six fit with their award names

local AWARD_LOOK: { [AwardRules.AwardId]: { name: string, icon: string } } = {
	MostBonked = { name = "Most Bonked", icon = "💫" },
	CardGoblin = { name = "Card Goblin", icon = "🃏" },
	BonkMachine = { name = "Bonk Machine", icon = "🔨" },
	StormSnack = { name = "Storm Snack", icon = "🌪️" },
	SprayAndPray = { name = "Spray and Pray", icon = "🎯" },
	Slippery = { name = "Slippery", icon = "💨" },
}

local AwardsScreen = {}
AwardsScreen.__index = AwardsScreen

-- Each trophy's sheet of pictures (rbxassetid, AwardsFx.CELL) once it is uploaded; while one is empty, that award
-- shows its emoji. The winner wears Mvp, so that crown has no foot.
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
		_set: LunchScene.Set,
		_belt: Frame,
		_fx: AwardsFx.AwardsFx,
		_body: Frame, -- everything `draw` makes; emptied each time
		_continue: TextButton,
		_clock: Frame,
		_seconds: TextLabel,
		_summary: AwardRules.Summary?,
		_localId: number,
		_endsAt: number,
		_revealAt: number, -- os.clock when a reveal began; far back when the last show had none
		_shown: number, -- bumps on every show/hide, so an old reveal or countdown stops
	},
	AwardsScreen
))

local function put(object: GuiObject, rect: Rect)
	object.AnchorPoint = CENTRE
	object.Position = UDim2.fromOffset((rect.Min.X + rect.Max.X) / 2, (rect.Min.Y + rect.Max.Y) / 2)
	object.Size = UDim2.fromOffset(rect.Width, rect.Height)
end

local function place(object: GuiObject, x: number, y: number, w: number, h: number)
	object.Position = UDim2.fromScale(x, y)
	object.Size = UDim2.fromScale(w, h)
end

local function round(object: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = object
end

local function plain(name: string, parent: Instance, color: Color3): Frame
	local new = Instance.new("Frame")
	new.Name = name
	new.BackgroundColor3 = color
	new.BorderSizePixel = 0
	new.Active = false
	new.Interactable = false
	new.Parent = parent
	return new
end

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		child:Destroy()
	end
end

-- An award's 3D render, or the emoji until that is uploaded. No text stroke: it would ring the emoji.
local function art(parent: Instance, icon: string, image: string): GuiObject
	local object: GuiObject
	if image ~= "" then
		local picture = Instance.new("ImageLabel")
		picture.Image = image
		picture.ScaleType = Enum.ScaleType.Fit
		object = picture
	else
		local glyph = Instance.new("TextLabel")
		glyph.Text = icon
		glyph.TextScaled = true
		object = glyph
	end
	object.Name = "Art"
	object.BackgroundTransparency = 1
	object.AnchorPoint = CENTRE
	object.Parent = parent
	return object
end

-- Makes placed art a trophy: its sheet's calm pose, and with `fx` its loop. An emoji sways instead.
local function trophy(picture: GuiObject, turn: number, fx: AwardsFx.AwardsFx?)
	if picture:IsA("ImageLabel") then
		picture.ImageRectSize = AwardsFx.CELL
		if fx then
			fx:play(picture, turn)
		end
	elseif fx then
		fx:bob(picture, turn)
	end
end

-- A name at the one size that fits its box whole.
local function nameLabel(name: string, parent: Instance, text: string, size: number): TextLabel
	local label = UiKit.number(name, parent, size)
	label.Text = text
	return label
end

local function tween(object: Instance, seconds: number, style: Enum.EasingStyle, goal: { [string]: any })
	TweenService:Create(object, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), goal):Play()
end

local function pop(object: GuiObject)
	local scale = object:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = object
	tween(scale, 0.35, Enum.EasingStyle.Back, { Scale = 1 })
end

function AwardsScreen.new(parent: Instance, reducedMotion: boolean): AwardsScreen
	local backdrop = Instance.new("ScreenGui")
	backdrop.Name = "AwardsBackdrop"
	backdrop.ResetOnSpawn = false
	backdrop.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	backdrop.ScreenInsets = Enum.ScreenInsets.None
	backdrop.DisplayOrder = 17 -- over the HUD (10), under the main menu (20), like the map vote after it
	backdrop.Enabled = false
	local set = LunchScene.set(backdrop)
	set.wall.Active = true -- swallows taps meant for the world under it
	local belt = plain("BeltTop", backdrop, UiStyle.World.SlateCheck)
	local edge = plain("Edge", belt, PINK)
	edge.AnchorPoint = Vector2.new(0, 1)
	place(edge, 0, 1, 1, 0.12)

	local gui = Instance.new("ScreenGui")
	gui.Name = "Awards"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 18
	gui.Enabled = false

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Active = false
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = gui

	local self = setmetatable({
		gui = gui,
		reducedMotion = reducedMotion,
		_backdrop = backdrop,
		_set = set,
		_belt = belt,
		_fx = AwardsFx.new(reducedMotion),
		_body = body,
		_continue = nil :: any,
		_clock = nil :: any,
		_seconds = nil :: any,
		_summary = nil :: AwardRules.Summary?,
		_localId = 0,
		_endsAt = 0,
		_revealAt = -math.huge,
		_shown = 0,
	}, AwardsScreen)

	self._continue = UiKit.button("Continue", gui, "CONTINUE", "Primary", function()
		self:hide()
	end)
	local clock = plain("Clock", gui, Colors.Ink) -- over the button, not in it: the button's padding would move it
	round(clock, ROUND)
	local seconds = UiKit.label("Seconds", clock, 40)
	place(seconds, 0.1, 0.1, 0.8, 0.8)
	self._clock, self._seconds = clock, seconds

	local waiting = false
	local function moved()
		if not gui.Enabled or waiting then
			return
		end
		if os.clock() - self._revealAt < 0.3 then
			self:_draw(true) -- right after opening it is only the first layout
			return
		end
		waiting = true -- a window being dragged sends many: one redraw, finished, at its new size
		task.delay(0.1, function()
			waiting = false
			if gui.Enabled then
				self:_draw(false)
			end
		end)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(moved)
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(moved) -- a phone turned round: its notch changes sides
	backdrop.Parent = parent
	gui.Parent = parent
	return self
end

local function bodyOf(line: AwardRules.StatLine): Model?
	if not line.isBot then
		local player = Players:GetPlayerByUserId(line.id)
		return if player then player.Character else nil
	end
	local bots = Workspace:FindFirstChild("Bots")
	for _, model in if bots then bots:GetChildren() else {} do
		if model:IsA("Model") and model:GetAttribute("BotId") == line.id then
			return model
		end
	end
	return nil
end

-- Stands a still copy of `body` in `view`, from the thighs up; false when there is no whole character to copy. A
-- ViewportFrame with nothing moving in it draws once, so this costs nothing per frame.
local function stand(view: ViewportFrame, body: Model): boolean
	local archivable = body.Archivable
	body.Archivable = true
	local copy = body:Clone()
	body.Archivable = archivable
	local head = copy:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		copy:Destroy()
		return false
	end
	for _, item in copy:GetDescendants() do
		if
			item:IsA("LuaSourceContainer")
			or item:IsA("ForceField")
			or item:IsA("BillboardGui")
			or item:IsA("Sound") -- running loops until a script stops it
		then
			item:Destroy()
		elseif item:IsA("BasePart") or item:IsA("Decal") then
			(item :: any).LocalTransparencyModifier = 0 -- first person hides the local player's own head and face
		end
	end
	copy:PivotTo(CFrame.new()) -- characters face -Z
	copy.Parent = view
	local centre, size = copy:GetBoundingBox()
	local floor = centre.Position.Y - size.Y / 2
	local headTop = head.Position.Y + head.Size.Y / 2
	-- Room for hair or a hat, but wings or a giant hat may leave the picture instead of shrinking the player.
	local top = math.min(centre.Position.Y + size.Y / 2, headTop + head.Size.Y * 1.2)
	if AwardsScreen.Images.Mvp ~= "" then
		top += head.Size.Y * 0.9 -- the crown
	end
	local bottom = floor + 0.3 * (headTop - floor)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = (top - bottom) / 2 / math.tan(math.rad(15)) + size.Z / 2
	local focus = Vector3.new(head.Position.X, (top + bottom) / 2, centre.Position.Z)
	camera.CFrame = CFrame.lookAt(focus - Vector3.zAxis * distance, focus)
	camera.Parent = view
	view.CurrentCamera = camera
	return true
end

local function drawWinner(body: Frame, layout: AwardsLayout.Layout, mvp: AwardRules.StatLine?, fx: AwardsFx.AwardsFx)
	local holder = Instance.new("Frame")
	holder.Name = "Winner"
	holder.BackgroundTransparency = 1
	holder.Active = false
	put(holder, layout.winner)
	holder.Parent = body
	fx:sparkles(holder, Colors.Action, 6)
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = Color3.new(1, 1, 1) -- flat light: the skins are flat-coloured (style sheet)
	view.LightColor = Color3.new(1, 1, 1)
	view.Active = false
	view.Parent = holder
	local model = if mvp then bodyOf(mvp) else nil
	if not (model and stand(view, model)) then
		local headshot = if mvp
				and not mvp.isBot
				and mvp.id > 0
			then `rbxthumb://type=AvatarHeadShot&id={mvp.id}&w=420&h=420`
			else ""
		place(art(holder, if mvp then "🤖" else "🤷", headshot), 0.5, 0.56, 0.75, 0.88)
	end
	if mvp and AwardsScreen.Images.Mvp ~= "" then
		local crown = art(holder, "", AwardsScreen.Images.Mvp)
		place(crown, 0.5, 0.12, 0.3, 0.22)
		trophy(crown, 3, fx)
	end
end

local function drawSigns(
	body: Frame,
	layout: AwardsLayout.Layout,
	mvp: AwardRules.StatLine?,
	winner: number?,
	localId: number
)
	local titleFace, titleHolder = UiKit.sticker("TitleSign", body, PINK)
	put(titleHolder, layout.title)
	titleHolder.Rotation = -4
	local title = UiKit.label("Title", titleFace, 120)
	place(title, 0.05, 0.08, 0.9, 0.84)
	title.Text = if not mvp then "NO WINNER" elseif mvp.id == winner then "WINNER!" else "MVP"

	local nameFace, nameHolder = UiKit.sticker("NameSign", body, CREAM)
	put(nameHolder, layout.name)
	local text, size = AwardsLayout.signName(
		layout.name,
		if mvp then AwardRules.nameOf(mvp, localId) else "No winner this time" -- who won rounds may have left
	)
	local name = nameLabel("Name", nameFace, text, math.min(size, 48))
	name.Size = UDim2.fromScale(1, 1)

	if not mvp then
		return
	end
	local stats = {
		{ "RoundWins", mvp.roundWins, if mvp.roundWins == 1 then "round win" else "round wins" },
		{ "Knockouts", mvp.knockouts, AwardRules.word("BonkMachine", mvp.knockouts) },
	} :: { { any } }
	for i, stat in stats do
		local face, holder = UiKit.sticker(stat[1], body, Colors.Ink, UDim.new(0.12, 0))
		put(holder, layout.stats[i])
		local number = UiKit.label("Number", face, 160)
		number.TextColor3 = Colors.Action
		place(number, 0.05, 0.04, 0.9, 0.64)
		number.Text = tostring(stat[2])
		local word = UiKit.label("Word", face, 48)
		place(word, 0.06, 0.68, 0.88, 0.27)
		word.Text = stat[3]
	end
end

local function drawTray(
	parent: Instance,
	rect: Rect,
	award: AwardRules.Award,
	rows: AwardsLayout.Rows,
	localId: number,
	turn: number,
	fx: AwardsFx.AwardsFx? -- nil for a tray that is gone again in a moment: its steps would outlive it
): Frame
	local mine = award.player.id == localId
	local face, tray = UiKit.sticker(award.id, parent, if mine then PINK else TRAY, UDim.new(0.1, 0))
	put(tray, rect)
	if mine then -- raised and rimmed in white, so it stands out without its colour
		tray.Position -= UDim2.fromOffset(0, AwardsLayout.LIFT * rect.Height)
		local rim = face:FindFirstChildOfClass("UIStroke")
		if rim then
			rim.Color = Colors.Text
			rim.Thickness = 5
			if fx then
				fx:pulse(rim)
			end
		end
	end
	local look = AWARD_LOOK[award.id]
	local picture = art(face, look.icon, AwardsScreen.Images[award.id] or "")
	local spot = AwardsLayout.trophy(Rect.new(Vector2.zero, Vector2.new(rect.Width, rect.Height)), rows)
	put(picture, spot)
	trophy(picture, turn, fx)
	local number = UiKit.label("Number", face, 120)
	place(number, spot.Max.X / rect.Width, rows.number[1], 0.98 - spot.Max.X / rect.Width, rows.number[2])
	number.Text = tostring(award.value)
	local word = UiKit.label("Word", face, 48)
	place(word, 0.02, rows.word[1], 0.96, rows.word[2])
	word.Text = AwardRules.word(award.id, award.value)

	local who = AwardRules.nameOf(award.player, localId)
	local lines = AwardsLayout.split(who)
	local size = math.floor(math.min(rect.Width / 6, AwardsLayout.nameSize(rect, rows, who)))
	local name = nameLabel("Player", face, lines, size)
	name.TextColor3 = Colors.Action
	place(name, 0, rows.name[1], 1, rows.name[2])
	if rows.award[2] > 0 then
		local title = UiKit.label("Award", face, 32)
		place(title, 0.03, rows.award[1], 0.94, rows.award[2])
		title.Text = look.name
	end
	return tray
end

-- Returns the XP bar's fill, or nil when nothing was paid.
local function drawRewards(body: Frame, rect: Rect, reward: AwardRules.Reward?): Frame?
	local strip, holder = UiKit.sticker("Rewards", body, Colors.Ink)
	put(holder, rect)
	if not reward then
		local none = UiKit.label("NoReward", strip, 40)
		place(none, 0.04, 0.2, 0.92, 0.6)
		none.Text = "No XP or Brain Cells this match"
		return nil
	end
	local packs = reward.packsGained > 0
	local function amount(name: string, x: number, w: number, text: string, color: Color3)
		local label = UiKit.label(name, strip, 48)
		label.TextColor3 = color
		place(label, x, 0.2, w, 0.6)
		label.Text = text
	end
	amount("Xp", 0.02, 0.17, `+{reward.xp} XP`, Colors.Action)
	amount("Level", 0.2, 0.12, `Lv {reward.level}{if reward.levelsGained > 0 then "!" else ""}`, Colors.Text)
	amount("BrainCells", if packs then 0.62 else 0.8, 0.18, `🧠 +{reward.brainCells}`, Colors.Action)
	if packs then
		amount("Packs", 0.82, 0.16, `🎴 +{reward.packsGained}`, Colors.Action)
	end

	local bar = plain("XpBar", strip, Colors.PanelLight)
	place(bar, 0.34, 0.32, if packs then 0.26 else 0.44, 0.36)
	round(bar, ROUND)
	local fill = plain("Fill", bar, Colors.Action)
	fill.Size = UDim2.fromScale(0, 1)
	round(fill, ROUND)
	return fill
end

-- Draws the last summary at the screen's size now. `reveal`: bring it in piece by piece instead of all at once.
function AwardsScreen._draw(self: AwardsScreen, reveal: boolean)
	local summary = self._summary
	if not summary then
		return
	end
	self._shown += 1
	local shown = self._shown
	local localId = self._localId
	local fx, body = self._fx, self._body
	fx:stop()
	fx.reduced = self.reducedMotion
	clear(body)

	local result = AwardRules.compute(summary)
	local names = {}
	for i, award in result.awards do
		names[i] = AwardRules.nameOf(award.player, localId)
	end
	local safe = self.gui.AbsoluteSize:Max(Vector2.new(480, 240)) -- a gui not laid out yet says 0
	local layout = AwardsLayout.fit(safe, names)
	local offset = self.gui.AbsolutePosition - self._backdrop.AbsolutePosition
	LunchScene.fit(self._set, layout.centre + offset, layout.unit)
	local beltTop, beltEnd = layout.solo.Max.Y - 0.6 * layout.solo.Height, layout.rewards.Min.Y
	self._belt.Position = UDim2.fromOffset(0, offset.Y + beltTop)
	self._belt.Size = UDim2.new(1, 0, 0, beltEnd - beltTop)

	drawWinner(body, layout, result.mvp, fx)
	drawSigns(body, layout, result.mvp, summary.winner, localId)
	local belt = Instance.new("Frame")
	belt.Name = "Belt"
	belt.BackgroundTransparency = 1
	belt.Active = false
	belt.Size = UDim2.fromScale(1, 1)
	belt.Parent = body
	local trays: { Frame } = {}
	for i, award in result.awards do
		trays[i] = drawTray(belt, layout.trays[i], award, layout.rows, localId, i - 1, fx)
	end
	local reward = summary.reward
	local fill = drawRewards(body, layout.rewards, reward)
	local fraction = if reward then AwardRules.xpFraction(reward.levelXp, reward.xpToNext) else 0

	local continue, clock = self._continue, self._clock
	put(continue, layout.continue)
	local timed = self._endsAt > 0
	local across = 0.62 * layout.continue.Height
	clock.Visible = timed
	clock.AnchorPoint = CENTRE
	clock.Position = continue.Position + UDim2.fromOffset(layout.continue.Width / 2 - across * 0.72, -2)
	clock.Size = UDim2.fromOffset(across, across)
	local inset = continue:FindFirstChildOfClass("UIPadding")
	if inset then -- the word keeps clear of the countdown
		inset.PaddingLeft = UDim.new(0, 0.2 * across)
		inset.PaddingRight = UDim.new(0, if timed then 1.35 * across else 0.2 * across)
	end

	fx:start()
	if not reveal then
		if fill then
			fill.Size = UDim2.fromScale(fraction, 1)
		end
		return
	end

	local moving = not self.reducedMotion
	local winner = body:FindFirstChild("Winner") :: GuiObject
	if moving then
		pop(winner)
	end
	for _, tray in trays do
		tray.Visible = false
	end
	task.spawn(function()
		-- A phone's row has no room for the award names, so each award comes past alone first. Under Reduced Motion
		-- too: they only change places without moving.
		local alone: { AwardRules.Award } = if layout.detailed then {} else result.awards
		for _, award in alone do
			local solo = drawTray(body, layout.solo, award, AwardsLayout.DETAILED, localId, 0, nil)
			if moving then
				pop(solo)
			end
			task.wait(SOLO_SECONDS)
			if self._shown ~= shown then
				return
			end
			solo:Destroy()
		end
		for _, tray in trays do
			tray.Visible = true
			if moving then
				pop(tray)
				fx:ring(tray, Colors.Text)
				if layout.detailed then
					task.wait(ROW_SECONDS)
					if self._shown ~= shown then
						return
					end
				end
			end
		end
		if fill then
			if moving then
				tween(fill, 0.8, Enum.EasingStyle.Quad, { Size = UDim2.fromScale(fraction, 1) })
			else
				fill.Size = UDim2.fromScale(fraction, 1)
			end
		end
	end)
end

local function countdown(self: AwardsScreen, endsAt: number)
	while self.gui.Enabled and self._endsAt == endsAt do
		local left = endsAt - Workspace:GetServerTimeNow()
		self._seconds.Text = tostring(math.max(0, math.ceil(left)))
		if left <= 0 then
			self:hide()
			return
		end
		task.wait(math.min(left, 0.25)) -- the map vote opens on the dot
	end
end

-- Shows one match summary. `localId`: this player's UserId (marks "YOU"). `endsAt`: server time the awards
-- end and the screen closes itself (not the end of MatchEnd: the map vote comes after), 0 for no countdown. A player
-- who comes late sees the finished screen at once, or nothing once that time has passed.
function AwardsScreen.show(self: AwardsScreen, summary: AwardRules.Summary, localId: number, endsAt: number)
	local now = Workspace:GetServerTimeNow()
	if endsAt > 0 and now >= endsAt then
		self:hide() -- opening for one frame would take the gamepad selection from the map vote
		return
	end
	local late = AwardRules.isLate(now, endsAt)
	self._summary, self._localId, self._endsAt = summary, localId, endsAt
	self._revealAt = if late then -math.huge else os.clock()
	self._backdrop.Enabled = true
	self.gui.Enabled = true
	self:_draw(not late)
	if GuiService.SelectedObject == nil and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = self._continue -- never taken from Settings or another open menu
	end
	if endsAt > 0 then
		task.spawn(countdown, self, endsAt)
	end
end

function AwardsScreen.hide(self: AwardsScreen)
	self._shown += 1
	self._endsAt = 0
	self._fx:stop()
	if GuiService.SelectedObject == self._continue then
		GuiService.SelectedObject = nil
	end
	self.gui.Enabled = false
	self._backdrop.Enabled = false
	clear(self._body) -- the winner's copy would stay in memory until the next match
end

return AwardsScreen
