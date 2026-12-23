--!strict
-- The match-end awards screen (#25, "Order Up"): the cafeteria counter with the winner standing in the hatch,
-- their name and two big numbers on signs, up to six award trays on the belt below, and this player's XP and Brain
-- Cells along the bottom next to CONTINUE. AwardRules says who gets what, AwardsLayout where it goes and AwardsMotion
-- when it moves; this draws it. Each piece adds a step that puts it where it belongs at a given time, and one
-- Heartbeat runs them. The set is LunchSet's; the trays, signs and belt are plain frames until their pictures exist.
-- Specs: tests/unit/client/ui/Awards/

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local LunchSet = require(script.Parent.Parent.LunchSet)
local UiKit = require(script.Parent.Parent.UiKit)
local AwardRules = require(script.Parent.AwardRules)
local AwardsFx = require(script.Parent.AwardsFx)
local AwardsLayout = require(script.Parent.AwardsLayout)
local AwardsMotion = require(script.Parent.AwardsMotion)

local Colors = UiStyle.Colors
local CREAM = UiStyle.World.CreamFloor
local PINK = UiStyle.World.BerryMilk
local TRAY = UiStyle.Rarity.Rare.color
local CENTRE = Vector2.new(0.5, 0.5)
local ROUND = UDim.new(0.5, 0)

local CELL = Vector2.new(256, 256) -- a trophy's sheet: 4 x 4 pictures, left to right, top to bottom
local LIP = 0.03 -- of the screen's height
local GLINTS = { -155, -38, 18, 147 } -- degrees round the winner's head
local TICKS = { -170, -140, -52, -24, 4, 162 }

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

-- Each trophy's sheet of pictures (rbxassetid, 4 x 4 of CELL) once it is uploaded; while one is empty, that award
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

AwardsScreen.Parts = { Tray = "", MyTray = "" }

type Step = (t: number) -> () -- puts one piece where it belongs `t` seconds in

export type AwardsScreen = typeof(setmetatable(
	{} :: {
		gui: ScreenGui,
		reducedMotion: boolean,
		_backdrop: ScreenGui, -- its own gui: it runs under the top bar and notches, the content stays clear of them
		_under: Frame, -- all of the backdrop, and
		_root: Frame, -- all of the content: these two roll in and drop out together
		_set: LunchSet.LunchSet,
		_belt: Frame,
		_slats: any,
		_body: Frame, -- everything `draw` makes; emptied each time
		_continue: TextButton,
		_clock: Frame,
		_seconds: TextLabel,
		_summary: AwardRules.Summary?,
		_localId: number,
		_endsAt: number,
		_openedAt: number, -- os.clock when the show began; far back when a late player sees it finished
		_steps: { Step },
		_drawnAt: number?, -- the time the steps last ran with
		_size: Vector2?, -- the gui's size and corner in the last drawing
		_corner: Vector2?,
		_fall: number, -- px from its place to just out of sight, the pink edge included
		_measuring: boolean,
		_waiting: boolean, -- a redraw is on its way
		_connection: RBXScriptConnection?,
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

-- A see-through frame over its whole parent, to hold or move other pieces.
local function layer(name: string, parent: Instance): Frame
	local new = plain(name, parent, Colors.Ink)
	new.BackgroundTransparency = 1
	new.Interactable = true
	new.Size = UDim2.fromScale(1, 1)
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

-- Makes placed art a trophy: its sheet's calm pose. The step plays its loop once from `start`; an emoji rocks.
local function trophy(picture: GuiObject, start: number): Step
	if picture:IsA("ImageLabel") then
		picture.ImageRectSize = CELL
		return function(t)
			local frame = AwardsMotion.frame(t, start)
			picture.ImageRectOffset = Vector2.new(frame % 4, frame // 4) * CELL
		end
	end
	return function(t)
		picture.Rotation = math.sin(AwardsMotion.played(t, start) * 6 * math.pi) * 14
	end
end

-- A name at the one size that fits its box whole.
local function nameLabel(name: string, parent: Instance, text: string, size: number): TextLabel
	local label = UiKit.number(name, parent, size)
	label.Text = text
	return label
end

local function scaleOf(object: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = object
	return scale
end

function AwardsScreen.new(parent: Instance, reducedMotion: boolean): AwardsScreen
	local backdrop = Instance.new("ScreenGui")
	backdrop.Name = "AwardsBackdrop"
	backdrop.ResetOnSpawn = false
	backdrop.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	backdrop.ScreenInsets = Enum.ScreenInsets.None
	backdrop.DisplayOrder = 17 -- over the HUD (10), under the main menu (20), like the map vote after it
	backdrop.Enabled = false
	local under = layer("Root", backdrop)
	local room = layer("Set", under)
	room.ClipsDescendants = true -- the pictures reach far above the screen, in sight while it rolls up and drops out
	local set = LunchSet.new(room)
	set.wall.Active = true -- swallows taps meant for the world under it
	local belt = plain("BeltTop", under, UiStyle.World.SlateCheck)
	local edge = plain("Edge", belt, PINK)
	edge.AnchorPoint = Vector2.new(0, 1)
	place(edge, 0, 1, 1, 0.12)
	local slats = layer("Slats", belt)
	local lip = plain("Lip", under, PINK) -- the counter's front edge, seen as it rolls up and drops away
	lip.AnchorPoint = Vector2.new(0, 1)
	place(lip, 0, 0, 1, LIP)

	local gui = Instance.new("ScreenGui")
	gui.Name = "Awards"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 18
	gui.Enabled = false

	local root = layer("Root", gui)
	local body = layer("Body", root)

	local self = setmetatable({
		gui = gui,
		reducedMotion = reducedMotion,
		_backdrop = backdrop,
		_under = under,
		_root = root,
		_set = set,
		_belt = belt,
		_slats = slats,
		_body = body,
		_continue = nil :: any,
		_clock = nil :: any,
		_seconds = nil :: any,
		_summary = nil :: AwardRules.Summary?,
		_localId = 0,
		_endsAt = 0,
		_openedAt = -math.huge,
		_steps = {} :: { Step },
		_drawnAt = nil :: number?,
		_size = nil :: Vector2?,
		_corner = nil :: Vector2?,
		_fall = 0,
		_measuring = false,
		_waiting = false,
		_connection = nil :: RBXScriptConnection?,
	}, AwardsScreen)

	self._continue = UiKit.button("Continue", root, "CONTINUE", "Primary", function()
		self:skip()
	end)
	local clock = plain("Clock", root, Colors.Ink) -- over the button, not in it: the button's padding would move it
	round(clock, ROUND)
	local seconds = UiKit.label("Seconds", clock, 40)
	place(seconds, 0.1, 0.1, 0.8, 0.8)
	self._clock, self._seconds = clock, seconds

	local function moved()
		self:_moved()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(moved)
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(moved) -- a phone turned round: its notch changes sides
	backdrop.Parent = parent
	gui.Parent = parent
	return self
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
	top += head.Size.Y * 0.9 -- the crown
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

-- One summary being drawn.
type Scene = {
	body: Frame,
	layout: AwardsLayout.Layout,
	awards: { AwardRules.Award }, -- in the row's order
	plays: { number }, -- when each one's trophy plays its loop
	localId: number,
	width: number, -- px, the whole screen's
	still: boolean, -- Reduced Motion
	steps: { Step },
}

-- The winner coming up behind the counter, the crown that drops on their head, and the burst it sets off.
local function drawWinner(scene: Scene, mvp: AwardRules.StatLine?)
	local rect = scene.layout.winner
	local w, h = rect.Width, rect.Height
	local hatch = layer("Hatch", scene.body) -- cuts them off at the counter's edge; open above, where the crown is
	hatch.ClipsDescendants = true
	hatch.Position = UDim2.fromOffset(0, -h)
	hatch.Size = UDim2.new(1, 0, 0, 2 * h)
	local x = rect.Min.X + w / 2

	if mvp then
		local burst = layer("Burst", hatch)
		local hub = AwardsFx.fan(burst, UDim2.fromOffset(x, 1.45 * h), 0, CREAM, 0, 6)
		local bars = hub:GetChildren() :: { any }
		local glints, ticks = {}, {}
		for i in GLINTS do
			glints[i] = AwardsFx.glint(burst, Colors.Action)
		end
		for i, angle in TICKS do
			local tick = plain("Tick", burst, Colors.Text)
			tick.AnchorPoint = CENTRE
			tick.Rotation = angle
			round(tick, ROUND)
			local stroke = Instance.new("UIStroke")
			stroke.Color = Colors.Ink
			stroke.Thickness = 2
			stroke.Parent = tick
			ticks[i] = tick
		end
		table.insert(scene.steps, function(t)
			local spread, strength = AwardsMotion.burst(t)
			burst.Visible = strength > 0
			if strength == 0 then
				return
			end
			hub.Size = UDim2.fromOffset(1.5 * w * spread, 1.5 * w * spread)
			for _, bar in bars do
				bar.BackgroundTransparency = 1 - 0.7 * strength
			end
			local function throw(piece: Frame, angle: number, reach: number)
				local at = math.rad(angle)
				piece.Position =
					UDim2.fromOffset(x + math.cos(at) * reach * h * spread, (1.45 + math.sin(at) * reach * spread) * h)
			end
			for i, glint in glints do
				throw(glint, GLINTS[i], 0.5)
				glint.Size = UDim2.fromOffset(0.18 * h * strength, 0.18 * h * strength)
			end
			for i, tick in ticks do
				throw(tick, TICKS[i], 0.56)
				tick.Size = UDim2.fromOffset(0.13 * h * strength, 0.035 * h)
			end
		end)
	end

	local holder = layer("Winner", hatch)
	holder.AnchorPoint = CENTRE
	table.insert(scene.steps, function(t)
		local drop, size, tilt = AwardsMotion.winner(t)
		holder.Position = UDim2.fromOffset(x, (1.5 + drop) * h)
		holder.Size = UDim2.fromOffset(w * size, h * size)
		holder.Rotation = tilt
	end)
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = Color3.new(1, 1, 1) -- flat light: the skins are flat-coloured (style sheet)
	view.LightColor = Color3.new(1, 1, 1)
	view.Active = false
	view.Parent = holder
	local model = if mvp then Fighters.find(mvp.id) else nil
	if not (model and stand(view, model)) then
		local headshot = if mvp
				and not mvp.isBot
				and mvp.id > 0
			then `rbxthumb://type=AvatarHeadShot&id={mvp.id}&w=420&h=420`
			else ""
		place(art(holder, if mvp then "🤖" else "🤷", headshot), 0.5, 0.56, 0.75, 0.88)
	end
	if not mvp then
		return
	end

	local crown = art(holder, "👑", AwardsScreen.Images.Mvp)
	crown.Name = "Crown"
	crown.AnchorPoint = Vector2.new(0.5, 1) -- pressed flat onto the head, not round its own middle
	table.insert(scene.steps, function(t)
		local drop, tilt, press = AwardsMotion.crown(t)
		crown.Visible = t >= AwardsMotion.CROWN -- it waits above the screen, in sight while the counter rolls up
		crown.Position = UDim2.fromScale(0.5, 0.23 + drop)
		crown.Size = UDim2.fromScale(0.3 * (1 + press), 0.22 * (1 - press))
		crown.Rotation = tilt
	end)
	if crown:IsA("ImageLabel") then
		local play = trophy(crown, AwardsMotion.HIT)
		if not scene.still then
			table.insert(scene.steps, play)
		end
	end
end

local function drawSigns(scene: Scene, mvp: AwardRules.StatLine?, winner: number?)
	local body, layout = scene.body, scene.layout
	local titleFace, titleHolder = UiKit.sticker("TitleSign", body, PINK)
	put(titleHolder, layout.title)
	titleHolder.Rotation = if layout.detailed then -4 else -2
	local title = UiKit.label("Title", titleFace, 120)
	place(title, 0.05, 0.08, 0.9, 0.84)
	title.Text = if not mvp then "NO WINNER" elseif mvp.id == winner then "WINNER!" else "MVP"
	local titleScale = scaleOf(titleHolder)
	table.insert(scene.steps, function(t)
		titleHolder.Visible = t >= AwardsMotion.HIT
		titleScale.Scale = 0.4 + 0.6 * AwardsMotion.pop(t, AwardsMotion.HIT)
	end)

	-- The other signs slide in from their own side of the screen (-1 left, 1 right), so nothing crosses the title.
	local function slide(holder: Frame, side: number, from: number)
		local home = holder.Position
		table.insert(scene.steps, function(t)
			holder.Position = home + UDim2.fromOffset(side * (1 - AwardsMotion.arrive(t, from)) * scene.width / 2, 0)
		end)
	end

	local nameFace, nameHolder = UiKit.sticker("NameSign", body, CREAM)
	put(nameHolder, layout.name)
	slide(nameHolder, -1, AwardsMotion.NAME)
	local text, size = AwardsLayout.signName(
		layout.name,
		if mvp then AwardRules.nameOf(mvp, scene.localId) else "No winner this time" -- who won rounds may have left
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
		slide(holder, 1, AwardsMotion.STATS)
		local number = UiKit.label("Number", face, 160)
		number.TextColor3 = Colors.Action
		place(number, 0.05, 0.04, 0.9, 0.64)
		number.Text = tostring(stat[2])
		local word = UiKit.label("Word", face, 48)
		place(word, 0.06, 0.68, 0.88, 0.27)
		word.Text = stat[3]
	end
end

-- `countFrom`: when its number counts up; nil for a tray that opens with it.
local function drawTray(
	scene: Scene,
	parent: Instance,
	rect: Rect,
	slot: number,
	rows: AwardsLayout.Rows,
	countFrom: number?
): Frame
	local award = scene.awards[slot]
	local mine = award.player.id == scene.localId
	local face, tray = UiKit.sticker(award.id, parent, if mine then PINK else TRAY, UDim.new(0.1, 0))
	put(tray, rect)
	if mine then -- raised and rimmed in white, so it stands out without its colour
		tray.Position -= UDim2.fromOffset(0, AwardsLayout.LIFT * rect.Height)
		local rim = face:FindFirstChildOfClass("UIStroke")
		if rim then
			rim.Color = Colors.Text
			rim.Thickness = 5
		end
	end
	local look = AWARD_LOOK[award.id]
	local picture = art(face, look.icon, AwardsScreen.Images[award.id] or "")
	local w, h = rect.Width, rect.Height
	local spot = AwardsLayout.trophy(Rect.new(0, 0, w, h), rows)
	place(
		picture,
		(spot.Min.X + spot.Width / 2) / w,
		(spot.Min.Y + spot.Height / 2) / h,
		spot.Width / w,
		spot.Height / h
	)
	local play = trophy(picture, scene.plays[slot])
	if not scene.still then
		table.insert(scene.steps, play)
	end

	local room = 0.98 * w - spot.Max.X
	-- A number that counts gets the size its last value has, so it does not shrink as its digits come.
	local largest = if countFrom
		then AwardsLayout.textSize(AwardsLayout.em(tostring(award.value)), 1, room, rows.number[2] * h)
		else 120
	local number = UiKit.label("Number", face, math.clamp(largest, UiStyle.MinText, 120))
	place(number, spot.Max.X / w, rows.number[1], room / w, rows.number[2])
	number.Text = tostring(award.value)
	if countFrom then
		table.insert(scene.steps, function(t)
			number.Text = tostring(AwardsMotion.count(t, countFrom, award.value))
		end)
	end
	local word = UiKit.label("Word", face, 48)
	place(word, 0.02, rows.word[1], 0.96, rows.word[2])
	word.Text = AwardRules.word(award.id, award.value)

	local who = AwardRules.nameOf(award.player, scene.localId)
	local lines = AwardsLayout.split(who)
	local size = math.floor(math.min(w / 6, AwardsLayout.nameSize(rect, rows, who)))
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

-- A phone's row has no room for the award names, so the awards ride by big first: all of them, or the row's last
-- slots and then its first `last`, which shrink into the row while the others come back to it.
local function drawGroups(scene: Scene, belt: Frame, row: { Frame }, last: number, groups: number)
	for group = 1, groups do
		local leads = group == groups
		local first, final = if leads then 1 else last + 1, if leads then last else #scene.awards
		local train = layer(`Group{group}`, scene.body)
		local places = AwardsLayout.group(scene.layout, final - first + 1)
		for slot = first, final do
			local lands = if group == 2 then AwardsMotion.SECOND else AwardsMotion.FIRST
			local big = drawTray(scene, train, places[slot - first + 1], slot, AwardsLayout.DETAILED, lands)
			local tray = row[slot]
			local home, size = tray.Position, tray.Size
			local start, startSize = big.Position, big.Size
			table.insert(scene.steps, function(t)
				local there = AwardsMotion.row(t)
				if leads then
					tray.Position = start:Lerp(home, there)
					tray.Size = startSize:Lerp(size, there)
				else
					tray.Position = home + UDim2.fromOffset((1 - there) * scene.width, 0)
				end
			end)
		end
		table.insert(scene.steps, function(t)
			train.Visible = t < AwardsMotion.ROW
			train.Position = UDim2.fromOffset((AwardsMotion.belt(t, groups, false) - group) * scene.width, 0)
		end)
	end
	table.insert(scene.steps, function(t)
		belt.Visible = t >= AwardsMotion.ROW
	end)
end

local function drawRewards(scene: Scene, reward: AwardRules.Reward?)
	local rect = scene.layout.rewards
	local strip, holder = UiKit.sticker("Rewards", scene.body, Colors.Ink)
	put(holder, rect)
	local home = holder.Position
	table.insert(scene.steps, function(t) -- up from under the screen
		local below = 1 - AwardsMotion.arrive(t, AwardsMotion.REWARDS)
		holder.Position = home + UDim2.fromOffset(0, below * 2 * rect.Height)
	end)
	if not reward then
		local none = UiKit.label("NoReward", strip, 40)
		place(none, 0.04, 0.2, 0.92, 0.6)
		none.Text = "No XP or Brain Cells this match"
		return
	end
	local packs = reward.packsGained > 0
	local function amount(name: string, x: number, w: number, text: string, color: Color3): TextLabel
		local label = UiKit.label(name, strip, 48)
		label.TextColor3 = color
		place(label, x, 0.2, w, 0.6)
		label.Text = text
		return label
	end
	amount("Xp", 0.02, 0.17, `+{reward.xp} XP`, Colors.Action)
	local level = amount("Level", 0.2, 0.12, "", Colors.Text)
	local brainCells = amount("BrainCells", if packs then 0.62 else 0.8, 0.18, "", Colors.Action)
	if packs then
		local pack = amount("Packs", 0.9, 0.16, `🎴 +{reward.packsGained}`, Colors.Action)
		pack.AnchorPoint = CENTRE -- pops from its middle
		pack.Position = UDim2.fromScale(0.9, 0.5)
		local scale = scaleOf(pack)
		table.insert(scene.steps, function(t)
			pack.Visible = t >= AwardsMotion.PACK
			scale.Scale = 0.4 + 0.6 * AwardsMotion.pop(t, AwardsMotion.PACK)
		end)
	end

	local bar = plain("XpBar", strip, Colors.PanelLight)
	place(bar, 0.34, 0.32, if packs then 0.26 else 0.44, 0.36)
	round(bar, ROUND)
	local fill = plain("Fill", bar, Colors.Action)
	round(fill, ROUND)
	local before = AwardRules.xpFractionBefore(reward)
	local after = AwardRules.xpFraction(reward.levelXp, reward.xpToNext)
	local levelled = reward.levelsGained > 0
	table.insert(scene.steps, function(t)
		fill.Size = UDim2.fromScale(AwardsMotion.xp(t, before, after, levelled), 1)
		level.Text = if not levelled
			then `Lv {reward.level}`
			elseif t < AwardsMotion.LEVEL then `Lv {reward.level - reward.levelsGained}`
			else `Lv {reward.level}!`
		brainCells.Text = `🧠 +{AwardsMotion.count(t, AwardsMotion.BRAIN, reward.brainCells)}`
	end)
end

-- Puts every piece where it belongs now. While everything rests the time stands still and only the end is watched.
function AwardsScreen._place(self: AwardsScreen)
	local t = os.clock() - self._openedAt
	if self.reducedMotion then
		t = AwardsMotion.still(t)
	elseif t >= AwardsMotion.DONE then
		t = math.huge
	end
	if t ~= self._drawnAt then
		self._drawnAt = t
		for _, step in self._steps do
			step(t)
		end
	end
	local ends = self._endsAt > 0 and not self.reducedMotion
	local left = if ends then self._endsAt - Workspace:GetServerTimeNow() else math.huge
	local drop = AwardsMotion.shell(t, left) * self._fall
	self._under.Position = UDim2.fromOffset(0, drop)
	self._root.Position = UDim2.fromOffset(0, drop)
end

-- The gui has a new size or corner, or says so again.
function AwardsScreen._moved(self: AwardsScreen)
	if not self.gui.Enabled or self._waiting or self._measuring then
		return
	end
	if self.gui.AbsoluteSize == self._size and self.gui.AbsolutePosition == self._corner then
		return
	end
	if os.clock() - self._openedAt < 0.3 then
		self:_draw() -- right after opening it is only the first layout
		return
	end
	self._waiting = true -- a window being dragged sends many: one redraw at its new size, at the same moment of the show
	task.delay(0.1, function()
		self._waiting = false
		if self.gui.Enabled then
			self:_draw()
		end
	end)
end

-- Draws the last summary at the screen's size now, at the moment of the show it has reached.
function AwardsScreen._draw(self: AwardsScreen)
	local summary = self._summary
	if not summary then
		return
	end
	self._measuring = true -- reading a size can fire its Changed, which would draw the whole screen inside this one
	local size, corner = self.gui.AbsoluteSize, self.gui.AbsolutePosition
	local full, offset = self._backdrop.AbsoluteSize, corner - self._backdrop.AbsolutePosition
	self._measuring = false
	local safe = size:Max(Vector2.new(480, 240)) -- a gui not laid out yet says 0
	local width = math.max(full.X, safe.X)
	self._size, self._corner, self._fall = size, corner, (1 + LIP) * math.max(full.Y, safe.Y)
	local body, localId = self._body, self._localId
	clear(body)

	local result = AwardRules.compute(summary)
	local mine: number? = nil
	for i, award in result.awards do
		if award.player.id == localId then
			mine = i
			break
		end
	end
	local order, last = AwardsMotion.line(#result.awards, mine)
	local awards: { AwardRules.Award }, names = {}, {}
	for slot, i in order do
		awards[slot] = result.awards[i]
		names[slot] = AwardRules.nameOf(awards[slot].player, localId)
	end
	local layout = AwardsLayout.fit(safe, names)
	LunchSet.fit(self._set, layout.centre + offset, layout.unit)
	local beltTop, beltEnd = layout.big.Max.Y - 0.6 * layout.big.Height, layout.rewards.Min.Y
	self._belt.Position = UDim2.fromOffset(0, offset.Y + beltTop)
	self._belt.Size = UDim2.new(1, 0, 0, beltEnd - beltTop)

	local roomy = layout.detailed
	local scene: Scene = {
		body = body,
		layout = layout,
		awards = awards,
		plays = AwardsMotion.plays(#awards, last, roomy),
		localId = localId,
		width = width,
		still = self.reducedMotion,
		steps = {},
	}
	drawWinner(scene, result.mvp)
	drawSigns(scene, result.mvp, summary.winner)
	local belt = layer("Belt", body)
	local row: { Frame } = {}
	for slot in awards do
		local countFrom = if roomy then AwardsMotion.ROOMY else nil
		row[slot] = drawTray(scene, belt, layout.trays[slot], slot, layout.rows, countFrom)
	end
	local groups = if not roomy and #awards > last then 2 else 1
	if roomy then
		table.insert(scene.steps, function(t)
			belt.Position = UDim2.fromOffset((AwardsMotion.belt(t, 1, true) - 1) * scene.width, 0)
		end)
	elseif AwardsMotion.row(os.clock() - self._openedAt) < 1 then
		drawGroups(scene, belt, row, last, groups)
	end
	drawRewards(scene, summary.reward)

	-- The belt's slats, a belt's height apart, run along with the trays.
	local slats, apart = self._slats, beltEnd - beltTop
	clear(slats)
	for i = 0, math.ceil(scene.width / apart) do
		local slat = plain("Slat", slats, Colors.Ink)
		slat.BackgroundTransparency = 0.75
		slat.Position = UDim2.fromOffset((i - 1) * apart, 0)
		slat.Size = UDim2.new(0, 4, 0.88, 0)
	end
	table.insert(scene.steps, function(t)
		slats.Position = UDim2.fromOffset(AwardsMotion.belt(t, groups, roomy) * scene.width % apart, 0)
	end)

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

	self._steps, self._drawnAt = scene.steps, nil
	self:_place() -- before the first frame draws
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
	self._openedAt = if late then -math.huge else os.clock()
	self._backdrop.Enabled = true
	self.gui.Enabled = true
	self:_draw()
	if not late then
		self._openedAt = os.clock() -- building it takes a cheap phone a moment, and the counter rolls up in 0.18 s
		self:_place()
	end
	if not self._connection then
		self._connection = RunService.Heartbeat:Connect(function()
			debug.profilebegin("Awards")
			self:_place()
			debug.profileend()
		end)
	end
	if endsAt > 0 then
		task.spawn(countdown, self, endsAt)
	end
end

-- Gives a gamepad with nothing selected CONTINUE.
function AwardsScreen.select(self: AwardsScreen)
	if GuiService.SelectedObject == nil and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = self._continue
	end
end

-- CONTINUE. Until the crown lands a tap or a jump was still meant for the fight.
function AwardsScreen.skip(self: AwardsScreen)
	if os.clock() - self._openedAt >= AwardsMotion.HIT then
		self:hide()
	end
end

function AwardsScreen.hide(self: AwardsScreen)
	self._endsAt = 0
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	table.clear(self._steps)
	if GuiService.SelectedObject == self._continue then
		GuiService.SelectedObject = nil
	end
	self.gui.Enabled = false
	self._backdrop.Enabled = false
	clear(self._body) -- the winner's copy would stay in memory until the next match
end

return AwardsScreen
