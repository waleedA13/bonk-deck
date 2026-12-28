--!strict
-- The red screen edge when you are hit (#7, #23): strongest on the hit, gone in half a second.
-- Not for a hit that leaves your shield up (its blue pop shows that), and not for the storm (its own steady red glow
-- does), so this always means "something just hit you".
-- Never strobes: a hit that lands while it still shows holds the red instead of flashing again, so it comes back at most
-- 3 times in any second. The middle of the screen stays clear, and it sits under the HUD and takes no taps.
-- Spec: tests/unit/client/vfx/HurtFlash.spec.luau

local RunService = game:GetService("RunService")

local HitFeel = require(script.Parent.HitFeel)

local HurtFlash = {}

HurtFlash.GUI_NAME = "BonkHurtFlash"
-- hurt_edge.png from tools/art/hud/hit_art.py: speed lines over a soft wash, in a true red, not the storm's red-orange.
HurtFlash.IMAGE = "rbxassetid://81704139270230"
-- One for every HitFeel tier (spec): a hit whose tier has none would stop with an error, before its burst and sound.
HurtFlash.STRENGTH = table.freeze({ Pop = 0.5, Light = 0.6, Heavy = 0.8, Finisher = 1 } :: { [string]: number })
HurtFlash.HOLD = 0.04 -- s at full after a single hit
HurtFlash.LINK = 0.5 -- s held after a hit that lands on red
HurtFlash.FADE = 0.46 -- s
-- At most 3 in a second: 4 of them take a HOLD and two of LINK or HOLD + FADE, so those two stay at 0.5 or more.
HurtFlash.MAX_OPACITY = 0.8 -- so an enemy at the edge still shows through
HurtFlash.REDUCED = 0.4 -- of that under Reduced Motion
HurtFlash.SPREAD = 0.3 -- a weaker hit is drawn bigger, so its lines reach less far in: 1.12 x for a light one

export type Flash = { peak: number, at: number, hold: number }

-- 0 when this hit is not yours or your shield is still up, else up to 1 for the biggest hit.
function HurtFlash.strength(payload: any, localUserId: number): number
	if payload.victim ~= localUserId or (payload.shieldLeft or 0) > 0 then
		return 0
	end
	return HurtFlash.STRENGTH[HitFeel.tier(payload.weaponId, payload.boosted).name]
end

function HurtFlash.level(flash: Flash, now: number): number
	local fading = math.max(0, now - flash.at - flash.hold)
	return flash.peak * math.max(0, 1 - fading / HurtFlash.FADE)
end

function HurtFlash.hit(flash: Flash?, strength: number, now: number): Flash
	local left = if flash then HurtFlash.level(flash, now) else 0
	return { peak = math.max(left, strength), at = now, hold = if left > 0 then HurtFlash.LINK else HurtFlash.HOLD }
end

local current: Flash? = nil
local gui: ScreenGui? = nil
local edge: ImageLabel? = nil
local stepping: RBXScriptConnection? = nil
local softness = 1

local function build(parent: Instance): ImageLabel
	local made = edge
	if gui and gui.Parent and made then
		return made
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = HurtFlash.GUI_NAME
	screen.ScreenInsets = Enum.ScreenInsets.None -- all the way to the glass, past a notch
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 3 -- under the kill feed (4) and the rest of the HUD, but over a phone's weapon strip (2)
	screen.Enabled = false
	local image = Instance.new("ImageLabel")
	image.Name = "Edge"
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.BackgroundTransparency = 1
	image.Image = HurtFlash.IMAGE
	image.Active = false
	image.Interactable = false
	image.Parent = screen
	screen.Parent = parent
	gui, edge = screen, image
	return image
end

-- How much red is on screen now, 0 to 1.
function HurtFlash.shown(): number
	return if current then HurtFlash.level(current, os.clock()) * softness else 0
end

local function draw()
	local level = HurtFlash.shown()
	if level <= 0 then
		HurtFlash.clear()
		return
	end
	if edge then
		edge.ImageTransparency = 1 - level * HurtFlash.MAX_OPACITY
	end
end

function HurtFlash.show(parent: Instance, strength: number, reducedMotion: boolean)
	if strength <= 0 then
		return
	end
	local picture, fresh = build(parent), current == nil
	local flash = HurtFlash.hit(current, strength, os.clock())
	current = flash
	softness = if reducedMotion then HurtFlash.REDUCED else 1
	local size = 1 + HurtFlash.SPREAD * (1 - flash.peak)
	if fresh or size < picture.Size.X.Scale then -- the lines only reach further in while red shows, or they twitch
		picture.Size = UDim2.fromScale(size, size)
	end
	if gui then
		gui.Enabled = true
	end
	draw()
	if not stepping then
		stepping = RunService.Heartbeat:Connect(draw)
	end
end

-- Nothing red left on screen: a new round, the spectator camera, or the fade is over.
function HurtFlash.clear()
	current = nil
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if gui then
		gui.Enabled = false
	end
end

return HurtFlash
