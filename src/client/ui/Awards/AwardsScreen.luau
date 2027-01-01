--!strict
-- The match-end awards screen (#25, "Winning Hand"): the winner standing on one giant card in the middle, up to six
-- award cards fanned out on both sides of them, their name and two big numbers above, and along the bottom what this
-- player earned, how far their next pack is, a pack that waits and PLAY AGAIN. AwardRules says who gets what, AwardsLayout where it goes, AwardsMotion
-- when it moves, WinnerPose how the winner cheers and AwardsSounds what is heard; this draws it. Each piece adds a
-- step that puts it where it belongs at a given time, and one Heartbeat runs them. The cards and plates are our own drawn pictures (Parts), so their
-- edges stay smooth when they are tilted; every word on them is live text.
-- Specs: tests/unit/client/ui/Awards/

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local UiKit = require(script.Parent.Parent.UiKit)
local AwardRules = require(script.Parent.AwardRules)
local AwardsFx = require(script.Parent.AwardsFx)
local AwardsLayout = require(script.Parent.AwardsLayout)
local AwardsMotion = require(script.Parent.AwardsMotion)
local AwardsSounds = require(script.Parent.AwardsSounds)
local Knockouts = require(script.Parent.Parent.Knockouts.Knockouts)
local WinCrown = require(script.Parent.WinCrown)
local WinnerPose = require(script.Parent.WinnerPose)

local Colors = UiStyle.Colors
local WHITE = Color3.new(1, 1, 1)
local PUNCH = Color3.fromRGB(224, 32, 122) -- the screen behind it all
local ROSE = Color3.fromRGB(255, 126, 182) -- OPEN PACK's edge; its fill is PUNCH, the lightest pink white words read on
local TRACK, CREAM = Color3.fromRGB(64, 67, 98), Color3.fromRGB(255, 241, 174) -- the XP bar
local JOINED = Color3.fromRGB(73, 201, 93)
local CENTRE = Vector2.new(0.5, 0.5)
local ROUND = UDim.new(0.5, 0)

local CELL = Vector2.new(256, 256) -- a trophy's sheet: 4 x 4 pictures, left to right, top to bottom
-- The bar's sheet, four CELLs side by side: a pack, the same one in grey, the replay arrow and the tick.
local PACK_ART, NEXT_ART, AGAIN_ART, TICK_ART = 0, 1, 2, 3
local PACK_CELL = Vector2.new(176, 256) -- a pack fills the middle of its CELL
local DRIFT = AwardsMotion.DRIFT -- the most the background turns, so it is that much bigger than the screen
local LIP = 0.03 -- of the screen's height
local MAX_TEXT = 100 -- the engine's largest TextSize
-- The pictures' own px. A card has 24 clear px round it for its rim and shadow, the giant one 40.
local CARD_MARGIN, CARD_MIDDLE = 24, Rect.new(64, 64, 284, 496)
local BIG_SCALE = Vector2.new(720 / 640, 1146 / 1066)
local PILL_RADIUS, PILL_MIDDLE = 40, Rect.new(44, 44, 84, 84)
local GLINTS = { -155, -38, 18, 147 } -- degrees round what they fly off
local TICKS = { -170, -140, -52, -24, 4, 162 }
-- Four-point stars on the background: from the middle (0) to the side (1), down the stage, and how big.
local STARS = {
	{ -0.93, 0.12, 0.05 },
	{ -0.6, 0.86, 0.045 },
	{ -0.52, 0.1, 0.03 },
	{ 0.93, 0.14, 0.045 },
	{ 0.6, 0.93, 0.05 },
	{ 0.55, 0.08, 0.035 },
}
-- Of the width of the winner's head: the crown's picture, the room over the head it needs, and where its foot is: under
-- the top of the head, and in front of its middle, so the band stays off the eyes when the head tips back.
local CROWN, CROWN_ROOM = 1.6, 1.05
local CROWN_DEEP, CROWN_FRONT = 0.4, 0.33
local EDGE, EDGE_COPIES = 0.01, 8 -- the white edge round the winner, a share of the picture's height
local EDGE_PX = 4 -- but at least this wide: dark skins need it on a phone
local PORTRAIT = 0.4 -- the round picture of a winner who already left, a share of the same height

local BRAINS, BRAIN_STEP, BRAIN_FLIGHT = 3, 0.08, 0.24 -- that fly into the counter, seconds between two, and in the air
local XP_TICKS, XP_STEP = 4, 0.12 -- the XP counts up in as many steps as its sound has notes

local AWARD_LOOK: { [AwardRules.AwardId]: { name: string, icon: string, color: Color3 } } = {
	MostBonked = { name = "Most Bonked", icon = "💫", color = Color3.fromRGB(106, 43, 224) },
	CardGoblin = { name = "Card Goblin", icon = "🃏", color = Color3.fromRGB(209, 26, 107) },
	BonkMachine = { name = "Bonk Machine", icon = "🔨", color = Color3.fromRGB(0, 116, 130) },
	StormSnack = { name = "Storm Snack", icon = "🌪️", color = Color3.fromRGB(184, 90, 0) },
	SprayAndPray = { name = "Spray and Pray", icon = "🎯", color = Color3.fromRGB(36, 71, 224) },
	Slippery = { name = "Slippery", icon = "💨", color = Color3.fromRGB(138, 31, 168) },
}

-- Every word in the bar.
local WORDS = table.freeze({
	xp = "+%d XP",
	cells = "+%d",
	toGo = "%d XP to go",
	level = "Lv %d",
	noReward = "No XP this time",
	Alone = "Play with 1 more real player to earn it",
	Idle = "Join the fight to earn it",
	pack = "OPEN\nPACK",
	again = "PLAY AGAIN",
	joining = "Joining automatically",
	joined = "YOU'RE IN!",
	streak = "Streak bonus",
})

local AwardsScreen = {}
AwardsScreen.__index = AwardsScreen

-- Each trophy's sheet of pictures (rbxassetid, 4 x 4 of CELL). All sixteen are the calm pose for now, so nothing moves
-- until a moving sheet takes its place. One left empty shows an emoji. The winner wears Mvp, so that crown has no foot.
AwardsScreen.Images = {
	Mvp = "rbxassetid://79059991071986",
	MostBonked = "rbxassetid://131958084404305",
	CardGoblin = "rbxassetid://70842551451743",
	BonkMachine = "rbxassetid://106833935556746",
	StormSnack = "rbxassetid://134711025473130",
	SprayAndPray = "rbxassetid://100391546171305",
	Slippery = "rbxassetid://99247570953297",
} :: { [string]: string }

-- The screen's own pictures (rbxassetid). The white and grey ones take their colour from the code.
AwardsScreen.Parts = {
	Burst = "rbxassetid://108175905632573", -- the background
	Hero = "rbxassetid://112891011710961", -- the giant card
	Card = "rbxassetid://94148028901448",
	Rim = "rbxassetid://128648051067797", -- of a card, in its award's colour
	MyRim = "rbxassetid://138670160186168", -- thick and white: the player's own
	Field = "rbxassetid://77254328273328", -- the coloured top of a card
	Pill = "rbxassetid://118587343046891",
	Star = "rbxassetid://138113935826058",
	Brain = "rbxassetid://115828882840829",
	Bar = "rbxassetid://115159368151136", -- the pack, the same in grey, PLAY AGAIN's sign and its tick
}

type Step = (t: number, out: number) -> () -- puts one piece where it belongs `t` seconds in, `out` into the way out

export type AwardsScreen = typeof(setmetatable(
	{} :: {
		gui: ScreenGui,
		reducedMotion: boolean,
		play: (name: string) -> (), -- starts a sound; AwardsController sets it
		openPack: () -> (), -- OPEN PACK; the controller sets it
		covered: () -> boolean, -- whether the pack screen hides all of this; the controller sets it
		crownOf: (id: number) -> string?, -- the picture of a player's own crown, nil: the free one; the controller sets it
		_backdrop: ScreenGui, -- its own gui: it runs under the top bar and notches, the content stays clear of them
		_under: Frame, -- all of the backdrop, and
		_root: Frame, -- all of the content: these two roll in and drop out together
		_sky: Frame, -- cuts the background off at the bar
		_burst: ImageLabel,
		_body: Frame, -- everything `draw` makes; emptied each time
		_play: TextButton,
		_pack: TextButton,
		_packs: number, -- how many wait to be opened
		_joined: boolean, -- PLAY AGAIN was pressed
		_unit: number, -- AwardsLayout.Bar's, in the last drawing
		_summary: AwardRules.Summary?,
		_crown: string?, -- the winner's own, from when the show began: they may leave before it ends
		_localId: number,
		_endsAt: number,
		_openedAt: number, -- os.clock when the show began; far back when a late player sees it finished
		_steps: { Step },
		_drawnAt: number?, -- the times the steps last ran with
		_outAt: number,
		_cues: { AwardsSounds.Cue },
		_heard: number, -- every sound up to here has started
		_size: Vector2?, -- the gui's size and corner in the last drawing
		_corner: Vector2?,
		_fall: number, -- px from its place to just out of sight, the edge included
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

local function picture(name: string, parent: Instance, image: string, scaleType: Enum.ScaleType): ImageLabel
	local new = Instance.new("ImageLabel")
	new.Name = name
	new.BackgroundTransparency = 1
	new.BorderSizePixel = 0
	new.Active = false
	new.Interactable = false
	new.Size = UDim2.fromScale(1, 1)
	new.Image = image
	new.ScaleType = scaleType
	new.Parent = parent
	return new
end

local function outline(object: GuiObject, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = object
end

-- Dark letters, for the light pieces: they need no outline.
local function dark(label: TextLabel)
	label.TextColor3 = Colors.Ink
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Enabled = false
	end
end

-- An award's 3D render, or the emoji until that is uploaded. No text stroke: it would ring the emoji.
local function art(parent: Instance, icon: string, image: string): GuiObject
	local object: GuiObject
	if image ~= "" then
		object = picture("Art", parent, image, Enum.ScaleType.Fit)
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

-- Makes placed art a trophy: its sheet's calm pose. The step plays its loop once from `start`, or shows the picture
-- `frameAt` says; an emoji has none.
local function trophy(prize: GuiObject, start: number, frameAt: ((t: number) -> number)?): Step?
	if not prize:IsA("ImageLabel") then
		return nil
	end
	prize.ImageRectSize = CELL
	return function(t)
		local frame = if frameAt then frameAt(t) else AwardsMotion.frame(t, start)
		prize.ImageRectOffset = Vector2.new(frame % 4, frame // 4) * CELL
	end
end

-- Live text at the one size that fits its box whole.
local function words(name: string, parent: Instance, text: string, size: number): TextLabel
	local label = UiKit.number(name, parent, size)
	label.Text = text
	return label
end

-- A drawn plate, or the inside of one, with smooth round corners at any tilt.
local function pill(name: string, parent: Instance, color: Color3, radius: number): ImageLabel
	local new = picture(name, parent, AwardsScreen.Parts.Pill, Enum.ScaleType.Slice)
	new.ImageColor3 = color
	new.SliceCenter = PILL_MIDDLE
	new.SliceScale = radius / PILL_RADIUS
	return new
end

-- Grows a placed piece from its middle: a UIScale grows it from its anchor.
local function scaleOf(object: GuiObject): UIScale
	local size, off = object.Size, CENTRE - object.AnchorPoint
	object.Position += UDim2.new(
		size.X.Scale * off.X,
		size.X.Offset * off.X,
		size.Y.Scale * off.Y,
		size.Y.Offset * off.Y
	)
	object.AnchorPoint = CENTRE
	local scale = Instance.new("UIScale")
	scale.Parent = object
	return scale
end

-- A band of light that runs over a piece now and then: `glass` is white and has its shape, clear but for the band.
local function shine(scene: { steps: { Step }, still: boolean }, glass: GuiObject, from: number)
	glass.Name = "Shine"
	glass.Visible = false
	local band = Instance.new("UIGradient")
	band.Rotation = 20
	band.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.36, 1),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(0.64, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	band.Parent = glass
	table.insert(scene.steps, function(t)
		local at = AwardsMotion.shine(t, from)
		glass.Visible = at ~= nil
		if at then
			band.Offset = Vector2.new(at, 0)
		end
	end)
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
	local wall = plain("Wall", under, PUNCH)
	wall.Size = UDim2.fromScale(1, 1)
	wall.Interactable = true
	wall.Active = true -- swallows taps meant for the world under it
	local sky = layer("Sky", under)
	sky.Interactable = false
	sky.ClipsDescendants = true
	local burst = picture("Burst", sky, AwardsScreen.Parts.Burst, Enum.ScaleType.Crop)
	burst.AnchorPoint = CENTRE
	local lip = plain("Lip", under, Colors.Ink) -- the screen's top edge, seen as it rolls up and drops away
	lip.AnchorPoint = Vector2.new(0, 1)
	place(lip, 0, 0, 1, LIP)

	local gui = Instance.new("ScreenGui")
	gui.Name = "Awards"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = false -- the bar along the bottom runs under the notch and to the screen's edge
	gui.DisplayOrder = 18
	gui.Enabled = false

	local root = layer("Root", gui)
	local body = layer("Body", root)

	local self = setmetatable({
		gui = gui,
		reducedMotion = reducedMotion,
		play = function(_name: string) end,
		openPack = function() end,
		covered = function()
			return false
		end,
		crownOf = function(_id: number): string?
			return nil
		end,
		_backdrop = backdrop,
		_under = under,
		_root = root,
		_sky = sky,
		_burst = burst,
		_body = body,
		_play = nil :: any,
		_pack = nil :: any,
		_packs = 0,
		_joined = false,
		_unit = 1,
		_summary = nil :: AwardRules.Summary?,
		_crown = nil :: string?,
		_localId = 0,
		_endsAt = 0,
		_openedAt = -math.huge,
		_steps = {} :: { Step },
		_drawnAt = nil :: number?,
		_outAt = 0,
		_cues = {} :: { AwardsSounds.Cue },
		_heard = math.huge,
		_size = nil :: Vector2?,
		_corner = nil :: Vector2?,
		_fall = 0,
		_measuring = false,
		_waiting = false,
		_connection = nil :: RBXScriptConnection?,
	}, AwardsScreen)

	-- Both stay while the rest is drawn anew, so a gamepad keeps its selection. Quiet: `again` clicks for a press it
	-- takes, and the pack machine has its own button sound.
	self._play = UiKit.button("Play", root, "", "Primary", function()
		self:again()
	end, true)
	local pack = UiKit.button("OpenPack", root, "", "Secondary", function()
		self:open()
	end, true)
	pack.BackgroundColor3 = PUNCH
	local edge = pack:FindFirstChildOfClass("UIStroke")
	if edge then
		edge.Color = ROSE
	end
	Instance.new("UIScale").Parent = pack
	self._pack = pack
	for _, button in { self._play, pack } do
		layer("Face", button).Interactable = false -- presses are the button's
	end

	local function moved()
		self:_moved()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(moved)
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(moved) -- a phone turned round: its notch changes sides
	backdrop.Parent = parent
	gui.Parent = parent
	return self
end

-- What stays on a white copy: its parts, their meshes, and the bones a cape hangs on.
local function whiten(white: Model)
	for _, item in white:GetDescendants() do
		if item:IsA("BasePart") then
			item.Color = WHITE
			item.Material = Enum.Material.Neon
			if item:IsA("MeshPart") then
				item.TextureID = ""
			end
		elseif item:IsA("SpecialMesh") then
			item.TextureId = ""
		elseif
			item:IsA("Humanoid") -- puts the clothes back on
			or #item:GetChildren() == 0 and not (item:IsA("Bone") or item:IsA("DataModelMesh"))
		then
			item:Destroy()
		end
	end
end

local function piecesOf(model: Model): { Instance }
	local pieces: { Instance } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Bone") then
			table.insert(pieces, item)
		end
	end
	return pieces
end

-- The white sticker edge round the winner: white copies of `copy` further back in the picture, each a little to one
-- side. Twice as far away and twice as big looks the same size, so only that edge shows. `rig` moves them along.
local function sticker(view: ViewportFrame, copy: Model, eye: Vector3, width: number, rig: WinnerPose.Rig?)
	local originals = piecesOf(copy)
	local white = copy:Clone()
	whiten(white)
	white:ScaleTo(2 * copy:GetScale())
	if rig then
		rig.eye = eye
	end
	for i = 1, EDGE_COPIES do
		local angle = 2 * math.pi * i / EDGE_COPIES
		local offset = 2 * width * Vector3.new(math.cos(angle), math.sin(angle), 0)
		local one = if i == EDGE_COPIES then white else white:Clone()
		one.Name = "Edge"
		for j, piece in piecesOf(one) do
			local original = originals[j]
			if piece:IsA("BasePart") and original:IsA("BasePart") then
				piece.CFrame = original.CFrame + (original.Position - eye) + offset
				if rig then
					local copies = rig.copies[original] or {}
					table.insert(copies, { part = piece, offset = offset })
					rig.copies[original] = copies
				end
			elseif rig and piece:IsA("Bone") then
				for _, link in rig.bones do
					if link.bones[1] == original then
						table.insert(link.bones, piece)
					end
				end
			end
		end
		one.Parent = view
	end
end

-- Moves the winner to `t` and `out`. Returns where the crown's foot is then, right of the picture's middle and down from
-- its top, as shares of the picture's height, and how far the head tilts from the calm pose.
type Dance = (t: number, out: number) -> (number, number, number)

-- Stands a copy of `body` in `view`, `height` px high, posed, from the feet up to where the crown goes. Returns what makes
-- it dance and how wide the head is, a share of the picture's height; nil when there is no whole character to copy.
local function stand(view: ViewportFrame, height: number, body: Model): (Dance?, number)
	local archivable = body.Archivable
	body.Archivable = true
	local copy = body:Clone()
	body.Archivable = archivable
	local head = copy:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		copy:Destroy()
		return nil, 0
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
	local rig = WinnerPose.rig(copy)
	if rig then
		WinnerPose.place(rig, math.huge, 0) -- the calm pose sets the size of the picture
	end
	copy.Parent = view
	-- Head and feet alone set the size: a hat or wings may leave the picture instead of shrinking the player. Not the
	-- chest: on most skins that part reaches down to the end of the cape.
	local crown = WinnerPose.reach(head.CFrame, head.Size, 1)
	local tip = head.Size.Y / 2
	-- A tall plume (Sir Yapsalot) would hold the crown up in the air: it goes on the skull, where the plume starts.
	local plume = head:FindFirstChild("PlumeRigAttachment")
	if plume and plume:IsA("Attachment") then
		local skull = (head.CFrame * plume.CFrame).Y
		if crown - skull > 0.25 * head.Size.Y then
			crown, tip = skull, plume.CFrame.Y
		end
	end
	local bottom = math.huge
	for _, part in copy:GetChildren() do
		if part:IsA("BasePart") and (string.find(part.Name, "Foot$") or string.find(part.Name, "Leg$")) then
			bottom = math.min(bottom, WinnerPose.reach(part.CFrame, part.Size, -1))
		end
	end
	if bottom == math.huge then
		bottom = crown - 5 * head.Size.Y
	end
	local top = crown + CROWN_ROOM * head.Size.X
	bottom -= 0.05 * (top - bottom) -- toes stand nearer than the feet, so they reach lower; and the white edge
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = (top - bottom) / 2 / math.tan(math.rad(15)) + head.Size.Z / 2
	local focus = Vector3.new(head.Position.X, (top + bottom) / 2, head.Position.Z)
	camera.CFrame = CFrame.lookAt(focus - Vector3.zAxis * distance, focus)
	camera.Parent = view
	view.CurrentCamera = camera
	local eye = camera.CFrame.Position
	local seen = 2 * distance * math.tan(math.rad(15)) -- studs from the picture's top to its bottom
	sticker(view, copy, eye, math.max(EDGE, EDGE_PX / height) * seen, rig)
	local seat = Vector3.new(0, tip, 0) - Vector3.new(0, CROWN_DEEP, CROWN_FRONT) * head.Size.X
	local function lean(): number
		local up = head.CFrame.UpVector
		return math.deg(math.atan2(-up.X, up.Y)) -- the camera looks along +Z: the picture's right is -X
	end
	local straight = if rig then lean() else 0
	return function(t, out)
		if rig then
			WinnerPose.place(rig, t, out)
		end
		local at = head.CFrame * seat
		local near = seen * (at.Z - eye.Z) / distance
		return (focus.X - at.X) / near, 0.5 - (at.Y - focus.Y) / near, lean() - straight
	end,
		head.Size.X / seen
end

-- One summary being drawn.
type Scene = {
	body: Frame,
	layout: AwardsLayout.Layout,
	safe: Vector2,
	awards: { AwardRules.Award }, -- left to right
	deals: { number }, -- when each one's card takes off
	plays: { number }, -- when each one's trophy plays its loop
	localId: number,
	crown: string?, -- the winner's own
	still: boolean, -- Reduced Motion
	steps: { Step },
}

-- Glints and ticks that fly off a landing piece, `far` px from `at`.
local function sparks(scene: Scene, parent: Instance, at: UDim2, far: number, from: number)
	local burst = layer("Sparks", parent)
	local pieces: { { piece: Frame, angle: number, reach: number, size: Vector2 } } = {}
	for _, angle in GLINTS do
		local glint = AwardsFx.glint(burst, Colors.Text)
		table.insert(pieces, { piece = glint, angle = angle, reach = far, size = Vector2.new(0.36, 0.36) * far })
	end
	for _, angle in TICKS do
		local tick = plain("Tick", burst, Colors.Action)
		tick.AnchorPoint = CENTRE
		tick.Rotation = angle
		round(tick, ROUND)
		outline(tick, Colors.Ink, 2)
		table.insert(pieces, { piece = tick, angle = angle, reach = 1.12 * far, size = Vector2.new(0.26, 0.07) * far })
	end
	table.insert(scene.steps, function(t)
		local spread, strength = AwardsMotion.burst(t, from)
		burst.Visible = strength > 0
		if strength == 0 then
			return
		end
		for _, p in pieces do
			local angle = math.rad(p.angle)
			p.piece.Position = at
				+ UDim2.fromOffset(math.cos(angle) * p.reach * spread, math.sin(angle) * p.reach * spread)
			p.piece.Size = UDim2.fromOffset(p.size.X * strength, p.size.Y * strength)
		end
	end)
end

-- The giant card slams in, the winner comes up from behind the bar in front of it, and the crown drops on their head.
local function drawWinner(scene: Scene, mvp: AwardRules.StatLine?)
	local layout = scene.layout
	local rect, big = layout.winner, layout.big
	local w, h = rect.Width, rect.Height
	local hero = layer("Hero", scene.body)
	put(hero, rect)
	local home = hero.Position

	local card = picture("Big", hero, AwardsScreen.Parts.Hero, Enum.ScaleType.Stretch)
	card.AnchorPoint = CENTRE
	local cardHome = UDim2.fromScale(0.5, (big.Min.Y + big.Height / 2 - rect.Min.Y) / h)
	local size = Vector2.new(big.Width, big.Height) * BIG_SCALE
	if not scene.still then
		local glass = plain("Shine", card, WHITE)
		glass.AnchorPoint = CENTRE
		glass.Position = UDim2.fromScale(0.5, 0.5)
		glass.Size = UDim2.fromScale(0.96 / BIG_SCALE.X, 0.97 / BIG_SCALE.Y)
		round(glass, UDim.new(0.06, 0))
		shine(scene, glass, 2.95)
	end
	table.insert(scene.steps, function(t, out)
		hero.Position = home + UDim2.fromOffset(if mvp or t < AwardsMotion.HIT then h * AwardsMotion.shake(t) else 0, 0)
		local above, tilt, grown, flat = AwardsMotion.slam(t)
		local gone = AwardsMotion.leave(out, "Big")
		card.Position = cardHome + UDim2.fromOffset(1.2 * gone * scene.safe.X, -1.25 * above * h)
		card.Size = UDim2.fromOffset(size.X * grown * (1 + 0.8 * flat), size.Y * grown * (1 - flat))
		card.Rotation = layout.tilt.big + tilt + 1.1 * AwardsMotion.sway(t, AwardsMotion.SWAY, 3.8, 0) + 18 * gone
	end)

	local holder = layer("Winner", hero)
	table.insert(scene.steps, function(t, out)
		holder.Position = UDim2.fromScale(0, AwardsMotion.rise(t) + 1.15 * AwardsMotion.leave(out, "Winner"))
	end)
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = WHITE -- flat light: the skins are flat-coloured (style sheet)
	view.LightColor = WHITE
	view.Active = false
	view.Parent = holder
	local model = if mvp then Fighters.find(mvp.id) else nil
	local dance: Dance?, headWidth = nil, 0
	if model then
		dance, headWidth = stand(view, h, model)
	end
	if not dance then
		local headshot = if mvp
				and not mvp.isBot
				and mvp.id > 0
			then `rbxthumb://type=AvatarHeadShot&id={mvp.id}&w=420&h=420`
			else ""
		if mvp then
			-- their body is gone: a round picture, so the photo's cut edge doesn't show
			local frame = plain("Portrait", holder, Colors.Ink)
			frame.AnchorPoint = CENTRE
			frame.Position = UDim2.fromScale(0.5, 0.52)
			frame.Size = UDim2.fromOffset(PORTRAIT * h, PORTRAIT * h)
			round(frame, ROUND)
			outline(frame, WHITE, math.max(3, EDGE * h))
			local photo = art(frame, "🤖", headshot)
			if headshot == "" then
				place(photo, 0.5, 0.5, 0.18, 0.18) -- small and scaled up: text stops growing at 100 px
				scaleOf(photo).Scale = 4
			else
				place(photo, 0.5, 0.5, 1, 1)
				round(photo, ROUND)
			end
		else
			local left = art(holder, "👑", AwardsScreen.Images.Mvp) -- the crown nobody won, as a shadow on the card
			left.Name = "NobodysCrown"
			place(left, 0.5, 0.52, 0.5 * h / w, 0.5)
			trophy(left, 0)
			if left:IsA("ImageLabel") then
				left.ImageColor3 = Colors.Ink
			end
		end
	end
	if not mvp then
		return
	end

	local wide = if dance then CROWN * headWidth else 0.26
	local worn: Dance = dance
		or function() -- on the round picture; the crown's own picture is clear under its band
			return 0, 0.52 - 0.46 * PORTRAIT + 0.3 * wide, 0
		end
	local _, foot = worn(math.huge, 0)
	sparks(scene, holder, UDim2.fromScale(0.5, foot - wide / 2), 0.3 * h, AwardsMotion.HIT)
	local crown = art(holder, "👑", scene.crown or AwardsScreen.Images.Mvp)
	crown.Name = "Crown"
	table.insert(scene.steps, function(t, out)
		local drop, tilt, press = AwardsMotion.crown(t)
		local right, down, lean = worn(t, out)
		local turn, half = math.rad(tilt + lean), wide * (1 - press) / 2 -- it turns round its middle, half its height over the foot
		crown.Visible = t >= AwardsMotion.CROWN -- it waits above the screen, in sight while that rolls up
		crown.Position =
			UDim2.fromScale(0.5 + (right + half * math.sin(turn)) * h / w, down + drop - half * math.cos(turn))
		crown.Size = UDim2.fromScale(wide * h / w * (1 + press), wide * (1 - press))
		crown.Rotation = tilt + lean
	end)
	local play = trophy(crown, AwardsMotion.CHEER, if scene.crown then WinCrown.frame else nil)
	if play and not scene.still then
		table.insert(scene.steps, play)
	end
end

-- Grows a piece into its place at `from`.
local function popIn(scene: Scene, piece: GuiObject, from: number)
	local scale = scaleOf(piece)
	table.insert(scene.steps, function(t)
		piece.Visible = t >= from
		scale.Scale = 0.4 + 0.6 * AwardsMotion.pop(t, from)
	end)
end

local function drawSigns(scene: Scene, mvp: AwardRules.StatLine?, winner: number?)
	local layout = scene.layout
	local signs = layer("Signs", scene.body)
	signs.ZIndex = 3
	table.insert(scene.steps, function(_, out)
		local gone = AwardsMotion.leave(out, "Signs")
		signs.Visible = gone < 1 -- or they come back down with the screen
		signs.Position = UDim2.fromOffset(0, -0.7 * scene.safe.Y * gone)
	end)

	local title = layer("TitleSign", signs)
	put(title, layout.title)
	title.Rotation = layout.tilt.title
	local text = if not mvp then "NO WINNER" elseif mvp.id == winner then "WINNER!" else "MVP"
	local letters = AwardsLayout.textSize(AwardsLayout.em(text), 1, layout.title.Width, 1.21 * layout.title.Height)
	local grow = math.max(1, letters / MAX_TEXT)
	-- White letters in ink, cut out like a sticker: a white edge round them and ink round that.
	for _, look in
		{
			{ "TitleShadow", Colors.Ink, 0.2, 0.05 },
			{ "TitleEdge", WHITE, 0.155, 0 },
			{ "Title", Colors.Ink, 0.075, 0 },
		} :: { { any } }
	do
		local label = words(look[1], title, text, letters / grow)
		label.AnchorPoint = CENTRE
		label.Position = UDim2.new(0.5, look[4] * letters, 0.5, look[4] * letters)
		label.Size = UDim2.fromScale(1 / grow, 1 / grow)
		scaleOf(label).Scale = grow
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = look[2]
			stroke.Thickness = look[3] * letters / grow
		end
	end
	local stamp = scaleOf(title)
	table.insert(scene.steps, function(t)
		local size = AwardsMotion.stamp(t, AwardsMotion.TITLE)
		title.Visible = t >= AwardsMotion.TITLE
		stamp.Scale = size
		title.Rotation = layout.tilt.title
			- 16 * math.max(0, size - 1)
			+ 0.8 * AwardsMotion.sway(t, AwardsMotion.CHEER, 2.7, 0.1)
	end)

	local plate = layer("NamePlate", signs)
	put(plate, layout.name)
	plate.Rotation = layout.tilt.name
	local radius = 0.26 * layout.name.Height
	for _, look in { { "Shadow", 3, 4 }, { "Edge", 3, 0 }, { "Face", 0, 0 } } :: { { any } } do
		local piece = pill(look[1], plate, if look[2] > 0 then Colors.Ink else WHITE, radius + look[2])
		piece.Position = UDim2.fromOffset(look[3] - look[2], look[3] - look[2])
		piece.Size = UDim2.new(1, 2 * look[2], 1, 2 * look[2])
	end
	local shown, size = AwardsLayout.plateName(
		layout.name,
		if mvp then AwardRules.nameOf(mvp, scene.localId) else "No winner this time" -- who won rounds may have left
	)
	local name = words("Name", plate, shown, math.min(size, math.max(24, 0.62 * layout.name.Height)))
	name.Size = UDim2.fromScale(1, 1)
	dark(name)
	popIn(scene, plate, AwardsMotion.NAME)
	local plateHome = plate.Position
	table.insert(scene.steps, function(t)
		plate.Position = plateHome
			- UDim2.fromOffset(0.55 * layout.name.Width * (1 - AwardsMotion.pop(t, AwardsMotion.NAME)), 0)
	end)

	if not mvp then
		return
	end
	local stats = {
		{ "RoundWins", mvp.roundWins, if mvp.roundWins == 1 then "round win" else "round wins" },
		{ "Knockouts", mvp.knockouts, AwardRules.word("BonkMachine", mvp.knockouts) },
	} :: { { any } }
	local widest = 0
	for _, stat in stats do
		widest = math.max(widest, AwardsLayout.em(stat[3]) + 1.35 * AwardsLayout.em(tostring(stat[2])) + 0.35)
	end
	for i, stat in stats do
		local rect = layout.stats[i]
		local sign = pill(stat[1], signs, Colors.Ink, 0.28 * rect.Height)
		put(sign, rect)
		sign.Rotation = layout.tilt.stats
		-- both the same size, whichever is the longer
		local word = math.floor(math.min((rect.Width - 0.4 * rect.Height) / widest, 0.5 * rect.Height))
		if word < UiStyle.MinText then -- readable comes before roomy
			word = math.min(math.floor((rect.Width - 6) / widest), UiStyle.MinText)
		end
		local number = tostring(stat[2])
		local first, second = 1.35 * AwardsLayout.em(number) * word, AwardsLayout.em(stat[3]) * word
		local x = (rect.Width - first - second - 0.35 * word) / 2
		for _, part in
			{
				{ "Number", number, 1.35 * word, x, first, Colors.Action },
				{ "Word", stat[3], word, x + first + 0.35 * word, second, Colors.Text },
			} :: { { any } }
		do
			local label = words(part[1], sign, part[2], part[3])
			label.Position = UDim2.fromOffset(part[4], 0)
			label.Size = UDim2.new(0, part[5], 1, 0)
			label.TextColor3 = part[6]
		end
		popIn(scene, sign, AwardsMotion.STATS + 0.06 * (i - 1))
	end
end

local function drawCard(scene: Scene, parent: Instance, slot: number)
	local award, spot, rows = scene.awards[slot], scene.layout.cards[slot], scene.layout.rows
	local rect = spot.rect
	local w, h = rect.Width, rect.Height
	local mine = award.player.id == scene.localId
	local look, parts = AWARD_LOOK[award.id], AwardsScreen.Parts
	local card = layer(award.id, parent)
	put(card, rect)
	card.ZIndex = spot.front

	local scale = h / AwardsLayout.CARD_HEIGHT
	local margin = CARD_MARGIN * scale
	for _, piece in { { "Card", parts.Card, WHITE }, { "Rim", parts.Rim, look.color } } :: { { any } } do
		local own = mine and piece[1] == "Rim"
		local new = picture(piece[1], card, if own then parts.MyRim else piece[2], Enum.ScaleType.Slice)
		new.ImageColor3 = if own then WHITE else piece[3]
		new.SliceCenter = CARD_MIDDLE
		new.SliceScale = scale
		new.Position = UDim2.fromOffset(-margin, -margin)
		new.Size = UDim2.new(1, 2 * margin, 1, 2 * margin)
	end
	local edge = 16 * scale
	local field = picture("Field", card, parts.Field, Enum.ScaleType.Stretch)
	field.ImageColor3 = look.color
	field.Position = UDim2.fromOffset(edge, edge)
	field.Size = UDim2.new(1, -2 * edge, rows.field, -edge)
	if mine and not scene.still then
		local glass = picture("Shine", card, parts.Field, Enum.ScaleType.Stretch) -- behind the trophy and the number
		glass.Position, glass.Size = field.Position, field.Size
		shine(scene, glass, 3.75)
	end

	local tall = rows.number[2] * h
	local bump = pill("Bump", card, Colors.Ink, 0.28 * tall) -- the dark of the card, up into its colour
	bump.AnchorPoint = Vector2.new(0.5, 0)
	bump.Position = UDim2.fromScale(0.5, rows.number[1])
	local bumpWidth = math.min(0.56 * w, 1.9 * tall)
	bump.Size = UDim2.fromOffset(bumpWidth, tall + (rows.field - rows.number[1]) * h)

	local prize = art(card, look.icon, AwardsScreen.Images[award.id] or "")
	local room = AwardsLayout.trophy(Rect.new(0, 0, w, h), rows)
	local prizeY, prizeH = (room.Min.Y + room.Height / 2) / h, room.Height / h
	place(prize, 0.5, prizeY, room.Width / w, prizeH)
	local play = trophy(prize, scene.plays[slot])
	if play and not scene.still then
		table.insert(scene.steps, play)
	end

	local function row(name: string, at: { number }, text: string, size: number): TextLabel
		local label = words(name, card, text, size)
		place(label, 0, at[1], 1, at[2])
		return label
	end
	-- sized for its last value, so it does not shrink as its digits come
	local digits = bumpWidth / (AwardsLayout.em(tostring(award.value)) + 0.3)
	local number =
		row("Number", rows.number, "", math.clamp(math.floor(math.min(tall, digits)), UiStyle.MinText, MAX_TEXT))
	local word = AwardRules.word(award.id, award.value)
	row("Word", rows.word, word, math.min(30, AwardsLayout.cardWord(rect, rows, word)))

	local inset = AwardsLayout.inset(rect)
	local chip = pill("Chip", card, if mine then WHITE else Colors.Ink:Lerp(look.color, 0.32), 0.2 * rows.name[2] * h)
	chip.Position = UDim2.new(0, inset, rows.name[1], 0)
	chip.Size = UDim2.new(1, -2 * inset, rows.name[2], 0)
	local shown, size = AwardsLayout.cardName(rect, rows, AwardRules.nameOf(award.player, scene.localId))
	local name = row("Player", rows.name, shown, size)
	if mine then
		dark(name)
		for _, share in { 0.14, 0.86 } do
			local star = picture("Star", chip, parts.Star, Enum.ScaleType.Fit)
			star.ImageColor3 = PUNCH
			star.AnchorPoint = CENTRE
			star.Position = UDim2.fromScale(share, 0.5)
			star.Size = UDim2.fromScale(0.5, 0.5)
			star.SizeConstraint = Enum.SizeConstraint.RelativeYY
		end
	end
	-- one size for every award's name, the longest one's
	local titleText, titleSize = AwardsLayout.cardTitle(rect, rows, look.name)
	for i, other in scene.awards do
		local _, needs = AwardsLayout.cardTitle(scene.layout.cards[i].rect, rows, AWARD_LOOK[other.id].name)
		titleSize = math.min(titleSize, needs)
	end
	row("Award", rows.award, titleText, math.min(26, titleSize)).TextColor3 = WHITE:Lerp(look.color, 0.22)

	-- Dealt from under the bar along the bottom; at the end back into one hand, and off to the right with it.
	local start, lands = scene.deals[slot], scene.deals[slot] + AwardsMotion.DEAL_SECONDS
	local home = card.Position
	local pile = UDim2.fromOffset(scene.safe.X / 2, scene.layout.floor + 0.62 * h)
	local hand = UDim2.fromOffset(scene.safe.X / 2, 0.55 * scene.layout.floor)
	local spin = if spot.tilt < 0 then -25 else 25
	local cardSize, prizeSize, numberSize = scaleOf(card), scaleOf(prize), scaleOf(number)
	local counted = lands + AwardsMotion.COUNT_SECONDS
	local written = -1
	table.insert(scene.steps, function(t, out)
		local there = AwardsMotion.card(t, start)
		card.Visible = there > 0
		if there == 0 then
			return
		end
		local fold, sweep = AwardsMotion.leave(out, "Fold"), AwardsMotion.leave(out, "Sweep")
		local float = AwardsMotion.sway(t, lands, 2.3 + 0.13 * slot, 0.17 * slot)
		local rock = AwardsMotion.sway(t, lands, 3 + 0.17 * slot, 0.21 * slot)
		card.Position = pile:Lerp(home, there):Lerp(hand, 0.92 * fold)
			+ UDim2.fromOffset(1.25 * sweep * scene.safe.X, 0.013 * h * float)
		card.Rotation = (spin + (spot.tilt - spin) * there) * (1 - 0.6 * fold) + 0.7 * rock + 20 * sweep
		cardSize.Scale = (0.65 + 0.35 * there + (if mine then 0.13 else 0.05) * AwardsMotion.flash(t, lands))
			* (1 - 0.2 * fold)
		local count = AwardsMotion.count(t, lands, award.value)
		if count ~= written then
			written = count
			number.Text = tostring(count)
		end
		numberSize.Scale = 1 + 0.16 * AwardsMotion.flash(t, counted)
		prizeSize.Scale = 0.3 + 0.7 * AwardsMotion.pop(t, lands)
		prize.Position = UDim2.fromScale(
			0.5,
			prizeY + 0.035 * prizeH * AwardsMotion.sway(t, lands + 0.24, 0.92 + 0.07 * slot, 0.13 * slot)
		)
		prize.Rotation = 4 * AwardsMotion.sway(t, lands + 0.24, 1.7 + 0.09 * slot, 0.16 * slot)
	end)
	if mine then
		sparks(scene, scene.body, UDim2.fromOffset(rect.Min.X + w / 2, rect.Min.Y + prizeY * h), 0.36 * h, lands)
	end
end

local function barArt(name: string, parent: Instance, cell: number, height: number): ImageLabel
	local new = picture(name, parent, AwardsScreen.Parts.Bar, Enum.ScaleType.Fit)
	local pack = cell == PACK_ART or cell == NEXT_ART
	local size = if pack then PACK_CELL else CELL
	new.ImageRectSize = size
	new.ImageRectOffset = Vector2.new(cell * CELL.X + (CELL.X - size.X) / 2, 0)
	new.AnchorPoint = CENTRE
	new.Size = UDim2.fromOffset(height * size.X / size.Y, height)
	if not pack then
		new.ImageColor3 = Colors.Ink
	end
	return new
end

-- The line under the Brain Cells: how many of them came from knockouts in a row (#315).
local function drawBonus(scene: Scene, strip: Frame, left: number, fit: AwardsLayout.Bonus, streakBonus: number)
	local line = layer("Streak", strip)
	local top = fit.badge.Min.Y
	put(line, Rect.new(left, top, left + fit.width, fit.badge.Max.Y))
	put(
		words("StreakWords", line, WORDS.streak, fit.size),
		Rect.new(fit.words.Min.X, fit.words.Min.Y - top, fit.words.Max.X, fit.words.Max.Y - top)
	)
	local badge = picture("StreakBadge", line, Knockouts.Images.Bonk, Enum.ScaleType.Fit)
	put(badge, Rect.new(fit.badge.Min.X, 0, fit.badge.Max.X, fit.badge.Height))
	local cells = UiKit.number("StreakCells", badge, fit.size)
	cells.Size = UDim2.fromScale(1, 1)
	cells.Rotation = -4
	cells.Text = WORDS.cells:format(streakBonus)
	cells.TextColor3 = Colors.Action
	local scale = scaleOf(line)
	table.insert(scene.steps, function(t)
		line.Visible = t >= AwardsMotion.BONUS
		scale.Scale = 0.4 + 0.6 * AwardsMotion.pop(t, AwardsMotion.BONUS)
	end)
end

-- What this player earned and how far the next level's pack is, or why the match paid nothing. Two rows round the
-- middle of its place, or three with a streak bonus (#315); `spot.unit` is 1 px on a phone.
local function drawGoal(
	scene: Scene,
	bar: Frame,
	summary: AwardRules.Summary,
	what: AwardRules.Bar,
	spot: AwardsLayout.Bar
)
	local strip = layer("Rewards", bar)
	put(strip, spot.goal)
	local stripHome = strip.Position
	table.insert(scene.steps, function(t)
		strip.Position = stripHome
			+ UDim2.fromOffset(0, 1.6 * spot.goal.Height * (1 - AwardsMotion.card(t, AwardsMotion.BAR)))
	end)
	local w, u = spot.goal.Width, spot.unit
	local top, bottom = -10 * u, 11 * u -- the middles of the two rows
	-- Words as wide as `longest`, from `x` to the right (`side` 0) or to the left (1).
	local function say(name: string, longest: string, size: number, x: number, y: number, side: number): TextLabel
		local label = words(name, strip, longest, size)
		label.AnchorPoint = Vector2.new(side, 0.5)
		label.TextXAlignment = if side == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		label.Position = UDim2.new(0, x, 0.5, y)
		label.Size = UDim2.fromOffset(math.ceil(AwardsLayout.em(longest) * size), 1.2 * size)
		return label
	end

	local reward = summary.reward
	if not reward then
		local why = if what.why then WORDS[what.why] else nil
		say("NoReward", WORDS.noReward, math.floor(20 * u), 0, if why then top else 0, 0)
		if why then
			local fits = math.floor(math.min(16 * u, w / AwardsLayout.em(why)))
			say("Why", why, math.max(UiStyle.MinText, fits), 0, bottom, 0)
		end
		return
	end

	local nextPack = barArt("Next", strip, NEXT_ART, 46 * u)
	nextPack.Position = UDim2.new(0, w - 16 * u, 0.5, 0)
	local edge = w - 36 * u -- the words end here

	-- On the smallest phones the three numbers shrink until they fit side by side.
	local earned = AwardRules.brainCells(reward)
	local xpText, cellsText, farText = WORDS.xp:format(reward.xp), WORDS.cells:format(earned), WORDS.toGo:format(3333)
	local room = edge - 45 * u -- the brain and what is clear round it
	local paidEm, farEm = AwardsLayout.em(xpText) + AwardsLayout.em(cellsText), AwardsLayout.em(farText)
	local share = math.min(1, room / ((21 * paidEm + 16 * farEm) * u))
	local farSize = math.max(UiStyle.MinText, math.floor(16 * u * share))
	local paidSize = math.max(UiStyle.MinText, math.floor(math.min(21 * u, (room - farEm * farSize) / paidEm)))

	local brainTall, cellsX = 24 * u, 26 * u -- the brain, and where its number starts behind it
	local streakBonus = reward.streakBonus or 0
	local streak: AwardsLayout.Bonus? = nil
	if streakBonus > 0 then -- its line goes between the two rows: the numbers move up, the level down
		local tall, row = spot.goal.Height, 17 * u
		local free = edge - AwardsLayout.em(xpText) * paidSize - 7 * u
		local fit = AwardsLayout.bonus(tall - row, free, cellsText, WORDS.streak)
		top = math.floor((fit.cells.Min.Y + fit.cells.Max.Y - tall) / 2) -- UDim cuts -16.8 to -16: down onto the badge
		bottom = (tall - row) / 2
		brainTall, cellsX = fit.brain.Width, fit.cells.Min.X
		paidSize = math.min(paidSize, fit.cells.Height)
		farSize = math.min(farSize, math.max(UiStyle.MinText, math.floor(14 * u)))
		streak = fit
	end

	local xp = say("Xp", xpText, paidSize, 0, top, 0)
	local brainX = xp.Size.X.Offset + 7 * u
	if streak then
		drawBonus(scene, strip, brainX, streak, streakBonus)
	end
	local brain = picture("Brain", strip, AwardsScreen.Parts.Brain, Enum.ScaleType.Fit)
	brain.AnchorPoint = CENTRE
	brain.Size = UDim2.fromOffset(brainTall, brainTall)
	local brainHome = UDim2.new(0, brainX + brainTall / 2, 0.5, top)
	brain.Position = brainHome
	local brainCells = say("BrainCells", cellsText, paidSize, brainX + cellsX, top, 0)
	local toGo = say("ToGo", farText, farSize, edge, top, 1)

	local small = math.floor(17 * u)
	local level = say("Level", WORDS.level:format(reward.level) .. "!", small, 0, bottom, 0)
	local nextLevel = say("NextLevel", WORDS.level:format(reward.level + 1), small, edge, bottom, 1)
	local track = plain("XpBar", strip, TRACK)
	local from = level.Size.X.Offset + 5 * u
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.Position = UDim2.new(0, from, 0.5, bottom)
	track.Size = UDim2.fromOffset(edge - nextLevel.Size.X.Offset - 8 * u - from, 17 * u)
	round(track, ROUND)
	local fill = plain("Fill", track, CREAM)
	round(fill, ROUND)

	if earned > 0 and not scene.still then
		for i = 0, BRAINS - 1 do -- fly into the counter, low enough to stay off the cards
			local one = picture("Flying", strip, AwardsScreen.Parts.Brain, Enum.ScaleType.Fit)
			one.AnchorPoint = CENTRE
			one.Size = UDim2.fromOffset(0.875 * brainTall, 0.875 * brainTall)
			local lands = AwardsMotion.BRAIN + BRAIN_STEP * i
			table.insert(scene.steps, function(t)
				local flown = 1 - (lands - t) / BRAIN_FLIGHT
				one.Visible = flown > 0 and flown < 1
				if one.Visible then
					one.Position = brainHome
						+ UDim2.fromOffset(
							(flown - 1) * (70 - 17 * i) * u,
							-(18 * u + top) * math.sin(math.pi * flown) * (1 - 0.3 * i) -- as high in both layouts
						)
					one.Rotation = 200 * (flown - 1)
				end
			end)
		end
	end

	local before = AwardRules.xpFractionBefore(reward)
	local after = AwardRules.xpFraction(reward.levelXp, reward.xpToNext)
	local levelled = reward.levelsGained > 0
	local xpSize, levelSize, brainSize = scaleOf(xp), scaleOf(level), scaleOf(brain)
	local paid = false
	table.insert(scene.steps, function(t)
		if paid and t > AwardsMotion.DONE then
			return -- its texts would be written anew every frame
		end
		paid = t > AwardsMotion.DONE
		local filled = AwardsMotion.xp(t, before, after, levelled)
		fill.Size = UDim2.fromScale(filled, 1)
		toGo.Text =
			WORDS.toGo:format(if paid and what.toGo then what.toGo else math.round((1 - filled) * reward.xpToNext))
		local shown = 0
		for tick = 1, XP_TICKS do -- with the four notes it is heard with
			if t >= AwardsMotion.XP + XP_STEP * (tick - 1) then
				shown = tick
			end
		end
		xp.Text = WORDS.xp:format(math.floor(reward.xp * shown / XP_TICKS))
		xpSize.Scale = 1
			+ (if shown > 0 then 0.12 * AwardsMotion.flash(t, AwardsMotion.XP + XP_STEP * (shown - 1)) else 0)
		local now = reward.level
		if levelled then
			local flash = AwardsMotion.flash(t, AwardsMotion.LEVEL)
			fill.BackgroundColor3 = CREAM:Lerp(WHITE, flash)
			track.BackgroundColor3 = TRACK:Lerp(WHITE, 0.7 * flash)
			levelSize.Scale = 1 + 0.3 * flash
			if t < AwardsMotion.LEVEL then
				now -= reward.levelsGained
			end
		end
		level.Text = WORDS.level:format(now) .. (if levelled and t >= AwardsMotion.LEVEL then "!" else "")
		nextLevel.Text = WORDS.level:format(now + 1)
		local landed = math.clamp((t - AwardsMotion.BRAIN) // BRAIN_STEP, 0, BRAINS - 1)
		brainSize.Scale = 1 + 0.22 * AwardsMotion.flash(t, AwardsMotion.BRAIN + BRAIN_STEP * landed)
		brainCells.Text = WORDS.cells:format(AwardsMotion.count(t, AwardsMotion.BRAIN, earned))
	end)
end

-- A waiting pack's button, with how many wait; `before`: how many did before this match, whose own pack comes later.
-- The pack stands out over the bar's top edge.
local function drawPack(scene: Scene, button: TextButton, before: string?, badge: string, spot: AwardsLayout.Bar)
	local u, face = spot.unit, button:FindFirstChild("Face") :: Frame
	clear(face)
	local pack = barArt("Pack", face, PACK_ART, 62 * u)
	local home = UDim2.new(0, 28 * u, 0.5, -5 * u)
	local size = math.floor(18 * u)
	local label = words("Words", face, WORDS.pack, size)
	label.Position = UDim2.fromOffset(50 * u, 0)
	label.Size = UDim2.new(1, -54 * u, 1, 0)
	local count = plain("Badge", face, Colors.Danger)
	count.AnchorPoint = CENTRE
	count.Position = UDim2.new(0, 12 * u, 0.5, -17 * u) -- on the pack: any higher it covers a card's award
	count.Size = UDim2.fromOffset(22 * u, 22 * u)
	round(count, ROUND)
	outline(count, Colors.Ink, 2 * u)
	local waiting = words("Count", count, badge, math.floor(15 * u))
	waiting.Size = UDim2.fromScale(1, 1)
	local pop = button:FindFirstChildOfClass("UIScale") :: UIScale
	local from = if before then AwardsMotion.BAR else AwardsMotion.PACK
	table.insert(scene.steps, function(t)
		button.Visible = t >= from
		waiting.Text = if before and t < AwardsMotion.PACK then before else badge
		pop.Scale = 0.4 + 0.6 * AwardsMotion.pop(t, from)
		local hop, lean = AwardsMotion.rock(t)
		pack.Position = home - UDim2.fromOffset(0, 5 * u * hop)
		pack.Rotation = 8 + lean
	end)
end

-- PLAY AGAIN, or that it was pressed.
local function drawPlay(button: TextButton, joined: boolean, u: number)
	local w, face = button.Size.X.Offset, button:FindFirstChild("Face") :: Frame
	clear(face)
	button.BackgroundColor3 = if joined then JOINED else Colors.Action
	local text = if joined then WORDS.joined else WORDS.again
	local em, across = AwardsLayout.em(text), 1.3 -- the sign takes this much of the text's size
	local size = math.floor(math.min((if joined then 25 else 22) * u, (w - 12 * u) / (em + across)))
	local left, y = (w - (em + across) * size) / 2, if joined then 0 else -7 * u
	local sign = barArt("Sign", face, if joined then TICK_ART else AGAIN_ART, 1.15 * size)
	sign.Position = UDim2.new(0, left + 0.55 * size, 0.5, y)
	local label = words("Words", face, text, size)
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.new(0, left + across * size, 0.5, y)
	label.Size = UDim2.fromOffset(math.ceil(em * size), 1.2 * size)
	dark(label)
	if not joined then
		local under = words("Under", face, WORDS.joining, math.floor(14 * u))
		under.AnchorPoint = CENTRE
		under.Position = UDim2.new(0.5, 0, 0.5, 11 * u)
		under.Size = UDim2.new(1, 0, 0, 17 * u)
		dark(under)
	end
end

-- Puts every piece where it belongs now, and starts the sounds that are due. Under Reduced Motion the finished hand
-- lies there from the start and nothing runs again. Behind an opening pack the show goes on unseen: no sound, no work.
function AwardsScreen._place(self: AwardsScreen)
	local elapsed, covered = os.clock() - self._openedAt, self.covered()
	if elapsed > self._heard then
		for _, name in AwardsSounds.between(self._cues, self._heard, elapsed) do
			if not covered then
				self.play(name)
			end
		end
		self._heard = elapsed
	end
	local t = if self.reducedMotion then math.huge else elapsed
	local ends = self._endsAt > 0 and not self.reducedMotion
	local left = if ends then self._endsAt - Workspace:GetServerTimeNow() else math.huge
	local out = AwardsMotion.out(left)
	if not covered and (t ~= self._drawnAt or out ~= self._outAt) then
		self._drawnAt, self._outAt = t, out
		for _, step in self._steps do
			step(t, out)
		end
	end
	local drop = AwardsMotion.shell(t, left) * self._fall
	self._under.Position = UDim2.fromOffset(0, drop)
	self._root.Position = UDim2.fromOffset(0, drop)
	if not self:settled() then
		self:_dropFocus()
	end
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
	full = full:Max(safe + offset)
	self._size, self._corner, self._fall = size, corner, (1 + LIP) * full.Y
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
	local awards: { AwardRules.Award }, names, own = {}, {}, nil :: number?
	for slot, i in AwardsLayout.order(#result.awards, mine) do
		awards[slot] = result.awards[i]
		names[slot] = AwardRules.nameOf(awards[slot].player, localId)
		if i == mine then
			own = slot
		end
	end
	local layout = AwardsLayout.fit(safe, names, own)
	self._sky.Size = UDim2.new(1, 0, 0, offset.Y + layout.floor)

	local scene: Scene = {
		body = body,
		layout = layout,
		safe = safe,
		awards = awards,
		deals = AwardsMotion.deals(#awards, own),
		plays = AwardsMotion.plays(#awards, own),
		localId = localId,
		crown = self._crown,
		still = self.reducedMotion,
		steps = {},
	}
	-- The background turns a little one way and back, bigger than the screen so its corners never show.
	local burst, turn = self._burst, math.rad(DRIFT)
	local crowned = if result.mvp then 1 else 0 -- nobody won: no crown lands, so nothing feels it
	local w, h = full.X, offset.Y + layout.floor
	local cover = Vector2.new(w * math.cos(turn) + h * math.sin(turn), h * math.cos(turn) + w * math.sin(turn))
	table.insert(scene.steps, function(t)
		local now = cover
			* (
				1
				+ 0.05 * AwardsMotion.flash(t, AwardsMotion.LAND)
				+ 0.08 * crowned * AwardsMotion.flash(t, AwardsMotion.HIT)
			)
		burst.Size = UDim2.fromOffset(now.X, now.Y)
		burst.Position =
			UDim2.new(0.5, -h * (if result.mvp or t < AwardsMotion.HIT then AwardsMotion.shake(t) else 0), 0.5, 0)
		burst.Rotation = AwardsMotion.drift(t)
	end)
	local soon = table.clone(AwardsScreen.Images)
	if self._crown then
		soon.Crown = self._crown
	end
	for _, id in soon do -- a picture is some 0.3 s late the first time it is drawn, loaded or not
		local early = picture("Early", body, id, Enum.ScaleType.Fit)
		early.Size = UDim2.fromOffset(2, 2)
		early.ImageTransparency = 0.99
	end
	local stars = layer("Stars", body)
	for i, spot in STARS do
		local star = picture("Star", stars, AwardsScreen.Parts.Star, Enum.ScaleType.Fit)
		star.AnchorPoint = CENTRE
		star.Position = UDim2.fromOffset((1 + spot[1]) * safe.X / 2, spot[2] * layout.floor)
		local across = 2 * spot[3] * layout.floor
		table.insert(scene.steps, function(t)
			local twinkle = AwardsMotion.sway(t, AwardsMotion.LAND, 1.1 + 0.11 * i, 0.19 * i)
			local now = across * (1 + 0.3 * twinkle + 0.7 * crowned * AwardsMotion.flash(t, AwardsMotion.HIT))
			star.Size = UDim2.fromOffset(now, now)
			star.ImageTransparency = 0.55 * math.max(0, -twinkle)
			star.Rotation = 14 * twinkle
		end)
	end
	drawWinner(scene, result.mvp)
	local cards = layer("Cards", body)
	cards.ZIndex = 2
	for slot in awards do
		drawCard(scene, cards, slot)
	end
	drawSigns(scene, result.mvp, summary.winner)
	local bar = layer("Bar", body)
	bar.ZIndex = 4 -- over the pile the cards come from
	local footer = plain("Footer", bar, Colors.Ink)
	footer.Position = UDim2.fromOffset(-offset.X, layout.floor)
	footer.Size = UDim2.fromOffset(full.X, full.Y - offset.Y - layout.floor + 1) -- offsets are whole px: no gap
	local reward = summary.reward
	local what = AwardRules.bar(summary, localId, self._packs)
	local spot = AwardsLayout.bar(safe, layout.floor, what.badge ~= nil)
	drawGoal(scene, bar, summary, what, spot)
	put(self._play, spot.play)
	self._unit = spot.unit
	drawPlay(self._play, self._joined, spot.unit)
	if what.badge and spot.pack then
		put(self._pack, spot.pack)
		local gained = if reward then reward.packsGained else 0
		drawPack(scene, self._pack, AwardRules.bar(summary, localId, self._packs - gained).badge, what.badge, spot)
	else
		self._pack.Visible = false
	end

	self._cues = AwardsSounds.cues({
		winner = result.mvp ~= nil,
		ownCrown = self._crown ~= nil,
		deals = scene.deals,
		own = own,
		xp = if reward then reward.xp else 0,
		levels = if reward then reward.levelsGained else 0,
		brainCells = if reward then AwardRules.brainCells(reward) else 0,
		packs = self._packs,
		still = self.reducedMotion,
	})

	self._steps, self._drawnAt = scene.steps, nil
	self:_place() -- before the first frame draws
	if GuiService.SelectedObject == self._pack and not self._pack.Visible then
		GuiService.SelectedObject = self._play -- a gamepad would be stuck on a button nobody sees
	end
end

local function countdown(self: AwardsScreen, endsAt: number)
	while self.gui.Enabled and self._endsAt == endsAt do
		local left = endsAt - Workspace:GetServerTimeNow()
		if left <= 0 then
			self:hide()
			return
		end
		task.wait(math.min(left, 0.25)) -- the map vote opens on the dot
	end
end

-- Shows one match summary. `localId`: this player's UserId (marks "YOU"). `endsAt`: server time the awards
-- end and the screen closes itself (not the end of MatchEnd: the map vote comes after), 0 for no countdown. A player
-- who comes late sees the finished screen at once and hears nothing, or gets nothing once that time has passed.
function AwardsScreen.show(self: AwardsScreen, summary: AwardRules.Summary, localId: number, endsAt: number)
	local now = Workspace:GetServerTimeNow()
	if endsAt > 0 and now >= endsAt then
		self:hide() -- opening for one frame would take the gamepad selection from the map vote
		return
	end
	local late = AwardRules.isLate(now, endsAt)
	self._summary, self._localId, self._endsAt, self._joined = summary, localId, endsAt, false
	local winner = AwardRules.compute(summary).mvp
	self._crown = if winner then self.crownOf(winner.id) else nil
	self._openedAt, self._heard = os.clock() - (if late then AwardsMotion.DONE else 0), math.huge
	self._backdrop.Enabled = true
	self.gui.Enabled = true
	self:_draw()
	if not late then
		-- building it takes a cheap phone a moment, and the screen rolls up in 0.18 s
		self._openedAt, self._heard = os.clock(), 0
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

-- Every picture the screen can show, to load before it opens.
function AwardsScreen.pictures(self: AwardsScreen): { Instance }
	local pictures: { Instance } = {}
	for _, object in self._backdrop:GetDescendants() do
		if object:IsA("ImageLabel") and object.Image ~= "" then
			table.insert(pictures, object)
		end
	end
	-- most are drawn at each opening
	for _, ids in { AwardsScreen.Parts :: { [string]: string }, AwardsScreen.Images, WinCrown.Images } do
		for _, id in ids do
			if id ~= "" then
				local label = Instance.new("ImageLabel")
				label.Image = id
				table.insert(pictures, label)
			end
		end
	end
	return pictures
end

-- Whether the buttons are in their place. A gamepad's selection holds only then: Roblox moves it from a button that has
-- left the screen to any other one, and it stayed there through the map vote and the next match (Studio, #367).
function AwardsScreen.settled(self: AwardsScreen): boolean
	return self._root.Position.Y.Offset == 0
end

-- Whether nothing behind the wall shows, now and for the next 0.25 s.
function AwardsScreen.hides(self: AwardsScreen): boolean
	return self:settled() and self._endsAt - Workspace:GetServerTimeNow() > AwardsMotion.EXIT_SECONDS
end

function AwardsScreen._dropFocus(self: AwardsScreen)
	local selected = GuiService.SelectedObject
	if selected and (selected == self._play or selected == self._pack) then
		GuiService.SelectedObject = nil
	end
end

-- Gives a gamepad with nothing selected PLAY AGAIN.
function AwardsScreen.select(self: AwardsScreen)
	local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	if pad and GuiService.SelectedObject == nil and self:settled() then
		GuiService.SelectedObject = self._play
	end
end

-- How many packs wait to be opened; the count may come or change while the screen is up. A redraw costs a phone too much
-- to do it under a pack that opens, so AwardsController says it again until this can be seen.
function AwardsScreen.setPacks(self: AwardsScreen, packs: number)
	if packs ~= self._packs and not self.covered() then
		self._packs = packs
		if self.gui.Enabled then
			self:_draw()
		end
	end
end

-- Until the crown lands a tap or a jump was still meant for the fight.
function AwardsScreen._ready(self: AwardsScreen): boolean
	return self.gui.Enabled and os.clock() - self._openedAt >= AwardsMotion.HIT
end

-- PLAY AGAIN. Everyone stays in anyway: this only says so, and the screen stays until the awards end.
function AwardsScreen.again(self: AwardsScreen)
	if not self._joined and self:_ready() then
		self._joined = true
		self.play("MenuPress")
		drawPlay(self._play, true, self._unit)
		if not self.reducedMotion then
			local scale = scaleOf(self._play:FindFirstChild("Face") :: Frame)
			scale.Scale = 0.85
			TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
	end
end

-- OPEN PACK.
function AwardsScreen.open(self: AwardsScreen)
	if self:_ready() then
		self.openPack()
	end
end

function AwardsScreen.hide(self: AwardsScreen)
	self._endsAt = 0
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	table.clear(self._steps)
	self:_dropFocus()
	self.gui.Enabled = false
	self._backdrop.Enabled = false
	clear(self._body) -- the winner's copy would stay in memory until the next match
end

return AwardsScreen
