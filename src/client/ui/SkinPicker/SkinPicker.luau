--!strict
-- The skin picker (#30), moved here from the main menu's Characters page (#52) so the menu and the lobby
-- share one picker: portrait tiles on the left, the picked character standing large on a comic burst in the
-- middle, its name and a card on the right. One tap on a tile equips it (no PICK button, nothing to read):
-- the tile pops, the green PICKED chip jumps to it, the character drops onto the stage with a hop and the
-- burst flashes once. Built in Scale inside the `body` frame the caller sizes for PC or phone.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local BurstIdle = require(script.Parent.BurstIdle)
local SkinPickerModel = require(script.Parent.SkinPickerModel)
local UiKit = require(script.Parent.Parent.UiKit)

local Colors = UiStyle.Colors

local SkinPicker = {}

-- The menu hands in its own builders so the picker gets its outlines, SOON tag and press feel.
export type Parts = {
	corner: (object: Instance, radius: UDim) -> (),
	inkStroke: (object: Instance, thickness: number) -> (),
	soonTag: (parent: Instance) -> Frame,
	bind: (button: GuiButton, holder: Instance) -> (), -- hover and press feel for a plain button
}

export type Tile = { holder: Frame, button: TextButton, picked: Frame }

export type Picker = {
	tiles: { Tile },
	idle: (on: boolean) -> (), -- runs or stops the burst's idle loop (stop it while the page is hidden)
	setPicked: (index: number, animate: boolean) -> (),
	-- Shows skin `index`'s head in `holder` (the menu's player badge); false when it has no model to show.
	setBadge: (holder: GuiObject, index: number) -> boolean,
}

local function corner(object: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = object
end

local function inkStroke(object: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = Colors.Ink
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = object
end

-- The red tilted SOON tag, for a skin that is not in the game yet.
local function soonTag(parent: Instance): Frame
	local tag = Instance.new("Frame")
	tag.Name = "Soon"
	tag.BackgroundColor3 = Colors.Danger
	tag.AnchorPoint = Vector2.new(1, 0)
	tag.Position = UDim2.new(1, 10, 0, -12)
	tag.Size = UDim2.fromOffset(78, 30)
	tag.Rotation = 8
	tag.ZIndex = 3
	tag.Active = false
	corner(tag, UDim.new(0.3, 0))
	inkStroke(tag, UiStyle.Outline.Ui)
	local word = UiKit.label("Word", tag, 22)
	word.Size = UDim2.fromScale(1, 1)
	word.Text = "SOON"
	word.ZIndex = 3
	tag.Parent = parent
	return tag
end

SkinPicker.DEFAULT_PARTS = table.freeze({
	corner = corner,
	inkStroke = inkStroke,
	soonTag = soonTag,
	bind = function(_button: GuiButton, _holder: Instance) end, -- the pick pop is the feedback on its own
} :: Parts)

-- The menu's 3D icon sheet (#52 MenuIcons): Locked and Picked are cells 8 and 9 of a 3 x 3 sheet.
-- shortcut: two cells copied from MenuIcons, which is still on the unmerged menu branch; require it once #52 merges.
local ICON_SHEET = "rbxassetid://93281243363479"
local ICON_CELL, ICON_PAD, ICON_SIZE = 341, 2, 336
local ICONS = { Locked = 7, Picked = 8 }

local function icon(parent: Instance, name: "Locked" | "Picked"): ImageLabel
	local index = ICONS[name]
	local image = Instance.new("ImageLabel")
	image.Name = "Icon"
	image.BackgroundTransparency = 1
	image.Image = ICON_SHEET
	image.ImageRectOffset = Vector2.new(index % 3 * ICON_CELL + ICON_PAD, index // 3 * ICON_CELL + ICON_PAD)
	image.ImageRectSize = Vector2.new(ICON_SIZE, ICON_SIZE)
	image.ScaleType = Enum.ScaleType.Fit
	image.SizeConstraint = Enum.SizeConstraint.RelativeYY
	image.Active = false
	image.Parent = parent
	return image
end

-- Picker art, drawn white and tinted here (the white-layer method): one picture takes any character's colour.
local ART = {
	BurstShell = "rbxassetid://123814493720355", -- flat silhouette behind the spikes
	BurstBody = "rbxassetid://120250045766161", -- the shaded spikes
	CardBackdrop = "rbxassetid://99189612461507", -- the lit wall behind the card's portrait
}

-- Four across keeps the list to two rows, so a tile stays over UiStyle.MinTouch on the smallest phone.
local GRID_COLUMNS = 4
local GRID_WIDTH = 0.34 -- share of the page the tile grid takes, on the left

local function scaleOf(object: Instance): UIScale
	local found = object:FindFirstChildOfClass("UIScale")
	if found then
		return found
	end
	local scale = Instance.new("UIScale")
	scale.Name = "Pop"
	scale.Parent = object
	return scale
end

-- Snaps `object` to `from`, then tweens it to `to`; with reduced motion it just lands on `to`.
local function pop(object: Instance, from: { [string]: any }, to: { [string]: any }, info: TweenInfo, animate: boolean)
	if not animate or GuiService.ReducedMotionEnabled then
		for property, value in to do
			(object :: any)[property] = value
		end
		return
	end
	for property, value in from do
		(object :: any)[property] = value
	end
	TweenService:Create(object, info, to):Play()
end

local POP = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local HOP = TweenInfo.new(0.35, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out)
local FLASH = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function tile(parts: Parts, name: string, parent: Instance, color: Color3): Frame
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 0.8
	ratio.Parent = holder
	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.BackgroundColor3 = Colors.Ink
	shadow.Position = UDim2.fromOffset(5, 7)
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Active = false
	parts.corner(shadow, UiKit.CARD_RADIUS)
	shadow.Parent = holder
	local face = Instance.new("TextButton")
	face.Name = "Face"
	face.Text = ""
	face.AutoButtonColor = false
	face.BackgroundColor3 = color
	face.Size = UDim2.fromScale(1, 1)
	parts.corner(face, UiKit.CARD_RADIUS)
	parts.inkStroke(face, UiStyle.Outline.CardFrame)
	face.Parent = holder
	holder.Parent = parent
	return holder
end

-- Stands a still copy of `model` in `view`, seen from its front left. `bust` frames the head only.
-- A ViewportFrame with nothing moving in it draws once, so a page of these costs nothing per frame.
local function pose(view: ViewportFrame, model: Model, bust: boolean)
	view:ClearAllChildren()
	local archivable = model.Archivable
	model.Archivable = true
	local copy = model:Clone()
	model.Archivable = archivable
	for _, item in copy:GetDescendants() do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		end
	end
	copy:PivotTo(CFrame.new()) -- skins face -Z, like characters
	copy.Parent = view
	local centre, size = copy:GetBoundingBox()
	local focus, height = centre.Position, size.Y
	local head = copy:FindFirstChild("Head")
	if bust and head and head:IsA("BasePart") then
		focus, height = head.Position, head.Size.Y * 1.5 -- room for a plume or a hat
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = height / 2 / math.tan(math.rad(camera.FieldOfView / 2)) * 1.1
	camera.CFrame = CFrame.lookAt(focus + Vector3.new(-0.3, 0.1, -1).Unit * distance, focus)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function viewport(name: string, parent: Instance): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Name = name
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = Color3.new(1, 1, 1) -- flat light: the skins are flat-coloured (style sheet)
	view.LightColor = Color3.new(1, 1, 1)
	view.Active = false
	view.Parent = parent
	return view
end

local function layer(name: string, parent: Instance, image: string, tint: Color3): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Image = image
	label.ImageColor3 = tint
	label.Size = UDim2.fromScale(1, 1)
	label.ScaleType = Enum.ScaleType.Fit
	label.Active = false
	label.Parent = parent
	return label
end

type Chain = {
	object: Instance,
	first: { [string]: any },
	steps: { { info: TweenInfo, goal: { [string]: any } } },
	tweens: { Tween },
}

local function ease(seconds: number, eased: boolean): TweenInfo
	return TweenInfo.new(
		math.max(seconds, 0.03),
		if eased then Enum.EasingStyle.Sine else Enum.EasingStyle.Linear,
		Enum.EasingDirection.InOut
	)
end

-- The burst behind the big character, with the idle loop from BurstIdle. Each sprite sits in a holder the
-- size of the whole burst, so moving the holder turns and scales the sprite about the burst's centre.
-- Returns the burst frame, the sprites that take the character's colour, and a switch for the loop. The
-- loop is engine tweens chained key to key (no per-frame Luau); every sprite starts again together each
-- time round, so they cannot drift apart.
local function burst(parent: Instance): (Frame, { ImageLabel }, (on: boolean) -> ())
	local frame = Instance.new("Frame")
	frame.Name = "Burst"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.48)
	frame.Size = UDim2.fromScale(0.95, 0.95)
	frame.SizeConstraint = Enum.SizeConstraint.RelativeYY
	frame.Active = false
	frame.Parent = parent

	local tints = { shell = Colors.Ink, body = Colors.Action, fx = Colors.Text, core = Colors.Text }
	local own = { shell = ART.BurstShell, body = ART.BurstBody }
	local px = BurstIdle.canvas
	local tinted: { ImageLabel } = {}
	local chains: { Chain } = {}
	for _, sprite in BurstIdle.sprites do
		local holder = Instance.new("Frame")
		holder.Name = sprite.name
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Active = false
		holder.Parent = frame
		local at = sprite.at
		local image = layer("Image", holder, own[sprite.role] or BurstIdle.sheet, tints[sprite.role])
		image.Position = UDim2.fromScale(at[1] / px, at[2] / px)
		image.Size = UDim2.fromScale(at[3] / px, at[4] / px)
		image.ScaleType = Enum.ScaleType.Stretch
		if sprite.rect then
			image.ImageRectOffset = Vector2.new(sprite.rect[1], sprite.rect[2])
			image.ImageRectSize = Vector2.new(sprite.rect[3], sprite.rect[4])
		end
		if sprite.role == "fx" then
			table.insert(tinted, image)
		end

		local move: Chain = { object = holder, first = {}, steps = {}, tweens = {} }
		for i, key in sprite.move do
			local goal = {
				Position = UDim2.fromScale(0.5 + key[2], 0.5 + key[3]),
				Size = UDim2.fromScale(key[4], key[4]),
				Rotation = key[5],
			}
			if i == 1 then
				move.first = goal
			else
				local from = sprite.move[i - 1]
				table.insert(move.steps, { info = ease(key[1] - from[1], from[6]), goal = goal })
			end
		end
		local fade: Chain = { object = image, first = {}, steps = {}, tweens = {} }
		for i, key in sprite.fade do
			local goal = { ImageTransparency = 1 - key[2] }
			if i == 1 then
				fade.first = goal
			else
				local from = sprite.fade[i - 1]
				table.insert(fade.steps, { info = ease(key[1] - from[1], from[3]), goal = goal })
			end
		end
		for _, chain in { move, fade } do
			for property, value in chain.first do
				(chain.object :: any)[property] = value
			end
			if #chain.steps > 0 then
				table.insert(chains, chain)
			end
		end
	end

	local run = 0 -- counts starts and stops, so a round that was switched off never carries on
	local on = false
	local playing: { Tween } = {}
	local step: (chain: Chain, slot: number, i: number) -> ()
	-- Made once and replayed, so a running loop makes no garbage.
	local function tweenFor(chain: Chain, slot: number, i: number): Tween
		local made = chain.tweens[i]
		if made then
			return made
		end
		local tween = TweenService:Create(chain.object, chain.steps[i].info, chain.steps[i].goal)
		chain.tweens[i] = tween
		tween.Completed:Connect(function(state)
			-- A cancelled step (the loop stopped, or started its next round) does not carry on.
			-- A step that ends as the loop stops or restarts (deferred signals) must not run on either.
			if state == Enum.PlaybackState.Completed and on and playing[slot] == tween and chain.steps[i + 1] then
				step(chain, slot, i + 1)
			end
		end)
		return tween
	end
	function step(chain: Chain, slot: number, i: number)
		local tween = tweenFor(chain, slot, i)
		playing[slot] = tween
		tween:Play()
	end
	local function round(mine: number)
		if run ~= mine then
			return
		end
		for slot, chain in chains do
			if playing[slot] then
				playing[slot]:Cancel()
			end
			for property, value in chain.first do
				(chain.object :: any)[property] = value
			end
			step(chain, slot, 1)
		end
		task.delay(BurstIdle.seconds, round, mine)
	end
	return frame,
		tinted,
		function(want: boolean)
			if want == on then
				return
			end
			on = want
			run += 1
			if want then
				round(run)
			else
				for _, tween in playing do
					tween:Cancel()
				end
			end
		end
end

-- Builds the picker into `body`. `find` gives a skin's model (nil: not in the game yet), `states` says per
-- skin whether it can be picked, and `onPick` hears the index of a tapped open tile that wasn't picked yet.
function SkinPicker.build(
	body: Frame,
	skins: { SkinPickerModel.Skin },
	find: (id: string) -> Model?,
	states: { SkinPickerModel.State },
	onPick: (index: number) -> (),
	parts: Parts?
): Picker
	local kit = parts or SkinPicker.DEFAULT_PARTS
	local grid = Instance.new("Frame")
	grid.Name = "Grid"
	grid.BackgroundTransparency = 1
	grid.Position = UDim2.fromScale(0.035, 0.33)
	grid.Size = UDim2.fromScale(GRID_WIDTH, 0.52)
	-- The grid takes the shape of its tiles (0.8 wide each), so the rows sit together on any screen.
	local rows = math.ceil(#skins / GRID_COLUMNS)
	local gridShape = Instance.new("UIAspectRatioConstraint")
	gridShape.AspectRatio = GRID_COLUMNS * 0.8 / rows
	gridShape.Parent = grid
	grid.Parent = body

	-- The character stands in the middle on a comic burst; its name and a card sit on the right.
	local stageFrame = Instance.new("Frame")
	stageFrame.Name = "Stage"
	stageFrame.BackgroundTransparency = 1
	stageFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	stageFrame.Position = UDim2.fromScale(0.51, 0.56)
	stageFrame.Size = UDim2.fromScale(0.3, 0.84)
	stageFrame.Active = false
	stageFrame.Parent = body
	local burstFrame, burstFx, idle = burst(stageFrame)
	local burstScale = scaleOf(burstFrame)
	local view = viewport("View", stageFrame)

	local name = UiKit.label("Name", body, 64)
	name.Position = UDim2.fromScale(0.67, 0.15)
	name.Size = UDim2.fromScale(0.3, 0.13)
	name.TextXAlignment = Enum.TextXAlignment.Left
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.BackgroundColor3 = Colors.Text
	card.Position = UDim2.fromScale(0.67, 0.3)
	card.Size = UDim2.fromScale(0.295, 0.56)
	card.Active = false
	kit.corner(card, UDim.new(0, 6))
	kit.inkStroke(card, UiStyle.Outline.CardFrame)
	card.Parent = body
	local band = Instance.new("Frame")
	band.Name = "Band"
	band.Position = UDim2.fromScale(0.03, 0.04)
	band.Size = UDim2.fromScale(0.94, 0.6)
	band.ClipsDescendants = true
	band.Active = false
	kit.corner(band, UDim.new(0, 4))
	kit.inkStroke(band, UiStyle.Outline.Ui)
	band.Parent = card
	local wall = layer("Backdrop", band, ART.CardBackdrop, Colors.Text)
	wall.ScaleType = Enum.ScaleType.Crop
	local bust = viewport("Bust", band)
	local blurb = UiKit.label("Blurb", card, 44)
	blurb.Position = UDim2.fromScale(0.06, 0.68)
	blurb.Size = UDim2.fromScale(0.88, 0.28)
	blurb.TextWrapped = true
	blurb.TextColor3 = Colors.Ink
	local outline = blurb:FindFirstChildOfClass("UIStroke")
	if outline then
		outline:Destroy() -- ink text on a pale card needs no outline
	end

	local chosen = 0
	local models: { Model? } = {}
	local tiles: { Tile } = {}
	for i, skin in skins do
		local model = find(skin.id)
		models[i] = model
		local open = states[i] == "Open"
		local color = if open then UiStyle.Menu.Paint[skin.color].face else Colors.Disabled
		local column, row = (i - 1) % GRID_COLUMNS, (i - 1) // GRID_COLUMNS
		local holder = tile(kit, skin.id, grid, color)
		holder.Position = UDim2.fromScale((column + 0.5) / GRID_COLUMNS, (row + 0.5) / rows)
		holder.Size = UDim2.fromScale(0.86 / GRID_COLUMNS, 0.86 / rows)
		local button = holder:FindFirstChild("Face") :: TextButton
		-- No caption in the tile: at this size it would not read on a phone. The stage names the character.
		local art = Instance.new("Frame")
		art.Name = "Art"
		art.BackgroundColor3 = Colors.Text
		art.Position = UDim2.fromScale(0.08, 0.06)
		art.Size = UDim2.fromScale(0.84, 0.88)
		art.ClipsDescendants = true
		art.Active = false
		kit.corner(art, UiKit.RADIUS)
		kit.inkStroke(art, UiStyle.Outline.ArtWindow)
		art.Parent = button
		if model then
			pose(viewport("Portrait", art), model, true)
		end
		if not open then
			local lock = icon(art, "Locked")
			lock.AnchorPoint = Vector2.new(0.5, 0.5)
			lock.Position = UDim2.fromScale(0.5, 0.5)
			lock.Size = UDim2.fromScale(0.7, 0.7)
		end
		local picked = Instance.new("Frame")
		picked.Name = "Picked"
		picked.BackgroundColor3 = Colors.Curse
		picked.AnchorPoint = Vector2.new(0.5, 0.5)
		picked.Position = UDim2.fromScale(0.5, 0.02)
		picked.Size = UDim2.fromScale(1.15, 0.32) -- wider than the tile, so the word fits at the smallest text size
		picked.Rotation = -4
		picked.ZIndex = 3
		picked.Visible = false
		picked.Active = false
		kit.corner(picked, UDim.new(0.3, 0))
		kit.inkStroke(picked, UiStyle.Outline.Ui)
		picked.Parent = holder
		local word = UiKit.label("Word", picked, 22)
		word.Size = UDim2.fromScale(1, 1)
		word.Text = "PICKED"
		word.ZIndex = 3
		local check = icon(picked, "Picked")
		check.AnchorPoint = Vector2.new(0.85, 0.5) -- off the left end, clear of the word
		check.Position = UDim2.fromScale(0, 0.5)
		check.Size = UDim2.fromScale(1.3, 1.3)
		check.ZIndex = 4
		if open then
			kit.bind(button, holder)
			button.Activated:Connect(function()
				if i ~= chosen then
					onPick(i)
				end
			end)
		else
			button.Interactable = false
			if states[i] == "Soon" then
				kit.soonTag(holder)
			end
		end
		tiles[i] = { holder = holder, button = button, picked = picked }
	end

	local function setPicked(index: number, animate: boolean)
		local before = chosen
		chosen = index
		local skin, model = skins[index], models[index]
		name.Text = skin.name
		blurb.Text = skin.blurb
		local tint = UiStyle.Menu.Paint[skin.color].face
		band.BackgroundColor3, wall.ImageColor3 = tint, tint
		for _, image in burstFx do
			image.ImageColor3 = tint:Lerp(Colors.Text, 0.5) -- the rings carry a pale wash of the character's colour
		end
		view.Visible, bust.Visible = model ~= nil, model ~= nil
		if model then
			pose(view, model, false)
			pose(bust, model, true)
		end
		for i, entry in tiles do
			entry.picked.Visible = i == index
		end
		animate = animate and before ~= index
		pop(scaleOf(tiles[index].holder), { Scale = 0.85 }, { Scale = 1 }, POP, animate)
		pop(scaleOf(tiles[index].picked), { Scale = 0 }, { Scale = 1 }, POP, animate)
		pop(view, { Position = UDim2.fromScale(0, -0.1) }, { Position = UDim2.fromScale(0, 0) }, HOP, animate)
		pop(burstScale, { Scale = 1.25 }, { Scale = 1 }, FLASH, animate)
	end

	return {
		tiles = tiles,
		idle = idle,
		setPicked = setPicked,
		setBadge = function(holder: GuiObject, index: number): boolean
			-- lihfolk-ignore: findfirstchild-chain (the `or` makes one when it is missing)
			local badge = (holder:FindFirstChild("Skin") or viewport("Skin", holder)) :: ViewportFrame
			local model = models[index]
			badge.Visible = model ~= nil
			if model then
				pose(badge, model, true)
			end
			return model ~= nil
		end,
	}
end

return SkinPicker
