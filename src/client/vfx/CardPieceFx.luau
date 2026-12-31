--!strict
-- Draws the cards' solid looks (#138) from ReplicatedStorage.CardModels.PackCards, every piece placed every frame where
-- the pure modules say: the play moments of six cards (CardMomentLook) and what eleven cards leave on a player for the
-- match (CardWearLook), and the burst on your gun as a card goes into it (CardPlayLook). Players and bots go by combatant id (Fighters), so a look outlives the body.
--   * Pieces are used again and never touch the game (no collision, no queries). A missing model is skipped.
--   * Your own view shows only what sits on your gun, your arms and the floor and at the screen's edges; the big pieces
--     are for everyone else.
--   * Culled and thinned by VfxBudget; phones get fewer bits; Reduce Motion stands still.
-- Spec: tests/unit/client/vfx/CardPieceFx.spec.luau
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Fighters = require(script.Parent.Parent.Fighters)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local CardMomentLook = require(script.Parent.CardMomentLook)
local CardPieces = require(script.Parent.CardPieces)
local CardPlayLook = require(script.Parent.CardPlayLook)
local CardWearLook = require(script.Parent.CardWearLook)
local VfxBudget = require(script.Parent.VfxBudget)
local ViewmodelCard = require(script.Parent.Viewmodel.ViewmodelCard)

local CardPieceFx = {}

local STEP = "CardPieceFx"
local DEPTH = 0.5 -- studs in front of the camera for the screen's pieces: nearer than the gun
local BEHIND = 12 -- studs: a body this far behind the camera shows nothing, wings and all
local STANCE = 3 -- a 5-stud figure's HumanoidRootPart above its feet
local MOMENTS_PC, MOMENTS_PHONE = 12, 6 -- at once; the oldest goes first
-- Half the chest Thicc Skin's padding is modelled round; a piece that fits is stretched from it
local CHEST = Vector3.new(0.68, 0.62, 0.48)
-- Half the forearm the sleeves are modelled round, and what a skin's own size is there, measured in the skins' files. Its
-- depth says how thick the arm is; its width does not, as the arm leans that way inside its part.
local ARM = Vector3.new(0.3, 0.31, 0.3)
local ARM_DEEP, ARM_TALL = 0.54, 0.62
-- Elbow to wrist on every skin (0.352), with 5% to spare: a stray triangle makes the new Capy Bara-Ba's part up to 20%
-- deeper than ARM_DEEP (his old one: 4%), his arm is as thick as ever
local ARM_JOINTS = 0.335

type Moment = { cardId: string, from: number, own: boolean, root: BasePart, spot: CFrame, scale: number }
local CONTACT_LEFT, CONTACT_NEAR = 0.35, 1.7 -- the gun's own studs (`contact`)

type Made = { part: BasePart, name: string, offset: CFrame, size: Vector3, color: Color3, used: boolean }
type Hit = { from: number, tint: string, pips: number, onYou: boolean, heard: boolean? }

local worn: { [number]: { [string]: CardWearLook.Worn } } = {}
local moments: { Moment } = {}
local hits: { Hit } = {}
local lastStep = 0
local live: { [string]: Made } = {} -- by the piece's place and id
local spare: { [string]: { Made } } = {}
local folder: Folder? = nil
local tinted: Highlight? = nil -- one, used again: the last body a thrown Curse hit
local running = false

-- The gun up in your hands this frame (nil: none). The viewmodel parents only the shown weapon to the camera.
function CardPieceFx.gun(): Model?
	local camera = Workspace.CurrentCamera
	return if camera then camera:FindFirstChildWhichIsA("Model") else nil
end

-- Where a card goes into your gun: its left side, over the hand that holds the barrel, and out towards you so the gun
-- does not hide the burst, and clear of the crosshair. Nil with no gun up.
function CardPieceFx.contact(): Vector3?
	local gun = CardPieceFx.gun()
	local muzzle = gun and gun:FindFirstChild("Muzzle", true)
	local camera = Workspace.CurrentCamera
	if gun and camera and muzzle and muzzle:IsA("Attachment") then
		local s, pivot = gun:GetScale(), gun:GetPivot()
		local at = pivot.Position:Lerp(muzzle.WorldPosition, 0.6) - pivot.RightVector * CONTACT_LEFT * s
		local seen = camera.CFrame:PointToObjectSpace(at + (camera.CFrame.Position - at).Unit * CONTACT_NEAR * s)
		local view, tan = camera.ViewportSize, math.tan(math.rad(camera.FieldOfView) / 2)
		local x, y = CardPlayLook.clear(seen.X, seen.Y, -seen.Z, tan, view.X / math.max(view.Y, 1), s)
		return camera.CFrame * Vector3.new(x, y, seen.Z)
	end
	return nil
end

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- Where a card for yourself goes: down past the bottom edge, under the hand that held it. Nil with no camera.
local ONTO_Y, ONTO_DEPTH = -0.96, 0.7 -- NDC, and studs in front of the camera
local ONTO_SIZE = 0.2 -- the burst there, of its model: a little bigger than on the gun, as only its top half shows
function CardPieceFx.onto(): Vector3?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local view = camera.ViewportSize
	local x = ViewmodelCard.HOLD.x + (if touch() then ViewmodelCard.TOUCH.x else 0)
	return camera.CFrame
		* ViewmodelCard.toCamera(x, ONTO_Y, ONTO_DEPTH, camera.FieldOfView, view.X / math.max(view.Y, 1))
end

local function model(name: string): (BasePart?, Model?)
	local models = ReplicatedStorage:FindFirstChild("CardModels")
	local pack = models and models:FindFirstChild("PackCards")
	local source = pack and pack:FindFirstChild(name)
	if pack and pack:IsA("Model") and source and source:IsA("BasePart") then
		return source, pack
	end
	return nil, nil
end

local function take(name: string): Made?
	local free = spare[name]
	local before = if free then table.remove(free) else nil
	if before then
		return before
	end
	local source, pack = model(name)
	if source == nil or pack == nil then
		return nil
	end
	local part = source:Clone()
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	local parent = folder
	if parent == nil or parent.Parent == nil then
		local created = Instance.new("Folder")
		created.Name = "CardPieceFx"
		created.Parent = Workspace
		folder = created
		parent = created
	end
	part.Parent = parent
	return {
		part = part,
		name = name,
		offset = pack:GetPivot():ToObjectSpace(source.CFrame),
		size = source.Size,
		color = source.Color,
		used = true,
	}
end

local function putBack(item: Made)
	item.part.Transparency = 1
	spare[item.name] = spare[item.name] or {}
	table.insert(spare[item.name], item)
end

-- One piece on `frame`; `stretch` multiplies its size.
local function place(key: string, piece: CardPieces.Piece, frame: CFrame, stretch: Vector3, fade: number)
	local item: Made? = live[key]
	if item and item.name ~= piece.name then
		live[key] = nil
		putBack(item)
		item = nil
	end
	local shown = item or take(piece.name)
	if shown == nil then
		return
	end
	if item == nil then
		live[key] = shown
		shown.part.Transparency = 0
	end
	shown.used = true
	shown.part.Color = if piece.color then Color3.fromHex(piece.color) else shown.color
	local size = Vector3.new(piece.sx, piece.sy, piece.sz) * stretch
	shown.part.Size = shown.size * size
	shown.part.CFrame = frame
		* CFrame.fromEulerAnglesYXZ(math.rad(piece.pitch), math.rad(piece.yaw), math.rad(piece.roll))
		* (CFrame.new(shown.offset.Position * size) * shown.offset.Rotation)
	shown.part.LocalTransparencyModifier = fade
end

-- A player's feet, facing where they face, and how big they are next to a 5-stud figure.
local function stand(root: BasePart): (CFrame, number)
	local character = root.Parent
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local up = root.Size.Y / 2 + (if humanoid and humanoid.HipHeight > 0 then humanoid.HipHeight else 2)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local feet = root.Position - Vector3.yAxis * up
	return if look.Magnitude > 0.01 then CFrame.lookAlong(feet, look) else CFrame.new(feet), up / STANCE
end

-- Roblox's own body, which every bot wears (BotBody): its arms are square, so what fits round a skin's arm must be this
-- much wider there or the corners come through (the sleeve also with all its air out, 0.92). Only its hands have a grip attachment (ViewmodelArms).
local SQUARE_ARM, SQUARE_SHOULDER = 1.33, 1.27
local SQUARE_TOP = 0.25 -- studs: that much higher is its shoulder's flat top, for what lies on it
local CAPE = 0.72 -- of the way out to a cape's hem: where it hangs behind the middle of the back
local HAND = 0.5 -- half a skin's hand from corner to corner: what holds it is sized from there, on your own small arms too
local function square(arm: BasePart, side: string): boolean
	local hand = arm.Parent and arm.Parent:FindFirstChild(side .. "Hand")
	return hand ~= nil and hand:FindFirstChild(side .. "GripAttachment") ~= nil
end

local function attachment(part: BasePart, name: string): Vector3?
	local found = part:FindFirstChild(name)
	return if found and found:IsA("Attachment") then found.Position else nil
end

-- The middle of a forearm, +Y to the wrist, and half its size. Its joint is not in its middle on every skin.
-- `eye`: its +Z is turned to there, for your own arms.
local function forearm(part: BasePart, side: string, eye: Vector3?): (CFrame, Vector3)
	local wrist, elbow = attachment(part, side .. "WristRigAttachment"), attachment(part, side .. "ElbowRigAttachment")
	local along = if wrist and elbow and wrist ~= elbow then wrist - elbow else nil
	local thick = part.Size.Z / ARM_DEEP
	if square(part, side) then
		thick *= SQUARE_ARM
	elseif along then
		thick = math.min(thick, along.Magnitude / ARM_JOINTS)
	end
	local half = Vector3.new(ARM.X * thick, ARM.Y / ARM_TALL * part.Size.Y, ARM.Z * thick)
	local up = part.CFrame:VectorToWorldSpace(if along then along.Unit else -Vector3.yAxis)
	local right = up:Cross(if eye then eye - part.Position else part.CFrame.LookVector)
	if right.Magnitude < 1e-3 then
		right = part.CFrame.RightVector -- seen straight along the arm
	end
	return CFrame.fromMatrix(part.Position, right.Unit, up), half
end

-- A place on a body that CardWearLook names, half its size, and how much wider than on a skin its pieces are (nil: 1).
-- Skins differ, so the chest is measured between the rig's own joints: a cape makes the torso's mesh far too big.
local function bodyPlace(character: Model, name: string, eye: Vector3?): (CFrame?, Vector3, number?)
	local side, lower = string.match(name, "^(%a+)Shoulder$"), string.match(name, "^(%a+)Forearm$")
	local part = character:FindFirstChild(
		if name == "Chest" or name == "Torso"
			then "UpperTorso"
			elseif side then side .. "UpperArm"
			elseif lower then lower .. "LowerArm"
			else name
	)
	if not (part and part:IsA("BasePart")) then
		return nil, Vector3.zero
	elseif lower then
		return forearm(part, lower, eye)
	elseif string.match(name, "Hand$") then
		return part.CFrame, part.Size / 2, part.Size.Magnitude / 2 / HAND
	elseif side then
		local joint = attachment(part, name .. "RigAttachment") or Vector3.yAxis * part.Size.Y / 2
		-- 0.3 is what CardWearLook puts the pad out from the joint: on the square arm that is its middle too
		return part.CFrame * CFrame.new(math.clamp(joint.X, -0.3, 0.3), joint.Y, joint.Z),
			Vector3.zero,
			if square(part, side) then SQUARE_SHOULDER else 1
	elseif name == "Chest" or name == "Torso" then
		local waist, neck = attachment(part, "WaistRigAttachment"), attachment(part, "NeckRigAttachment")
		local shoulder = attachment(part, "RightShoulderRigAttachment")
		if waist and neck and shoulder then
			local half = Vector3.new(
				1.22 * math.abs(shoulder.X),
				1.15 * (neck.Y - waist.Y) / 2,
				math.clamp(part.Size.Z / 2, 0.45, 0.95)
			)
			if name == "Torso" then
				-- The joints are in the middle of the body, and a cape hangs out from its back to the part's
				local deep = part.Size.Z / 2
				local back = 2 * waist.Z + deep
				back += CAPE * (deep - back)
				local middle = (waist + neck) / 2 * Vector3.new(1, 1, 0) + Vector3.zAxis * (back - deep) / 2
				return part.CFrame * CFrame.new(middle), Vector3.new(half.X, half.Y, (back + deep) / 2)
			end
			return part.CFrame * CFrame.new((waist + neck) / 2), half
		end
	end
	return part.CFrame, part.Size / 2
end

-- A body's places this frame: a vest has 13 pieces on one chest
type Places = { [string]: { base: CFrame?, half: Vector3, wide: number } }

local function drawWorn(
	key: string,
	piece: CardWearLook.Piece,
	character: Model,
	feet: CFrame,
	scale: number,
	fade: number,
	places: Places,
	eye: Vector3?
)
	local found = places[piece.at]
	if found == nil then
		local base, half, wide = bodyPlace(character, piece.at, eye)
		found = { base = base, half = half, wide = wide or 1 }
		places[piece.at] = found
	end
	local base, half = found.base, found.half
	if base == nil then
		return
	end
	local at = base * Vector3.new(piece.ax * half.X, piece.ay * half.Y, piece.az * half.Z)
	local turn = if piece.level then feet.Rotation else base.Rotation
	local size = if piece.fit
		then half / (if piece.at == "Chest" then CHEST else ARM)
		else Vector3.one * scale * found.wide
	if math.abs(piece.yaw) > 45 then -- a bubble on the chest: its X is the chest's depth
		size = Vector3.new(size.Z, size.Y, size.X)
	end
	local up = if piece.level and found.wide == SQUARE_SHOULDER then SQUARE_TOP else 0
	place(key, piece, turn * CFrame.new(Vector3.new(piece.x, piece.y + up, piece.z) * scale) + at, size, fade)
end

-- `faded`: how far the player's own body is hidden; a spectator's camera sits inside the one it watches.
local function draw(key: string, piece: CardPieces.Piece, base: CFrame, scale: number, camera: Camera, faded: number)
	local offset = Vector3.new(piece.x, piece.y, piece.z)
	if piece.at == "gun" then
		local gun = CardPieceFx.gun()
		if gun then
			local s = gun:GetScale()
			local mesh = gun:FindFirstChildWhichIsA("BasePart", true)
			local fade = if mesh then mesh.LocalTransparencyModifier else 0
			place(key, piece, gun:GetPivot() * CFrame.new(offset * s), Vector3.one * s, fade)
		end
	elseif piece.at == "hit" then
		local gun, contact = CardPieceFx.gun(), CardPieceFx.contact()
		if gun and contact then
			local s = gun:GetScale()
			-- Its -Z points away from you; a turned piece's X is the screen's right
			local seen = camera.CFrame.Rotation + contact
			place(key, piece, seen * CFrame.new(offset * s), Vector3.one * s, 0)
		end
	elseif piece.at == "screen" then
		local view = camera.ViewportSize
		local tall = 2 * DEPTH * math.tan(math.rad(camera.FieldOfView) / 2)
		local at = camera.CFrame
			* CFrame.new((piece.x - 0.5) * tall * view.X / math.max(view.Y, 1), (0.5 - piece.y) * tall, -DEPTH)
		place(key, piece, at, Vector3.one * tall, 0)
	else
		local at = base * CFrame.new(offset * scale)
		if piece.face then
			local eye = camera.CFrame.Position
			at = CFrame.lookAt(at.Position, at.Position * 2 - eye)
			if piece.near then
				local far = (at.Position - eye).Magnitude
				at *= CFrame.new(0, 0, math.min(piece.near * scale, 0.6 * far))
				scale *= math.min(1, (at.Position - eye).Magnitude / 10) -- up close it stays as big as from 10 studs
			end
		end
		place(key, piece, at, Vector3.one * scale, faded)
	end
end

local function drawLooks(now: number, camera: Camera, calm: boolean, phone: boolean)
	local dt = math.clamp(now - lastStep, 0, 0.1)
	local gun = CardPieceFx.gun()
	local weapon = if gun then string.gsub(gun.Name, "^Viewmodel_", "") else nil
	local found = if gun then gun:FindFirstChild("Arms") else nil
	local arms = if found and found:IsA("Model") then found else nil
	local armsPart = if arms then arms:FindFirstChildWhichIsA("BasePart") else nil
	local armsFade = if armsPart then armsPart.LocalTransparencyModifier else 0
	lastStep = now
	local bots = Fighters.bots() -- once a frame, not once a wearer
	local eye, small = camera.CFrame, camera.ViewportSize.Y < HudModel.PHONE_HEIGHT
	for id, held in worn do
		local player = Players:GetPlayerByUserId(id)
		local character = if player then player.Character else bots[id]
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character == nil or not (root and root:IsA("BasePart")) then
			continue -- between two bodies
		end
		local feet, scale = stand(root)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local flat = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		local pace = math.clamp((flat / math.max(if humanoid then humanoid.WalkSpeed else 16, 1) - 0.4) / 0.5, 0, 1)
		local away = root.Position - eye.Position
		local distance = away.Magnitude
		local behind = distance > BEHIND and away:Dot(eye.LookVector) < 0
		local places: Places = {}
		local newest = CardWearLook.newest(held, now)
		for cardId, look in held do
			if look.again and now >= look.again then
				look.from, look.again = look.again, nil
			end
			local shield = if cardId == "BubbleWrapArmor" then (player or character):GetAttribute("Shield") else nil
			-- a bot has no Player: its number is on its model (BotBody)
			if typeof(shield) == "number" and CardWearLook.shield(look, shield, now) and look.own then
				Sfx.play("BubblePop")
			end
			if cardId == "PaperPlateArmor" and humanoid then
				CardWearLook.plates(look, humanoid.Health, now)
			elseif cardId == "HotSpring" then
				CardWearLook.soak(look, root.Position, if humanoid then humanoid.Health else 0, now, dt)
			end
			look.run = math.clamp(pace, look.run - dt / 0.12, look.run + dt / 0.1)
			local plays, detail = VfxBudget.decide(distance, look.own, 1)
			if not plays or (behind and not look.own) or cardId ~= newest then
				continue
			end
			local pieces = CardWearLook.pieces(cardId, {
				t = now - look.from,
				did = now - look.did,
				beat = look.beat,
				run = look.run,
				clock = now,
				own = look.own,
				calm = calm,
				phone = phone or detail < 1,
				small = small,
				gun = weapon,
				left = look.left,
				by = look.by,
				bath = look.bath,
			})
			for _, piece in pieces do
				local key = `{id}{cardId}{piece.id}`
				if piece.at == "body" or piece.at == "screen" then
					draw(key, piece :: any, feet, scale, camera, if look.own then 0 else root.LocalTransparencyModifier)
				elseif look.own and piece.at ~= "gun" then
					if arms then
						drawWorn(key, piece, arms, feet, scale, armsFade, places, eye.Position)
					end
				elseif look.own then
					draw(key, piece :: any, feet, scale, camera, 0)
				else
					drawWorn(key, piece, character, feet, scale, root.LocalTransparencyModifier, places)
				end
			end
		end
	end
end

-- Colours the whole body a thrown Curse hits, `there` 0 to 1. `body` nil: nobody.
local function colourBody(body: Instance?, color: string, there: number)
	local highlight = tinted
	if body and folder and (highlight == nil or highlight.Parent == nil) then
		local made = Instance.new("Highlight")
		made.Name = "CurseHit"
		made.DepthMode = Enum.HighlightDepthMode.Occluded
		made.OutlineTransparency = 1
		made.Parent = folder
		tinted = made
		highlight = made
	end
	if highlight then
		highlight.Enabled = body ~= nil
		if body then
			highlight.Adornee = body
			highlight.FillColor = Color3.fromHex(color)
			highlight.FillTransparency = 1 - there
		end
	end
end

local function drawMoments(now: number, camera: Camera, calm: boolean, phone: boolean)
	local last: { [BasePart]: number } = {} -- when the newest one on each body began: it ends those before it
	for _, moment in moments do
		if moment.from <= now then
			last[moment.root] = math.max(last[moment.root] or 0, moment.from)
		end
	end
	local view = camera.ViewportSize
	local aspect = view.X / math.max(view.Y, 1)
	local struck: Instance?, color, there = nil, "", 0
	for i = #moments, 1, -1 do
		local moment = moments[i]
		local t = now - moment.from
		if t < 0 or CardMomentLook.WORN[moment.cardId] then
			moment.spot, moment.scale = stand(moment.root)
		end
		if t < 0 then
			continue
		end
		local state = { own = moment.own, calm = calm, phone = phone, aspect = aspect }
		local body = moment.root.Parent
		local humanoid = body and body:FindFirstChildOfClass("Humanoid")
		-- Knocked out while the card was in the air
		local out = humanoid ~= nil and humanoid.Health <= 0 and CardMomentLook.ON_TARGET[moment.cardId]
		local over = out or moment.from < last[moment.root]
		local pieces = if body and not over then CardMomentLook.pieces(moment.cardId, t, state) else nil
		if pieces == nil then
			table.remove(moments, i)
			continue
		end
		local away = (camera.CFrame.Position - moment.spot.Position).Magnitude
		if VfxBudget.decide(away, moment.own, 1) then
			local faded = if moment.own then 0 else moment.root.LocalTransparencyModifier
			for _, piece in pieces do
				draw(`{moment.from}{moment.cardId}{piece.id}`, piece, moment.spot, moment.scale, camera, faded)
			end
			local hex, much = CardMomentLook.tint(moment.cardId, t, calm, away)
			-- shortcut: one Highlight, so of two bodies hit in the same tenth of a second one takes the colour; both still
			-- get their splash
			if much > there and not moment.own and faded < 1 then
				struck, color, there = body, hex, much
			end
		end
	end
	colourBody(struck, color, there)
end

local function drawHits(now: number, camera: Camera, calm: boolean)
	local onto = CardPieceFx.onto()
	for i = #hits, 1, -1 do
		local hit = hits[i]
		if now >= hit.from and not hit.heard then
			hit.heard = true
			Sfx.play(if hit.onYou then "CardSlap" else "CardSlam")
		end
		local pieces = CardPlayLook.burst(now - hit.from, hit.tint, hit.pips, calm)
		if #pieces == 0 and now > hit.from then
			table.remove(hits, i)
		end
		for _, piece in pieces do
			local key = `{hit.from}{piece.id}`
			if hit.onYou and onto then
				local offset = Vector3.new(piece.x, piece.y, piece.z) * ONTO_SIZE
				place(key, piece, (camera.CFrame.Rotation + onto) * CFrame.new(offset), Vector3.one * ONTO_SIZE, 0)
			elseif not hit.onYou then
				draw(key, piece, CFrame.identity, 1, camera, 0)
			end
		end
	end
end

-- Draws everything as it is at `now` (os.clock time).
function CardPieceFx.step(now: number)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	for _, item in live do
		item.used = false
	end
	local calm, phone = GuiService.ReducedMotionEnabled, touch()
	drawLooks(now, camera, calm, phone)
	drawMoments(now, camera, calm, phone)
	drawHits(now, camera, calm)
	for key, item in live do
		if not item.used then
			live[key] = nil
			putBack(item)
		end
	end
end

local function run()
	if not running then
		running = true
		-- After CardFx's face (Camera + 5), which calls the hit off when a swap or the scope takes the card away
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 6, function()
			CardPieceFx.step(os.clock())
			if next(worn) == nil and #moments == 0 and #hits == 0 and next(live) == nil then
				running = false
				RunService:UnbindFromRenderStep(STEP)
			end
		end)
	end
end

-- Whether this card has a solid play moment and its models are here.
function CardPieceFx.hasMoment(cardId: string): boolean
	local first = CardMomentLook.FIRST[cardId]
	return first ~= nil and model(first) ~= nil
end

-- A held card gives its power in `delay` seconds: its solid moment, on the player with this root (a Curse's: on the one
-- it hits).
function CardPieceFx.moment(cardId: string, root: BasePart, own: boolean, delay: number)
	if not CardPieceFx.hasMoment(cardId) then
		return
	end
	while #moments >= (if touch() then MOMENTS_PHONE else MOMENTS_PC) do
		table.remove(moments, 1)
	end
	local spot, scale = stand(root)
	table.insert(
		moments,
		{ cardId = cardId, from = os.clock() + delay, own = own, root = root, spot = spot, scale = scale }
	)
	run()
end

-- A card goes into your gun in `delay` seconds, or onto you (`onYou`): the burst there. `pips` is its rarity, 1 to 5.
function CardPieceFx.hit(tint: string, pips: number, delay: number, onYou: boolean?)
	local dim = Color3.fromHex(tint):Lerp(Color3.new(), CardPlayLook.GLOWS):ToHex()
	table.insert(hits, { from = os.clock() + delay, tint = dim, pips = pips, onYou = onYou == true })
	run()
end

-- The card that was to break at `breaksAt` (os.clock time) was taken away first: no burst. One that broke before keeps its.
function CardPieceFx.miss(breaksAt: number)
	for i = #hits, 1, -1 do
		if hits[i].from > breaksAt then
			table.remove(hits, i)
		end
	end
end

-- Whether this card leaves a solid look on its player and its models are here.
function CardPieceFx.hasWorn(cardId: string): boolean
	local name = CardWearLook.CARDS[cardId]
	return name ~= nil and model(name) ~= nil
end

-- A card lands on player or bot `id` in `delay` seconds and stays on them, through every respawn, until `clearWorn`.
-- Only the last one's look shows, so a card without one belongs here too. `over`: it shows over those that land later.
function CardPieceFx.wear(id: number, cardId: string, own: boolean, delay: number, over: boolean?)
	local curse = CardWearLook.CURSES[cardId]
	if curse == nil or model(curse) then
		local held = worn[id] or {}
		worn[id] = held
		local look = held[cardId]
		if look then
			local lands = os.clock() + delay
			if curse == nil then
				-- The next landing and the last: a copy that got no turn (CardFx.keep) is known before those in line
				local last = math.max(lands, look.from, look.again or 0)
				if look.from > os.clock() then
					look.from = math.min(look.from, lands)
				end
				look.again = if last > look.from then last else nil
			elseif look.from > os.clock() then
				look.from = lands -- not on yet
			else
				look.again = lands -- another copy: the look stays on, and lands again then
			end
		else
			held[cardId] = { from = os.clock() + delay, again = nil, did = -math.huge, run = 0, own = own, over = over }
		end
		run()
	end
end

-- The card whose look shows on `id` now.
function CardPieceFx.newest(id: number): string?
	local held = worn[id]
	return if held then CardWearLook.newest(held, os.clock()) else nil
end

function CardPieceFx.wearing(id: number, cardId: string): boolean
	return worn[id] ~= nil and worn[id][cardId] ~= nil
end

-- Whether the card of a look on `id` has yet to hit them.
function CardPieceFx.waiting(id: number, cardId: string): boolean
	local look = worn[id] and worn[id][cardId]
	return look ~= nil and look.from > os.clock()
end

-- A Curse on `id` is over: its look comes off.
function CardPieceFx.unwear(id: number, cardId: string)
	local held = worn[id]
	if held then
		held[cardId] = nil
		if next(held) == nil then
			worn[id] = nil -- so nothing runs each frame for nobody
		end
	end
end

-- How many uses a look has left; one less and it moves, as when a card does its work.
function CardPieceFx.setLeft(id: number, cardId: string, left: number)
	local look = worn[id] and worn[id][cardId]
	if look and look.left ~= left then
		if look.left then
			look.did = os.clock()
		end
		look.left = left
	end
end

-- The card just did its work: a hit, a jump, a shot, a wound. `now`: os.clock() unless a test says otherwise.
function CardPieceFx.worked(id: number, cardId: string, now: number?)
	local look = worn[id] and worn[id][cardId]
	if look then
		local at = now or os.clock()
		look.beat, look.did = at - look.did, at
	end
end

-- Takes every look off player `id` (they left), or off everyone (the match is over), with what was about to land.
function CardPieceFx.clearWorn(id: number?)
	if id then
		worn[id] = nil
	else
		table.clear(worn)
		table.clear(moments)
	end
end

function CardPieceFx.stop()
	table.clear(worn)
	table.clear(moments)
	table.clear(hits)
	table.clear(live)
	table.clear(spare)
	tinted = nil
	if folder then
		folder:Destroy()
		folder = nil
	end
	if running then
		running = false
		RunService:UnbindFromRenderStep(STEP)
	end
end

return CardPieceFx
