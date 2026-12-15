--!strict
-- The menu's side pages (#52): Characters, Settings and Store. MainMenu owns the paging and hands in its own
-- part builders, so every page gets the same slabs, outlines and press feel. Everything here is laid out in
-- Scale inside the page's body frame, which MainMenu sizes for PC or phone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local BurstIdle = require(script.Parent.BurstIdle)
local MenuIcons = require(script.Parent.MenuIcons)
local MenuModel = require(script.Parent.MenuModel)
local SettingsModel = require(script.Parent.Parent.Settings.SettingsModel)
local UiKit = require(script.Parent.Parent.UiKit)

local Colors = UiStyle.Colors

local MenuPages = {}

export type Parts = {
	-- A MainMenu slab: returns { holder: Frame, button: TextButton, ... }.
	slab: (name: string, parent: Instance, text: string, kind: UiKit.ButtonKind, onPress: () -> ()) -> any,
	corner: (object: Instance, radius: UDim) -> (),
	inkStroke: (object: Instance, thickness: number) -> (),
	soonTag: (parent: Instance) -> Frame,
	bind: (button: GuiButton, holder: Instance) -> (), -- hover, press and pop feel for a plain button
}

local function tile(parts: Parts, name: string, parent: Instance, x: number, width: number, color: Color3): Frame
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(x, 0.5)
	holder.Size = UDim2.fromScale(width, 1)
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

local function window(parts: Parts, parent: Instance): Frame
	local art = Instance.new("Frame")
	art.Name = "Art"
	art.BackgroundColor3 = Colors.Text
	art.Position = UDim2.fromScale(0.1, 0.08)
	art.Size = UDim2.fromScale(0.8, 0.56)
	art.Active = false
	parts.corner(art, UiKit.RADIUS)
	parts.inkStroke(art, UiStyle.Outline.ArtWindow)
	art.Parent = parent
	return art
end

local function caption(parent: Instance, text: string): TextLabel
	local label = UiKit.label("Name", parent, 30)
	label.Position = UDim2.fromScale(0.06, 0.68)
	label.Size = UDim2.fromScale(0.88, 0.26)
	label.TextWrapped = true
	label.Text = text
	return label
end

export type SkinTile = { holder: Frame, button: TextButton, picked: Frame, face: ImageLabel? }
-- The big character in the middle of the page: `view` for a 3D skin, `face` for the player's own headshot.
export type SkinStage = {
	view: ViewportFrame,
	face: ImageLabel,
	cardFace: ImageLabel, -- the same headshot, on the card
	name: TextLabel,
	blurb: TextLabel,
	pick: TextButton,
	idle: (on: boolean) -> (), -- runs or stops the burst's idle loop
	show: (index: number) -> (), -- previews a character without picking it
	setPicked: (index: number) -> (),
	-- Shows character `index`'s face in `holder` (the player badge); false when it has no 3D model to show.
	setBadge: (holder: GuiObject, index: number) -> boolean,
}

-- Four across keeps seven skins to two rows, so a tile stays over UiStyle.MinTouch on the smallest phone.
local GRID_COLUMNS = 4
local GRID_WIDTH = 0.34 -- share of the page the tile grid takes, on the left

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

-- Menu art, drawn white and tinted here (the white-layer method): one picture can take any character's colour.
local ART = {
	BurstShell = "rbxassetid://123814493720355", -- flat silhouette behind the spikes
	BurstBody = "rbxassetid://120250045766161", -- the shaded spikes
	CardBackdrop = "rbxassetid://99189612461507", -- the lit wall behind the card's portrait
}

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
-- Returns the sprites that take the character's colour, and a switch for the loop. The loop is engine
-- tweens chained key to key (no per-frame Luau); every sprite starts again together each time round, so
-- they cannot drift apart.
local function burst(parent: Instance): ({ ImageLabel }, (on: boolean) -> ())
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
	local playing: { Tween } = {}
	local function step(chain: Chain, slot: number, i: number)
		local tween = chain.tweens[i]
		if not tween then -- made once and replayed, so a running loop makes no garbage
			tween = TweenService:Create(chain.object, chain.steps[i].info, chain.steps[i].goal)
			chain.tweens[i] = tween
			tween.Completed:Connect(function(state)
				-- A cancelled step (the loop stopped, or started its next round) does not carry on.
				if state == Enum.PlaybackState.Completed and chain.steps[i + 1] then
					step(chain, slot, i + 1)
				end
			end)
		end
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
	local on = false
	return tinted,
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

-- Characters: a grid of portrait tiles on the left and the picked character standing large on the right.
-- A skin shows its real model from `find` (head in the tile, whole body on the stage); a skin whose model
-- is not in the game yet is grey with SOON. Tapping an open tile picks it.
function MenuPages.skins(
	parts: Parts,
	body: Frame,
	skins: { MenuModel.Skin },
	find: (id: string) -> Model?,
	onPick: (id: string) -> ()
): ({ SkinTile }, SkinStage)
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

	-- The character stands in the middle on a comic burst; its name, a card and PICK sit on the right.
	local stageFrame = Instance.new("Frame")
	stageFrame.Name = "Stage"
	stageFrame.BackgroundTransparency = 1
	stageFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	stageFrame.Position = UDim2.fromScale(0.51, 0.56)
	stageFrame.Size = UDim2.fromScale(0.3, 0.84)
	stageFrame.Active = false
	stageFrame.Parent = body
	local burstFx, idle = burst(stageFrame)
	local view = viewport("View", stageFrame)
	local bigFace = Instance.new("ImageLabel")
	bigFace.Name = "Face"
	bigFace.BackgroundTransparency = 1
	bigFace.AnchorPoint = Vector2.new(0.5, 0.5)
	bigFace.Position = UDim2.fromScale(0.5, 0.48)
	bigFace.Size = UDim2.fromScale(0.5, 0.5)
	bigFace.SizeConstraint = Enum.SizeConstraint.RelativeYY
	bigFace.ScaleType = Enum.ScaleType.Fit
	bigFace.Active = false
	bigFace.Parent = stageFrame

	local name = UiKit.label("Name", body, 64)
	name.Position = UDim2.fromScale(0.67, 0.15)
	name.Size = UDim2.fromScale(0.3, 0.13)
	name.TextXAlignment = Enum.TextXAlignment.Left
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.BackgroundColor3 = Colors.Text
	card.Position = UDim2.fromScale(0.67, 0.3)
	card.Size = UDim2.fromScale(0.295, 0.42)
	card.Active = false
	parts.corner(card, UDim.new(0, 6))
	parts.inkStroke(card, UiStyle.Outline.CardFrame)
	card.Parent = body
	local band = Instance.new("Frame")
	band.Name = "Band"
	band.Position = UDim2.fromScale(0.03, 0.05)
	band.Size = UDim2.fromScale(0.94, 0.5)
	band.ClipsDescendants = true
	band.Active = false
	parts.corner(band, UDim.new(0, 4))
	parts.inkStroke(band, UiStyle.Outline.Ui)
	band.Parent = card
	local wall = layer("Backdrop", band, ART.CardBackdrop, Colors.Text)
	wall.ScaleType = Enum.ScaleType.Crop
	local bust = viewport("Bust", band)
	local bustFace = Instance.new("ImageLabel")
	bustFace.Name = "Face"
	bustFace.BackgroundTransparency = 1
	bustFace.Size = UDim2.fromScale(1, 1)
	bustFace.ScaleType = Enum.ScaleType.Fit
	bustFace.Active = false
	bustFace.Parent = band
	local blurb = UiKit.label("Blurb", card, 44)
	blurb.Position = UDim2.fromScale(0.06, 0.6)
	blurb.Size = UDim2.fromScale(0.88, 0.34)
	blurb.TextWrapped = true
	blurb.TextColor3 = Colors.Ink
	local outline = blurb:FindFirstChildOfClass("UIStroke")
	if outline then
		outline:Destroy() -- ink text on a pale card needs no outline
	end

	-- Tapping a tile only previews it; PICK makes it yours. `shown` is the previewed tile, `chosen` the picked one.
	local shown, chosen = 1, 1
	local pick = parts.slab("Pick", body, "PICK", "Primary", function()
		onPick(skins[shown].id)
	end)
	pick.holder.Position = UDim2.fromScale(0.8175, 0.85)
	pick.holder.Size = UDim2.fromScale(0.295, 0.17) -- 47 px tall on the smallest phone
	local pointer = Instance.new("Frame")
	pointer.Name = "Pointer"
	pointer.BackgroundColor3 = Colors.Action
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Position = UDim2.fromScale(0.5, -0.04)
	pointer.Size = UDim2.fromScale(0.2, 0.2)
	pointer.SizeConstraint = Enum.SizeConstraint.RelativeXX
	pointer.Rotation = 45
	pointer.ZIndex = 2
	pointer.Active = false
	parts.inkStroke(pointer, UiStyle.Outline.Ui)

	local models: { Model? } = {}
	local tiles = {}
	local stage: SkinStage
	for i, skin in skins do
		local model = if skin.portrait then nil else find(skin.id)
		models[i] = model
		local open = skin.enabled and (skin.portrait or model ~= nil)
		local color = if open then (UiStyle.World :: any)[skin.color] else Colors.Disabled
		local column, row = (i - 1) % GRID_COLUMNS, (i - 1) // GRID_COLUMNS
		local holder = tile(parts, skin.id, grid, (column + 0.5) / GRID_COLUMNS, 0.86 / GRID_COLUMNS, color)
		holder.Position = UDim2.fromScale((column + 0.5) / GRID_COLUMNS, (row + 0.5) / rows)
		holder.Size = UDim2.fromScale(0.86 / GRID_COLUMNS, 0.86 / rows)
		local button = holder:FindFirstChild("Face") :: TextButton
		-- No caption in the tile: at this size it would not read on a phone. The stage names the character.
		local art = window(parts, button)
		art.Position = UDim2.fromScale(0.08, 0.06)
		art.Size = UDim2.fromScale(0.84, 0.88)
		art.ClipsDescendants = true
		local face: ImageLabel? = nil
		if skin.portrait then
			local image = Instance.new("ImageLabel")
			image.Name = "Portrait"
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			image.ScaleType = Enum.ScaleType.Fit
			image.Active = false
			image.Parent = art
			face = image
		elseif model then
			pose(viewport("Portrait", art), model, true)
		else
			local lock = MenuIcons.add(art, "Locked")
			lock.AnchorPoint = Vector2.new(0.5, 0.5)
			lock.Position = UDim2.fromScale(0.5, 0.5)
			lock.Size = UDim2.fromScale(0.7, 0.7)
		end
		local picked = Instance.new("Frame")
		picked.Name = "Picked"
		picked.BackgroundColor3 = Colors.Curse
		picked.AnchorPoint = Vector2.new(0.5, 0)
		picked.Position = UDim2.fromScale(0.5, -0.14)
		picked.Size = UDim2.fromScale(1.15, 0.32) -- wider than the tile, so the word fits at the smallest text size
		picked.Rotation = -4
		picked.ZIndex = 3
		picked.Visible = false
		picked.Active = false
		parts.corner(picked, UDim.new(0.3, 0))
		parts.inkStroke(picked, UiStyle.Outline.Ui)
		picked.Parent = holder
		local word = UiKit.label("Word", picked, 22)
		word.Size = UDim2.fromScale(1, 1)
		word.Text = "PICKED"
		word.ZIndex = 3
		local check = MenuIcons.add(picked, "Picked")
		check.AnchorPoint = Vector2.new(0.85, 0.5) -- off the left end, clear of the word
		check.Position = UDim2.fromScale(0, 0.5)
		check.Size = UDim2.fromScale(1.3, 1.3)
		check.ZIndex = 4
		if open then
			parts.bind(button, holder)
			button.Activated:Connect(function()
				stage.show(i)
			end)
		else
			button.Interactable = false
			parts.soonTag(holder)
		end
		tiles[i] = { holder = holder, button = button, picked = picked, face = face }
	end

	local function show(index: number)
		shown = index
		local skin, model = skins[index], models[index]
		name.Text = skin.name
		blurb.Text = skin.blurb
		local tint = (UiStyle.World :: any)[skin.color]
		band.BackgroundColor3, wall.ImageColor3 = tint, tint
		for _, image in burstFx do
			image.ImageColor3 = tint:Lerp(Colors.Text, 0.5) -- the rings carry a pale wash of the character's colour
		end
		view.Visible, bigFace.Visible = model ~= nil, skin.portrait
		bust.Visible, bustFace.Visible = model ~= nil, skin.portrait
		if model then
			pose(view, model, false)
			pose(bust, model, true)
		end
		pointer.Parent = tiles[index].holder
		-- The word and the colour both say it: green PICKED is yours already, gold PICK is one tap away.
		pick.button.Text = if index == chosen then "PICKED" else "PICK"
		pick.button.BackgroundColor3 = if index == chosen then Colors.Curse else Colors.Action
	end
	stage = {
		view = view,
		face = bigFace,
		cardFace = bustFace,
		name = name,
		blurb = blurb,
		pick = pick.button,
		idle = idle,
		show = show,
		setPicked = function(index: number)
			chosen = index
			show(index)
		end,
		setBadge = function(holder: GuiObject, index: number): boolean
			local badge = (holder:FindFirstChild("Skin") or viewport("Skin", holder)) :: ViewportFrame
			local model = models[index]
			badge.Visible = model ~= nil
			if model then
				pose(badge, model, true)
			end
			return model ~= nil
		end,
	}
	return tiles, stage
end

export type SettingRow = { item: SettingsModel.Item, set: (value: number) -> (), first: TextButton }

local SLIDER_ROWS, TOGGLE_ROWS = 3, 3 -- rows per column, so both columns share one row height

-- Settings: sliders (minus, ten blocks, plus) on the left, ON/OFF switches on the right. Steps, not drag
-- bars, so touch, mouse and gamepad all use the same two buttons.
function MenuPages.settings(
	parts: Parts,
	body: Frame,
	onStep: (item: SettingsModel.Item, delta: number) -> ()
): { [string]: SettingRow }
	local rows = {}
	local sliders, toggles = 0, 0
	for _, item in SettingsModel.ITEMS do
		local row = Instance.new("Frame")
		row.Name = item.id
		row.BackgroundTransparency = 1
		row.Active = false
		row.Parent = body
		local label = UiKit.label("Label", row, 30)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Text = item.label
		local function place(slab: any, x: number, width: number)
			slab.holder.Position = UDim2.fromScale(x + width / 2, 0.5)
			slab.holder.Size = UDim2.fromScale(width, 0.96)
		end
		if item.kind == "Slider" then
			row.Position = UDim2.fromScale(0, sliders / SLIDER_ROWS)
			row.Size = UDim2.fromScale(0.57, 1 / SLIDER_ROWS - 0.02)
			sliders += 1
			label.Size = UDim2.fromScale(0.3, 1)
			local minus = parts.slab("Minus", row, "-", "Secondary", function()
				onStep(item, -1)
			end)
			place(minus, 0.31, 0.16)
			local plus = parts.slab("Plus", row, "+", "Secondary", function()
				onStep(item, 1)
			end)
			place(plus, 0.84, 0.16)
			local blocks = {}
			for i = 1, SettingsModel.STEPS do
				local block = Instance.new("Frame")
				block.Name = `Block{i}`
				block.Position = UDim2.fromScale(0.495 + (i - 1) * 0.033, 0.25)
				block.Size = UDim2.fromScale(0.027, 0.5)
				block.Active = false
				parts.inkStroke(block, 2)
				block.Parent = row
				blocks[i] = block
			end
			rows[item.id] = {
				item = item,
				first = minus.button,
				set = function(value: number)
					for i, block in blocks do
						block.BackgroundColor3 = if i <= value then UiStyle.World.SkyTable else Colors.Panel
					end
				end,
			}
		else
			row.Position = UDim2.fromScale(0.62, toggles / TOGGLE_ROWS)
			row.Size = UDim2.fromScale(0.38, 1 / TOGGLE_ROWS - 0.02)
			toggles += 1
			label.Size = UDim2.fromScale(0.54, 1)
			local switch = parts.slab("Switch", row, "ON", "Secondary", function()
				onStep(item, 1)
			end)
			place(switch, 0.58, 0.42)
			rows[item.id] = {
				item = item,
				first = switch.button,
				set = function(value: number)
					-- The word says the state, the colour only backs it up.
					switch.button.Text = if value == 1 then "ON" else "OFF"
					switch.button.BackgroundColor3 = if value == 1 then Colors.Action else UiStyle.World.CreamFloor
					switch.button.TextColor3 = Colors.Ink
				end,
			}
		end
	end
	return rows
end

-- Store: the four shelves the cosmetic shop will open with. Nothing is for sale yet, so there are no prices
-- and nothing here can be pressed.
export type Store = {
	buttons: { [string]: TextButton }, -- shelf buttons by shelf id
	shelves: { [string]: Frame }, -- each shelf's row of item cards, one shown at a time
	open: (id: string) -> (),
	fit: (compact: boolean) -> (), -- shelves down the left on PC, across the top on a phone
}

local SHELF_GAP = 0.04 -- of the column's height, between shelf buttons
local PHONE_SHELF = 60 -- design px, the phone's shelf row height

-- Store (#52): shelf buttons down the left, the open shelf's item cards on the right. A showcase for launch
-- week: every card is marked SOON and none can be pressed, so there are no prices and no buy buttons.
function MenuPages.store(parts: Parts, body: Frame, shelves: { MenuModel.Shelf }): Store
	local column = Instance.new("Frame")
	column.Name = "Shelves"
	column.BackgroundTransparency = 1
	column.Active = false
	column.Parent = body
	local grid = Instance.new("UIGridLayout")
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = column
	local rows: { Frame } = {}

	local store: Store
	store = {
		buttons = {},
		shelves = {},
		open = function(id: string)
			for shelfId, row in store.shelves do
				row.Visible = shelfId == id
				store.buttons[shelfId].BackgroundColor3 = if shelfId == id
					then Colors.Action
					else UiStyle.World.CreamFloor
			end
		end,
		fit = function(compact: boolean)
			-- PC: shelves down the left. Phone: one row of shelves across the top, so the cards below get the
			-- full width; the row is a fixed 60 design px, which is 45 px on the smallest phone (a full tap).
			local columns = if compact then #shelves else 1
			local count = math.ceil(#shelves / columns)
			local gap = if compact then 0.015 else SHELF_GAP
			column.Size = if compact then UDim2.new(1, 0, 0, PHONE_SHELF) else UDim2.fromScale(0.36, 1)
			grid.CellPadding = UDim2.fromScale(gap, gap)
			grid.CellSize = UDim2.fromScale((1 - gap * (columns - 1)) / columns, (1 - gap * (count - 1)) / count)
			for _, row in rows do
				row.Position = if compact then UDim2.fromOffset(0, PHONE_SHELF + 16) else UDim2.fromScale(0.4, 0)
				row.Size = if compact then UDim2.new(1, 0, 1, -(PHONE_SHELF + 16)) else UDim2.fromScale(0.56, 1)
			end
		end,
	}
	for i, shelf in shelves do
		local slab = parts.slab(shelf.id, column, shelf.name, "Secondary", function()
			store.open(shelf.id)
		end)
		slab.holder.AnchorPoint = Vector2.zero
		slab.holder.LayoutOrder = i
		local button = slab.button :: TextButton
		-- Same as the home words: the icon takes the left fifth, the word the rest.
		local padding = button:FindFirstChildOfClass("UIPadding")
		if padding then
			padding.PaddingLeft = UDim.new(0.2, 0)
		end
		local icon = MenuIcons.item(button, shelf.items[1].id)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(-0.125, 0.5)
		icon.Size = UDim2.fromScale(1.2, 1.2)
		icon.ZIndex = 2
		store.buttons[shelf.id] = button

		local row = Instance.new("Frame")
		row.Name = shelf.id
		row.BackgroundTransparency = 1
		row.Active = false
		row.Parent = body
		-- Cards are sized as if there were at least two, so a lone card is not a giant; the row stays centred.
		local step = 1 / math.max(#shelf.items, 2)
		local left = (1 - step * #shelf.items) / 2
		local color = (UiStyle.World :: any)[shelf.color]
		for j, item in shelf.items do
			local holder = tile(parts, item.id, row, left + step * (j - 0.5), step * 0.9, color)
			local face = holder:FindFirstChild("Face") :: TextButton
			face.Interactable = false
			local art = window(parts, face)
			art.ClipsDescendants = true
			local picture = MenuIcons.item(art, item.id)
			picture.AnchorPoint = Vector2.new(0.5, 0.5)
			picture.Position = UDim2.fromScale(0.5, 0.5)
			picture.Size = UDim2.fromScale(0.95, 0.95)
			caption(face, item.name)
			parts.soonTag(holder)
		end
		store.shelves[shelf.id] = row
		table.insert(rows, row)
	end
	store.fit(false)
	store.open(shelves[1].id)
	return store
end

return MenuPages
