--!strict
-- The knockout pop-up and the "bonked by" card (#278, look "Comic Slam", picked by shakoifish-dotcom 2026-12-23):
-- your own knockout slams in with their face and name, and when you are out a card shows who did it and their gun.
-- Knockouts and headshots in a row have their number on the burst (#315). KnockoutRules says what shows,
-- KnockoutLayout where and KnockoutMotion how it moves. KnockoutToast is the shop's Toasted (#451). Rebuilt for each
-- one, nothing runs in between. No voice and no flash. Spec: tests/unit/client/ui/Knockouts/Knockouts.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local VfxWarm = require(script.Parent.Parent.Parent.vfx.VfxWarm)
local UiKit = require(script.Parent.Parent.UiKit)
local WeaponPicture = require(script.Parent.Parent.WeaponPicture)
local KnockoutLayout = require(script.Parent.KnockoutLayout)
local KnockoutMotion = require(script.Parent.KnockoutMotion)
local KnockoutPose = require(script.Parent.KnockoutPose)
local KnockoutRules = require(script.Parent.KnockoutRules)
local KnockoutToast = require(script.Parent.KnockoutToast)

local Knockouts = {}

Knockouts.GUI_NAME = "BonkKnockouts"

local Colors = UiStyle.Colors
local CENTRE = Vector2.new(0.5, 0.5)
local FACE_VIEW = 1.35 -- heads high: the head alone, a plume or a hat is part of it
local TOAST_VIEW = 1.15 -- heads high: in the slice's window the face counts, a tall hat is cut
local BODY_VIEW = 2.1 -- heads high: head, shoulders and the gun they hold up
local WIDE_VIEW = 0.9 -- shoulder widths high, at least: a plain body has a small head on wide shoulders
local HEM = 0.98 -- how much of its height a body fills: the ink under it closes the outline where it is cut
local STROKE = 0.08 -- the killer's name: its ink outline, in text sizes
local MAX_TEXT = 100 -- the engine's largest TextSize
local RINGS = table.freeze({ 4.5, 3, 1.9 }) -- a streak's number: ink, white and ink round it, px on the smallest phone
local OUTLINE = 0.018 -- how thick the ink round a character is, of the height it fills; never under a pixel

-- R15's parts under the head: left out of a face, or it ends in a sliced off pair of shoulders.
local BODY: { [string]: boolean } = {}
for _, name in { "UpperTorso", "LowerTorso", "HumanoidRootPart" } do
	BODY[name] = true
end
for _, name in { "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot" } do
	BODY["Left" .. name], BODY["Right" .. name] = true, true
end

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
	-- The streaks' (#315).
	Points = "rbxassetid://119111074028239", -- the yellow points behind five in a row
	Cross = "rbxassetid://86563476270992", -- behind headshots in a row
	Speed = "rbxassetid://128098120587909",
	Five = "rbxassetid://71844336954264", -- the kill feed's badge from five
} :: { [string]: string }

-- The plates' pixels. The middle half of each is plain, so it stretches and the ends don't.
local PLATES: { [string]: Vector2 } = table.freeze({
	Plate = Vector2.new(1024, 205),
	Slab = Vector2.new(512, 128),
	Tag = Vector2.new(640, 128),
})

-- Which of KnockoutMotion's moves each piece makes. What sits on a plate moves with it. The card's plates, words and
-- gun have none of their own: on the way in the gun crossed its name and the tag the killer's face.
local MOVES: { [string]: { [string]: string } } = table.freeze({
	PopUp = {
		Burst = "Burst",
		Face1 = "Face",
		Face2 = "Face",
		Slab = "Plate",
		Words = "Plate",
		Tag = "Plate",
		Name = "Plate",
		Slashes = "Slashes",
		Star = "Star",
		Star2 = "Star",
		Sparkle = "Sparkle",
		Sparkle2 = "Sparkle",
	},
	Card = {
		Burst = "Burst",
		Face1 = "Body",
		Nobody = "Face",
		Lines = "Lines",
		Star = "Star",
		Sparkle = "Sparkle",
	},
})

-- What twinkles on the sticker, and its picture.
local TWINKLES: { [string]: string } =
	table.freeze({ Star = "Star", Star2 = "Star", Sparkle = "Sparkle", Sparkle2 = "Sparkle" })

type Showing = {
	frame: Frame,
	started: number,
	hold: number,
	counted: number?, -- when its number last went up, in seconds since `started`
	step: RBXScriptConnection?,
}

-- Who shares a phone's top right corner with the pop-up (the kill feed, the pop-up words): told true while it is up,
-- under the feed's newest line and over the older ones. `card`: the "bonked by" card is up, on the left (Spectate).
Knockouts.onCover = {} :: { [string]: (covered: boolean, card: boolean?) -> () }

local function cover(covered: boolean, card: boolean?)
	for _, tell in Knockouts.onCover do
		tell(covered, card)
	end
end

local gui: ScreenGui? = nil
local showing: Showing? = nil

local function put(object: GuiObject, box: KnockoutLayout.Box)
	local centre = box.position + box.size / 2 -- pieces grow and turn round their middle
	object.AnchorPoint = CENTRE
	object.Position = UDim2.fromOffset(centre.X, centre.Y)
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

-- With `most` the words are at most that size and shrink when a translation is longer.
local function words(
	name: string,
	parent: Instance,
	text: string,
	box: KnockoutLayout.Box,
	color: Color3,
	most: number?
): TextLabel
	local label = if most
		then UiKit.label(name, parent, most)
		else UiKit.number(name, parent, KnockoutLayout.textSize(text, box))
	put(label, box)
	label.Text = text
	label.TextColor3 = color
	-- Only a name too long even at the smallest text is cut. The rest fits, but lost its end while the slam was small.
	if name == "Name" and not most and label.TextSize <= UiStyle.MinText then
		label.TextTruncate = Enum.TextTruncate.AtEnd
	end
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke and color == Colors.Ink then
		stroke.Enabled = false -- ink on ink only makes the letters fat
	end
	return label
end

-- Every part `line` studs bigger on each side, so the ink is as thick at an elbow or a muzzle as it is at the head.
local function thicken(body: Model, line: number)
	for _, item in body:GetDescendants() do
		if item:IsA("BasePart") then
			local size = item.Size + Vector3.one * 2 * line
			local mesh = item:FindFirstChildOfClass("SpecialMesh")
			if mesh and mesh.MeshType == Enum.MeshType.FileMesh then
				mesh.Scale *= size / item.Size -- it doesn't follow its part's size
			end
			item.Size = size
		end
	end
end

-- A still copy of their body from their front right, so they look at the words, with a thick ink outline, `heads` heads
-- high and with `weaponId` in their hands; their picture when the body is gone. The camera follows the head, so a body
-- that is already falling over still shows its face.
local function portrait(
	name: string,
	parent: Instance,
	id: number,
	box: KnockoutLayout.Box,
	heads: number,
	weaponId: string?
)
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
		if
			item:IsA("LuaSourceContainer")
			or item:IsA("ForceField")
			or item:IsA("Sound")
			or (heads <= FACE_VIEW and BODY[item.Name])
		then
			item:Destroy()
		elseif item:IsA("BasePart") or item:IsA("Decal") then
			(item :: any).LocalTransparencyModifier = 0 -- first person hides your own head, and you can be in the toast
		end
	end
	local head = copy:FindFirstChild("Head") :: BasePart
	local gun = if weaponId then WeaponPicture.model(weaponId) else nil
	if gun and not KnockoutPose.hold(copy, gun, head) then
		gun:Destroy()
	end
	local fieldOfView = 30
	local tall = math.max(head.Size.Y * heads, KnockoutPose.shoulders(copy) * WIDE_VIEW)
	local distance = tall / 2 / math.tan(math.rad(fieldOfView / 2)) * 1.1
	local focus = Vector3.new(0, math.min((head.Size.Y * FACE_VIEW - tall) / 2, 0), 0) -- lower when more than the head shows
	local towards = Vector3.new(if heads <= FACE_VIEW then 0.3 else 0.5, 0.1, -1).Unit * distance
	local function view(body: Model): ViewportFrame
		local frame = Instance.new("ViewportFrame")
		frame.Name = name
		frame.BackgroundTransparency = 1
		local camera = Instance.new("Camera")
		camera.FieldOfView = fieldOfView
		camera.CFrame = head.CFrame * CFrame.lookAt(focus + towards, focus)
		camera.Parent = frame
		frame.CurrentCamera = camera
		body.Parent = frame
		return frame
	end
	local shadow = copy:Clone()
	thicken(shadow, math.max(OUTLINE, 1.1 / math.max(box.size.Y, 1)) * tall) -- 1.1: the room round the body
	local ink = view(shadow)
	ink.ImageColor3 = Colors.Ink
	put(ink, box)
	local body = view(copy)
	body.Name = "Body"
	body.Ambient = Color3.fromRGB(225, 225, 235) -- a little shade on one side, or the flat colours read as paper
	body.LightColor = Color3.fromRGB(150, 150, 140) -- strong: a dark helmet read as a blob on the burst
	body.LightDirection = head.CFrame:VectorToWorldSpace(Vector3.new(-0.7, -0.8, 0.8))
	if heads == BODY_VIEW then
		body.Size = UDim2.fromScale(1, HEM)
		-- The lower frame shows less at the same scale, or the body shrinks and its ink is thin above and thick below.
		local camera = body.CurrentCamera :: Camera
		camera.FieldOfView = 2 * math.deg(math.atan(HEM * math.tan(math.rad(fieldOfView / 2))))
		camera.CFrame *= CFrame.new(0, (1 - HEM) * distance * math.tan(math.rad(fieldOfView / 2)), 0)
	else
		body.Size = UDim2.fromScale(1, 1)
	end
	body.Parent = ink
	ink.Parent = parent
end

local function nameOf(id: number): string
	return Fighters.name(id) or "Player"
end

-- How many in a row, over the burst. It grows by a UIScale: text doesn't follow its label's size.
local function number(frame: Frame, streak: number, box: KnockoutLayout.Box, scale: number)
	local holder = Instance.new("Frame")
	holder.Name = "Number"
	holder.BackgroundTransparency = 1
	holder.Rotation = -6
	local big = math.max(1, box.size.Y / MAX_TEXT) -- a PC's number is larger than text goes: the scale does the rest
	local size = box.size / big
	put(holder, { position = box.position + (box.size - size) / 2, size = size })
	local grown = Instance.new("UIScale")
	grown.Scale = big
	grown.Parent = holder
	for i, thick in RINGS do
		local label = UiKit.number(if i == #RINGS then "Digits" else `Ring{i}`, holder, size.Y)
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromOffset(0, if i == 1 then 0.6 * scale / big else 0) -- the outer ink is its shadow too
		label.Text = tostring(streak)
		label.TextColor3 = if i == #RINGS then Colors.Action elseif i == 1 then Colors.Ink else Colors.Text
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Thickness = thick * scale / big
			stroke.Color = if i == 2 then Colors.Text else Colors.Ink
		end
	end
	holder.Parent = frame
end

-- Changes a streak's number where it stands.
function Knockouts.count(frame: Frame, streak: number)
	for _, label in (frame:FindFirstChild("Number") :: Instance):GetChildren() do
		if label:IsA("TextLabel") then
			label.Text = tostring(streak)
		end
	end
end

local function drawStreak(frame: Frame, show: KnockoutRules.Show, size: Vector2)
	local parts = KnockoutLayout.popUpParts(show.kind, size, show.streak)
	for _, name in { "Points", "Cross", "Speed" } do
		if parts[name] then
			picture(name, frame, Knockouts.Images[name], parts[name])
		end
	end
	picture("Burst", frame, Knockouts.Images.Bonk, parts.Burst)
	for i = #show.who, 1, -1 do -- the newest in front; only a double has them
		if parts[`Face{i}`] then
			portrait(`Face{i}`, frame, show.who[i], parts[`Face{i}`], FACE_VIEW)
		end
	end
	local title, line = KnockoutRules.words(show)
	if line then
		plate("Tag", frame, parts.Tag)
		words("Name", frame, line, parts.Name, Colors.Ink, KnockoutLayout.streakText(parts.Name))
	end
	plate("Slab", frame, parts.Slab)
	words("Words", frame, title, parts.Words, Colors.Action, KnockoutLayout.streakText(parts.Words))
	if parts.Number and show.streak then
		number(frame, show.streak, parts.Number, KnockoutLayout.streakScale(size))
	end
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
	if id and weaponId then
		plate("Slab", frame, parts.GunPlate) -- the character stands in front of it
	end
	local toast = show.toast
	if toast and parts.Face1 then
		local box = parts.Face1
		KnockoutToast.draw(frame, box.position, box.size, parts.GunName ~= nil, function(window, across)
			portrait("Face1", window, toast, { position = Vector2.zero, size = Vector2.one * across }, TOAST_VIEW)
		end)
	elseif id and parts.Face1 then
		portrait(
			"Face1",
			frame,
			id,
			parts.Face1,
			if parts.GunName then BODY_VIEW else FACE_VIEW,
			parts.GunName and weaponId
		)
	elseif parts.Face1 then
		picture("Nobody", frame, Knockouts.Images.Star, parts.Face1)
	end
	local title = KnockoutRules.words(show)
	local name = if id then nameOf(id) elseif weaponId then KnockoutRules.gun(weaponId) else title
	local label = words("Name", frame, name, parts.Name, Colors.Text)
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Thickness = math.max(stroke.Thickness, label.TextSize * STROKE)
	end
	if id or weaponId then
		plate("Tag", frame, parts.Tag).ImageColor3 = Colors.Danger
		words("Words", frame, title, parts.Words, Colors.Ink)
	end
	if id and weaponId then
		if parts.GunName then
			words("GunName", frame, KnockoutRules.gun(weaponId), parts.GunName, Colors.Action)
		end
		local holder = Instance.new("Frame")
		holder.Name = "Gun"
		holder.BackgroundTransparency = 1
		put(holder, parts.Gun)
		holder.Parent = frame
		WeaponPicture.new(weaponId, holder)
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
		if show.streak then
			drawStreak(frame, show, size)
		else
			drawPopUp(frame, show, size)
		end
		parts = KnockoutLayout.popUpParts(show.kind, size, show.streak)
	end
	frame.Rotation = KnockoutLayout.tilt(show.kind, size, show.streak)
	for name, image in TWINKLES do
		if parts[name] then
			picture(name, frame, Knockouts.Images[image], parts[name])
		end
	end
	frame.Parent = parent
	return frame
end

-- Sets a drawn pop-up or card in motion. The result places every piece as it is `t` seconds after the slam, when it
-- leaves at `hold`; the frame itself moves round `centre`. It grows and leaves to the left, away from the crosshair; one
-- that sits right of it gets the screen's width as `right` and does both to the right. `most`: KnockoutLayout.most.
-- `counted`: when a streak's number last went up.
function Knockouts.animate(
	frame: Frame,
	size: Vector2,
	centre: Vector2,
	right: number?,
	most: number?
): (t: number, hold: number, counted: number?) -> ()
	local moves = if frame.Name == "Card" then MOVES.Card else MOVES.PopUp
	local burst = frame:FindFirstChild("Burst") :: ImageLabel
	local unit = burst.Size.Y.Offset
	local pieces: { { object: GuiObject, move: string, late: number, at: Vector2, size: Vector2 } } = {}
	for _, object in frame:GetChildren() do
		local move = moves[object.Name]
		if move and object:IsA("GuiObject") then
			table.insert(pieces, {
				object = object,
				move = move,
				late = if object.Name == "Face2"
					then 0.09
					elseif object.Name == "Star2" or object.Name == "Sparkle2" then 0.06
					else 0,
				at = Vector2.new(object.Position.X.Offset, object.Position.Y.Offset),
				size = Vector2.new(object.Size.X.Offset, object.Size.Y.Offset),
			})
		end
	end
	-- Shares of the frame, as pixels in a UDim2 are whole and slow moves would stutter.
	local function place(object: GuiObject, at: Vector2, objectSize: Vector2, pose: KnockoutMotion.Pose)
		local position, grown = (at + unit * Vector2.new(pose.x, pose.y)) / size, objectSize * pose.scale / size
		object.Position = UDim2.fromScale(position.X, position.Y)
		object.Size = UDim2.fromScale(grown.X, grown.Y)
		object.Rotation = pose.turn
	end
	local streak = frame:FindFirstChild("Number")
	local grown = streak and streak:FindFirstChildOfClass("UIScale")
	local rest = if grown then grown.Scale else 1
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	-- A text limit is in real px, whatever a UIScale does: it has to shrink with the slam, or a word loses its end.
	local limits: { UITextSizeConstraint } = {}
	for _, item in frame:GetDescendants() do
		if item:IsA("UITextSizeConstraint") then
			table.insert(limits, item)
		end
	end
	local toast = frame:FindFirstChild("Toaster") or frame:FindFirstChild("Toast")
	local toasting = if toast then KnockoutToast.animate(toast :: Frame) else nil
	local lean = frame.Rotation
	local side = if right then -1 else 1
	local gone = if right then right + size.X else -size.X -- past the strip beside a phone's camera too

	return function(t: number, hold: number, counted: number?)
		for _, piece in pieces do
			place(piece.object, piece.at, piece.size, KnockoutMotion.piece(piece.move, t - piece.late))
		end
		if grown then
			local pose = if counted
				then KnockoutMotion.piece("Count", t - counted)
				else KnockoutMotion.piece("Number", t)
			grown.Scale = rest * pose.scale
		end
		if toasting then
			toasting(t)
		end
		local whole = KnockoutMotion.whole(t, hold, most)
		local x = centre.X + (gone - centre.X) * whole.away
		frame.Position = UDim2.fromOffset(x + side * unit * whole.x, centre.Y + unit * whole.y)
		frame.Rotation = lean + whole.turn
		scale.Scale = whole.scale
		for _, limit in limits do
			limit.MinTextSize = math.floor(UiStyle.MinText * math.min(whole.scale, 1))
		end
	end
end

local function remove(): boolean
	local old = showing
	showing = nil
	if old == nil then
		return false
	end
	if old.step then
		old.step:Disconnect()
	end
	old.frame:Destroy()
	return true
end

function Knockouts.hide()
	if remove() then
		cover(false)
	end
end

-- Back in the game: the card must not cover it, so it leaves now.
local function leave()
	if showing and showing.step then
		showing.hold = math.min(showing.hold, os.clock() - showing.started)
	else
		Knockouts.hide()
	end
end

local quietAt = 0 -- os.clock() when your last knockout's sounds are over

-- Seconds until then, for a sound that must not play over them.
function Knockouts.quietIn(): number
	return math.max(quietAt - os.clock(), 0)
end

-- The card's sound, and the toaster's as it throws the slice out; or the bell of your own knockout's pop-up, then its
-- streak's sting. The second sound stays away when another pop-up, the card or the menu took its place in between.
function Knockouts.ring(state: KnockoutRules.State, show: KnockoutRules.Show)
	if show.kind == "Card" then
		local seconds = if show.toast then KnockoutRules.TOAST_SOUND_SECONDS else KnockoutRules.CARD_SOUND_SECONDS
		quietAt = math.max(quietAt, os.clock() + seconds) -- your bell may still ring
		Sfx.play("KnockedOut")
		if show.toast then
			local card = showing
			task.delay(KnockoutToast.POP, function()
				if showing == card then
					Sfx.play("Toasted")
				end
			end)
		end
		return
	end
	quietAt = os.clock() + KnockoutRules.BELL_SOUND_SECONDS
	if KnockoutRules.bell(state, os.clock()) then
		Sfx.play("KnockoutConfirm", KnockoutRules.BELL_VOLUME)
	end
	local mine, sting = showing, KnockoutRules.sting(show.streak)
	if sting then
		task.delay(KnockoutRules.STING_DELAY, function()
			if showing == mine then
				Sfx.play(sting)
			end
		end)
	end
end

-- Puts you (`me`) in the toast when the one who knocked you out wears Toasted (#451). `find`: a player by user id.
function Knockouts.dress(show: KnockoutRules.Show, me: number, find: (id: number) -> Instance?)
	local killer = if show.kind == "Card" and show.who[1] then find(show.who[1]) else nil
	if ShopItems.equippedBy(killer, "KnockoutCard") == KnockoutToast.ITEM then
		show.toast = me
	end
end

-- The menu turns the Hud off.
local function behindMenu(): boolean
	local hud = Players.LocalPlayer.PlayerGui:FindFirstChild("Hud")
	return hud ~= nil and hud:IsA("ScreenGui") and not hud.Enabled
end

-- Slams `show` in, over whatever is up. Reduced Motion: it is just there, for as long.
-- One more headshot while their pop-up is up: only its number changes, or it would slam with every shot.
local function slam(screen: ScreenGui, show: KnockoutRules.Show)
	local old = showing
	if old and show.streak and show.kind == "Heads" and old.frame.Name == "Heads" then
		local t = os.clock() - old.started
		if t < old.hold then
			Knockouts.count(old.frame, show.streak)
			old.counted, old.hold = t, t + KnockoutRules.POP_UP_SECONDS
			return
		end
	end
	local safe = screen.AbsoluteSize
	local box = if show.kind == "Card" then KnockoutLayout.card(safe) else KnockoutLayout.popUp(safe)
	local frame = Knockouts.draw(screen, show, box.size)
	remove() -- after the drawing: if that fails, the old one still ends and frees the corner
	local centre = box.position + box.size / 2
	frame.Position = UDim2.fromOffset(centre.X, centre.Y)
	local new: Showing = {
		frame = frame,
		started = os.clock(),
		hold = if show.kind == "Card" then KnockoutRules.CARD_SECONDS else KnockoutRules.POP_UP_SECONDS,
	}
	showing = new
	local right = if centre.X > safe.X / 2 then safe.X else nil
	cover(right ~= nil, show.kind == "Card") -- told once: a "free" between two pop-ups would start the waiting words behind the second
	local most = KnockoutLayout.most(show.kind, box.size, show.streak)
	local move = if GuiService.ReducedMotionEnabled
		then nil
		else Knockouts.animate(frame, box.size, centre, right, most)
	if move then
		move(0, new.hold)
	end
	local out = if move then KnockoutMotion.OUT_SECONDS else 0
	new.step = RunService.PreRender:Connect(function()
		local t = os.clock() - new.started
		if t >= new.hold + out or behindMenu() then
			Knockouts.hide()
		elseif move then
			move(t, new.hold, new.counted)
		end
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
	screen.ClipToDeviceSafeArea = false -- one that leaves runs to the screen's edge, or it is cut off in mid-air
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = 11 -- over the HUD (10), under a PC's pop-up words (12)
	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen
	local pictures = { KnockoutToast.SHEET }
	for _, id in Knockouts.Images do
		table.insert(pictures, id)
	end
	VfxWarm.start(screen.Parent :: Instance, pictures, {}) -- a pop-up is over before a cold picture shows
	-- The guns too: the first card had an empty gun for a third of a second (seen in Studio). As good as unseen.
	for id in WeaponConfig.Weapons do
		local holder = Instance.new("Frame")
		holder.Name = "Warm"
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(2, 2)
		holder.Parent = screen
		WeaponPicture.new(id, holder).ImageTransparency = 0.98
	end
	local state = KnockoutRules.new()
	player.CharacterAdded:Connect(leave)
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		Remotes.DraftOffers.OnClientEvent:Connect(function()
			if showing and showing.frame.Name == "Card" then -- the draft's cards lie over it; your own pop-up stays
				Knockouts.hide()
			end
		end)
		Remotes.HitLanded.OnClientEvent:Connect(function(payload: unknown)
			local show = KnockoutRules.hit(state, payload, player.UserId, os.clock())
			if show and not behindMenu() then
				slam(screen, show)
			end
		end)
		Remotes.Knockout.OnClientEvent:Connect(function(payload: unknown)
			local show = KnockoutRules.knockout(state, payload, player.UserId, os.clock())
			-- Rules first, so a knockout behind the menu still counts for a double.
			if show and not behindMenu() then
				Knockouts.dress(show, player.UserId, function(id)
					return Players:GetPlayerByUserId(id)
				end)
				slam(screen, show)
				Knockouts.ring(state, show)
			end
		end)
	end)
end

return Knockouts
