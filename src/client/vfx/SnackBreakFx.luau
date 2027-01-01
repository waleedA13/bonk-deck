--!strict
-- Snack Break (#207) while it heals. Somebody else: a biscuit comes up beside their free arm, gets a bite and a heart
-- pops out, a new one every second. You, or whoever you look out of: one flash of green round the screen. Then, only
-- on your own screen, the biscuit at the bottom edge, bitten on the very frame your health comes.
--   * Looks only: the server's `Healing` (a player's own, a bot's on its model) says when, and only for holders of the
--     card: another card heals too. All of it is gone in the frame it stops, and behind a wall: it never tells where
--     somebody hides.
--   * No models yet, or they can't load: nothing shows, the card works the same.
--   * CardActiveFx says who holds it. Nothing runs while nobody does.
-- SnackBreakLook holds the times and places. The models: tools/art/cards/snack_break.py
-- Spec: tests/unit/client/vfx/SnackBreakFx.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)
local Fighters = require(script.Parent.Parent.Fighters)
local Spectate = require(script.Parent.Parent.Camera.Spectate)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CardBarModel = require(script.Parent.Parent.ui.CardBar.CardBarModel)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local WeaponBarModel = require(script.Parent.Parent.ui.WeaponBarModel)
local CardFxModel = require(script.Parent.CardFxModel)
local MeshArt = require(script.Parent.MeshArt)
local ScreenEdge = require(script.Parent.ScreenEdge)
local SnackBreakLook = require(script.Parent.SnackBreakLook)

local SnackBreakFx = {}

SnackBreakFx.FOLDER = "SnackBreakFx"
-- Our own models, one wide each, owned by the group (third_party/LICENSES.md).
SnackBreakFx.Art = {
	Biscuit = { mesh = "rbxassetid://81580481896115", picture = "" },
	Bitten = { mesh = "rbxassetid://103419955444499", picture = "" },
	Heart = { mesh = "rbxassetid://115473779096664", picture = "" },
	Glint = { mesh = "rbxassetid://113254291516952", picture = "" },
	Crumb = { mesh = "rbxassetid://101221292282447", picture = "" },
} :: { [string]: MeshArt.Art }

local CARD = "SnackBreak"
-- Of a mesh, from the point both biscuits share: without it the biscuit jumps when it is bitten
local MIDDLE: { [string]: Vector3 } = {
	Bitten = Vector3.new(0.001, -0.117, 0.005),
	Heart = Vector3.new(0, -0.031, 0),
}
local CRUMBS: { [string]: Color3 } = {
	CrumbPink = Color3.fromRGB(255, 98, 180),
	CrumbGold = Color3.fromRGB(237, 165, 80),
	CrumbCream = Color3.fromRGB(255, 227, 166),
}
local STEP, APART = 1.5, 0.25 -- health in one of the server's steps; seconds two of them are apart at least
local BESIDE, GROWS = Vector3.new(-1.42, 0, -1.05), 0.45 -- studs from the root; further out as it grows with the distance
local CHEST = 1.3 -- studs, the chest that fits
local TILT = CFrame.Angles(math.rad(-10), math.rad(14), 0) -- shows how thick it is
local FAR = 24 -- studs: no crumbs from here on
local STILL: { SnackBreakLook.Piece } = { { name = "Bitten", x = 0, y = 0, size = 1, turn = 0, fade = 0 } }
local TALL, AWAY = 2.4, 8 -- your own: what its picture shows, in biscuits; how far off its camera is
SnackBreakFx.OWN = 0.18 -- your biscuit's width, of the screen's height

export type View = {
	eye: Vector3,
	mine: number?, -- whose eyes you look out of
	screen: Instance?,
	calm: boolean,
	few: boolean, -- a phone: no crumbs from others
	watching: boolean?, -- through somebody else's eyes: no biscuit, the SPECTATING bar is in its place
}
type Snack = {
	health: number,
	from: number?, -- since when it heals
	short: boolean, -- nothing left to heal after the first step
	steps: number,
	stepAt: number,
	up: number, -- your own biscuit: when it came, when it was bitten
	bitten: number?,
	facing: CFrame,
	round: number, -- somebody else's biscuit: which one it is, and which side its bite is on
	side: number,
	parts: { [string]: BasePart },
}

local snacks: { [number]: Snack } = {} -- by whoever holds the card
local models: { [string]: BasePart }? = nil
local loading = false
local folder: Folder? = nil
local plate: { gui: ScreenGui, view: ViewportFrame, parts: { [string]: BasePart } }? = nil -- your own biscuit
local flash: { of: number, from: number }? = nil
local running: RBXScriptConnection? = nil

local function draw(
	parts: { [string]: BasePart },
	parent: Instance,
	pieces: { SnackBreakLook.Piece },
	at: CFrame,
	wide: number,
	side: number
)
	local used: { [string]: boolean } = {}
	for _, piece in pieces do
		local name = piece.name
		local model = (models :: { [string]: BasePart })[if CRUMBS[name] then "Crumb" else name]
		local part = parts[name] or model:Clone()
		if parts[name] ~= part then
			part.Name = name
			part.Color = CRUMBS[name] or part.Color
			part.Parent = parent
			parts[name] = part
		end
		used[name] = true
		local size = math.max(piece.size, 0.01) * wide
		local turn = piece.turn * side
		local front = 0 -- the bite's small pieces are in front of the biscuit
		local tilt = CFrame.identity
		if name == "Biscuit" or name == "Bitten" then
			tilt = TILT
			turn += if side < 0 and name == "Bitten" then 90 else 0 -- a cross looks the same, but the bite is on the other side
		elseif name ~= "Heart" then
			front = 0.25
		end
		part.Size = model.Size * size
		part.CFrame = at
			* CFrame.new(piece.x * side * wide, piece.y * wide, front * wide)
			* tilt
			* CFrame.Angles(0, 0, math.rad(turn))
			* CFrame.new((MIDDLE[name] or Vector3.zero) * size)
			* MeshArt.TURN
		part.Transparency = piece.fade
	end
	for name, part in parts do
		if not used[name] then
			part.Transparency = 1
		end
	end
end

local function clear(parts: { [string]: BasePart })
	for _, part in parts do
		part:Destroy()
	end
	table.clear(parts)
end

local function takePlate()
	if plate then
		plate.gui:Destroy()
		plate = nil
	end
end

-- The middle of your own biscuit, in shares of the screen: right beside a full hand of cards, on a tablet beside the
-- weapons, which are right of the cards there. A phone's cards are up at the side: there it is between the stick and Hot
-- Spring's heart, which can be there at the same time (without touch, in a window that small: right of the middle).
function SnackBreakFx.place(size: Vector2, touch: boolean): Vector2
	if CardBarModel.isPhone(size) then
		return Vector2.new(if touch then 0.28 else 0.535, 0.89)
	end
	local _, _, card = CardBarModel.layout(HudModel.PLAYED_MAX, 1, size, touch)
	local taken = CardBarModel.MARGIN + card.position.X + card.size.X
	if touch then -- the reload box ends where the weapons do
		local scale = HudModel.scale(size)
		taken = math.max(taken, WeaponBarModel.reloadLeft(size.X, scale) + WeaponBarModel.RELOAD.X * scale)
	end
	return Vector2.new((taken + 0.55 * SnackBreakFx.OWN * size.Y) / size.X, 0.89)
end

-- One picture at the bottom edge.
local function setPlate(parent: Instance): { gui: ScreenGui, view: ViewportFrame, parts: { [string]: BasePart } }
	if plate and plate.gui.Parent == parent then
		return plate
	end
	takePlate()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BonkSnack"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 1 -- under the HUD
	local view = Instance.new("ViewportFrame")
	view.AnchorPoint = Vector2.new(0.5, 0.5)
	local eyes = Workspace.CurrentCamera
	local at = SnackBreakFx.place(
		if eyes then eyes.ViewportSize else Vector2.new(16, 9),
		UserInputService.PreferredInput == Enum.PreferredInput.Touch
	)
	view.Position = UDim2.fromScale(at.X, at.Y)
	view.Size = UDim2.fromScale(SnackBreakFx.OWN * TALL, SnackBreakFx.OWN * TALL)
	view.SizeConstraint = Enum.SizeConstraint.RelativeYY
	view.BackgroundTransparency = 1
	view.Active = false
	view.Interactable = false
	view.Ambient = Color3.new(1, 1, 1) -- the light is in the models' colours
	view.LightColor = Color3.new(0, 0, 0)
	local camera = Instance.new("Camera")
	camera.CFrame = CFrame.new(0, 0, AWAY)
	camera.FieldOfView = 2 * math.deg(math.atan(TALL / 2 / AWAY))
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = gui
	gui.Parent = parent
	local made = { gui = gui, view = view, parts = {} }
	plate = made
	return made
end

-- Counts the steps of health. True in the frame of a bite: every second one.
local function follow(snack: Snack, healing: boolean, humanoid: Humanoid?, now: number): boolean
	local health = if humanoid then humanoid.Health else 0
	local raised = health > snack.health
	snack.health = health
	if not healing or humanoid == nil then
		snack.from = nil
		return false
	elseif snack.from == nil then
		snack.from, snack.stepAt, snack.up = now, now, now
		snack.steps, snack.bitten = 1, nil
		snack.short = humanoid.MaxHealth - health <= STEP
		return false
	end
	if snack.bitten and now - snack.bitten >= SnackBreakLook.LOOP - SnackBreakLook.BITE then
		snack.up, snack.bitten = now, nil
	end
	if raised and now - snack.stepAt >= APART then
		snack.stepAt = now
		snack.steps += 1
		if snack.steps % 2 == 0 and not snack.short then
			snack.bitten = now
			return true
		end
	end
	return false
end

local function drawOther(
	snack: Snack,
	body: Model,
	root: BasePart,
	now: number,
	view: View,
	home: Folder,
	sight: RaycastParams
)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	-- Not round and round with a body that slipped on a banana
	if
		look.Magnitude > 0.01
		and not SpinRules.isSpinning(body:GetAttribute("SpinEndsAt"), Workspace:GetServerTimeNow())
	then
		snack.facing = CFrame.lookAlong(Vector3.zero, look)
	end
	local distance = (root.Position - view.eye).Magnitude
	local chest = body:FindFirstChild("UpperTorso")
	local wide = SnackBreakLook.wide(distance)
	local out = GROWS * (wide / SnackBreakLook.wide(0) - 1)
		+ (if chest and chest:IsA("BasePart") then math.max(chest.Size.X - CHEST, 0) / 2 else 0)
	local at = root.Position + snack.facing * (BESIDE - Vector3.xAxis * out)
	local frame = CFrame.lookAt(at, at * 2 - view.eye) -- its front, +Z, to you
	local t = now - (snack.from :: number) - SnackBreakLook.WAIT
	local head = body:FindFirstChild("Head")
	local face = (if head and head:IsA("BasePart") then head else root).Position
	local pieces = if Workspace:Raycast(view.eye, face - view.eye, sight)
		then {}
		elseif view.calm then STILL
		elseif t < 0 then {}
		else SnackBreakLook.pieces(t % SnackBreakLook.LOOP, SnackBreakLook.HIP / wide, view.few or distance > FAR)
	local round = t // SnackBreakLook.LOOP
	if round ~= snack.round then -- never in the middle of one: the heart would jump across
		snack.round = round
		-- Seen from behind, away from the body is to the left
		snack.side = if frame.RightVector:Dot(snack.facing.RightVector) <= 0 then 1 else -1
	end
	draw(snack.parts, home, pieces, frame, wide, snack.side)
end

local function drawEdge(now: number, view: View)
	local level = if flash and flash.of == view.mine and not view.calm then SnackBreakLook.edge(now - flash.from) else 0
	if flash and level <= 0 and now > flash.from then
		flash = nil
	end
	ScreenEdge.glow(view.screen, level, SnackBreakLook.EDGE)
end

-- One frame. True when the biscuit on your own screen was bitten in it.
function SnackBreakFx.step(now: number, view: View): boolean
	local bots = Fighters.bots()
	local bite, own = false, false
	local sight: RaycastParams? = nil
	for id, snack in snacks do
		local player = Players:GetPlayerByUserId(id)
		local body = if player then player.Character else bots[id]
		local humanoid = if body then body:FindFirstChildOfClass("Humanoid") else nil
		local root = if body then body:FindFirstChild("HumanoidRootPart") else nil
		local signal = if player
			then player:GetAttribute("Healing")
			elseif body then body:GetAttribute("Healing")
			else nil
		local healing = signal == true and humanoid ~= nil and humanoid.Health > 0
		local before = snack.from
		local bitten = follow(snack, healing, humanoid, now)
		local mine = id == view.mine
		if mine and before == nil and snack.from and models then
			flash = { of = id, from = now }
		elseif mine and snack.from == nil then
			flash = nil
		end
		local home = folder
		if models == nil or home == nil then
			continue
		elseif mine and snack.from and not snack.short and view.screen and not view.watching then
			local set = setPlate(view.screen)
			local t = SnackBreakLook.mine(now - snack.up, if snack.bitten then now - snack.bitten else nil)
			local pieces = if view.calm then STILL else SnackBreakLook.pieces(t, 0, false)
			for i = #pieces, 1, -1 do
				local piece = pieces[i]
				if piece.name == "Heart" or piece.name == "Glint" then
					table.remove(pieces, i) -- your heart is the one on your health bar
				end
				piece.size *= 1 - piece.fade -- see-through parts turn grey in a ViewportFrame
				piece.fade = 0
			end
			draw(set.parts, set.view, pieces, CFrame.identity, 1, 1)
			own, bite = true, bitten
		end
		if not mine and snack.from and not snack.short and body and root and root:IsA("BasePart") then
			local ray = sight or Fighters.sight()
			sight = ray
			drawOther(snack, body, root, now, view, home, ray)
		else
			clear(snack.parts)
		end
	end
	if not own then
		takePlate()
	end
	drawEdge(now, view)
	if bite then
		Sfx.play("SnackBite")
	end
	return bite
end

local function run()
	local camera, me = Workspace.CurrentCamera, Players.LocalPlayer
	if camera == nil then
		return
	end
	local watched = Spectate.watched()
	SnackBreakFx.step(os.clock(), {
		eye = camera.CFrame.Position,
		mine = watched or me.UserId,
		screen = me:FindFirstChildOfClass("PlayerGui"),
		calm = GuiService.ReducedMotionEnabled,
		few = UserInputService.PreferredInput == Enum.PreferredInput.Touch,
		watching = watched ~= nil,
	})
end

-- `makeModel` and `drawOnce`: only for the spec.
function SnackBreakFx.load(makeModel: MeshArt.Make?, drawOnce: MeshArt.DrawOnce?)
	if models or loading or (makeModel == nil and SnackBreakFx.Art.Biscuit.mesh == "") then
		return
	end
	loading = true
	task.spawn(function()
		models = MeshArt.load(SnackBreakFx.Art, makeModel, drawOnce)
		loading = false
	end)
end

local function forget(id: number)
	clear(snacks[id].parts)
	snacks[id] = nil
end

-- Whoever holds the card, now that somebody's cards changed.
function SnackBreakFx.refresh(cards: CardFxModel.State)
	for id in snacks do
		if not CardFxModel.holds(cards, id, CARD) then
			forget(id)
		end
	end
	for id in cards.held do
		if snacks[id] == nil and CardFxModel.holds(cards, id, CARD) then
			snacks[id] = {
				health = math.huge,
				short = false,
				steps = 0,
				stepAt = 0,
				up = 0,
				facing = CFrame.identity,
				round = -2, -- none yet: the wait before the first is -1
				side = 1,
				parts = {},
			}
		end
	end
	if next(snacks) == nil then
		SnackBreakFx.stop()
		return
	end
	SnackBreakFx.load()
	if folder == nil then
		local made = Instance.new("Folder")
		made.Name = SnackBreakFx.FOLDER
		made.Parent = Workspace
		folder = made
	end
	-- RenderStepped exists only on a client; specs run on a server and call step()
	if running == nil and RunService:IsClient() then
		running = RunService.RenderStepped:Connect(run)
	end
end

-- The models stay: the next match has holders again.
function SnackBreakFx.stop()
	if running then
		running:Disconnect()
		running = nil
	end
	for id in snacks do
		forget(id)
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	takePlate()
	flash = nil
	ScreenEdge.glow(nil, 0, SnackBreakLook.EDGE)
end

return SnackBreakFx
