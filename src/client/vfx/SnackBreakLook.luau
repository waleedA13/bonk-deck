--!strict
-- Snack Break (#207) while it heals: a biscuit a second, whole, then bitten, and a heart. Only the times, places and
-- sizes; SnackBreakFx draws them. Places and sizes are in biscuit widths from beside the chest, x away from the body.
-- Pure. Spec: tests/unit/client/vfx/SnackBreakLook.spec.luau

local SnackBreakLook = {}

SnackBreakLook.LOOP = 1 -- seconds a biscuit, two of the server's steps of health
SnackBreakLook.BITE = 0.3 -- seconds into it
SnackBreakLook.WAIT = 0.2 -- seconds from the first health to the others' first biscuit: bites then fall on every other step
SnackBreakLook.HIP = 1.3 -- studs below the chest, where the others' biscuit comes from
SnackBreakLook.EDGE = Color3.fromRGB(101, 245, 138)

local WIDE = 1.44 -- studs, for others
local UP, READY = 0.1, 0.28 -- seconds: popped up, at the chest
local GO = 0.95 -- seconds: it shrinks away from here on
local FLASH_IN, FLASH_OUT, FLASH = 0.06, 0.4, 0.5
local BITTEN_AT = Vector2.new(0.23, 0.28) -- the middle of the bite

-- `turn`: degrees, seen from the front. `fade`: 0 there, 1 gone
export type Piece = { name: string, x: number, y: number, size: number, turn: number, fade: number }

local CRUMBS = table.freeze({
	{ name = "CrumbPink", to = Vector2.new(-0.03, 0.66), size = 0.14, turn = -105, ends = 0.46 },
	{ name = "CrumbGold", to = Vector2.new(0.85, 0.43), size = 0.16, turn = 135, ends = 0.49 },
	{ name = "CrumbCream", to = Vector2.new(0.72, -0.08), size = 0.13, turn = 180, ends = 0.52 },
})

local function share(t: number, from: number, to: number): number
	return math.clamp((t - from) / (to - from), 0, 1)
end

local function out(u: number): number
	return 1 - (1 - u) ^ 2
end

local lerp = math.lerp

-- What there is `t` seconds into a biscuit. `hip`: how far below the chest it comes from. `few`: without the crumbs
-- and the glint, for far away.
function SnackBreakLook.pieces(t: number, hip: number, few: boolean): { Piece }
	local pieces: { Piece } = {}
	local function add(name: string, x: number, y: number, size: number, turn: number, fade: number)
		table.insert(pieces, { name = name, x = x, y = y, size = size, turn = turn, fade = fade })
	end
	if t >= SnackBreakLook.LOOP then
		return pieces
	elseif t < SnackBreakLook.BITE then
		local pop, rise = out(share(t, 0, UP)), out(share(t, UP, READY))
		add("Biscuit", 0, hip * (rise - 1), lerp(0.75, 1.1, pop) - 0.1 * rise, lerp(-16, -8, pop) + 8 * rise, 0)
		return pieces
	end
	local going = share(t, GO, SnackBreakLook.LOOP)
	local size, jump = 1 - 0.25 * going, out(share(t, 0.3, 0.35))
	add("Bitten", 0, 0, size, 0, going)
	add(
		"Heart",
		lerp(0.3, 0.4, jump),
		lerp(0.58, 0.94, jump),
		0.875 * lerp(1.15, 1, jump) * size,
		10 * (jump - 1),
		going
	)
	if few then
		return pieces
	end
	if t < 0.36 then
		add("Glint", BITTEN_AT.X, BITTEN_AT.Y, 0.24 * (1 - share(t, 0.33, 0.36)), 12, 0)
	end
	for _, crumb in CRUMBS do
		local u = share(t, SnackBreakLook.BITE, crumb.ends)
		if u < 1 then
			local at = BITTEN_AT:Lerp(crumb.to, u)
			add(crumb.name, at.X, at.Y + 0.72 * u * (1 - u), crumb.size * (1 - 0.4 * u), crumb.turn * u, u ^ 3)
		end
	end
	return pieces
end

-- How wide a biscuit is, in studs: more from afar, so a phone still shows it.
function SnackBreakLook.wide(distance: number): number
	return WIDE * math.clamp(distance / 16, 1, 2)
end

-- Where your own biscuit is in its second: it waits whole until your health comes and the bite falls on that very frame.
-- `up`: seconds since it came up. `bitten`: seconds since the bite, if there was one.
function SnackBreakLook.mine(up: number, bitten: number?): number
	return if bitten then SnackBreakLook.BITE + bitten else math.min(up, READY)
end

-- How strong the green edge of your screen is, `t` seconds after your healing began.
function SnackBreakLook.edge(t: number): number
	return FLASH * math.min(share(t, 0, FLASH_IN), 1 - share(t, FLASH_IN, FLASH_OUT))
end

return SnackBreakLook
