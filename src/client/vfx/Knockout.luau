--!strict
-- Confetti knockout (#19), client only: on Remotes.Knockout the knocked-out body pops a white flash, a puff and
-- confetti, and dizzy stars circle its head for a few seconds (GDD: "ragdoll, see stars, burst into confetti").
-- The server already ragdolls the body (#12, `Ragdolled`); nothing here touches it. CombatFx plays only on
-- HitLanded and ShotFired, never on Knockout, so the killing hit's foam and this burst don't double up, and a
-- body bursts once per character even if a second Knockout arrives for it.
-- All ages: confetti only, never red. Ink outlines keep it readable on the cream floor and
-- the Berry walls (HANDOFF Known issues, #7 confetti). Cheap by construction: one fixed pool (VfxPool), bursts
-- only, the phone budget (VfxBudget), and the spec keeps this pool plus CombatFx's under the phone's live cap.
-- Stars are a small BillboardGui pool turned by one RenderStepped connection that runs only while stars show
-- (on a client only: the specs also run on a server in CI).
-- Reduced Motion: nothing flies, only the stars, standing still.
-- A knockout effect from the shop (#451) plays in place of all this, for whoever its owner knocks out.
-- Spec: tests/unit/client/vfx/Knockout.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Fighters)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local HitFeedback = require(script.Parent.HitFeedback)
local PopQuizFx = require(script.Parent.PopQuizFx)
local PopQuizLook = require(script.Parent.PopQuizLook)
local VfxBudget = require(script.Parent.VfxBudget)
local VfxPool = require(script.Parent.VfxPool)
local CombatFx = require(script.Parent.CombatFx)
local HazardFx = require(script.Parent.HazardFx)
local HitFeel = require(script.Parent.HitFeel)

local Knockout = {}

Knockout.FOLDER_NAME = "BonkKnockoutFx"
-- Original white-layer texture (tinted). Empty until uploaded: a drawn star glyph with an ink stroke.
Knockout.STAR_TEXTURE = ""
Knockout.STAR_COUNT = 3
Knockout.STAR_SECONDS = 2.5
Knockout.STAR_POOL = 6 -- one per player in a full server
Knockout.STAR_TURN = 2.2 -- turns per second
Knockout.STAR_RADIUS = 34 -- px, the orbit's half width; it is drawn flattened (a ring seen from the side)

local Colors = UiStyle.Colors
local W = UiStyle.World

local function ns(a: number, b: number): NumberSequence
	return NumberSequence.new(a, b)
end

local FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.8, 0),
	NumberSequenceKeypoint.new(1, 1),
})

local function confetti(name: string, color: Color3, count: number): CombatFx.Burst
	return {
		name = name,
		count = count,
		lifetime = NumberRange.new(0.9, 1.4),
		colors = { color },
		props = {
			EmissionDirection = Enum.NormalId.Top,
			Speed = NumberRange.new(14, 24),
			SpreadAngle = Vector2.new(55, 55), -- a fountain up from the body, then it tumbles down
			Acceleration = Vector3.new(0, -30, 0),
			Drag = 1.6,
			Size = ns(0.5, 0.35),
			Texture = CombatFx.Images.HeadStar, -- white with an ink edge, tinted
			Squash = ns(0.5, -0.4), -- flat pieces that flutter
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-480, 480),
			Transparency = FADE,
		},
	}
end

-- Saturated pieces that differ from the map's cream floor and butter walls.
local Recipe: CombatFx.Recipe = {
	life = 1.5,
	pool = 3,
	bursts = {
		{
			name = "Flash",
			count = 1,
			lifetime = NumberRange.new(0.08, 0.1),
			colors = { Colors.Text },
			props = { Speed = NumberRange.new(0), Size = ns(3.2, 4.2), LightEmission = 0.6, ZOffset = 1 },
		},
		{
			name = "Puff",
			count = 6,
			lifetime = NumberRange.new(0.18, 0.24), -- puffs open and are gone, so the stars read
			colors = { Colors.Text, W.CreamFloor },
			props = {
				Speed = NumberRange.new(6, 12),
				SpreadAngle = Vector2.new(180, 180),
				Drag = 6,
				Size = ns(0.6, 1.6),
				Texture = CombatFx.SOFT_SPRITE,
				Transparency = FADE,
			},
		},
		confetti("Action", Colors.Action, 5),
		confetti("Sky", W.SkyTable, 5),
		confetti("Berry", W.BerryMilk, 5),
		confetti("Curse", Colors.Curse, 4),
	},
}
Knockout.Recipe = Recipe

type Stars = { gui: BillboardGui, labels: { GuiObject }, startedAt: number, busyUntil: number, still: boolean }

local pool: VfxPool.Pool? = nil
local folder: Folder? = nil
local stars: { Stars } = {}
local lastRig: VfxPool.Rig? = nil
local lastStars: BillboardGui? = nil
local PLAYED = "KnockoutPlayed" -- set on the body, on this client only: one burst per life
local turning: RBXScriptConnection? = nil

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Knockout.valid(payload: any): boolean
	return typeof(payload) == "table" and finite(payload.victim)
end

-- Your own knockout, or one you made, is never skipped by the budget.
function Knockout.important(payload: any, localUserId: number): boolean
	return payload.victim == localUserId or payload.attacker == localUserId
end

local function starLabel(parent: Instance): GuiObject
	local label: GuiObject
	if Knockout.STAR_TEXTURE ~= "" then
		local image = Instance.new("ImageLabel")
		image.Image = Knockout.STAR_TEXTURE
		image.ImageColor3 = Colors.Action
		image.BackgroundTransparency = 1
		label = image
	else
		local text = Instance.new("TextLabel")
		text.Text = utf8.char(0x2605) -- a filled star: an icon, not a word
		text.TextScaled = true
		text.FontFace = UiStyle.Font
		text.TextColor3 = Colors.Action
		text.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Color = Colors.Ink
		stroke.Thickness = UiStyle.Outline.TextStroke
		stroke.LineJoinMode = Enum.LineJoinMode.Bevel
		stroke.Parent = text
		label = text
	end
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(26, 26)
	label.Parent = parent
	return label
end

local function build()
	Knockout.reset()
	local created = Instance.new("Folder")
	created.Name = Knockout.FOLDER_NAME
	pool = VfxPool.new("Knockout", Recipe.pool, function(attachment: Attachment)
		local emitters: { [string]: ParticleEmitter } = {}
		for _, burst in Recipe.bursts do
			local emitter = Instance.new("ParticleEmitter")
			emitter.Name = burst.name
			emitter.Rate = 0
			emitter.Lifetime = burst.lifetime
			emitter.Color = if #burst.colors >= 2
				then ColorSequence.new(burst.colors[1], burst.colors[2])
				else ColorSequence.new(burst.colors[1])
			emitter.LightInfluence = 0
			for key, value in burst.props do
				(emitter :: any)[key] = value
			end
			emitter.Parent = attachment
			emitters[burst.name] = emitter
		end
		return emitters
	end, created)
	for i = 1, Knockout.STAR_POOL do
		local gui = Instance.new("BillboardGui")
		gui.Name = `Stars{i}`
		gui.Size = UDim2.fromOffset(110, 60)
		gui.StudsOffset = Vector3.new(0, 1.6, 0)
		gui.AlwaysOnTop = false
		gui.LightInfluence = 0
		gui.MaxDistance = VfxBudget.LOW_DETAIL_DISTANCE
		gui.Enabled = false
		local labels = {}
		for _ = 1, Knockout.STAR_COUNT do
			table.insert(labels, starLabel(gui))
		end
		gui.Parent = created
		table.insert(
			stars,
			{ gui = gui, labels = labels, startedAt = -math.huge, busyUntil = -math.huge, still = false }
		)
	end
	created.Parent = Workspace
	folder = created
end

local function ensure()
	local f = folder
	if f == nil or f.Parent == nil then
		build()
	end
end

-- Turns every showing star ring; disconnects itself once none is left.
local function turn()
	local now = os.clock()
	local any = false
	for _, s in stars do
		if s.gui.Enabled then
			local adornee = s.gui.Adornee :: Instance?
			if now >= s.busyUntil or adornee == nil or adornee.Parent == nil then
				s.gui.Enabled = false
				s.gui.Adornee = nil :: any
			else
				any = true
				-- still: a quarter turn, or two of the three stand in one column
				local t = if s.still then math.pi / 2 else (now - s.startedAt) * Knockout.STAR_TURN * math.pi * 2
				for i, label in s.labels do
					local a = t + (i - 1) * (math.pi * 2 / #s.labels)
					local depth = math.sin(a) -- toward the viewer when positive
					label.Position = UDim2.new(0.5, math.cos(a) * Knockout.STAR_RADIUS, 0.5, depth * 9)
					label.ZIndex = if depth > 0 then 2 else 1
					local size = 22 + 8 * depth
					label.Size = UDim2.fromOffset(size, size)
				end
			end
		end
	end
	if not any and turning then
		turning:Disconnect()
		turning = nil
	end
end

local function showStars(head: BasePart, important: boolean, still: boolean)
	local now = os.clock()
	local chosen: Stars? = nil
	local oldest: Stars? = nil
	for _, s in stars do
		if not s.gui.Enabled or now >= s.busyUntil then
			chosen = s
			break
		end
		if oldest == nil or s.startedAt < (oldest :: Stars).startedAt then
			oldest = s
		end
	end
	if chosen == nil and important then
		chosen = oldest
	end
	local s = chosen
	if s == nil then
		return
	end
	s.startedAt = now
	s.still = still
	s.busyUntil = now + Knockout.STAR_SECONDS
	s.gui.Adornee = head
	s.gui.Enabled = true
	lastStars = s.gui
	-- RenderStepped exists only on a client. Specs run on a server in CI (Open Cloud), where the stars are
	-- placed once by the turn() below and never turn.
	if turning == nil and RunService:IsClient() then
		turning = RunService.RenderStepped:Connect(turn)
	end
	turn()
end

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- A knockout effect from the shop (#451): shows itself on the body, or returns false when it can't.
export type Bought = (model: Model, eye: Vector3?, detail: number?, still: boolean?) -> boolean

-- What the one who did it has equipped, nil for the normal knockout. `find`: a player by user id.
function Knockout.effectOf(payload: any, find: (id: number) -> Instance?): Bought?
	local owner = if finite(payload.attacker) then find(payload.attacker) else nil
	return if ShopItems.equippedBy(owner, "KnockoutEffect") == "PopQuiz" then PopQuizFx.play else nil
end

-- Plays the knockout on `model` (the victim's character). `watched`: whose eyes you spectate through, if any.
-- `still`: Reduced Motion. `bought`: plays in place of the confetti and the stars.
-- Returns whether the confetti or `bought` played.
function Knockout.play(
	payload: any,
	model: Model?,
	localUserId: number,
	cameraPosition: Vector3?,
	watched: number?,
	still: boolean?,
	bought: Bought?
): boolean
	if not Knockout.valid(payload) or model == nil or model:GetAttribute(PLAYED) then
		return false
	end
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if root == nil or not root:IsA("BasePart") then
		return false -- not loaded (streamed out) or already gone
	end
	local important = Knockout.important(payload, localUserId)
	local distance = if cameraPosition then (cameraPosition - root.Position).Magnitude else nil
	local ok, detail = VfxBudget.decide(distance, important, VfxBudget.quality(touch()))
	if not ok then
		return false
	end
	local yours = payload.victim == localUserId or payload.victim == watched
	local head = model:FindFirstChild("Head")
	-- A head you look out of is hidden; the camera can be a frame behind a fast body.
	local hidden = head ~= nil and head:IsA("BasePart") and head.LocalTransparencyModifier >= 1
	local inside = yours and (hidden or (distance ~= nil and distance < CombatFx.MIN_CAMERA_DISTANCE))
	if bought and not inside and bought(model, cameraPosition, detail, still) then
		model:SetAttribute(PLAYED, true)
		if payload.attacker == localUserId and not still then
			task.delay(PopQuizLook.BODY, HitFeedback.hideMarker) -- it would sit on the giant kernel's eye
		end
		if important then
			Sfx.play("PopQuiz")
		else
			HazardFx.sound("PopQuiz", root.Position, HitFeel.OTHER_VOLUME)
		end
		return true
	end
	ensure()
	if still or inside then
		-- Reduced Motion, or the body you look out of: the pieces would fly right through the camera. The stars stay
		-- for the next view.
		model:SetAttribute(PLAYED, true)
		if head and head:IsA("BasePart") then
			showStars(head, important, still == true)
		end
		return false
	end
	local rig = VfxPool.acquire(pool :: VfxPool.Pool, os.clock(), Recipe.life, important)
	if rig == nil then
		return false
	end
	model:SetAttribute(PLAYED, true)
	rig.part.CFrame = CFrame.new(root.Position)
	for _, burst in Recipe.bursts do
		rig.emitters[burst.name]:Emit(VfxBudget.count(burst.count, detail))
	end
	lastRig = rig
	if head and head:IsA("BasePart") then
		showStars(head, important, false)
	end
	return true
end

local connection: RBXScriptConnection? = nil

-- Plays every Remotes.Knockout on the victim's body, a player's or a bot's.
function Knockout.start()
	if connection then
		return
	end
	local Players = game:GetService("Players")
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	local Spectate = require(script.Parent.Parent.Camera.Spectate)
	connection = Remotes.Knockout.OnClientEvent:Connect(function(payload: any)
		if not Knockout.valid(payload) then
			return
		end
		local camera = Workspace.CurrentCamera
		Knockout.play(
			payload,
			Fighters.find(payload.victim),
			Players.LocalPlayer.UserId,
			camera and camera.CFrame.Position,
			Spectate.watched(),
			GuiService.ReducedMotionEnabled,
			Knockout.effectOf(payload, function(id)
				return Players:GetPlayerByUserId(id)
			end)
		)
	end)
	PopQuizFx.start()
end

-- The rig and star ring the last knockout used (specs and the Studio preview).
function Knockout.lastRig(): VfxPool.Rig?
	return lastRig
end

function Knockout.lastStars(): BillboardGui?
	return lastStars
end

-- Removes every rig, star ring and the folder (specs, or a full teardown).
function Knockout.reset()
	if turning then
		turning:Disconnect()
		turning = nil
	end
	local p = pool
	if p then
		VfxPool.destroy(p)
		pool = nil
	end
	table.clear(stars)
	lastRig = nil
	lastStars = nil
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
end

return Knockout
