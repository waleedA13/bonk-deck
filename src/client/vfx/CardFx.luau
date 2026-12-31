--!strict
-- The card play moment (#138): `CardFx.play(cardId, playerId)`. Viewmodel.playCard's hand pulls the card up and holds it
-- (its real face, UiKit.card + CardArt, or the draft's green card for a Curse, is a part on the "card" socket): a glint
-- runs over it and its picture stands off it, then its edges charge up in the card's colour and it breaks into chunks (CardPlayLook) that go
--   * into the gun, with a burst there, and the gun kicks (CardGunFx). Eight cards leave a look on it for the match
--     (CardGunFx, CardPieceFx.wear);
--   * onto yourself, for the ones that stay on your body (ViewmodelCard.ON_BODY): slapped on below the screen, then your
--     arm comes up with it, and both arms wear it for the match. The gun does nothing;
--   * or out in front of you, for Banana Drop, which throws something.
-- The Curses stay whole: the hand throws the card itself, spinning (ViewmodelCard.LETS_GO), and it hits the body its
-- Curse is on: the one the server names for a card from the hand (#109), or the draft's Leader if it can reach them
-- (CurseFx.inReach). With that body out of sight it flies off, and nothing is hit.
-- In six cards one solid thing does what the card does (CardPieceFx.moment).
-- A card with no look of its own yet, or whose models are not in ReplicatedStorage.CardModels, only breaks. With no
-- weapon on screen the card shows at the same place without the hand. Another player's stands over their left hand and
-- goes into them.
-- FxController calls it for each pick once its player has respawned, and for each card played from the hand. Nothing here
-- locks the gun. Only your own card is heard.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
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
local CardPlayLook = require(script.Parent.CardPlayLook)
local CurseFx = require(script.Parent.CurseFx)
local Cards = require(ReplicatedStorage.Shared.Cards)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local DraftArt = require(script.Parent.Parent.ui.Draft.DraftArt)
local DraftModel = require(script.Parent.Parent.ui.Draft.DraftModel)
local DraftScreen = require(script.Parent.Parent.ui.Draft.DraftScreen)
local UiKit = require(script.Parent.Parent.ui.UiKit)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local VfxBudget = require(script.Parent.VfxBudget)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)
local ViewmodelCard = require(script.Parent.Viewmodel.ViewmodelCard)

local CardFx = {}

local FACE = Vector3.new(0.3, 0.42, 0.01) -- studs: the card in the hand, about 0.4 of the screen's height
-- A phone's health bar and thumbstick are close to the card's place: there the card is smaller, and the hand that holds
-- it moves into the gap between them and the crosshair (ViewmodelCard.TOUCH).
local TOUCH_FACE = 0.8
local FACE_PIXELS = Vector2.new(300, 420)
-- The card's place with no weapon on screen: where the hand holds it (ViewmodelCard.HOLD) at 16:9, and a phone's
local NO_HAND = CFrame.new(-0.44, -0.09, -0.74) * CFrame.Angles(0, 0, math.rad(8))
local NO_HAND_TOUCH = CFrame.new(0.03, -0.07, 0) * NO_HAND
local FACE_STEP = "CardFxFace"
local WORLD_FACE = 4.5 -- another player's card, this many times yours, so it reads across the map
local WORLD_FACE_UP = Vector3.new(0, 0.9, 0) -- its middle above their hand
local WORLD_FACE_GROWS = 0.12 -- s
local AHEAD = CFrame.new(-0.1, -0.5, -1.2) -- where a card that throws something goes, from your camera
local THICK = 0.02 -- studs: the card is a slab, with ink edges until they charge up
local GROWS = 0.07 -- parts of the card its edges stand out when it breaks
local PICTURE_OFF = 0.035 -- studs its picture stands off it, and that much bigger it is
local PICTURE_SIZE = 1.14
local GHOSTS_PC, GHOSTS_PHONE = 2, 1 -- after-images behind a card swung fast
local GHOST_GAP = 0.022 -- s from one to the next
local GHOST_FROM = 0.05 -- studs a card has moved in that time before they show
local STREAK = 0.015 -- s of its way a chunk's streak covers
local UNDRAWN = 3 -- frames until a card's picture is surely drawn: before that its body would show as a black card
local WAITS = 0.03 -- studs behind the card that its after-images and chunks wait: their pictures take a frame or two to draw

local LOOMS = 8 -- studs: another player's thrown card looks no bigger than it does from here, however close it comes
local STREAK_PART = 0.28 -- of its flight a thrown card's streak covers
local THROWN_GLOW = 0.5 -- a thrown card stays whole: its edges burn in its colour, not white-hot like one that breaks
local FADES = 0.2 -- of its flight a card that hits nobody, or you, shrinks away in

local plays = 0 -- counts plays and stops, so a late sound knows it is stale
-- The cards' faces now up: yours under OWN, another player's under their root part
type Chunk = { part: Part, streak: Part, beam: Beam, size: Vector3, offset: Vector3, spin: Vector3 }
-- A thrown card in the air
type Flight = { to: () -> Vector3, whole: boolean, streak: Part, beam: Beam }
type Face = {
	part: Part, -- see-through: the card's face is on its near side
	slab: Part, -- the card's body behind it, whose edges charge up
	picture: Part?, -- yours only: the drawing, standing off the card
	window: GuiObject?, -- the drawing's place on the card, which changes once the card's frame has loaded
	glint: UIGradient,
	art: Frame,
	ghosts: { Part },
	was: { { at: number, cframe: CFrame } }, -- where it has just been, in `space`
	chunks: { Chunk },
	tint: Color3,
	from: number,
	breaksAt: number, -- os.clock()
	broke: CFrame?, -- where it broke, in `space`
	size: Vector3,
	place: () -> CFrame?,
	target: () -> Vector3?, -- where its chunks go
	own: boolean, -- yours
	throw: ((from: CFrame) -> (() -> Vector3, boolean))?, -- a thrown card's: where it flies, and whether it keeps its size to the end
	flight: Flight?,
	space: () -> CFrame, -- what its way is measured in: your camera, so running does not leave it behind
}
local OWN = "own"
local faces: { [any]: Face } = {} -- a broken one goes by itself, so the next card can take its place

local function dropFace(key: any)
	local held = faces[key]
	if held then
		faces[key] = nil
		if key == OWN then -- not broken yet (a broken one has another key), so it never gets to the gun
			CardPieceFx.miss(held.breaksAt)
			CardGunFx.miss(Players.LocalPlayer.UserId, held.breaksAt)
		end
		held.part:Destroy()
		held.slab:Destroy()
		if held.picture then
			held.picture:Destroy()
		end
		for _, ghost in held.ghosts do
			ghost:Destroy()
		end
		for _, chunk in held.chunks do
			chunk.part:Destroy()
			chunk.streak:Destroy()
		end
		if held.flight then
			held.flight.streak:Destroy()
		end
		if next(faces) == nil then
			RunService:UnbindFromRenderStep(FACE_STEP)
		end
	end
end

local function isCurse(cardId: string): boolean
	local card = Cards.get(cardId)
	return card ~= nil and card.type == "Curse"
end

-- Draws the card's face in `parent`. Returns its rarity and its colour. A Curse is the green card of the draft and the
-- hand, so you see it is the one you threw.
function CardFx.face(cardId: string, parent: Instance): (UiStyle.Rarity, Color3)
	if isCurse(cardId) then
		local drawn = DraftModel.cardInfo(cardId, {})
		DraftScreen.card(parent, cardId, drawn, true)
		return UiStyle.rarity(drawn.tier), UiStyle.Colors.Curse
	end
	-- shortcut: always the first copy's line; count copies in CardFxModel if a 3rd copy's half value must show here
	local info = HudModel.cardInfo(cardId, Cards.get(cardId), 1)
	local memeMode = Players.LocalPlayer:GetAttribute("SettingMemeMode") ~= 0
	local frame = UiKit.card("Card", parent, info, { memeMode = memeMode })
	frame.Size = UDim2.fromScale(1, 1)
	local art = frame:FindFirstChild("ArtWindow")
	if art and art:IsA("GuiObject") then
		CardArt.apply(art, cardId)
	end
	local rarity = UiStyle.rarity(info.tier)
	local hex = CardGunLook.TINT[cardId]
	return rarity, if hex then Color3.fromHex(hex) else rarity.color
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
	if not inHand then
		return camera.CFrame * (if touch() then NO_HAND_TOUCH else NO_HAND)
	end
	local cf = Viewmodel.socketCFrame("card")
	-- The smaller card slides down in the fingers, so its bottom edge stays in them
	return if cf and touch() then cf * CFrame.new(0, (TOUCH_FACE - 1) / 2 * FACE.Y, 0) else cf
end

local INK = Color3.fromHex(CardPlayLook.INK)
local WHITE = Color3.new(1, 1, 1)

local function block(name: string, color: Color3, material: Enum.Material): Part
	local made = Instance.new("Part")
	made.Name = name
	made.Anchored = true
	made.CanCollide, made.CanQuery, made.CanTouch, made.CastShadow = false, false, false, false
	made.Color = color
	made.Material = material
	return made
end

local function screenOn(part: Part, size: Vector2): SurfaceGui
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Back -- the "card" socket's -Z points away from you
	surface.CanvasSize = size
	surface.LightInfluence = 0
	surface.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	surface.Parent = part
	return surface
end

-- A streak in the card's colour, hot at its head and running out to nothing: a see-through part that holds it, so it can
-- outlast its chunk.
local function streakIn(tint: Color3): (Part, Beam)
	local holder = block("CardStreak", tint, Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.05
	local beam = Instance.new("Beam")
	beam.Color = ColorSequence.new(tint, tint:Lerp(WHITE, 0.15))
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.4, 0.55),
		NumberSequenceKeypoint.new(1, 0.45),
	})
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = 0
	local tail, head = Instance.new("Attachment"), Instance.new("Attachment")
	tail.Parent, head.Parent = holder, holder
	beam.Attachment0, beam.Attachment1 = tail, head
	beam.Parent = holder
	return holder, beam
end

-- Cuts the card into its chunks: each a thick block in the card's colour with its own part of the face on it. On a phone
-- other players' are plain: after a draft five of their cards can break at once, and each face is a whole card of UI.
local function cutUp(held: Face, faced: boolean)
	local cuts: { CardPlayLook.Cut } = if touch() then CardPlayLook.CUTS.phone else CardPlayLook.CUTS.pc
	for i, cut in cuts do
		local pixels = Vector2.new(cut.w * FACE_PIXELS.X, cut.h * FACE_PIXELS.Y)
		local part = block("CardChunk", held.tint:Lerp(WHITE, 0.3), Enum.Material.SmoothPlastic) -- or an orange is red in shade
		if faced then
			local window = Instance.new("Frame")
			window.BackgroundTransparency = 1
			window.ClipsDescendants = true
			window.Size = UDim2.fromScale(1, 1)
			window.Parent = screenOn(part, pixels)
			local art = held.art:Clone()
			art.Position = UDim2.fromOffset(-cut.x * FACE_PIXELS.X, -cut.y * FACE_PIXELS.Y)
			art.Parent = window
		end
		local streak, beam = streakIn(held.tint)
		held.chunks[i] = {
			part = part,
			streak = streak,
			beam = beam,
			size = Vector3.new(cut.w * held.size.X, cut.h * held.size.Y, 0.12 * held.size.X),
			offset = Vector3.new(cut.x + cut.w / 2 - 0.5, 0.5 - cut.y - cut.h / 2, 0) * held.size,
			spin = Vector3.new(1, if i % 3 == 0 then 0.6 else -0.4, if i % 2 == 0 then 0.8 else -0.8).Unit,
		}
	end
end

-- The broken card's chunks on their way. False once the last one is in.
local function stepChunks(held: Face, broke: CFrame, now: number): boolean
	local target, space = held.target(), held.space()
	if target == nil then
		return false
	end
	local calm = GuiService.ReducedMotionEnabled
	local from, to, big = broke.Position, space:PointToObjectSpace(target), held.size.X / FACE.X
	local flying = false
	for i, chunk in held.chunks do
		local own = broke:VectorToWorldSpace(chunk.offset)
		local function at(s: number): CardPlayLook.Flight?
			return CardPlayLook.flight(i, s, from.X, from.Y, from.Z, to.X, to.Y, to.Z, own.X, own.Y, calm)
		end
		local s = now - held.breaksAt
		local spot, last = at(s), at(math.max(0, s - STREAK))
		chunk.part.Parent = if spot then Workspace else nil
		chunk.streak.Parent = if last and s > 0 and not calm then Workspace else nil
		if spot then
			flying = true
			chunk.part.Size = chunk.size * spot.size
			chunk.part.CFrame = space
				* CFrame.new(spot.x, spot.y, spot.z)
				* broke.Rotation
				* CFrame.fromAxisAngle(chunk.spin, math.rad(spot.turn))
		end
		if last then -- a streak in the card's colour from where it was to where it is, until it is all in
			flying = true
			local tail = Vector3.new(last.x, last.y, last.z)
			local head = if spot then Vector3.new(spot.x, spot.y, spot.z) else to
			chunk.streak.CFrame = space * CFrame.new(head)
			local start = chunk.beam.Attachment0 :: Attachment
			start.WorldPosition = space * tail
			chunk.beam.Width1 = 0.09 * big * last.size
		end
	end
	return flying
end

-- After-images where a fast card has just been, behind it: they never cover its face.
local function stepGhosts(held: Face, at: CFrame, now: number)
	local space, was = held.space(), held.was
	local waits = space * at * CFrame.new(0, 0, -WAITS)
	table.insert(was, 1, { at = now, cframe = at })
	for i, ghost in held.ghosts do
		local before: CFrame? = nil
		for _, spot in was do
			if now - spot.at >= i * GHOST_GAP then
				before = spot.cframe
				break
			end
		end
		local shown = before ~= nil and (before.Position - at.Position).Magnitude > GHOST_FROM * i
		local times = 0.9 -- small enough to be hidden while it waits
		ghost.CFrame = waits
		if before and shown then
			times = CardPlayLook.behind(-before.Position.Z, -at.Position.Z)
			ghost.CFrame = space * (before.Rotation + before.Position * times)
		end
		ghost.Size = held.size * Vector3.new(times, times, 0.1)
		ghost.Parent = Workspace
	end
	while #was > 12 do
		table.remove(was)
	end
end

-- Draws the whole card at `cf`, its edges charged by `glow`.
local function drawCard(held: Face, cf: CFrame, size: Vector3, glow: number)
	held.part.Size = size
	held.slab.Size =
		Vector3.new(size.X * (0.96 + GROWS * glow), size.Y * (0.97 + GROWS * glow), THICK * size.X / FACE.X)
	held.slab.Material = if glow > 0.2 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	held.slab.Color = INK:Lerp(held.tint:Lerp(Color3.new(), CardPlayLook.GLOWS), math.min(1, glow * 5))
		:Lerp(WHITE, math.max(0, glow - 0.5))
	held.part.CFrame = cf
	held.slab.CFrame = cf * CFrame.new(0, 0, -held.slab.Size.Z / 2 - 0.004)
end

-- A thrown card on its way, spinning, with one streak behind it. False once it is there.
local function stepFlight(held: Face, flight: Flight, let: CFrame, now: number): boolean
	local u, camera = (now - held.breaksAt) / CardPlayLook.FLIGHT, Workspace.CurrentCamera
	if u >= 1 or camera == nil then
		return false
	end
	local calm = GuiService.ReducedMotionEnabled
	local start, to, eye = held.space() * let, flight.to(), camera.CFrame.Position
	local near, far = (start.Position - eye).Magnitude, (to - eye).Magnitude
	local grows = if held.own then FACE.X * WORLD_FACE / held.size.X else 1 -- yours ends as big as another player's
	local spot = CardPlayLook.thrown(u, near, far, grows, calm)
	local since = math.max(0, u - STREAK_PART)
	local before = CardPlayLook.thrown(since, near, far, grows, calm)
	local function along(share: number, part: number): Vector3
		return if held.own
			then CardPlayLook.way(eye, start.Position, to, share, part)
			else start.Position:Lerp(to, part)
	end
	local at = along(u, spot.part)
	local size = held.size * spot.size
	if not flight.whole then
		size *= math.clamp((1 - u) / FADES, 0.05, 1)
	end
	if not held.own then
		size *= 1 - u + u * math.min(1, (at - eye).Magnitude / LOOMS) -- as big as in their hand when it leaves it
	end
	local turn = CFrame.Angles(math.rad(spot.tip), 0, 0) * CFrame.Angles(0, 0, math.rad(spot.turn))
	drawCard(held, CFrame.new(at) * start.Rotation * turn, size, if calm then 0 else THROWN_GLOW)
	flight.streak.CFrame = CFrame.new(at);
	(flight.beam.Attachment0 :: Attachment).WorldPosition = along(since, before.part)
	flight.beam.Width1 = 0.3 * size.X
	flight.streak.Parent = if calm then nil else Workspace
	return true
end

local function stepFaces()
	local now, calm = os.clock(), GuiService.ReducedMotionEnabled
	for key, held in table.clone(faces) do
		local broke, flight = held.broke, held.flight
		if broke then
			local flying = if flight then stepFlight(held, flight, broke, now) else stepChunks(held, broke, now)
			if not flying then
				dropFace(key)
			end
			continue
		end
		local cf = held.place()
		local respawned = key == OWN and ownRoot ~= nil and not ownRoot:IsDescendantOf(Workspace)
		local left = held.breaksAt - now
		if cf == nil and key == OWN and left <= 0 and held.was[1] then
			cf = held.space() * held.was[1].cframe -- a slow frame jumped past the break: it breaks where it last was
		end
		if respawned or (cf == nil and (key ~= OWN or left <= 0)) then
			dropFace(key)
			continue
		end
		local charge = CardPlayLook.charge(left)
		if charge > 0 and #held.chunks == 0 and held.throw == nil then
			cutUp(held, key == OWN or not touch()) -- ahead of the break, which must not wait for it
		end
		if cf and left <= 0 then
			held.broke = held.space():ToObjectSpace(cf)
			faces[key] = nil
			faces[held] = held
			if held.picture then
				held.picture.Parent = nil
			end
			for _, ghost in held.ghosts do
				ghost.Parent = nil
			end
			if held.throw then
				local to, whole = held.throw(cf)
				local streak, beam = streakIn(held.tint)
				held.flight = { to = to, whole = whole, streak = streak, beam = beam }
				held.part.Parent, held.slab.Parent = Workspace, Workspace
				stepFlight(held, held.flight :: Flight, held.broke :: CFrame, now)
			else
				held.part.Parent, held.slab.Parent = nil, nil
				stepChunks(held, held.broke :: CFrame, now)
			end
			continue
		end
		local glow = if calm then 0 else charge * (if held.throw then THROWN_GLOW else 1)
		-- Yours comes up with the hand
		local grow = if key == OWN then 1 else math.clamp((now - held.from) / WORLD_FACE_GROWS, 0.1, 1)
		local size = held.size * grow
		local glint = if calm then nil else CardPlayLook.glint(now - held.from)
		held.glint.Offset = Vector2.new(if glint then glint else -2, 0)
		if cf then
			drawCard(held, cf, size, glow)
			local picture, window = held.picture, held.window
			if picture and window then
				local w, h = window.Size.X.Scale, window.Size.Y.Scale
				local surface = picture:FindFirstChildOfClass("SurfaceGui") :: SurfaceGui
				surface.CanvasSize = Vector2.new(w * FACE_PIXELS.X, h * FACE_PIXELS.Y)
				picture.Size = Vector3.new(w * size.X, h * size.Y, 0.001) * PICTURE_SIZE
				picture.CFrame = cf
					* CFrame.new(0, (0.5 - window.Position.Y.Scale - h / 2) * size.Y, PICTURE_OFF * size.X / FACE.X)
			end
			stepGhosts(held, held.space():ToObjectSpace(cf), now)
			held.slab.Transparency = if #held.was > UNDRAWN then 0 else 1
			for _, chunk in held.chunks do
				chunk.part.Size = chunk.size * Vector3.new(0.9, 0.9, 0.1)
				chunk.part.CFrame = cf * CFrame.new(chunk.offset * 0.9 - Vector3.zAxis * WAITS * size.X / FACE.X)
				chunk.part.Parent = Workspace
			end
		end
		for _, part in { held.part, held.slab, held.picture :: any } do
			part.Parent = if cf then Workspace else nil
		end
		if cf == nil then -- let go or put away: nothing of it stays in the air
			for _, ghost in held.ghosts do
				ghost.Parent = nil
			end
			for _, chunk in held.chunks do
				chunk.part.Parent = nil
			end
			table.clear(held.was)
		end
	end
end

-- Puts the card's face at `place` (nil: hidden, or gone for another player). At `breaksAt` (os.clock time) it breaks,
-- and its chunks go to `target`; with `throw` it is let go whole instead. Returns the card's rarity.
local function holdFace(
	key: any,
	cardId: string,
	breaksAt: number,
	size: Vector3,
	place: () -> CFrame?,
	target: () -> Vector3?,
	throw: ((from: CFrame) -> (() -> Vector3, boolean))?
): UiStyle.Rarity
	dropFace(key)
	local made = block("PlayedCard", INK, Enum.Material.SmoothPlastic)
	made.Transparency = 1
	local surface = screenOn(made, FACE_PIXELS)
	local art = Instance.new("Frame")
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromOffset(FACE_PIXELS.X, FACE_PIXELS.Y)
	art.Parent = surface
	local rarity, tint = CardFx.face(cardId, art)

	local shine = Instance.new("Frame")
	shine.Size = UDim2.fromScale(1, 1)
	shine.BorderSizePixel = 0
	shine.ZIndex = 50
	shine.Parent = surface
	local glint = Instance.new("UIGradient")
	glint.Rotation = 20
	glint.Offset = Vector2.new(-2, 0)
	glint.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.47, 0.35),
		NumberSequenceKeypoint.new(0.55, 0.35),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	glint.Parent = shine

	local own = key == OWN
	local picture: Part? = nil
	local found = art:FindFirstChild("ArtWindow", true)
	local window = if found and found:IsA("GuiObject") then found else nil
	local drawing = window and window:FindFirstChild("Art")
	if own and drawing and drawing:IsA("ImageLabel") and drawing.Image ~= "" then
		-- shortcut: the flat drawing under it stays, hidden by the bigger one; only its shadow side shows from the edge
		local off = block("CardPicture", INK, Enum.Material.SmoothPlastic)
		off.Transparency = 1
		local copy = drawing:Clone()
		copy.Parent = screenOn(off, FACE_PIXELS)
		picture = off
	end
	local ghosts = {}
	if own and not GuiService.ReducedMotionEnabled then
		for i = 1, if touch() then GHOSTS_PHONE else GHOSTS_PC do
			local ghost = block("CardGhost", tint, Enum.Material.SmoothPlastic)
			ghost.Transparency = 1
			local back = screenOn(ghost, FACE_PIXELS)
			back.Brightness = 2
			local shade = Instance.new("ImageLabel") -- its frame alone, in its colour: a whole card would read as another one
			shade.BackgroundTransparency = 1
			shade.Size = UDim2.fromScale(1, 1)
			if isCurse(cardId) then
				DraftArt.set(shade, "frame")
			else
				shade.Image = UiKit.CARD_PICTURES[rarity.tier] or ""
			end
			shade.ImageColor3 = tint
			shade.ImageTransparency = 0.74 + 0.08 * i -- faint: the real card is the one to look at
			shade.Parent = back
			ghosts[i] = ghost
		end
	end
	if next(faces) == nil then
		-- After the viewmodel has moved this frame (it runs at Camera + 4), so the card never lags the hand
		RunService:BindToRenderStep(FACE_STEP, Enum.RenderPriority.Camera.Value + 5, stepFaces)
	end
	faces[key] = {
		part = made,
		slab = block("CardSlab", INK, Enum.Material.SmoothPlastic),
		picture = picture,
		window = window,
		glint = glint,
		art = art,
		ghosts = ghosts,
		was = {},
		chunks = {},
		tint = tint,
		from = os.clock(),
		breaksAt = breaksAt,
		broke = nil,
		size = size,
		place = place,
		target = target,
		own = own,
		throw = throw,
		flight = nil,
		space = function()
			local camera = Workspace.CurrentCamera
			return if own and camera then camera.CFrame else CFrame.identity
		end,
	}
	return rarity
end

-- Your own card goes into your gun, or out in front of you when it throws something or no gun is up.
local function ahead(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera then (camera.CFrame * AHEAD).Position else nil
end

local function intoGun(): Vector3?
	return CardPieceFx.contact() or ahead()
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

-- The hand of the player with this root lets a Curse go at `from`: it flies to the body the Curse is on, if it can reach
-- it (and you can see that, in your own view), and hits it. If not it flies off, and you only hear it go. `target`: who
-- the server says it hit, with a card from the hand (#109), so nothing is in its way.
function CardFx.letGo(
	cardId: string,
	own: boolean,
	root: BasePart?,
	from: CFrame,
	at: number,
	target: number?
): (() -> Vector3, boolean)
	local camera = Workspace.CurrentCamera
	local body = if target
		then CurseFx.body(target)
		else CurseFx.inReach(cardId, from.Position, if root then root.Parent :: Model else nil)
	if own and body and camera then
		local _, seen = camera:WorldToViewportPoint(body.Position)
		body = if seen then body else nil
	end
	local wait = if body then math.max(at + CardPlayLook.FLIGHT - os.clock(), 0) else 0
	local name, played = CardFxModel.SOUNDS.play[cardId], plays
	if own and name then
		task.delay(wait, function()
			if plays == played then
				Sfx.play(name)
			end
		end)
	end
	if body then
		CurseFx.land(cardId, body, wait)
		local me = Players.LocalPlayer
		return function()
			return body.Position
		end, me == nil or body.Parent ~= me.Character -- at its full size it would seem to miss you and fall through the floor
	end
	if own and camera then
		local off = CardPlayLook.past(camera.CFrame:PointToObjectSpace(from.Position))
		return function()
			return (Workspace.CurrentCamera or camera).CFrame * off -- turning mid-throw never sweeps it over the crosshair
		end,
			false
	end
	local off = if root then root.CFrame * CardPlayLook.past(-Vector3.zAxis) else from.Position
	return function()
		return off
	end, false
end

-- Plays the card for `playerId` (a Player.UserId, or a bot's id). `target`: who a Curse from the hand hit.
function CardFx.play(cardId: string, playerId: number, target: number?)
	local own = playerId == Players.LocalPlayer.UserId
	local model = Fighters.find(playerId)
	local found = model and model:FindFirstChild("HumanoidRootPart")
	local root = if found and found:IsA("BasePart") then found else nil
	local activate = ViewmodelCard.TIMES.activate
	local began = os.clock() -- the hand's clock: building the card takes time, and nothing may run late against the hand
	local function left(at: number): number
		return began + at - os.clock()
	end
	if own then
		plays += 1
		Sfx.play("CardPlay")
		inHand = Viewmodel.isShown()
		ownRoot = root
		activate = Viewmodel.playCard(cardId).activate - (Viewmodel.cardTime() or 0) -- gun and hand moves too
	end
	-- A card breaks just before it hits the gun or you, or as a thing comes out of it. A thrown one stays whole.
	local onGun, onYou = ViewmodelCard.slams(cardId), ViewmodelCard.ON_BODY[cardId] == true
	local lets = ViewmodelCard.LETS_GO[cardId]
	local hits = activate
		+ (
			if onGun
				then ViewmodelCard.SLAM.hit
				elseif onYou then ViewmodelCard.ONTO.slap
				else CardPlayLook.BREAK + (lets or 0)
		)
	local breaks, zero = hits - CardPlayLook.BREAK, hits - CardGunLook.CONTACT -- `zero`: the gun look's clock
	local throw = if lets
		then function(from: CFrame)
			return CardFx.letGo(cardId, own, root, from, began + breaks, target)
		end
		else nil
	if own then
		local size = if touch() then FACE * TOUCH_FACE else FACE
		local goal = if onGun then intoGun elseif onYou then CardPieceFx.onto else ahead
		local rarity = holdFace(OWN, cardId, began + breaks, size, cardPlace, goal, throw)
		if onGun or onYou then
			local tint = CardGunLook.TINT[cardId] or rarity.color:ToHex()
			CardPieceFx.hit(tint, rarity.pips, left(hits), onYou)
			if onGun and CardGunFx.hits(cardId) then
				-- shortcut: your own gun only, as no weapon shows on other bodies (#158); give theirs here once one does
				CardGunFx.play(cardId, playerId, true, left(zero), CardPieceFx.gun, tint)
			end
		end
	elseif root then
		local camera = Workspace.CurrentCamera
		local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else nil
		if VfxBudget.decide(distance, false, 1) then
			holdFace(root, cardId, began + breaks, FACE * WORLD_FACE, worldPlace(root), function()
				return if root.Parent then root.Position else nil
			end, throw)
		end
	end
	-- When what the card leaves or throws is first seen
	local shows = if onGun
		then zero + CardGunLook.REVEAL
		elseif onYou then activate + ViewmodelCard.ONTO.grows
		else activate
	if not isCurse(cardId) then
		CardPieceFx.wear(playerId, cardId, own, left(shows)) -- the look of their last card goes, also for one without
	end
	if throw then
		return -- the rest comes as the hand lets go
	end
	if root and not CardGunFx.ready(cardId) then
		CardPieceFx.moment(cardId, root, own, left(shows))
	end
	local name = CardFxModel.SOUNDS.play[cardId]
	if own and name then
		local played = plays
		task.delay(left(shows), function()
			if plays == played then
				Sfx.play(name)
			end
		end)
	end
end

-- Gives `playerId` the card's lasting look with no play, in `delay` seconds: they were knocked out before its turn came.
function CardFx.keep(cardId: string, playerId: number, delay: number?)
	if isCurse(cardId) then
		return
	end
	local own = playerId == Players.LocalPlayer.UserId
	if own and CardGunFx.ready(cardId) and not ViewmodelCard.ON_BODY[cardId] then
		CardGunFx.play(cardId, playerId, true, -CardGunLook.DONE, CardPieceFx.gun)
	end
	CardPieceFx.wear(playerId, cardId, own, delay or 0)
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
	CardPieceFx.miss(0) -- one already broken still had its burst to come
	CardGunFx.stop()
	CardPieceFx.clearWorn()
end

return CardFx
