--!strict
-- The card play moment (#138): `CardFx.play(cardId, playerId)`. Viewmodel.playCard's hand pulls the card up and holds it
-- (its real face, UiKit.card + CardArt, is a part on the "card" socket), then the face burns away as its power goes
--   * into the gun, which flashes and stays changed for the match (CardGunFx, CardPieceFx.wear): nine cards;
--   * or into one solid thing that comes out of it and does what the card does (CardPieceFx.moment): six cards.
-- A card with no look of its own yet, or whose models are not in ReplicatedStorage.CardModels, just burns away. With no
-- weapon on screen the card shows at the same place without the hand. Another player's stands over their left hand.
-- FxController calls it for each pick once its player has respawned; a play-card event can call it directly. Nothing
-- here locks the gun. Only your own card is heard.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Fighters = require(script.Parent.Parent.Fighters)
local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardFxModel = require(script.Parent.CardFxModel)
local CardGunFx = require(script.Parent.CardGunFx)
local CardGunLook = require(script.Parent.CardGunLook)
local CardPieceFx = require(script.Parent.CardPieceFx)
local Cards = require(ReplicatedStorage.Shared.Cards)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local UiKit = require(script.Parent.Parent.ui.UiKit)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local VfxBudget = require(script.Parent.VfxBudget)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)
local ViewmodelCard = require(script.Parent.Viewmodel.ViewmodelCard)

local CardFx = {}

local FACE = Vector3.new(0.3, 0.42, 0.01) -- studs: the card in the hand, about 0.4 of the screen's height
-- A phone's health bar lies over the card's place and the thumbstick is under it: there the card is smaller and moved
-- right and down (screen heights), into the gap between them and the crosshair.
local TOUCH_FACE = 0.8
local TOUCH_SHIFT = Vector2.new(0.1, 0.03)
local FACE_PIXELS = Vector2.new(300, 420)
-- The card's place with no weapon on screen: the viewmodel's own hold (ViewmodelCard.HOLD) at 16:9
local NO_HAND = CFrame.new(-0.41, -0.17, -0.72) * CFrame.Angles(0, 0, math.rad(8))
local FACE_STEP = "CardFxFace"
local WORLD_FACE = 4.5 -- another player's card, this many times yours, so it reads across the map
local WORLD_FACE_UP = Vector3.new(0, 0.9, 0) -- its middle above their hand
local WORLD_FACE_GROWS = 0.12 -- s
local BURN = 0.16 -- s the card takes to burn away; its power lands as the last of it goes

local plays = 0 -- counts plays and stops, so a late sound knows it is stale
-- The cards' faces now up: yours under OWN, another player's under their root part
-- shortcut: cut by clipping, since a CanvasGroup's fade and gradient draw nothing on a SurfaceGui in the world (seen in
-- Studio 2026-12-21).
type Face = {
	part: Part,
	window: Frame, -- shows what is left of the card
	art: Frame,
	edge: Frame, -- the glowing line it burns away along
	from: number,
	burnsAt: number, -- os.clock()
	size: Vector3,
	place: () -> CFrame?,
}
local OWN = "own"
local faces: { [any]: Face } = {}

local function dropFace(key: any)
	local held = faces[key]
	if held then
		held.part:Destroy()
		faces[key] = nil
		if next(faces) == nil then
			RunService:UnbindFromRenderStep(FACE_STEP)
		end
	end
end

-- Draws the card's face in `parent`. Returns its rarity's colour.
local function cardFace(cardId: string, parent: Instance): Color3
	-- shortcut: always the first copy's line; count copies in CardFxModel if a 3rd copy's half value must show here
	local info = HudModel.cardInfo(cardId, Cards.get(cardId), 1)
	local memeMode = Players.LocalPlayer:GetAttribute("SettingMemeMode") ~= 0
	local frame = UiKit.card("Card", parent, info, { memeMode = memeMode })
	frame.Size = UDim2.fromScale(1, 1)
	local art = frame:FindFirstChild("ArtWindow")
	if art and art:IsA("GuiObject") then
		CardArt.apply(art, cardId)
	end
	return UiStyle.rarity(info.tier).color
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

local TEETH = 11
local EDGE_INK = Color3.fromHex("2A1830") -- the drawings' outline

-- The glowing, jagged line the card burns away along.
local function jagged(tint: Color3, parent: Instance): Frame
	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.BackgroundTransparency = 1
	edge.Visible = false
	edge.Parent = parent
	for layer, color in { EDGE_INK, tint, tint:Lerp(Color3.new(1, 1, 1), 0.45) } do -- each narrower, all wide enough to join up
		for i = 1, TEETH do
			local tooth = Instance.new("Frame")
			local across = FACE_PIXELS.X / (TEETH - 1)
			local size = across * (if i % 2 == 0 then 0.75 else 1) * (1.8 - layer * 0.3)
			tooth.AnchorPoint = Vector2.new(0.5, 0.5)
			tooth.Rotation = 45
			tooth.BorderSizePixel = 0
			tooth.BackgroundColor3 = color
			tooth.ZIndex = layer
			tooth.Size = UDim2.fromOffset(size, size)
			tooth.Position = UDim2.fromOffset((i - 1) * across, 0)
			tooth.Parent = edge
		end
	end
	return edge
end

local function stepFaces()
	local now = os.clock()
	for key, held in faces do
		local left = (now - held.burnsAt) / BURN -- 0 whole, 1 gone
		local cf = held.place()
		local respawned = key == OWN and ownRoot ~= nil and not ownRoot:IsDescendantOf(Workspace)
		if left >= 1 or (cf == nil and key ~= OWN) or respawned then
			dropFace(key)
			continue
		end
		if left > 0 then -- the top edge slides down; the picture stays where it is
			held.window.Position = UDim2.fromScale(0, left)
			held.window.Size = UDim2.fromScale(1, 1 - left)
			held.art.Position = UDim2.fromOffset(0, -left * FACE_PIXELS.Y)
			held.edge.Position = UDim2.fromScale(0, left)
			held.edge.Visible = true
		end
		-- Yours comes up with the hand
		local grow = if key == OWN then 1 else math.clamp((now - held.from) / WORLD_FACE_GROWS, 0.1, 1)
		held.part.Size = held.size * grow
		if cf then
			held.part.CFrame = cf
		end
		held.part.Parent = if cf then Workspace else nil
	end
end

-- Puts the card's face at `place` (nil: hidden, or gone for another player). It burns away `seconds` from now.
local function holdFace(key: any, cardId: string, seconds: number, size: Vector3, place: () -> CFrame?)
	dropFace(key)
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
	local window = Instance.new("Frame")
	window.BackgroundTransparency = 1
	window.ClipsDescendants = true
	window.Size = UDim2.fromScale(1, 1)
	window.Parent = surface
	local art = Instance.new("Frame")
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromOffset(FACE_PIXELS.X, FACE_PIXELS.Y)
	art.Parent = window
	local rarity, own = cardFace(cardId, art), CardGunLook.TINT[cardId]
	if next(faces) == nil then
		-- After the viewmodel has moved this frame (it runs at Camera + 4), so the card never lags the hand
		RunService:BindToRenderStep(FACE_STEP, Enum.RenderPriority.Camera.Value + 5, stepFaces)
	end
	local now = os.clock()
	faces[key] = {
		part = made,
		window = window,
		art = art,
		edge = jagged(if own then Color3.fromHex(own) else rarity, surface),
		from = now,
		burnsAt = now + seconds,
		size = size,
		place = place,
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

-- Plays the card for `playerId` (a Player.UserId, or a bot's id).
function CardFx.play(cardId: string, playerId: number)
	local own = playerId == Players.LocalPlayer.UserId
	local model = Fighters.find(playerId)
	local found = model and model:FindFirstChild("HumanoidRootPart")
	local root = if found and found:IsA("BasePart") then found else nil
	local activate = ViewmodelCard.TIMES.activate
	if own then
		plays += 1
		Sfx.play("CardPlay")
		inHand = Viewmodel.isShown()
		ownRoot = root
		activate = Viewmodel.playCard(cardId).activate - (Viewmodel.cardTime() or 0) -- gun and hand moves too
	end
	-- A gun card is gone as its power hits the gun; the others burn as their moment comes out of them
	local hits = activate + (CardGunLook.HITS[cardId] or BURN)
	if own then
		holdFace(OWN, cardId, hits - BURN, if touch() then FACE * TOUCH_FACE else FACE, cardPlace)
	elseif root then
		local camera = Workspace.CurrentCamera
		local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else nil
		if VfxBudget.decide(distance, false, 1) then
			holdFace(root, cardId, hits - BURN, FACE * WORLD_FACE, worldPlace(root))
		end
	end
	local zero = hits - CardGunLook.CONTACT -- the gun look's clock
	-- When what the card leaves or throws is first seen
	local shows = if CardGunLook.HITS[cardId] then zero + CardGunLook.REVEAL else activate
	if CardGunFx.ready(cardId) then
		if own then
			-- shortcut: your own gun only, as no weapon shows on other bodies (#158); give theirs here once one does
			CardGunFx.play(cardId, playerId, true, zero, CardPieceFx.gun)
		end
		CardPieceFx.wear(playerId, cardId, own, shows)
	elseif root then
		CardPieceFx.moment(cardId, root, own, shows)
	end
	local name = CardFxModel.SOUNDS.play[cardId]
	if own and name then
		local played = plays
		task.delay(shows, function()
			if plays == played then
				Sfx.play(name)
			end
		end)
	end
end

-- Gives `playerId` the card's lasting look with no play: they were knocked out before its turn came.
function CardFx.keep(cardId: string, playerId: number)
	if CardGunFx.ready(cardId) then
		local own = playerId == Players.LocalPlayer.UserId
		if own then
			CardGunFx.play(cardId, playerId, true, -CardGunLook.DONE, CardPieceFx.gun)
		end
		CardPieceFx.wear(playerId, cardId, own, 0)
	end
end

-- Loads the cards' models and pictures ahead of the first play: a moment is over in 0.7 s.
function CardFx.preload()
	local wanted: { any } = { ReplicatedStorage:FindFirstChild("CardModels") }
	for _, image in CardGunFx.Images do
		if image ~= "" then
			table.insert(wanted, image)
		end
	end
	pcall(ContentProvider.PreloadAsync, ContentProvider, wanted) -- what fails to load now loads as it is shown
end

-- Player `playerId` left the match: their cards' looks go too.
function CardFx.forget(playerId: number)
	CardGunFx.cancel(playerId)
	CardPieceFx.clearWorn(playerId)
end

-- Ends the card in hand and every player's lasting looks (match end).
function CardFx.stop()
	plays += 1
	for key in faces do
		dropFace(key)
	end
	CardGunFx.stop()
	CardPieceFx.clearWorn()
end

return CardFx
