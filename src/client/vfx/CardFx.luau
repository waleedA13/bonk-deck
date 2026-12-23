--!strict
-- The card play moment (#138): `CardFx.play(cardId, playerId)`. Viewmodel.playCard's hand pulls the card up and holds it
-- (its real face, UiKit.card + CardArt, is a part on the "card" socket), one black and white impact frame lands on
-- TIMES.activate (your own screen only, off with Reduce Motion), then the face burns away or splits while its power
-- crosses to the gun or the arm as particles (CardBurst). With no weapon on screen (the draft) the card shows at the
-- same place without the hand. Another player's card stands over their left hand.
-- Until CardBurst's pictures are uploaded a card plays the older "PlayCard" burn (CardFxTiming, CardFxModel.heldCard).
-- FxController calls it for each pick once its player has respawned; week 2's play-card event can call it directly.
-- Nothing here locks the gun.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Fighters = require(script.Parent.Parent.Fighters)
local CardActiveLook = require(script.Parent.CardActiveLook)
local CardBurst = require(script.Parent.CardBurst)
local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardFxModel = require(script.Parent.CardFxModel)
local Cards = require(ReplicatedStorage.Shared.Cards)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local UiKit = require(script.Parent.Parent.ui.UiKit)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)
local ViewmodelCard = require(script.Parent.Viewmodel.ViewmodelCard)

local CardFx = {}

local CARD_ASPECT = 5 / 7
-- The hand under the card, in screen heights from the aim: the ribbon, burn and streak are placed from it.
local HAND = { -0.44, 0.21 }
local CHARGE_FRAME = 42 -- PlayCard's frame where the charge reaches the gun (its "wrap" and "charge_glint" layers)
local FACE = Vector3.new(0.3, 0.42, 0.01) -- studs: the card in the hand, about 0.4 of the screen's height
-- A phone's health bar lies over the card's place and the thumbstick is under it: there the card is smaller and moved
-- right and down (screen heights), into the gap between them and the crosshair.
local TOUCH_FACE = 0.8
local TOUCH_SHIFT = Vector2.new(0.1, 0.03)
local FACE_PIXELS = Vector2.new(300, 420)
local IMPACT_DEPTH = 3 -- studs: the black behind the gun and the hand
local IMPACT_RAYS = 1.3 -- screen heights across
-- The card's place with no weapon on screen: the viewmodel's own hold (ViewmodelCard.HOLD) at 16:9
local NO_HAND = CFrame.new(-0.41, -0.17, -0.72) * CFrame.Angles(0, 0, math.rad(8))
local FACE_STEP = "CardFxFace"
local WORLD_FACE = 4.5 -- another player's card, this many times yours, so it reads across the map
local WORLD_FACE_UP = Vector3.new(0, 0.9, 0) -- its middle above their hand
local WORLD_FACE_GROWS = 0.12 -- s
local BURN_AT = Vector3.new(-0.02, 0.06, 0) -- the burning card is drawn low in its picture: this lines it up
local CARD_Z = 25 -- the card's face among the effect layers: lower ZIndex behind it, higher in front
local MIN_X = 0.24 -- screen heights from the left edge: a narrow screen keeps the whole card on it

-- The card's parts and their own transparency, faded together.
type Fade = { { target: Instance, property: string, base: number } }

local holder: Frame? = nil
local fade: Fade = {}
local startedAt = 0
local plays = 0 -- counts plays and stops, so a late gun kick knows it is stale
local connection: RBXScriptConnection? = nil
-- The CardBurst cards' faces now up: yours under OWN, another player's under their root part
-- shortcut: cut by clipping, since a CanvasGroup's fade and gradient draw nothing on a SurfaceGui in the world (seen in
-- Studio 2026-12-21); a clipped frame can't turn, so each half is a part of its own.
type Piece = { part: Part, window: Frame, art: Frame, edge: Frame }
type Face = {
	pieces: { Piece }, -- the whole card, or its two halves
	from: number,
	hitsAt: number, -- os.clock() of the impact frame
	hit: boolean, -- the impact frame has been shown
	size: Vector3,
	place: () -> CFrame?,
	leaves: CardBurst.Face,
}
local OWN = "own"
local faces: { [any]: Face } = {}

-- The impact frame: black behind the gun and the hand, which turn into white outlines, and rays round the card.
type Impact = { part: Part, rays: ImageLabel, outline: Highlight }
local impact: Impact? = nil

-- Out of sight behind you, but loaded: a picture that starts loading on its one frame would miss it.
local function hideImpact()
	local camera = Workspace.CurrentCamera
	if impact and camera then
		impact.part.CFrame = camera.CFrame * CFrame.new(0, 0, IMPACT_DEPTH)
		impact.outline.FillTransparency = 1
		impact.outline.OutlineTransparency = 1
	end
end

local function loadImpact(camera: Camera)
	local made = impact
	if made == nil or made.outline.Parent == nil then
		if made then
			made.part:Destroy()
		end
		local part = Instance.new("Part")
		part.Name = "CardImpact"
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Back
		surface.LightInfluence = 0
		surface.CanvasSize = Vector2.new(1280, 720)
		surface.Parent = part
		local black = Instance.new("Frame")
		black.Size = UDim2.fromScale(1, 1)
		black.BorderSizePixel = 0
		black.BackgroundColor3 = Color3.new(0, 0, 0)
		black.Parent = surface
		local rays = Instance.new("ImageLabel")
		rays.AnchorPoint = Vector2.new(0.5, 0.5)
		rays.BackgroundTransparency = 1
		rays.Image = CardBurst.Images.fb_burst
		rays.Parent = black
		local outline = Instance.new("Highlight")
		outline.Name = "CardImpactOutline"
		outline.FillColor = Color3.new(0, 0, 0)
		outline.OutlineColor = Color3.new(1, 1, 1)
		outline.DepthMode = Enum.HighlightDepthMode.Occluded
		outline.Parent = CardActiveLook.gui()
		made = { part = part, rays = rays, outline = outline }
		impact = made
	end
	local loaded = made :: Impact
	loaded.outline.Adornee = camera:FindFirstChildWhichIsA("Model")
	loaded.outline.Enabled = loaded.outline.Adornee ~= nil
	loaded.part.Parent = Workspace
	hideImpact()
end

local function showImpact(camera: Camera, at: Vector3)
	local shown = impact
	if shown == nil then
		return
	end
	-- A little larger than the view at that depth, so the edges never show
	local viewport = camera.ViewportSize
	local height = 2 * IMPACT_DEPTH * math.tan(math.rad(camera.FieldOfView) / 2) * 1.2
	local width = height * viewport.X / viewport.Y
	shown.part.Size = Vector3.new(width, height, 0.01)
	shown.part.CFrame = camera.CFrame * CFrame.new(0, 0, -IMPACT_DEPTH)
	local seen = camera:WorldToViewportPoint(at)
	shown.rays.Position =
		UDim2.fromScale(0.5 + (seen.X / viewport.X - 0.5) / 1.2, 0.5 + (seen.Y / viewport.Y - 0.5) / 1.2)
	local across = IMPACT_RAYS / 1.2
	shown.rays.Size = UDim2.fromScale(across * viewport.Y / viewport.X, across)
	shown.outline.FillTransparency = 0
	shown.outline.OutlineTransparency = 0
end

local function dropFace(key: any)
	local held = faces[key]
	if held then
		for _, piece in held.pieces do
			piece.part:Destroy()
		end
		faces[key] = nil
		if key == OWN and impact then
			impact.part.Parent = nil
			impact.outline.Enabled = false
		end
		if next(faces) == nil then
			RunService:UnbindFromRenderStep(FACE_STEP)
		end
	end
end

local function clear()
	if holder then
		holder:Destroy()
		holder = nil
	end
	if connection then
		connection:Disconnect()
		connection = nil
	end
	dropFace(OWN)
end

-- `compact`: only the picture and the pips, for the older flat card, whose pieces fade one by one.
local function cardFace(cardId: string, parent: Instance, compact: boolean?): Frame
	-- shortcut: always the first copy's line; count copies in CardFxModel if a 3rd copy's half value must show here
	local info = HudModel.cardInfo(cardId, Cards.get(cardId), 1)
	local memeMode = Players.LocalPlayer:GetAttribute("SettingMemeMode") ~= 0
	local frame = UiKit.card("Card", parent, info, { compact = compact, memeMode = memeMode })
	frame.Size = UDim2.fromScale(1, 1)
	local art = frame:FindFirstChild("ArtWindow")
	if art and art:IsA("GuiObject") then
		CardArt.apply(art, cardId)
	end
	return frame
end

local function card(cardId: string)
	-- A plain Frame, not a CanvasGroup: a CanvasGroup redraws the moving card late and clips its outline. Its parts
	-- fade one by one instead.
	local made = Instance.new("Frame")
	made.Name = "PlayedCard"
	made.BackgroundTransparency = 1
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.Visible = false
	made.ZIndex = CARD_Z
	made.Parent = CardActiveLook.gui()
	local frame = cardFace(cardId, made, true)
	local art = frame:FindFirstChild("ArtWindow")
	fade = {}
	local function add(target: Instance, property: string, base: number)
		table.insert(fade, { target = target, property = property, base = base })
	end
	for _, part in frame:GetDescendants() do
		if part:IsA("UIStroke") then
			add(part, "Transparency", part.Transparency)
		elseif part:IsA("ImageLabel") then
			add(part, "ImageTransparency", part.ImageTransparency)
		elseif part:IsA("TextLabel") then
			add(part, "TextTransparency", part.TextTransparency)
		end
		-- The art window's fill is CardArt's (shown until the picture loads), so it is left alone
		if part:IsA("GuiObject") and part ~= art then
			add(part, "BackgroundTransparency", part.BackgroundTransparency)
		end
	end
	add(frame, "BackgroundTransparency", frame.BackgroundTransparency)
	holder = made
end

-- Where the hand under the card is, in screen heights from the aim, on this viewport.
local function handX(viewport: Vector2): number
	local shift = math.max(0, MIN_X - (viewport.X / 2 / viewport.Y - 0.48))
	return HAND[1] + shift
end

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- Where the played card is in your own view: in the hand, or at the same place with no weapon on screen. Nil while the
-- hand has no card up (rising, let go, cut short by a swap or the scope).
local ownRoot: Instance? = nil -- your body in this play: a respawn ends it
local inHand = false -- the play began with a weapon up: put away mid-play, the card goes too
local function cardPlace(): CFrame?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local cf = if inHand then Viewmodel.socketCFrame("card") else camera.CFrame * NO_HAND
	if cf and touch() then
		local depth = -camera.CFrame:PointToObjectSpace(cf.Position).Z
		local shift = TOUCH_SHIFT * 2 * depth * math.tan(math.rad(camera.FieldOfView) / 2)
		cf += camera.CFrame.RightVector * shift.X - camera.CFrame.UpVector * shift.Y
	end
	return cf
end

-- CardBurst's places in your own view.
local function ownPlace(name: string): Vector3?
	if name == "gun_body" then -- the viewmodel's own is the grip, under the hand: the middle of the gun reads better
		local front, back = Viewmodel.socket("gun_muzzle"), Viewmodel.socket("gun_back")
		return if front and back then front:Lerp(back, 0.5) else Viewmodel.socket(name)
	elseif name == "between" then -- low enough that the sweep passes under the aim
		local camera, hand, gun = Workspace.CurrentCamera, ownPlace("card"), ownPlace("gun_body")
		return if camera and hand and gun then hand:Lerp(gun, 0.5) - camera.CFrame.UpVector * 0.2 else nil
	elseif name ~= "card" then
		return Viewmodel.socket(name)
	end
	local cf = cardPlace()
	return if cf then cf * BURN_AT else nil
end

local HALF_DRIFT, HALF_TURN = 0.45, math.rad(22) -- how far each half goes (card widths) and turns
local TEETH = 11
local EDGE_INK = Color3.fromHex("2A1830") -- the drawings' outline

-- The glowing, jagged line the card burns or splits along, in the card's colour.
local function jagged(cardId: string, split: boolean, parent: Instance): Frame
	local recipe = CardBurst.Recipes[cardId]
	local tint = Color3.fromHex(recipe.tint)
	local glow = if recipe.face.glow then Color3.fromHex(recipe.face.glow) else tint:Lerp(Color3.new(1, 1, 1), 0.45)
	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.BackgroundTransparency = 1
	edge.Visible = false
	edge.Parent = parent
	for layer, color in { EDGE_INK, tint, glow } do -- each narrower, all wide enough to join up
		for i = 1, TEETH do
			local tooth = Instance.new("Frame")
			local across = (if split then FACE_PIXELS.Y else FACE_PIXELS.X) / (TEETH - 1)
			local size = across * (if i % 2 == 0 then 0.75 else 1) * (1.8 - layer * 0.3)
			tooth.AnchorPoint = Vector2.new(0.5, 0.5)
			tooth.Rotation = 45
			tooth.BorderSizePixel = 0
			tooth.BackgroundColor3 = color
			tooth.ZIndex = layer
			tooth.Size = UDim2.fromOffset(size, size)
			tooth.Position = if split
				then UDim2.fromOffset(0, (i - 1) * across)
				else UDim2.fromOffset((i - 1) * across, 0)
			tooth.Parent = edge
		end
	end
	return edge
end

local function stepFaces()
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	for key, held in faces do
		local since, leaves = now - held.hitsAt, held.leaves
		local left = (since - leaves.at) / leaves.seconds -- 0 whole, 1 gone
		local cf = held.place()
		local respawned = key == OWN and ownRoot ~= nil and not ownRoot:IsDescendantOf(Workspace)
		if left >= 1 or (cf == nil and key ~= OWN) or respawned then
			dropFace(key)
			continue
		end
		local grow = 1
		if key ~= OWN then -- yours comes up with the hand
			grow = math.clamp((now - held.from) / WORLD_FACE_GROWS, 0.1, 1)
		elseif cf and camera and since >= 0 and not held.hit and not GuiService.ReducedMotionEnabled then
			held.hit = true -- one rendered frame, whatever the frame rate
			showImpact(camera, cf.Position)
		else
			hideImpact()
		end
		local up = (leaves.rise or 0) * held.size.Y * math.clamp(since / (leaves.at + leaves.seconds), 0, 1)
		for i, piece in held.pieces do
			local at = if cf then cf * CFrame.new(0, up, 0) else nil
			piece.edge.Visible = left > 0
			if left > 0 and leaves.ends == "burn" then -- the top edge slides down; the picture stays where it is
				piece.window.Position = UDim2.fromScale(0, left)
				piece.window.Size = UDim2.fromScale(1, 1 - left)
				piece.art.Position = UDim2.fromOffset(0, -left * FACE_PIXELS.Y)
				piece.edge.Position = UDim2.fromScale(0, left)
			elseif left > 0 and at then -- a half drifts off, turning, then shrinks to nothing
				local way = if i == 1 then -1 else 1
				local far = way * HALF_DRIFT * held.size.X * (1 - (1 - left) ^ 2)
				at *= CFrame.new(far, -far * 0.4, 0) * CFrame.Angles(0, 0, -way * HALF_TURN * left)
				grow = math.min(1, 2 - left * 2)
			end
			piece.part.Size = held.size * math.max(grow, 0.05)
			if at then
				piece.part.CFrame = at
			end
			piece.part.Parent = if at then Workspace else nil
		end
	end
end

-- Puts the card's face at `place` (nil: hidden, or gone for another player). The impact frame is `seconds` from now;
-- the face leaves the hand its recipe's own way after it.
local function holdFace(key: any, cardId: string, seconds: number, size: Vector3, place: () -> CFrame?)
	dropFace(key)
	local leaves = CardBurst.Recipes[cardId].face
	local split = leaves.ends == "split"
	local pieces: { Piece } = {}
	for i = 1, if split then 2 else 1 do
		local made = Instance.new("Part")
		made.Name = "PlayedCard"
		made.Size = size
		made.Transparency = 1
		made.Anchored = true
		made.CanCollide = false
		made.CanQuery = false
		made.CanTouch = false
		made.CastShadow = false
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Back -- the "card" socket's -Z points away from you
		surface.CanvasSize = FACE_PIXELS
		surface.LightInfluence = 0
		surface.Parent = made
		local window = Instance.new("Frame") -- shows its part of the card
		window.BackgroundTransparency = 1
		window.ClipsDescendants = true
		window.Size = if split then UDim2.fromScale(0.5, 1) else UDim2.fromScale(1, 1)
		window.Position = UDim2.fromScale((i - 1) / 2, 0)
		window.Parent = surface
		local art = Instance.new("Frame")
		art.BackgroundTransparency = 1
		art.Size = UDim2.fromOffset(FACE_PIXELS.X, FACE_PIXELS.Y)
		art.Position = UDim2.fromOffset(-(i - 1) / 2 * FACE_PIXELS.X, 0)
		art.Parent = window
		cardFace(cardId, art)
		local edge = jagged(cardId, split, surface)
		edge.Position = if split then UDim2.fromScale(0.5, 0) else UDim2.fromScale(0, 0)
		pieces[i] = { part = made, window = window, art = art, edge = edge }
	end
	if next(faces) == nil then
		-- After the viewmodel has moved this frame (it runs at Camera + 4), so the card never lags the hand
		RunService:BindToRenderStep(FACE_STEP, Enum.RenderPriority.Camera.Value + 5, stepFaces)
	end
	local camera = Workspace.CurrentCamera
	if key == OWN and camera and not GuiService.ReducedMotionEnabled then
		loadImpact(camera)
	end
	local now = os.clock()
	faces[key] = {
		pieces = pieces,
		from = now,
		hitsAt = now + seconds,
		hit = false,
		size = size,
		place = place,
		leaves = leaves,
	}
end

-- Another player's card stands over their left hand and always faces you, so its picture reads from any side.
local function worldPlace(root: BasePart): () -> CFrame?
	return function()
		local character, camera = root.Parent, Workspace.CurrentCamera
		if character == nil or camera == nil then
			return nil
		end
		local hand = character:FindFirstChild("LeftHand")
		local at = (if hand and hand:IsA("BasePart") then hand.Position else root.Position) + WORLD_FACE_UP
		return CFrame.lookAt(at, at * 2 - camera.CFrame.Position)
	end
end

local function step()
	local camera = Workspace.CurrentCamera
	local pose = CardFxModel.heldCard(math.floor((os.clock() - startedAt) * CardFxModel.FPS))
	local object = holder
	if pose == nil or object == nil or camera == nil then
		clear()
		return
	end
	local viewport = camera.ViewportSize
	local unit = viewport.Y
	local x = viewport.X / 2 + (pose.x + handX(viewport) - HAND[1]) * unit
	object.Position = UDim2.fromOffset(x, viewport.Y / 2 + pose.y * unit)
	object.Size = UDim2.fromOffset(pose.height * CARD_ASPECT * unit, pose.height * pose.stretch * unit)
	object.Rotation = pose.angle
	for _, f in fade do
		(f.target :: any)[f.property] = f.base + (1 - f.base) * pose.fade
	end
	object.Visible = true
end

-- Plays the card's moment for `playerId` (a Player.UserId, or a bot's id). `character` overrides the player's own (the Studio
-- preview's stand-in), and is always seen from outside.
function CardFx.play(cardId: string, playerId: number, character: Model?)
	local me = Players.LocalPlayer
	local own = playerId == me.UserId and character == nil
	local model = character or Fighters.find(playerId)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	local c = Cards.get(cardId)
	local gunCard = CardFxModel.GUN_CARDS[cardId] == true
	local burst = CardBurst.ready(cardId)
	local activate = ViewmodelCard.TIMES.activate
	if own and burst then -- also with no body (between rounds)
		clear()
		inHand = Viewmodel.isShown()
		ownRoot = root
		activate = Viewmodel.playCard(cardId).activate - (Viewmodel.cardTime() or 0) -- gun and hand moves too
		holdFace(OWN, cardId, activate, if touch() then FACE * TOUCH_FACE else FACE, cardPlace)
	end
	if root and root:IsA("BasePart") then
		-- The last card's look ends as the next card comes up
		CardBurst.cancel(root)
		CardActiveLook.cancel(root, "CardPlay")
		dropFace(root)
		if burst then
			if not own and CardBurst.near(root) then
				holdFace(root, cardId, activate, FACE * WORLD_FACE, worldPlace(root))
			end
			CardBurst.play(cardId, root, own, activate, if own then ownPlace else nil)
		else
			local options: CardActiveLook.Options = {
				key = "CardPlay",
				tint = CardFxModel.tint(if c then c.rarity else "Mid"),
				-- A card that changes you and not the weapon charges the wrist
				alias = if gunCard then nil else { gun_body = "wrist" },
			}
			if own then
				local camera = Workspace.CurrentCamera
				options.sockets =
					{ off_hand = { handX(if camera then camera.ViewportSize else Vector2.new(16, 9)), HAND[2] } }
				options.screen = not GuiService.ReducedMotionEnabled
			end
			CardActiveLook.play("PlayCard", if own then "own" else "world", root, options)
		end
	end
	if own then
		plays += 1
		Sfx.play("CardPlay")
	end
	if own and not burst then
		clear()
		card(cardId)
		startedAt = os.clock()
		connection = RunService.RenderStepped:Connect(step)
		-- A gun card jolts the weapon as its power lands (the viewmodel's own kick, unboosted so the last-shot
		-- glow is left alone; no gun on screen, no kick).
		local played = plays
		if gunCard then
			task.delay(CHARGE_FRAME / CardFxModel.FPS, function()
				if plays == played then
					Viewmodel.shot(false)
				end
			end)
		end
	end
end

-- Ends the card in hand and every player's lasting mark (match end).
function CardFx.stop()
	plays += 1
	clear()
	for key in faces do
		dropFace(key)
	end
	CardActiveLook.cancelAll("CardPlay")
	CardBurst.stop()
end

return CardFx
