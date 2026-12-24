--!strict
-- The knockout pop-up and the "bonked by" card (#278, look "Comic Slam", picked by shakoifish-dotcom 2026-12-23):
-- your own knockout slams in with their face and name, and when you are out a card shows who did it and their gun.
-- KnockoutRules says what shows and KnockoutLayout where. Rebuilt for each knockout, nothing runs in between. No voice
-- and no flash. Spec: tests/unit/client/ui/Knockouts/Knockouts.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local VfxWarm = require(script.Parent.Parent.Parent.vfx.VfxWarm)
local UiKit = require(script.Parent.Parent.UiKit)
local WeaponBar = require(script.Parent.Parent.WeaponBar)
local KnockoutLayout = require(script.Parent.KnockoutLayout)
local KnockoutRules = require(script.Parent.KnockoutRules)

local Knockouts = {}

Knockouts.GUI_NAME = "BonkKnockouts"

local Colors = UiStyle.Colors
local CENTRE = Vector2.new(0.5, 0.5)
local POP_UP_SECONDS = 0.97 -- slam and hold, before it leaves
local FACE_VIEW = 1.5 -- heads high: room for a plume or a hat
local BODY_VIEW = 2.6 -- heads high: head and shoulders

-- The drawn pieces (rbxassetid).
Knockouts.Images = {
	Bonk = "rbxassetid://140415370626650",
	Head = "rbxassetid://134396655127264",
	Double = "rbxassetid://106661361890001",
	Card = "rbxassetid://123178137407194", -- the yellow burst behind the character
	Plate = "rbxassetid://88286981498988",
	Slab = "rbxassetid://139676842023892",
	Tag = "rbxassetid://119508864058952", -- white: takes its colour from the code
	Lines = "rbxassetid://134156616049798",
	Slashes = "rbxassetid://91768454018180",
	Star = "rbxassetid://109056359453106",
	Sparkle = "rbxassetid://82581513437123",
} :: { [string]: string }

-- The plates' pixels. The middle half of each is plain, so it stretches and the ends don't.
local PLATES: { [string]: Vector2 } = table.freeze({
	Plate = Vector2.new(1024, 205),
	Slab = Vector2.new(512, 128),
	Tag = Vector2.new(640, 128),
})

local gui: ScreenGui? = nil
local showing: Frame? = nil

local function put(object: GuiObject, box: KnockoutLayout.Box)
	object.Position = UDim2.fromOffset(box.position.X, box.position.Y)
	object.Size = UDim2.fromOffset(box.size.X, box.size.Y)
end

local function picture(name: string, parent: Instance, image: string, box: KnockoutLayout.Box): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Image = image
	label.ScaleType = Enum.ScaleType.Fit
	put(label, box)
	label.Parent = parent
	return label
end

local function plate(name: string, parent: Instance, box: KnockoutLayout.Box): ImageLabel
	local label = picture(name, parent, Knockouts.Images[name], box)
	local pixels = PLATES[name]
	label.ScaleType = Enum.ScaleType.Slice
	label.SliceCenter = Rect.new(pixels.X / 4, pixels.Y / 2 - 1, pixels.X * 3 / 4, pixels.Y / 2 + 1)
	label.SliceScale = math.max(box.size.Y / pixels.Y, 0.01) -- as high as its box, so only the middle stretches
	return label
end

local function words(name: string, parent: Instance, text: string, box: KnockoutLayout.Box, color: Color3): TextLabel
	local label = UiKit.number(name, parent, KnockoutLayout.textSize(text, box))
	put(label, box)
	label.Text = text
	label.TextColor3 = color
	label.TextTruncate = Enum.TextTruncate.AtEnd
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke and color == Colors.Ink then
		stroke.Enabled = false -- ink on ink only makes the letters fat
	end
	return label
end

-- A still copy of their body from the front left, `heads` heads high; their picture when the body is gone. The camera
-- follows the head, so a body that is already falling over still shows its face.
local function portrait(name: string, parent: Instance, id: number, box: KnockoutLayout.Box, heads: number)
	local model = Fighters.find(id)
	if not (model and model:FindFirstChild("Head")) then
		Fighters.headshot(picture(name, parent, "", box), id, 150)
		return
	end
	local archivable = model.Archivable
	model.Archivable = true
	local copy = model:Clone()
	model.Archivable = archivable
	for _, item in copy:GetDescendants() do
		if item:IsA("LuaSourceContainer") or item:IsA("ForceField") then
			item:Destroy()
		end
	end
	local view = Instance.new("ViewportFrame")
	view.Name = name
	view.BackgroundTransparency = 1
	view.Ambient = Color3.new(1, 1, 1) -- flat light: the skins are flat-coloured (style sheet)
	view.LightColor = Color3.new(1, 1, 1)
	put(view, box)
	copy.Parent = view
	local head = copy:FindFirstChild("Head") :: BasePart
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local tall = head.Size.Y * heads
	local distance = tall / 2 / math.tan(math.rad(camera.FieldOfView / 2)) * 1.1
	local focus = Vector3.new(0, -(heads - FACE_VIEW) / 2 * head.Size.Y, 0) -- lower when more than the head shows
	local eye = focus + Vector3.new(-0.3, 0.1, -1).Unit * distance
	camera.CFrame = head.CFrame * CFrame.lookAt(eye, focus)
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = parent
end

local function nameOf(id: number): string
	return Fighters.name(id) or "Player"
end

local function drawPopUp(frame: Frame, show: KnockoutRules.Show, size: Vector2)
	local parts = KnockoutLayout.popUpParts(show.kind, size)
	picture("Burst", frame, Knockouts.Images[show.kind], parts.Burst)
	picture("Slashes", frame, Knockouts.Images.Slashes, parts.Slashes)
	for i = #show.who, 1, -1 do -- the newest in front
		portrait(`Face{i}`, frame, show.who[i], parts[`Face{i}`], FACE_VIEW)
	end
	plate("Slab", frame, parts.Slab)
	words("Words", frame, KnockoutRules.words(show), parts.Words, Colors.Action)
	if parts.Tag then
		plate("Tag", frame, parts.Tag)
		words("Name", frame, nameOf(show.who[1]), parts.Name, Colors.Ink)
	end
end

local function drawCard(frame: Frame, show: KnockoutRules.Show, size: Vector2)
	local parts = KnockoutLayout.cardParts(size)
	local id, weaponId = show.who[1], show.weaponId
	if parts.Lines then
		picture("Lines", frame, Knockouts.Images.Lines, parts.Lines)
	end
	plate("Plate", frame, parts.Plate)
	picture("Burst", frame, Knockouts.Images.Card, parts.Burst)
	if id then
		portrait("Face1", frame, id, parts.Face1, if parts.GunName then BODY_VIEW else FACE_VIEW)
	else
		picture("Nobody", frame, Knockouts.Images.Star, parts.Face1)
	end
	local title = KnockoutRules.words(show)
	local name = if id then nameOf(id) elseif weaponId then KnockoutRules.gun(weaponId) else title
	words("Name", frame, name, parts.Name, Colors.Text)
	if id or weaponId then
		plate("Tag", frame, parts.Tag).ImageColor3 = Colors.Danger
		words("Words", frame, title, parts.Words, Colors.Ink)
	end
	if id and weaponId then
		if parts.GunName then
			plate("Slab", frame, parts.GunPlate)
			words("GunName", frame, KnockoutRules.gun(weaponId), parts.GunName, Colors.Action)
		end
		local holder = Instance.new("Frame")
		holder.Name = "Gun"
		holder.BackgroundTransparency = 1
		put(holder, parts.Gun)
		holder.Parent = frame
		WeaponBar.picture(weaponId, holder)
	end
end

-- Builds a pop-up or the card in a box of `size`; the caller places it.
function Knockouts.draw(parent: Instance, show: KnockoutRules.Show, size: Vector2): Frame
	local frame = Instance.new("Frame")
	frame.Name = show.kind
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = CENTRE
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	local parts: KnockoutLayout.Parts
	if show.kind == "Card" then
		drawCard(frame, show, size)
		parts = KnockoutLayout.cardParts(size)
	else
		drawPopUp(frame, show, size)
		parts = KnockoutLayout.popUpParts(show.kind, size)
	end
	frame.Rotation = KnockoutLayout.tilt(size)
	for _, name in { "Star", "Sparkle" } do
		if parts[name] then
			picture(name, frame, Knockouts.Images[name], parts[name])
		end
	end
	frame.Parent = parent
	return frame
end

function Knockouts.hide()
	local frame = showing
	showing = nil
	if frame then
		frame:Destroy()
	end
end

-- Slams `show` in, over whatever is up. Reduced Motion: it is just there, for as long.
local function slam(screen: ScreenGui, show: KnockoutRules.Show)
	Knockouts.hide()
	local safe = screen.AbsoluteSize
	local box: KnockoutLayout.Box
	if show.kind == "Card" then
		box = KnockoutLayout.card(safe)
	else
		local camera = Workspace.CurrentCamera
		-- Where the camera looks, like the crosshair and the pop-up words (CalloutRules.crosshair).
		local crosshair = if camera
			then camera:WorldToScreenPoint(camera.CFrame.Position + camera.CFrame.LookVector).X - screen.AbsolutePosition.X
			else safe.X / 2
		box = KnockoutLayout.popUp(safe, crosshair)
	end
	local frame = Knockouts.draw(screen, show, box.size)
	showing = frame
	local centre = box.position + box.size / 2
	frame.Position = UDim2.fromOffset(centre.X, centre.Y)
	local seconds = if show.kind == "Card" then KnockoutRules.CARD_SECONDS else POP_UP_SECONDS
	if GuiService.ReducedMotionEnabled then
		task.delay(seconds, function()
			if showing == frame then
				Knockouts.hide()
			end
		end)
		return
	end
	local scale = Instance.new("UIScale")
	scale.Scale = 1.5
	scale.Parent = frame
	local slammed = TweenService:Create(
		scale,
		TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Scale = 0.92 }
	)
	slammed.Completed:Once(function()
		TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
	slammed:Play()
	task.delay(seconds, function()
		if showing ~= frame then
			return
		end
		local out = TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(scale, out, { Scale = 0.6 }):Play()
		local left = TweenService:Create(frame, out, { Position = UDim2.fromOffset(-box.size.X / 2, centre.Y) })
		left.Completed:Once(function()
			if showing == frame then
				Knockouts.hide()
			end
		end)
		left:Play()
	end)
end

function Knockouts.start()
	if gui then
		return
	end
	local player = Players.LocalPlayer
	local screen = Instance.new("ScreenGui")
	screen.Name = Knockouts.GUI_NAME
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = 11 -- over the HUD (10), under the pop-up words (12)
	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen
	local pictures = {}
	for _, id in Knockouts.Images do
		table.insert(pictures, id)
	end
	VfxWarm.start(screen.Parent :: Instance, pictures, {}) -- a pop-up is over before a cold picture shows
	local state = KnockoutRules.new()
	player.CharacterAdded:Connect(Knockouts.hide) -- back in the game: the card must not cover it
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		Remotes.HitLanded.OnClientEvent:Connect(function(payload: unknown)
			KnockoutRules.hit(state, payload, player.UserId)
		end)
		Remotes.Knockout.OnClientEvent:Connect(function(payload: unknown)
			local show = KnockoutRules.knockout(state, payload, player.UserId, os.clock())
			-- Rules first, so a knockout behind the menu still counts for a double. The menu turns the Hud off.
			local hud = player.PlayerGui:FindFirstChild("Hud")
			if show and not (hud and hud:IsA("ScreenGui") and not hud.Enabled) then
				slam(screen, show)
			end
		end)
	end)
end

return Knockouts
