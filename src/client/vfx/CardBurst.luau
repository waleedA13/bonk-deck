--!strict
-- Card powers in the world (#138): what a played card turns into, as particles on the gun, the hand and the
-- character, not pictures on the HUD. Each burst is three layers: the ink drawing (a flipbook cut from the pass 3
-- sheets by tools/art/cardfx/flipbooks.py), an additive glow behind it and a few sparks; the gun gets a short
-- light. After the burst a small lasting mark keeps being emitted until the next card, `cancel` or `stop`.
-- One pool of rigs per card and view (VfxPool): emitters only Emit, nothing is enabled while idle, and counts go
-- through VfxBudget. A card with no recipe, or with a picture not uploaded, is not `ready`: CardFx plays its
-- older look. Spec: tests/unit/client/vfx/CardBurst.spec.luau

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local VfxBudget = require(script.Parent.VfxBudget)
local VfxPool = require(script.Parent.VfxPool)

local CardBurst = {}

-- Group-owned Images (Risotto Games), drawn by tools/art/cardfx/flipbooks.py. Empty = not uploaded yet.
CardBurst.Images = {
	fb_glow = "", -- soft and round; this and the next two are shared by every card
	fb_glint = "",
	fb_burst = "", -- the impact frame's rays (CardFx)
	fb_ec_sweep = "",
	fb_ec_burn = "",
	fb_ec_coil = "",
	fb_ec_smoke = "",
	fb_ec_cracks = "",
	fb_ec_cinder = "",
	fb_zo_bolt = "",
	fb_zo_wake = "",
	fb_ms_moon = "",
	fb_ms_ring = "",
	fb_ms_rock = "",
	fb_ms_fly = "",
	fb_ms_float = "",
	fb_tj_count = "",
	fb_tj_slam = "",
	fb_tj_orbit = "",
	fb_vf_bite = "",
	fb_vf_run = "",
	fb_vf_vein = "",
	fb_vf_fangs = "",
	fb_ts_hex = "",
	fb_ts_tile = "",
	fb_ts_chip = "",
	fb_ts_armor = "",
	fb_rn_puff = "",
	fb_rn_fly = "",
	fb_rn_jet = "",
	fb_sc_hands = "",
	fb_sc_click = "",
	fb_sc_tap = "",
	fb_bm_grow = "",
	fb_bm_fly = "",
	fb_bm_slam = "",
	fb_bm_mag = "",
} :: { [string]: string }

-- White sprite from the LihFolk Asset Pack (licensed), uploaded 2026-12-13 (the id ShieldPopFx uses).
local SPARK = "rbxassetid://78038376839634" -- spark_streak

-- Sizes and speeds are authored at arm's length. The viewmodel is drawn about 0.8 studs from the camera, so your own
-- view shrinks them; on another player they grow, so the mark reads at 30 studs.
local OWN_SCALE = 0.36
local WORLD_SCALE = 2.4
local WORLD_RIGS = 5 -- every other player in a full server
-- On a phone your own card sits between the health bar, the thumbstick and the crosshair (CardFx.TOUCH_SHIFT), so what
-- is drawn round it has to fit there; what is on the gun only stays off the jump button.
local TOUCH_CARD, TOUCH_GUN = 0.5, 0.85
local LIGHT = 1.5 -- the gun light's brightness at the hit
local LIGHT_SECONDS = 0.14
local STEP = "CardBurst"

type Layer = {
	at: string, -- "card" (where the played card is held), "between" (low, between the hands) or a
	-- Viewmodel.socket name
	image: string, -- a CardBurst.Images key, or a whole asset id
	grid: boolean?, -- a 4 x 4 flipbook (1024 px) played once over the particle's life
	size: number, -- studs across, before the view's scale
	world: number?, -- times this again on another player (a glow wider than the hand is high is cut by the floor)
	shrink: boolean?, -- a spark: shrinks to nothing (default: pops 0.6, 1.15, 1 and holds)
	soft: boolean?, -- a lasting mark: fades in and out at one size, so repeats run together
	solid: boolean?, -- a lasting drawing: repeats swap without going see-through
	flash: boolean?, -- a hit that blinks: left out with Reduce Motion
	life: { number }, -- seconds, least and most
	color: { string }, -- hex, from birth to death
	props: { [string]: any }?,
}
-- How the card's face leaves the hand (CardFx)
export type Face = {
	ends: "burn" | "split",
	at: number, -- seconds after the impact frame
	seconds: number,
	rise: number?, -- how far it floats up meanwhile, in card heights
	glow: string?, -- its edge's hottest colour (default: a light tint)
}
type Recipe = {
	tint: string, -- the card's colour: its light, glow and the edge the card burns away with
	face: Face,
	layers: { [string]: Layer },
	beats: { { t: number, emit: string, count: number } }, -- seconds after the impact frame, in order
	life: number, -- the lasting mark starts this long after the impact frame
	mark: { { emit: string, count: number, every: number } },
	light: { at: string, t: number }?,
}

local ORANGE, HOT, SMOKE = "FF761C", "FFF3D6", "B9B2AE"
local WHITE = "FFFFFF" -- for a picture that has its own colours
local MARK = 1.4 -- s: a lasting mark's life. Emitted every half life, one fades in as the last fades out
local HALF = MARK / 2
local CARD_WORLD = 0.7 -- layers on the card itself: CardFx.WORLD_FACE's size over OWN_SCALE's

local function with(layer: Layer, more: { [string]: any }?): Layer
	local changes: { [string]: any } = more or {}
	for key, value in changes do
		if key == "props" then
			for property, setting in value do
				(layer.props :: any)[property] = setting
			end
		else
			(layer :: any)[key] = value
		end
	end
	return layer
end

-- One drawing with its ink, playing its flipbook once over `life` (`grid = false`: a still).
local function ink(at: string, image: string, size: number, life: number, more: { [string]: any }?): Layer
	local layer: Layer = {
		at = at,
		image = image,
		grid = true,
		size = size,
		world = if at == "card" then CARD_WORLD else nil,
		life = { life },
		color = { WHITE },
		props = { ZOffset = 0.8 },
	}
	return with(layer, more)
end

local DIM = NumberSequence.new(0.45, 1) -- light behind the drawing, not over the scene

-- The additive glow behind a drawing.
local function glow(at: string, size: number, life: number, color: { string }): Layer
	return {
		at = at,
		image = "fb_glow",
		size = size,
		world = if at == "card" then 0.8 else 0.85,
		life = { life },
		color = color,
		props = { LightEmission = 1, ZOffset = -0.3, Transparency = DIM },
	}
end

-- A lasting mark: white light art in the card's colour, or (`light = false`) a small drawing.
local function lasting(at: string, image: string, size: number, color: { string }, more: { [string]: any }?): Layer
	local layer: Layer = {
		at = at,
		image = image,
		size = size,
		soft = true,
		life = { MARK },
		color = color,
		props = { ZOffset = 0.8, LightEmission = 1, Brightness = 2 },
	}
	return with(layer, more)
end

-- Small bits thrown out of a place, slowing down as they go.
local function bits(at: string, image: string, size: number, color: { string }, more: { [string]: any }?): Layer
	local layer: Layer = {
		at = at,
		image = image,
		size = size,
		shrink = true,
		life = { 0.3, 0.5 },
		color = color,
		props = {
			Speed = NumberRange.new(2, 4.5), -- stops before it reaches the crosshair
			SpreadAngle = Vector2.new(180, 180),
			Drag = 4,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-260, 260),
			ZOffset = 0.8,
		},
	}
	return with(layer, more)
end

local STREAK = {
	LightEmission = 1,
	Rotation = NumberRange.new(0),
	RotSpeed = NumberRange.new(0),
	Orientation = Enum.ParticleOrientation.VelocityParallel,
}
local function sparks(at: string, tint: string): Layer
	return bits(at, SPARK, 0.3, { HOT, tint }, { props = STREAK })
end

-- What every card has: a glint on its face before the impact, a glow as it goes, a flash and sparks where its power
-- lands, and a soft aura there while the mark lasts.
local function base(tint: string, lands: string, own: { [string]: Layer }): { [string]: Layer }
	own.glint = lasting("card", "fb_glint", 0.5, { WHITE }, { life = { 0.16 }, world = CARD_WORLD })
	own.cardGlow = glow("card", 1.35, 0.4, { tint })
	own.landGlow = glow(lands, 1.4, 0.35, { HOT, tint })
	own.sparks = sparks(lands, tint)
	own.aura = lasting(lands, "fb_glow", 1, { tint }, { world = 0.95, props = { ZOffset = -0.3, Brightness = 0.5 } })
	return own
end
local GLINT = { t = -0.2, emit = "glint", count = 1 }
local AURA = { emit = "aura", count = 1, every = HALF }

-- Times follow the hand and gun moves of the same card (ViewmodelCard.MOVES).
local Recipes: { [string]: Recipe } = {
	-- Lightning splits the card, jumps to the gun, and both keep trailing speed.
	Zoomies = {
		tint = "16EBD4",
		face = { ends = "split", at = 0.05, seconds = 0.42 },
		life = 0.42,
		layers = base("16EBD4", "gun_body", {
			bolt = ink("card", "fb_zo_bolt", 1.5, 0.34),
			jump = ink("gun_body", "fb_zo_bolt", 1.15, 0.3, {
				world = 1.2,
				props = { Rotation = NumberRange.new(-80) }, -- along the gun
			}),
			wake = lasting(
				"gun_body",
				"fb_zo_wake",
				1,
				{ "D8FFFA", "16EBD4" },
				{ grid = true, props = { Brightness = 1.2 } }
			),
		}),
		beats = {
			GLINT,
			{ t = 0, emit = "bolt", count = 1 },
			{ t = 0, emit = "cardGlow", count = 1 },
			{ t = 0.16, emit = "jump", count = 1 },
			{ t = 0.16, emit = "landGlow", count = 1 },
			{ t = 0.16, emit = "sparks", count = 10 },
		},
		mark = { AURA, { emit = "wake", count = 1, every = HALF } },
		light = { at = "gun_body", t = 0.16 },
	},
	-- Gravity lets go: the card floats up in front of a moon, a ring and stones rise, the moon whips over to the gun and
	-- a small one stays there with stones circling it.
	MoonShoes = {
		tint = "AD62FF",
		face = { ends = "burn", at = 0.28, seconds = 0.26, rise = 0.14 },
		life = 0.5,
		layers = base("AD62FF", "gun_body", {
			moon = ink("card", "fb_ms_moon", 1.05, 0.36, { grid = false, world = 1, props = { ZOffset = -0.15 } }),
			ring = ink("card", "fb_ms_ring", 1.05, 0.45, { world = 0.9 }),
			fly = ink("between", "fb_ms_fly", 1.4, 0.2),
			rocks = bits("card", "fb_ms_rock", 0.3, { WHITE }, {
				world = CARD_WORLD,
				life = { 0.6, 0.9 },
				props = { Speed = NumberRange.new(1.5, 3), Acceleration = Vector3.new(0, 5, 0) },
			}),
			-- a crescent with stones circling it, over the gun
			float = lasting("gun_body", "fb_ms_float", 0.8, { WHITE }, {
				solid = true,
				grid = true,
				world = 1.5,
				props = { LightEmission = 0.3, Brightness = 1 },
			}),
		}),
		beats = {
			GLINT,
			{ t = 0, emit = "moon", count = 1 },
			{ t = 0, emit = "cardGlow", count = 1 },
			{ t = 0.05, emit = "ring", count = 1 },
			{ t = 0.08, emit = "rocks", count = 5 },
			{ t = 0.28, emit = "fly", count = 1 },
			{ t = 0.45, emit = "landGlow", count = 1 },
			{ t = 0.45, emit = "sparks", count = 8 },
		},
		mark = {
			AURA,
			{ emit = "float", count = 1, every = HALF },
		},
		light = { at = "gun_body", t = 0.45 },
	},
	-- Three slams counted on the card, then three balls circle the hand: the jumps you have.
	TripleJump = {
		tint = "FFD21C",
		face = { ends = "burn", at = 0.36, seconds = 0.18 },
		life = 0.48,
		layers = base("FFD21C", "off_hand", {
			count = ink("card", "fb_tj_count", 0.95, 0.56),
			slam = ink("card", "fb_tj_slam", 0.85, 0.1, { grid = false, flash = true, props = { ZOffset = 0.4 } }),
			last = ink("card", "fb_tj_slam", 1.3, 0.2, { grid = false, flash = true, props = { ZOffset = 0.4 } }),
			orbit = lasting("off_hand", "fb_tj_orbit", 0.8, { WHITE }, {
				solid = true,
				grid = true,
				props = { LightEmission = 0.3, Brightness = 1 },
			}),
		}),
		beats = {
			GLINT,
			{ t = 0.03, emit = "count", count = 1 },
			{ t = 0.03, emit = "cardGlow", count = 1 },
			{ t = 0.05, emit = "slam", count = 1 },
			{ t = 0.19, emit = "slam", count = 1 },
			{ t = 0.33, emit = "last", count = 1 },
			{ t = 0.33, emit = "sparks", count = 10 },
			{ t = 0.36, emit = "landGlow", count = 1 },
		},
		mark = { AURA, { emit = "orbit", count = 1, every = HALF } },
		light = { at = "off_hand", t = 0.33 },
	},
	-- The card grows a mouth and bites; the red runs to the gun, which keeps its veins and grows fangs.
	VampireFangs = {
		tint = "FF2768",
		face = { ends = "burn", at = 0.17, seconds = 0.2 },
		life = 0.42,
		layers = base("FF2768", "gun_body", {
			bite = ink("card", "fb_vf_bite", 1.1, 0.4),
			run = ink("between", "fb_vf_run", 1, 0.26, { -- larger, its longest vein touches the crosshair
				world = 1.35,
				props = { Rotation = NumberRange.new(75) }, -- drawn growing up: lies toward the gun
			}),
			vein = lasting(
				"gun_body",
				"fb_vf_vein",
				0.95,
				{ "FF2768" },
				{ props = { Brightness = 1.2, LightEmission = 0.5 } }
			),
			fangs = lasting("gun_muzzle", "fb_vf_fangs", 0.55, { WHITE }, {
				solid = true,
				grid = true,
				props = { LightEmission = 0, Brightness = 1 },
			}),
		}),
		beats = {
			GLINT,
			{ t = 0, emit = "bite", count = 1 },
			{ t = 0, emit = "cardGlow", count = 1 },
			{ t = 0.1, emit = "run", count = 1 },
			{ t = 0.28, emit = "landGlow", count = 1 },
			{ t = 0.28, emit = "sparks", count = 10 },
		},
		mark = {
			AURA,
			{ emit = "vein", count = 1, every = HALF },
			{ emit = "fangs", count = 1, every = HALF },
		},
		light = { at = "gun_body", t = 0.28 },
	},
	-- The card burns away in the hand, a sweep of fire runs from the hand to the gun and coils round it, and the gun
	-- keeps glowing cracks and smoke at its back.
	ExtraCrispy = {
		tint = ORANGE,
		face = { ends = "burn", at = 0, seconds = 0.34, glow = "FFC21A" },
		life = 0.45,
		layers = base(ORANGE, "gun_body", {
			burn = ink("card", "fb_ec_burn", 1, 0.42, {
				world = 1, -- bigger on another player: they have to see who burns
				props = { ZOffset = 0.15, Rotation = NumberRange.new(9) },
			}),
			cinders = bits("card", "fb_ec_cinder", 0.3, { HOT, ORANGE }, {
				world = CARD_WORLD,
				life = { 0.4, 0.65 },
				props = { SpreadAngle = Vector2.new(70, 70), Acceleration = Vector3.new(0, 4, 0), LightEmission = 0.4 },
			}),
			sweep = ink("between", "fb_ec_sweep", 1.1, 0.3, { world = 1.3 }),
			coil = ink(
				"gun_body",
				"fb_ec_coil",
				0.95,
				0.45,
				{ world = 1.4, props = { RotSpeed = NumberRange.new(30, 60) } }
			),
			cracks = lasting("gun_body", "fb_ec_cracks", 0.85, { ORANGE, "E8330A" }, { world = 1.4 }),
			flecks = bits("gun_body", "fb_ec_cinder", 0.16, { HOT, ORANGE }, {
				life = { 0.7, 1.1 },
				props = {
					Speed = NumberRange.new(0.4, 0.9),
					SpreadAngle = Vector2.new(60, 60),
					Acceleration = Vector3.new(0, 1, 0),
					Drag = 0,
					LightEmission = 0.6,
				},
			}),
			smoke = lasting("gun_back", "fb_ec_smoke", 0.26, { SMOKE }, {
				grid = true,
				life = { 1.2 },
				props = { -- drawn tall and thin, so it curls up like a wisp
					Squash = NumberSequence.new(0.9),
					Speed = NumberRange.new(0.9, 1.2),
					SpreadAngle = Vector2.new(8, 8),
					LightEmission = 0,
					Brightness = 1,
					ZOffset = 0,
				},
			}),
		}),
		beats = {
			GLINT,
			{ t = 0.02, emit = "burn", count = 1 },
			{ t = 0.02, emit = "cardGlow", count = 1 },
			{ t = 0.04, emit = "cinders", count = 10 },
			{ t = 0.12, emit = "sweep", count = 1 },
			{ t = 0.3, emit = "coil", count = 1 },
			{ t = 0.3, emit = "landGlow", count = 1 },
			{ t = 0.3, emit = "sparks", count = 10 },
		},
		mark = {
			AURA,
			{ emit = "cracks", count = 1, every = HALF },
			{ emit = "flecks", count = 1, every = 0.35 },
			{ emit = "smoke", count = 1, every = 1 },
		},
		light = { at = "gun_body", t = 0.3 },
	},
	-- The card cracks into hexagons that fly off and lock onto the arm; the hexagons keep glowing there.
	ThiccSkin = {
		tint = "17B7FF",
		face = { ends = "burn", at = 0.06, seconds = 0.26 },
		life = 0.5,
		layers = base("17B7FF", "off_hand", {
			crack = ink("card", "fb_ts_hex", 1.1, 0.15, {
				grid = false,
				color = { WHITE, "17B7FF" },
				props = { LightEmission = 1, Brightness = 3 },
			}),
			tiles = bits("card", "fb_ts_tile", 0.36, { WHITE }, {
				world = CARD_WORLD,
				props = { Acceleration = Vector3.new(0, -8, 0) },
			}),
			chips = bits("card", "fb_ts_chip", 0.32, { WHITE }, { world = CARD_WORLD }),
			armor = ink("off_hand", "fb_ts_armor", 1, 0.6),
			plates = lasting("off_hand", "fb_ts_hex", 0.75, { "BDEBFF", "17B7FF" }),
		}),
		beats = {
			GLINT,
			{ t = 0, emit = "crack", count = 1 },
			{ t = 0, emit = "cardGlow", count = 1 },
			{ t = 0.05, emit = "tiles", count = 5 },
			{ t = 0.05, emit = "chips", count = 8 },
			{ t = 0.1, emit = "armor", count = 1 },
			{ t = 0.3, emit = "landGlow", count = 1 }, -- the arm's second clank
		},
		mark = {
			AURA,
			{ emit = "plates", count = 1, every = HALF },
		},
		light = { at = "off_hand", t = 0.3 },
	},
	-- The card pops into a smoke ring, a rocket flies out of it into the gun, and the gun's back end stays lit.
	RocketNoodles = {
		tint = "7FE31B",
		face = { ends = "burn", at = 0, seconds = 0.14 },
		life = 0.34,
		layers = base("7FE31B", "gun_back", {
			puff = ink("card", "fb_rn_puff", 1.05, 0.36, { world = 0.9 }),
			fly = ink("between", "fb_rn_fly", 1.9, 0.26),
			jet = lasting("gun_back", "fb_rn_jet", 0.55, { WHITE }, {
				solid = true,
				grid = true,
				world = 2.5,
				props = { LightEmission = 0.2, Brightness = 1, Rotation = NumberRange.new(20) },
			}),
		}),
		beats = {
			GLINT,
			{ t = 0, emit = "puff", count = 1 },
			{ t = 0, emit = "cardGlow", count = 1 },
			{ t = 0.06, emit = "fly", count = 1 },
			{ t = 0.28, emit = "landGlow", count = 1 },
			{ t = 0.28, emit = "sparks", count = 10 },
		},
		mark = { { emit = "jet", count = 1, every = HALF } },
		light = { at = "gun_back", t = 0.28 },
	},
	-- Three big cursors punch the card in turn until it pops; one keeps tapping at the trigger.
	SpamClicker = {
		tint = "FFBE1E",
		face = { ends = "burn", at = 0.33, seconds = 0.2 },
		life = 0.5,
		layers = base("FFBE1E", "gun_body", {
			hands = ink("card", "fb_sc_hands", 1.2, 0.42, { world = 0.9 }),
			click = ink("card", "fb_sc_click", 0.8, 0.07, { grid = false, flash = true }),
			pop = ink("card", "fb_sc_click", 1.1, 0.16, { grid = false, flash = true }),
			tap = lasting(
				"wrist",
				"fb_sc_tap",
				0.8,
				{ WHITE },
				{ grid = true, solid = true, props = { LightEmission = 0, Brightness = 1 } }
			),
		}),
		beats = {
			GLINT,
			{ t = 0, emit = "hands", count = 1 },
			{ t = 0, emit = "cardGlow", count = 1 },
			{ t = 0.03, emit = "click", count = 1 },
			{ t = 0.15, emit = "click", count = 1 },
			{ t = 0.27, emit = "click", count = 1 },
			{ t = 0.33, emit = "pop", count = 1 },
			{ t = 0.36, emit = "landGlow", count = 1 },
			{ t = 0.36, emit = "sparks", count = 10 },
		},
		mark = { AURA, { emit = "tap", count = 1, every = HALF } },
		light = { at = "gun_body", t = 0.36 },
	},
	-- The card puffs up into a magazine that swings under the aim and slams into the gun, huge for a moment; a small one
	-- stays there.
	BiggerMag = {
		tint = "FFBE1E",
		face = { ends = "burn", at = 0, seconds = 0.16 },
		life = 0.62,
		layers = base("FFBE1E", "magazine", {
			grow = ink("card", "fb_bm_grow", 0.8, 0.13),
			fly = ink("between", "fb_bm_fly", 1.4, 0.18),
			slam = ink("gun_body", "fb_bm_slam", 1, 0.45, { world = 1.3, props = { ZOffset = 1.3 } }),
			mag = lasting("magazine", "fb_bm_mag", 0.7, { WHITE }, {
				solid = true,
				world = 1.4,
				props = { LightEmission = 0, Brightness = 1 },
			}),
		}),
		beats = {
			GLINT,
			{ t = 0, emit = "cardGlow", count = 1 },
			{ t = 0, emit = "grow", count = 1 },
			{ t = 0.12, emit = "fly", count = 1 },
			{ t = 0.28, emit = "slam", count = 1 },
			{ t = 0.28, emit = "landGlow", count = 1 },
			{ t = 0.28, emit = "sparks", count = 10 },
		},
		mark = {
			AURA,
			{ emit = "mag", count = 1, every = HALF },
		},
		light = { at = "magazine", t = 0.28 },
	},
}
CardBurst.Recipes = Recipes

local function key(a: number, b: number): NumberSequenceKeypoint
	return NumberSequenceKeypoint.new(a, b)
end
-- Anticipation, hit, follow-through: nothing here switches straight on or off.
local FADE = NumberSequence.new({ key(0, 0), key(0.75, 0), key(0.9, 0.5), key(1, 1) })
local SOFT = NumberSequence.new({ key(0, 1), key(0.5, 0), key(1, 1) })
-- Emitted every half life: the next one is fully there before this one goes
local SOLID = NumberSequence.new({ key(0, 1), key(0.08, 0), key(0.6, 0), key(0.68, 1), key(1, 1) })

local function emitter(name: string, layer: Layer, own: boolean, phone: boolean): ParticleEmitter
	local scale = if own then OWN_SCALE else WORLD_SCALE
	if own and phone then
		scale *= if layer.at == "card" then TOUCH_CARD else TOUCH_GUN
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Rate = 0
	e.Speed = NumberRange.new(0)
	e.LightInfluence = 0
	e.Lifetime = NumberRange.new(layer.life[1], layer.life[2] or layer.life[1])
	e.Color = ColorSequence.new(Color3.fromHex(layer.color[1]), Color3.fromHex(layer.color[2] or layer.color[1]))
	local size = layer.size * scale * (if own then 1 else layer.world or 1)
	e.Size = if layer.shrink
		then NumberSequence.new({ key(0, size * 0.2), key(0.12, size), key(1, 0) })
		elseif layer.soft then NumberSequence.new(size)
		else NumberSequence.new({ key(0, size * 0.6), key(0.18, size * 1.15), key(0.4, size), key(1, size) })
	e.Transparency = if layer.solid then SOLID elseif layer.soft then SOFT else FADE
	e.Texture = CardBurst.Images[layer.image] or layer.image
	if layer.grid then
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.FlipbookBlendFrames = false -- drawn frames, held: blending shows two at once
	end
	local props: { [string]: any } = layer.props or {}
	for property, value in props do
		(e :: any)[property] = value
	end
	e.Speed = NumberRange.new(e.Speed.Min * scale, e.Speed.Max * scale)
	e.Acceleration *= scale
	e.ZOffset *= scale
	if not own then -- never far enough toward you to show through a wall; a lasting mark would give a hider away
		e.ZOffset = math.min(e.ZOffset, if layer.soft then 0.5 else 2)
	end
	return e
end

-- Whether `cardId` has a recipe whose pictures can all be drawn.
function CardBurst.ready(cardId: string): boolean
	local recipe = Recipes[cardId]
	if recipe == nil then
		return false
	end
	for _, layer in recipe.layers do
		if CardBurst.Images[layer.image] == "" then
			return false
		end
	end
	return CardBurst.Images.fb_burst ~= ""
end

-- The most particles one play of `cardId` has alive at once at this detail: its whole burst plus its mark.
function CardBurst.live(cardId: string, detail: number): number
	local recipe = Recipes[cardId]
	local total = 0
	for _, beat in recipe.beats do
		total += VfxBudget.count(beat.count, detail)
	end
	for _, mark in recipe.mark do
		local life = recipe.layers[mark.emit].life
		total += VfxBudget.count(mark.count, detail) * math.ceil((life[2] or life[1]) / mark.every)
	end
	return total
end

type Active = {
	rig: VfxPool.Rig,
	recipe: Recipe,
	own: boolean,
	at: number, -- os.clock() of the impact frame
	beat: number, -- the next beat to emit
	marks: { number }, -- per mark, when it is next emitted
	detail: number,
	calm: boolean, -- Reduce Motion: no light flash, no blinking hits
	where: (string) -> Vector3?,
}

local folder: Folder? = nil
local pools: { [string]: VfxPool.Pool } = {}
local places: { [Part]: { [string]: Attachment } } = {}
local lights: { [Part]: PointLight } = {}
local active: { [BasePart]: Active } = {}
local stepping = false

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function pool(cardId: string, own: boolean): VfxPool.Pool
	local parent = folder
	if parent == nil or parent.Parent == nil then
		table.clear(pools)
		table.clear(places)
		table.clear(lights)
		local made = Instance.new("Folder")
		made.Name = "CardBurstFx"
		made.Parent = Workspace
		folder = made
		parent = made
	end
	local phone = own and touch()
	local name = cardId .. (if phone then "OwnTouch" elseif own then "Own" else "World")
	local found = pools[name]
	if found then
		return found
	end
	local recipe = Recipes[cardId]
	local made = VfxPool.new(name, if own then 1 else WORLD_RIGS, function(attachment: Attachment)
		local part = attachment.Parent :: Part
		local at: { [string]: Attachment } = {}
		local emitters: { [string]: ParticleEmitter } = {}
		for layerName, layer in recipe.layers do
			local socket: Attachment = at[layer.at] or Instance.new("Attachment")
			socket.Name = layer.at
			socket.Parent = part
			at[layer.at] = socket
			local e = emitter(layerName, layer, own, phone)
			e.Parent = socket
			emitters[layerName] = e
		end
		local flash = recipe.light
		if flash and at[flash.at] then
			local light = Instance.new("PointLight")
			light.Brightness = 0
			light.Range = 6
			light.Color = Color3.fromHex(recipe.tint)
			light.Shadows = false
			light.Parent = at[flash.at]
			lights[part] = light
		end
		places[part] = at
		return emitters
	end, parent :: Folder)
	-- In your own view the particles ride the gun as you turn; on another player they are left behind in the world
	if own then
		for _, rig in made.rigs do
			for _, e in rig.emitters do
				e.LockedToPart = true
			end
		end
	end
	pools[name] = made
	return made
end

-- Loads every picture and builds the effects, one a frame, so a card's first play has them. Yields.
function CardBurst.preload()
	local list = {}
	local ids = table.clone(CardBurst.Images)
	ids.spark = SPARK
	for _, id in ids do
		if id ~= "" then
			local label = Instance.new("ImageLabel") -- a bare id can report Failure (CardArt)
			label.Image = id
			table.insert(list, label)
		end
	end
	ContentProvider:PreloadAsync(list)
	for cardId in Recipes do
		if CardBurst.ready(cardId) then
			pool(cardId, true)
			task.wait()
			pool(cardId, false)
			task.wait()
		end
	end
end

-- Ends `root`'s burst and lasting mark.
function CardBurst.cancel(root: BasePart)
	local a = active[root]
	if a == nil then
		return
	end
	active[root] = nil
	a.rig.busyUntil = -math.huge
	for _, e in a.rig.emitters do
		e:Clear()
	end
	local light = lights[a.rig.part]
	if light then
		light.Brightness = 0
	end
	if next(active) == nil and stepping then
		stepping = false
		RunService:UnbindFromRenderStep(STEP)
	end
end

-- Moves and emits one play as of `now`; returns how many particles it emitted. A place that is not on screen (the gun
-- put away, the card let go) draws nothing: its beats and marks pass by.
local function advance(root: BasePart, a: Active, now: number): number
	if not root:IsDescendantOf(Workspace) then -- a respawned character is unparented with its parts still inside it
		CardBurst.cancel(root)
		return 0
	end
	local camera = Workspace.CurrentCamera
	local part, recipe, emitted = a.rig.part, a.recipe, 0
	local light, flash = lights[part], recipe.light
	local t = now - a.at
	-- Another player's particles stay where they were emitted: with only marks left, there is nothing to do until one
	-- is due
	if not a.own and t > recipe.life and a.beat > #recipe.beats and (not light or light.Brightness == 0) then
		local due = false
		for i in recipe.mark do
			due = due or now >= (a.marks[i] or 0)
		end
		if not due then
			return 0
		end
	end
	part.CFrame = if a.own and camera then camera.CFrame else root.CFrame
	local seen: { [string]: boolean } = {}
	for name, socket in places[part] do
		local position = a.where(name)
		if position then
			socket.WorldPosition = position
			seen[name] = true
		end
	end
	local function emit(name: string, count: number)
		if seen[recipe.layers[name].at] then
			a.rig.emitters[name]:Emit(count)
			emitted += count
		end
	end
	while a.beat <= #recipe.beats and t >= recipe.beats[a.beat].t do
		local beat = recipe.beats[a.beat]
		-- a beat long past (a stall) is dropped, not drawn late
		if t - beat.t < 0.5 and not (a.calm and recipe.layers[beat.emit].flash) then
			emit(beat.emit, VfxBudget.count(beat.count, a.detail))
		end
		a.beat += 1
	end
	if light and flash then
		local since = t - flash.t
		light.Brightness = if a.calm
				or not seen[flash.at]
				or since < 0
				or since > LIGHT_SECONDS
			then 0
			else LIGHT * (1 - since / LIGHT_SECONDS)
	end
	if t >= recipe.life then
		local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else nil
		local ok, detail = VfxBudget.decide(distance, a.own, VfxBudget.quality(touch()))
		for i, mark in recipe.mark do
			if now >= (a.marks[i] or 0) then
				a.marks[i] = now + mark.every
				if ok then
					emit(mark.emit, VfxBudget.count(mark.count, detail))
				end
			end
		end
	end
	return emitted
end

-- For the spec: one step of `root`'s play, `seconds` after its impact frame.
function CardBurst.stepAt(root: BasePart, seconds: number): number
	local a = active[root]
	return if a then advance(root, a, a.at + seconds) else 0
end

local function step()
	local now = os.clock()
	for root, a in active do
		advance(root, a, now)
	end
end

local WORLD_CARD_UP = Vector3.new(0, 1.15, 0) -- the burning card stands over the hand (CardFx.WORLD_FACE_UP)
local WORLD_PARTS: { [string]: string } = {
	card = "LeftHand",
	off_hand = "LeftHand",
	gun_body = "RightHand",
	gun_back = "RightHand",
	gun_muzzle = "RightHand",
	magazine = "RightHand",
	wrist = "RightHand",
}

-- Whether another player's card play is close enough to draw.
function CardBurst.near(root: BasePart): boolean
	local camera = Workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else nil
	return (VfxBudget.decide(distance, false, VfxBudget.quality(touch())))
end

-- Plays `cardId`'s power for the character whose root part is `root`, with the impact frame `delay` seconds
-- from now. `where` gives each place in your own view (nil for a place that is not on screen); another player's
-- are their hands.
-- shortcut: the lasting mark is the last played card's and stays until the next card, cancel or stop; upgrade
-- when the play-card event (week 2) says which cards are still working. A respawn drops it too, and a play too far away
-- to draw leaves no mark.
function CardBurst.play(cardId: string, root: BasePart, own: boolean, delay: number, where: ((string) -> Vector3?)?)
	if not CardBurst.ready(cardId) then
		return
	end
	CardBurst.cancel(root)
	local camera = Workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else nil
	local ok, detail = VfxBudget.decide(distance, own, VfxBudget.quality(touch()))
	local now = os.clock()
	local rig = if ok then VfxPool.acquire(pool(cardId, own), now, math.huge, own) else nil
	if rig == nil then
		return
	end
	if not own and camera then
		-- Seen from the front their gun hand is on your left: turn what flies there round, so it goes the right way
		local front = root.CFrame:PointToObjectSpace(camera.CFrame.Position).Z < 0
		for name, layer in Recipes[cardId].layers do
			if layer.at == "between" then
				local drawn = (layer.props and (layer.props :: any).Rotation or NumberRange.new(0)) :: NumberRange
				rig.emitters[name].Rotation = NumberRange.new(drawn.Min + (if front then 180 else 0))
			end
		end
	end
	active[root] = {
		rig = rig,
		recipe = Recipes[cardId],
		own = own,
		at = now + delay,
		beat = 1,
		marks = {},
		detail = detail,
		calm = GuiService.ReducedMotionEnabled,
		where = where or function(name: string): Vector3?
			local character = root.Parent
			local part = character and character:FindFirstChild(WORLD_PARTS[name] or "")
			local at = if part and part:IsA("BasePart") then part.Position else root.Position
			return if name == "card" then at + WORLD_CARD_UP else at
		end,
	}
	if not stepping and RunService:IsClient() then -- CI runs the spec on a server, which has no render steps
		stepping = true
		-- After the camera and the viewmodel have moved, so the particles sit on this frame's gun
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Last.Value, step)
	end
end

-- Ends every burst and mark (match end).
function CardBurst.stop()
	for root in active do
		CardBurst.cancel(root)
	end
end

return CardBurst
