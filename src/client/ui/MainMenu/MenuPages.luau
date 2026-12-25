--!strict
-- The menu's side pages (#52): Characters and Store. MainMenu owns the paging and hands in its own
-- part builders, so every page gets the same slabs, outlines and press feel. Everything here is laid out in
-- Scale inside the page's body frame, which MainMenu sizes for PC or phone.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local BurstIdle = require(script.Parent.BurstIdle)
local MenuIcons = require(script.Parent.MenuIcons)
local MenuModel = require(script.Parent.MenuModel)
local SkinPickerModel = require(script.Parent.Parent.SkinPicker.SkinPickerModel)
local UiKit = require(script.Parent.Parent.UiKit)

local Colors = UiStyle.Colors

local MenuPages = {}

export type Parts = {
	-- A MainMenu slab: returns { holder: Frame, button: TextButton, ... }.
	slab: (
		name: string,
		parent: Instance,
		text: string,
		kind: UiKit.ButtonKind,
		onPress: () -> (),
		hover: number?, -- grow on hover, default MenuMotion.HOVER_SCALE
		quiet: boolean? -- no press sound: the page plays its own
	) -> any,
	corner: (object: GuiObject, radius: UDim) -> (),
	inkStroke: (object: GuiObject, thickness: number) -> (),
	soonTag: (parent: Instance) -> Frame,
	bind: (button: GuiButton, holder: Instance, quiet: boolean?) -> (), -- hover, press and pop feel for a plain button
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
	art.BackgroundColor3 = UiStyle.World.CreamFloor -- bare white looks unfinished beside the kit's cream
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

export type SkinTile = { holder: Frame, button: TextButton, picked: Frame }
-- The big character in the middle of the page.
export type SkinStage = {
	view: ViewportFrame,
	name: TextLabel,
	blurb: TextLabel,
	pick: TextButton,
	idle: (on: boolean) -> (), -- runs or stops the burst's idle loop
	show: (index: number) -> (), -- previews a character without picking it
	setPicked: (index: number) -> (),
	-- Shows character `index`'s face in `holder` (the player badge); false when it has no 3D model to show.
	setBadge: (holder: GuiObject, index: number) -> boolean,
}

-- Four across keeps eight skins to two rows, so a tile stays over UiStyle.MinTouch on the smallest phone.
local GRID_COLUMNS = 4
local GRID_WIDTH = 0.34 -- share of the page the tile grid takes, on the left
local BURST_WIDTH = 0.83 -- of the stage's width: the burst ends inside the backdrop (stage 0.368 to 0.668)

local RIM_PUSH = 1.5 -- how much further from the lens the rim stands than the character

-- A white sticker edge round `copy`, so a dark look never sinks into the page: a fatter all-white copy behind it,
-- pushed away from the lens and grown to match, which draws at the same size.
local function rim(copy: Model, lens: Vector3, width: number)
	local edge = copy:Clone()
	edge.Name = "Rim"
	for _, item in edge:GetDescendants() do
		if
			item:IsA("Decal")
			or item:IsA("SurfaceAppearance")
			or item:IsA("Clothing")
			or item:IsA("ShirtGraphic")
			or item:IsA("BodyColors")
		then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Size += Vector3.one * width
			item.Color, item.Material = Colors.Text, Enum.Material.SmoothPlastic
			if item:IsA("MeshPart") then
				item.TextureID = ""
			end
		elseif item:IsA("SpecialMesh") then
			item.TextureId, item.VertexColor = "", Vector3.one
			item.Scale *= 1.06 -- a file mesh ignores its part's size
		end
	end
	edge:ScaleTo(edge:GetScale() * RIM_PUSH)
	edge:PivotTo(CFrame.new(lens * (1 - RIM_PUSH))) -- `copy` stands at the origin
	edge.Parent = copy.Parent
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
		if item:IsA("LuaSourceContainer") or item:IsA("ForceField") then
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
	local tanV = math.tan(math.rad(camera.FieldOfView / 2))
	local back = Vector3.new(-0.3, 0.1, -1).Unit
	local distance = height / 2 / tanV * 1.1
	if not bust then
		-- Fit every corner of the box, not its middle: a cape or a hat nearer the lens draws bigger and got cut.
		local turn = CFrame.lookAt(back, Vector3.zero)
		local shown = view.AbsoluteSize
		local tanH = tanV * (if shown.X > 0 and shown.Y > 0 then shown.X / shown.Y else 1)
		distance = 0
		for _, corner in
			{ Vector3.new(-1, -1, -1), Vector3.new(-1, -1, 1), Vector3.new(-1, 1, -1), Vector3.new(-1, 1, 1) }
		do
			for _, flip in { 1, -1 } do
				local r = turn:VectorToObjectSpace(centre * (size / 2 * corner * flip) - focus)
				distance = math.max(distance, r.Z + math.max(math.abs(r.Y) / tanV, math.abs(r.X) / tanH) * 1.1)
			end
		end
	end
	camera.CFrame = CFrame.lookAt(focus + back * distance, focus)
	if not bust then
		rim(copy, camera.CFrame.Position, size.Y * 0.022)
		local shadow = Instance.new("Part") -- a round one on the floor, so the character stands on something
		shadow.Name = "Shadow"
		shadow.Shape = Enum.PartType.Cylinder
		shadow.Material = Enum.Material.SmoothPlastic
		shadow.Color, shadow.Transparency = Colors.Ink, 0.45
		local across = math.max(size.X, size.Z) * 0.7 -- wider would reach past the backdrop's bottom edge
		shadow.Size = Vector3.new(0.05, across, across)
		shadow.CFrame = CFrame.new(focus.X, focus.Y - size.Y / 2, focus.Z) * CFrame.Angles(0, 0, math.pi / 2)
		shadow.Parent = view
	end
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
	-- As wide as the gap between the slot grid and the right column allows: sized by height alone it covered
	-- the fourth slot and the title on 16:9.
	frame.Size = UDim2.fromScale(BURST_WIDTH, 0.95)
	frame.Active = false
	frame.Parent = parent
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = frame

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
			local made = TweenService:Create(chain.object, chain.steps[i].info, chain.steps[i].goal)
			tween = made
			chain.tweens[i] = made
			made.Completed:Connect(function(state)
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
	skins: { SkinPickerModel.Skin },
	find: (id: string) -> Model?,
	onPick: (id: string) -> ()
): ({ SkinTile }, SkinStage)
	local grid = Instance.new("Frame")
	grid.Name = "Grid"
	grid.BackgroundTransparency = 1
	grid.Position = UDim2.fromScale(0.027, 0.33)
	grid.Size = UDim2.fromScale(GRID_WIDTH, 0.52)
	-- The grid takes the shape of its tiles (0.8 wide each), so the rows sit together on any screen.
	local rows = math.ceil(#skins / GRID_COLUMNS)
	local gridShape = Instance.new("UIAspectRatioConstraint")
	gridShape.AspectRatio = GRID_COLUMNS * 0.8 / rows
	gridShape.Parent = grid
	grid.Parent = body

	-- The character stands in the middle on a comic burst, on its own backdrop so the counter's bustle stays out of
	-- it; its name, a card and PICK sit on the right.
	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.AnchorPoint = Vector2.new(0.5, 0)
	backdrop.Position = UDim2.fromScale(0.518, 0.2) -- clear of the page tabs on the shortest phone
	backdrop.Size = UDim2.fromScale(0.27, 0.735) -- down to PICK's bottom edge
	backdrop.ClipsDescendants = true
	backdrop.Active = false
	parts.corner(backdrop, UDim.new(0, 6))
	parts.inkStroke(backdrop, UiStyle.Outline.CardFrame)
	backdrop.Parent = body
	local backWall = layer("Wall", backdrop, ART.CardBackdrop, Colors.Text)
	backWall.ScaleType = Enum.ScaleType.Crop
	local stageFrame = Instance.new("Frame")
	stageFrame.Name = "Stage"
	stageFrame.BackgroundTransparency = 1
	stageFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	stageFrame.Position = UDim2.fromScale(0.518, 0.555)
	stageFrame.Size = UDim2.fromScale(0.3, 0.8)
	stageFrame.Active = false
	stageFrame.Parent = body
	local burstFx, idle = burst(stageFrame)
	local view = viewport("View", stageFrame)
	view.ZIndex = 2 -- over the burst's sparkles

	local name = UiKit.label("Name", body, 54) -- the page's own heading, level with CHARACTERS (MainMenu)
	name.TextColor3 = Colors.Action
	name.Position = UDim2.fromScale(0.678, 0.21)
	name.Size = UDim2.fromScale(0.295, 0.1)
	name.TextXAlignment = Enum.TextXAlignment.Left
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.BackgroundColor3 = Colors.Text
	card.Position = UDim2.fromScale(0.678, 0.33)
	card.Size = UDim2.fromScale(0.295, 0.39)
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
	pick.holder.Position = UDim2.fromScale(0.8255, 0.85)
	pick.holder.Size = UDim2.fromScale(0.295, 0.17) -- 47 px tall on the smallest phone
	local tick = MenuIcons.add(pick.button, "Picked")
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Position = UDim2.fromScale(-0.16, 0.5) -- in the room `show` makes left of the word
	tick.Size = UDim2.fromScale(0.75, 0.75)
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
		local model = find(skin.id)
		models[i] = model
		local open = model ~= nil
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
		if model then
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
		picked.AnchorPoint = Vector2.new(0.5, 1)
		picked.Position = UDim2.fromScale(0.5, 1.1) -- on the bottom edge, under the face
		picked.Size = UDim2.fromScale(1.15, 0.32) -- wider than the tile, so the word fits at the smallest text size
		picked.Rotation = -4
		picked.ZIndex = 3
		picked.Visible = false
		picked.Active = false
		parts.corner(picked, UDim.new(0.3, 0))
		parts.inkStroke(picked, UiStyle.Outline.Ui)
		picked.Parent = holder
		local word = UiKit.label("Word", picked, 100) -- the tag sets the size
		word.Size = UDim2.fromScale(1, 1)
		word.Text = "PICKED"
		word.ZIndex = 3
		if open then
			parts.bind(button, holder)
			button.Activated:Connect(function()
				stage.show(i)
			end)
		else
			button.Interactable = false
			local soon = parts.soonTag(holder)
			soon.AnchorPoint = Vector2.new(0.5, 1)
			soon.Position = UDim2.fromScale(0.5, 1.06) -- on the bottom edge like PICKED, clear of the row above
			soon.Rotation = -4
		end
		tiles[i] = { holder = holder, button = button, picked = picked }
	end

	local function show(index: number)
		shown = index
		local skin, model = skins[index], models[index]
		name.Text = skin.name
		blurb.Text = skin.blurb
		local tint = (UiStyle.World :: any)[skin.color]
		band.BackgroundColor3, wall.ImageColor3 = tint, tint
		backdrop.BackgroundColor3, backWall.ImageColor3 = tint, tint
		for _, image in burstFx do
			image.ImageColor3 = tint:Lerp(Colors.Text, 0.5) -- the rings carry a pale wash of the character's colour
		end
		view.Visible, bust.Visible = model ~= nil, model ~= nil
		if model then
			pose(view, model, false)
			pose(bust, model, true)
		end
		pointer.Parent = tiles[index].holder
		-- Gold PICK is one tap away; PICKED is yours already, so it is a flat white label with a tick, not a button.
		local mine = index == chosen
		if mine and GuiService.SelectedObject == pick.button then
			GuiService.SelectedObject = tiles[index].button -- a gamepad can't stay on a button that just switched off
		end
		UiKit.setEnabled(pick.button, not mine)
		pick.holder.Visible = model ~= nil -- nothing to pick while the character is SOON
		pick.button.Text = if mine then "PICKED" else "PICK"
		pick.button.BackgroundColor3 = if mine then Colors.Text else Colors.Action
		pick.button.TextColor3 = Colors.Ink
		tick.Visible = mine
		pick.button.UIPadding.PaddingLeft = UDim.new(if mine then 0.25 else 0, 0)
		for _, raised in { pick.holder.Shadow, pick.button.Shine } do
			raised.Visible = not mine
		end
	end
	-- The page is built before layout, so the first fit uses a stale size: fit again once the stage has its own.
	view:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local model = models[shown]
		if model then
			pose(view, model, false)
		end
	end)
	stage = {
		view = view,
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

export type Store = {
	buttons: { [string]: TextButton }, -- shelf buttons by shelf id
	shelves: { [string]: Frame }, -- each shelf's row of item cards, one shown at a time
	open: (id: string) -> (),
	fit: (compact: boolean) -> (), -- shelves down the left on PC, across the top on a phone
}

local SHELF_GAP = 0.04 -- of the column's height, between shelf buttons
local SHELF_HOVER = 1.03 -- the usual 1.1 grows a wide shelf button past its column
local PHONE_SHELF = 60 -- design px, the phone's shelf row height
local PHONE_SHELF_GAP = 34 -- under it: a leaning card's SOON tag stands this far over the card's top
local STORE_LEAN = 3 -- degrees, left and right in turn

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
				row.Position = if compact
					then UDim2.fromOffset(0, PHONE_SHELF + PHONE_SHELF_GAP)
					else UDim2.fromScale(0.4, 0)
				row.Size = if compact
					then UDim2.new(1, 0, 1, -(PHONE_SHELF + PHONE_SHELF_GAP))
					else UDim2.fromScale(0.56, 1)
			end
		end,
	}
	for i, shelf in shelves do
		local slab = parts.slab(shelf.id, column, shelf.name, "Secondary", function()
			store.open(shelf.id)
		end, SHELF_HOVER)
		slab.holder.AnchorPoint = Vector2.zero
		slab.holder.LayoutOrder = i
		local button = slab.button :: TextButton
		-- Same as the menu's other icon buttons: the icon takes the left fifth, the word the rest, short of the edge.
		local padding = button:FindFirstChildOfClass("UIPadding")
		if padding then
			padding.PaddingLeft, padding.PaddingRight = UDim.new(0.2, 0), UDim.new(0.05, 0)
		end
		local icon = MenuIcons.item(button, shelf.items[1].id)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(-0.1 / 0.75, 0.5)
		icon.SizeConstraint = Enum.SizeConstraint.RelativeXY -- on a narrow phone button the width caps it, clear of the word
		icon.Size = UDim2.fromScale(0.26, 1.2)
		icon.ZIndex = 2
		store.buttons[shelf.id] = button

		local row = Instance.new("Frame")
		row.Name = shelf.id
		row.BackgroundTransparency = 1
		row.Active = false
		row.Parent = body
		-- Cards are sized as if there were at least two, so a lone card is not a giant; the row stays centred.
		local step = 1 / math.max(#shelf.items, 2)
		local width = step * (if #shelf.items > 2 then 0.8 else 0.9) -- leaning cards and their tags need more room in three
		local left = (1 - step * #shelf.items) / 2
		local color = (UiStyle.World :: any)[shelf.color]
		for j, item in shelf.items do
			local holder = tile(parts, item.id, row, left + step * (j - 0.5), width, color)
			holder.Rotation = if j % 2 == 1 then -STORE_LEAN else STORE_LEAN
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
