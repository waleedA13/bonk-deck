--!strict
-- A comic spike that points to where a hit on you came from (#23): red when it hurt, blue when your shield took it.
-- It turns with the camera, so facing the shooter brings it to the top. One for each shooter: more hits hold it, so
-- quick fire never blinks. It sits under the HUD and takes no taps. The storm and a fall have no side, so no mark.
-- Spec: tests/unit/client/vfx/HitSide.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AnimationRules = require(ReplicatedStorage.Shared.Animation.AnimationRules)
local CalloutRules = require(script.Parent.Parent.ui.Callouts.CalloutRules)
local HeadshotFx = require(script.Parent.HeadshotFx)

local HitSide = {}

HitSide.GUI_NAME = "BonkHitSide"
-- hit_side.png from tools/art/hud/hit_art.py: the red spike, then the blue one. Not uploaded yet, so nothing draws.
HitSide.IMAGE = ""
HitSide.CELL = Vector2.new(256, 128)
HitSide.SHIELD_CELL = Vector2.new(256, 0)
HitSide.HOLD = 0.7 -- s at full after the last hit: time to see it and turn
HitSide.FADE = 0.3 -- s
HitSide.REDUCED = 0.7 -- opacity under Reduced Motion, which also leaves out the pop
HitSide.MIN_FLAT = 1 -- studs; closer than this over the ground (right above you) has no side
-- Shares of the screen's height. By the crosshair where there is room.
HitSide.WIDTH = 0.176
HitSide.RING = 0.15
-- On a phone the hand and the health bar fill the space left of the crosshair, so it is bigger and at the glass.
HitSide.PHONE_WIDTH = 0.28
HitSide.GLASS = 0.27 -- of its own width, from the glass to its middle
HitSide.STRIP = 95 -- px from the bottom glass to the weapon strip's top on a Galaxy A06; a hit from behind sits above it

-- Where the hit came from, nil when it is not yours or has no side.
function HitSide.source(payload: any, localUserId: number): Vector3?
	return if payload.victim == localUserId then AnimationRules.hitSource(payload.from, nil) else nil
end

-- Radians clockwise from straight ahead. From the camera's right side, which stays level when you look up or down.
function HitSide.angle(camera: CFrame, source: Vector3): number?
	local offset = (source - camera.Position) * Vector3.new(1, 0, 1)
	if offset.Magnitude < HitSide.MIN_FLAT then
		return nil
	end
	local right = camera.RightVector
	return math.atan2(offset:Dot(right), offset:Dot(Vector3.new(right.Z, 0, -right.X)))
end

-- Its middle and its size on this screen.
function HitSide.place(angle: number, screen: Vector2): (Vector2, Vector2)
	local phone = screen.Y < HeadshotFx.SHORT_SCREEN
	local width = screen.Y * (if phone then HitSide.PHONE_WIDTH else HitSide.WIDTH)
	local size = Vector2.new(width, width * HitSide.CELL.Y / HitSide.CELL.X)
	local way = Vector2.new(math.sin(angle), -math.cos(angle))
	local reach = screen.Y * HitSide.RING
	if phone then
		local room = screen / 2 - Vector2.one * (width * HitSide.GLASS)
		local down = screen.Y / 2 - HitSide.STRIP - size.Y / 2
		down = math.max(down, CalloutRules.CROSSHAIR_CLEAR + 1 + size.Y / 2)
		reach = math.min(room.X / math.abs(way.X), (if way.Y > 0 then down else room.Y) / math.abs(way.Y))
	end
	return screen / 2 + way * reach, size
end

type Mark = { image: ImageLabel, source: Vector3, at: number }
local marks: { [number]: Mark } = {} -- by shooter
local gui: ScreenGui? = nil
local stepping: RBXScriptConnection? = nil
local opacity = 1

local function screenIn(parent: Instance): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = HitSide.GUI_NAME
	screen.ScreenInsets = Enum.ScreenInsets.None -- its middle is the crosshair
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 3 -- with HurtFlash, under the HUD
	screen.Parent = parent
	gui = screen
	return screen
end

local function draw()
	local camera, now = Workspace.CurrentCamera, os.clock()
	for shooter, mark in marks do
		local fade = (now - mark.at - HitSide.HOLD) / HitSide.FADE
		if fade >= 1 then
			mark.image:Destroy()
			marks[shooter] = nil
			continue
		end
		mark.image.ImageTransparency = 1 - opacity * (1 - math.max(fade, 0))
		local angle = if camera then HitSide.angle(camera.CFrame, mark.source) else nil
		mark.image.Visible = angle ~= nil
		if camera and angle then
			local at, size = HitSide.place(angle, camera.ViewportSize)
			mark.image.Position = UDim2.fromOffset(at.X, at.Y)
			mark.image.Size = UDim2.fromOffset(size.X, size.Y)
			mark.image.Rotation = math.deg(angle)
		end
	end
	if next(marks) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

function HitSide.show(parent: Instance, shooter: number, source: Vector3, shielded: boolean, reducedMotion: boolean)
	local mark = marks[shooter]
	if not mark then
		local image = Instance.new("ImageLabel")
		image.Name = "Side"
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.BackgroundTransparency = 1
		image.Image = HitSide.IMAGE
		image.ImageRectSize = HitSide.CELL
		image.Active = false
		image.Interactable = false
		if not reducedMotion then
			local pop = Instance.new("UIScale")
			pop.Scale = 1.4
			pop.Parent = image
			TweenService:Create(pop, TweenInfo.new(0.14, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
		image.Parent = screenIn(parent)
		mark = { image = image, source = source, at = 0 }
		marks[shooter] = mark
	end
	mark.source, mark.at = source, os.clock()
	mark.image.ImageRectOffset = if shielded then HitSide.SHIELD_CELL else Vector2.zero
	opacity = if reducedMotion then HitSide.REDUCED else 1
	draw()
	if not stepping then
		stepping = RunService.Heartbeat:Connect(draw)
	end
end

function HitSide.count(): number
	local n = 0
	for _ in marks do
		n += 1
	end
	return n
end

-- None left on screen: a new round, the spectator camera, or the end of the match.
function HitSide.clear()
	for _, mark in marks do
		mark.image:Destroy()
	end
	table.clear(marks)
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

return HitSide
