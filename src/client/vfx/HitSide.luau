--!strict
-- A mark that points to where a hit on you came from (#23): a red spike when it hurt, a blue shield when your shield
-- took it, cracked when that hit used the shield up.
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
local HitSheet = require(script.Parent.HitSheet)

local HitSide = {}

HitSide.GUI_NAME = "BonkHitSide"
HitSide.HOLD = 0.7 -- s at full after the last hit: time to see it and turn
HitSide.FADE = 0.3 -- s
HitSide.REDUCED = 0.7 -- opacity under Reduced Motion, which also leaves out the pop
HitSide.MIN_FLAT = 1 -- studs; closer than this over the ground (right above you) has no side
-- Shares of the screen's height. By the crosshair where there is room.
HitSide.WIDTH = 0.176
HitSide.RING = 0.15
-- On a phone the hand and the health bar fill the space left of the crosshair, so it is bigger and at the glass.
HitSide.PHONE_WIDTH = 0.28
HitSide.CLEAR = 4 -- px between its points and the glass, also while it pops
HitSide.STRIP = 101 -- px from the bottom glass to just over the weapon slots on a Galaxy A06: a hit from behind sits
-- there, over the reload box (#347), which takes its taps all the same
-- shortcut: measured with the hand of cards off, measure again when it is switched on for phones.
HitSide.UNDER = 209 -- px from the top glass to just under the health bar and the shield number
HitSide.STAY = 1.4 -- a mark at the side glass stays there this much past its edge, so it never flickers between two places
HitSide.INNER = 0.17 -- of its width: how far the art reaches from its middle toward the crosshair

-- Halves of its size: the point, the two ends, then the wing tips and shoulders of the drawing (hit_art.py).
local OUTLINE = table.freeze({
	Vector2.new(0, -1),
	Vector2.new(-1, 1),
	Vector2.new(1, 1),
	Vector2.new(-0.9, 0.16),
	Vector2.new(0.9, 0.16),
	Vector2.new(-0.7, -0.24),
	Vector2.new(0.7, -0.24),
})

-- Where the hit came from, nil when it is not yours or has no side.
function HitSide.source(payload: any, localUserId: number): Vector3?
	return if payload.victim == localUserId then AnimationRules.hitSource(payload.from, nil) else nil
end

-- What a hit on you looks like. `before`: the shield you saw before it. A hit your shield took whole is never red.
function HitSide.look(payload: any, before: number): HitSheet.Cell
	local left = payload.shieldLeft
	if left == nil then
		return HitSheet.Hurt
	elseif left > 0 then
		return HitSheet.Shield
	end
	return if type(payload.damage) == "number" and payload.damage <= before then HitSheet.Broken else HitSheet.Hurt
end

-- Whose mark it is. A launcher's or a gnome's hit has shotId 0 and names the player who set it off: that player's own
-- shots keep their mark.
function HitSide.key(payload: any): number | string
	return if payload.shotId == 0 then payload.weaponId else payload.attacker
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

-- `view`: the camera's ViewportSize, which leaves a cutout in the left or right glass out.
function HitSide.hasCutout(view: Vector2, glass: Vector2): boolean
	return view.X < glass.X
end

-- Its middle and its size on this screen, while it is drawn `pop` times that size, and whether it sits at the side
-- glass at a height of its own. `was`: it did on the last frame.
function HitSide.place(
	angle: number,
	screen: Vector2,
	pop: number,
	cutout: boolean,
	was: boolean?
): (Vector2, Vector2, boolean)
	local phone = screen.Y < HeadshotFx.SHORT_SCREEN
	local width = screen.Y * (if phone then HitSide.PHONE_WIDTH else HitSide.WIDTH)
	local size = Vector2.new(width, width / 2)
	local sin, cos = math.sin(angle), math.cos(angle)
	local way = Vector2.new(sin, -cos)
	local reach = screen.Y * HitSide.RING
	if phone then
		local half = size / 2 * pop
		local side, up, under = 0, 0, 0 -- how far it sticks out past its middle, as it is turned
		for _, point in OUTLINE do
			local corner = point * half
			side = math.max(side, (corner.X * cos - corner.Y * sin) * math.sign(sin))
			up = math.max(up, -(corner.X * sin + corner.Y * cos))
			under = math.max(under, corner.X * sin + corner.Y * cos)
		end
		local down = screen.Y / 2 - HitSide.STRIP - half.Y
		down = math.max(down, CalloutRules.CROSSHAIR_CLEAR + 1 + HitSide.INNER * width * pop)
		local rise = if way.Y > 0 then down else screen.Y / 2 - HitSide.CLEAR - up
		local wide = screen.X / 2 - HitSide.CLEAR - side
		local toSide, toEnd = wide / math.abs(way.X), rise / math.abs(way.Y)
		reach = math.min(toSide, toEnd)
		-- At the side glass: over a cutout, and on the left of a phone without one under the health bar.
		-- Over a cutout it meets the top line at the same height, so there it needs no hold.
		local hold = was and (way.Y > 0 or not cutout)
		if (cutout or way.X < 0) and toSide < toEnd * (if hold then HitSide.STAY else 1) then
			local y = HitSide.CLEAR + up
			if not cutout then
				y = math.min(HitSide.UNDER + up, screen.Y - HitSide.CLEAR - under)
			end
			return Vector2.new(screen.X / 2 + wide * math.sign(way.X), y), size, true
		end
	end
	return screen / 2 + way * reach, size, false
end

type Mark = { image: ImageLabel, pop: UIScale, source: Vector3, at: number, side: boolean }
local marks: { [number | string]: Mark } = {} -- by HitSide.key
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
	-- The camera's ViewportSize leaves out a notch, so its middle is not the crosshair.
	local glass = if gui then gui.AbsoluteSize else Vector2.zero
	for key, mark in marks do
		local fade = (now - mark.at - HitSide.HOLD) / HitSide.FADE
		if fade >= 1 then
			mark.image:Destroy()
			marks[key] = nil
			continue
		end
		mark.image.ImageTransparency = 1 - opacity * (1 - math.max(fade, 0))
		local angle = if camera then HitSide.angle(camera.CFrame, mark.source) else nil
		mark.image.Visible = angle ~= nil and glass.Y > 0
		if angle and glass.Y > 0 then
			local cutout = HitSide.hasCutout(camera.ViewportSize, glass)
			local at, size, side = HitSide.place(angle, glass, mark.pop.Scale, cutout, mark.side)
			mark.side = side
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

function HitSide.show(
	parent: Instance,
	key: number | string,
	source: Vector3,
	look: HitSheet.Cell,
	reducedMotion: boolean
)
	local mark = marks[key]
	if not mark then
		local image = Instance.new("ImageLabel")
		image.Name = "Side"
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.BackgroundTransparency = 1
		image.Image = HitSheet.IMAGE
		image.ImageRectSize = look.size
		image.Active = false
		image.Interactable = false
		local pop = Instance.new("UIScale")
		pop.Parent = image
		if not reducedMotion then
			pop.Scale = 1.4
			TweenService:Create(pop, TweenInfo.new(0.14, Enum.EasingStyle.Cubic), { Scale = 1 }):Play()
		end
		image.Parent = screenIn(parent)
		mark = { image = image, pop = pop, source = source, at = 0, side = false }
		marks[key] = mark
	end
	mark.source, mark.at = source, os.clock()
	mark.image.ImageRectOffset = look.offset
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
