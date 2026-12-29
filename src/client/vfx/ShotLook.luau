--!strict
-- How a drawn shot looks at each moment (#311), look A "stretch": the gun's own food crosses pulled long like rubber with
-- a short streak behind it, is slapped flat, then springs back and hops off a player, drops off a wall, or shrinks away.
-- Pure: ShotVisuals draws it. The sizes were agreed on #311 from pictures at 35 studs on a small phone.
-- Look: vault Design/Bonk Deck Shot Trails and Damage Numbers (I-311).md.
-- Spec: tests/unit/client/vfx/ShotLook.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local PistolFx = require(script.Parent.PistolFx)

local ShotLook = {}

-- Seconds from the gun to the end, however far: the shot has landed already (#309). After a turn off a wall (#206) it
-- takes them again.
ShotLook.FLIGHT = 0.08
ShotLook.FADE = 0.08 -- s a shot that hit nothing takes to shrink away after that
ShotLook.FLAT = 0.05 -- s the food sticks flat to what it hit; the streak shrinks into it in the same time
ShotLook.TUMBLE = 0.46 -- s the food bounces or drops after it landed: all over 0.6 s after a straight shot at 30 frames a second
ShotLook.MOST = 0.14 -- of the view's height: the thickest a shot is drawn, however near it is
ShotLook.LONGEST = 0.4 -- of the view's height: the longest it is drawn, so its near end never comes up to your eyes
ShotLook.OWN_LEAST = 1 -- stud: your own far shot is never fattened past this, half a body, so the target shows
ShotLook.STREAK = 0.18 -- of the view's height: the streak's length
ShotLook.BOOST = 1.5 -- times as big: the last noodle that does 2x damage

export type Hit = "Player" | "Wall" | "None"

export type Look = {
	model: string, -- in ReplicatedStorage.Weapons, nose along -Z
	size: Vector3, -- of the stand-in for places without the model
	color: Color3, -- the streak's, between its white middle and its ink edge
	stretch: number, -- times its length on the way
	share: number, -- of the view's height: the thinnest it is drawn, so a far shot still shows
}

-- Where the food is `t` seconds into its shot. `move`: studs to the shooter's left, up, and back off what it hit.
export type Pose = { long: number, wide: number, size: number, move: Vector3, turn: number }

local LOOKS: { [string]: Look } = {
	StarterPistol = {
		model = "ProjectileDart",
		size = Vector3.new(0.37, 0.38, 1.15),
		color = PistolFx.TEAL,
		stretch = 3,
		share = 0.025,
	},
	-- Shorter and fatter than the other two: pulled 3 times as long it was a yellow line at 35 studs (Studio, 2026-12-25).
	ChickenBlaster = {
		model = "ProjectileChicken",
		size = Vector3.new(1.08, 1.44, 2.5),
		color = Color3.fromHex("#FFC830"),
		stretch = 2,
		share = 0.05,
	},
	NoodleSniper = {
		model = "ProjectileNoodle",
		size = Vector3.new(0.68, 1.02, 1.9),
		color = UiStyle.World.BerryMilk,
		stretch = 3,
		share = 0.025,
	},
}

function ShotLook.of(weaponId: string?): Look
	return LOOKS[weaponId or ""] or LOOKS[WeaponConfig.DefaultWeaponId]
end

-- How many times its real thickness, `thick` studs, to draw the food where a stud covers `perStud` px of a view
-- `viewY` px high. `grow`: how many times bigger than that for the boost and the squash; the most holds for all of it.
function ShotLook.fat(look: Look, thick: number, perStud: number, viewY: number, own: boolean, grow: number?): number
	local px = thick * perStud
	local least = look.share * viewY
	if own then
		least = math.min(least, ShotLook.OWN_LEAST * perStud)
	end
	return math.min(math.max(px, least) * (grow or 1), ShotLook.MOST * viewY) / px
end

-- `long` studs, cut to the longest a shot may be drawn there, so the near end of one straight at you stays well in front
-- of your eyes.
function ShotLook.short(long: number, perStud: number, viewY: number): number
	return math.min(long, ShotLook.LONGEST * viewY / perStud)
end

-- nil once it is gone. `still`: Reduced Motion, no bounce.
function ShotLook.food(look: Look, t: number, hit: Hit, still: boolean): Pose?
	if t < ShotLook.FLIGHT then
		return { long = look.stretch, wide = 1, size = 1, move = Vector3.zero, turn = 0 }
	end
	local u = t - ShotLook.FLIGHT
	if still or u >= (if hit == "None" then ShotLook.FADE else ShotLook.TUMBLE) then
		return nil
	elseif hit == "None" then
		return { long = look.stretch, wide = 1, size = 1 - u / ShotLook.FADE, move = Vector3.zero, turn = 0 }
	end
	local v = math.max(0, u - ShotLook.FLAT) -- s since it came loose
	local back = math.min(1, v / 0.095) -- 0.095 s to get its shape back
	local squash = (1 - back) * math.cos(back * math.pi) -- 1 while flat, then past its own shape and back to it
	return {
		long = 1 - 0.6 * squash,
		wide = 1 + 0.55 * squash,
		size = math.min(1, (ShotLook.TUMBLE - u) / 0.12),
		move = if hit == "Player"
			then Vector3.new(8 * v, 10 * v - 24 * v * v, 3.5 * v)
			else Vector3.new(0, v - 14 * v * v, 2.5 * v),
		turn = if hit == "Player" then 14 * v else 8 * v,
	}
end

-- How much of the streak is left, 1 to 0.
function ShotLook.streak(t: number): number
	return math.clamp(1 - (t - ShotLook.FLIGHT) / ShotLook.FLAT, 0, 1)
end

return ShotLook
