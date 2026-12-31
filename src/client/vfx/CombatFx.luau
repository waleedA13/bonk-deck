--!strict
-- Placeholder fire and hit effects (#7), client only. They stand in until the weapon (#4), its model (#8) and the
-- real hit feedback (#23) land, and they key off the combat payloads, not the weapon:
--   playShot(Types.FirePayload): a foam puff at the shot's origin, facing the shot.
--   playHit(Types.HitLandedPayload): a flat white splat, foam and confetti where the server says the hit landed,
--     your own a little lower on the screen, clear of the hit marker's X.
--   playWall(where a shot ended on a wall): a popcorn puff (#311).
--   playHeadshot(top of the head): hot sparks shooting up off the head (#115), in place of playHit's burst.
-- All ages (HANDOFF Known issues): foam and confetti only, never red. The spec checks every tint; a drawn
-- picture (the headshot's spark) brings its own colours.
-- Cheap by construction: two fixed pools (VfxPool), bursts only, short lives, the phone budget (VfxBudget), and
-- the worst case (every rig busy at full quality) is under the phone's live-particle cap (spec).
-- Foam and puffs use a soft sprite of the engine, confetti our outlined star, the flashes our splat.
-- Spec: tests/unit/client/vfx/CombatFx.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local PistolFx = require(script.Parent.PistolFx)
local VfxBudget = require(script.Parent.VfxBudget)
local VfxPool = require(script.Parent.VfxPool)

local CombatFx = {}

CombatFx.FOLDER_NAME = "BonkFx"
-- First person (#60): an effect closer than this to the camera fills the screen. Your own muzzle puff moves out to
-- where a held gun would be; a hit on you this close is skipped (the HUD shows it), any other hit moves out to this
-- distance along the same line, so a hit you land point blank still shows.
CombatFx.MIN_CAMERA_DISTANCE = 3 -- studs
CombatFx.VIEW_MAX = 0.14 -- of the view's height: the widest a wall puff or a hit's splat is drawn, like the shot itself
local WALL_SIZE = 2 -- the wall puff's picture at its biggest; the cloud fills nine tenths of it
local SPLAT_SIZE = 2 -- the same for a hit's splat, whose spikes fill nine tenths of it
local HEAVY = 1.3 -- times as big: the splat of a heavy hit
local RING_SIZE = 6.5 -- a heavy hit's ring, opened all the way
local RING_VIEW = 0.32 -- of the view's height: the widest that ring is drawn. Unheld it was three times as high as the screen at 3 studs.
local BELOW = 0.35 -- times SPLAT_SIZE, how far your own hit's splat sits under the hit marker's X. At none both ran into one white clump (Studio, Galaxy A06).
local MUZZLE_SIZE = 0.64 -- a shot's splat at its biggest
local OWN_VIEW = 0.2 -- of the view's height: your own shot's splat. A quarter reaches the crosshair from the noodle's muzzle.
CombatFx.GUN_SIDE = Vector3.new(0.9, -0.7, 0) -- studs right and down from the crosshair, in camera space
-- With the held weapon showing (#82) your puff goes on the line from the camera through its muzzle, so it sits on the
-- muzzle on screen; the 2x last noodle's puff comes closer and is drawn a bit bigger.
CombatFx.BOOSTED_DISTANCE = 2.2 -- studs
local BOOSTED = 1.15 -- times as big

-- How far a headshot's longest spark gets from the top of the head (spec): HeadshotFx.sparkScale fits it to the screen.
CombatFx.SPARK_REACH = 2.87 -- studs

export type Burst = {
	name: string,
	still: boolean?, -- true: plays only under Reduce Motion, in place of the recipe's other bursts
	image: string?, -- key in CombatFx.Images: once that id is set it replaces props.Texture (with imageProps)
	imageProps: { [string]: any }?,
	tilt: number?, -- shoots out this many degrees right of straight up
	wing: number?, -- the tilt on a short screen, where a fan would go up behind the player row
	start: number?, -- studs along the tilt that it starts from
	short: boolean?, -- true: plays only on a short screen
	count: number, -- particles at full quality
	lifetime: NumberRange,
	colors: { Color3 }, -- one colour, or a start and end colour over the particle's life
	props: { [string]: any }, -- other ParticleEmitter properties
}

export type Recipe = {
	life: number, -- seconds a rig stays busy; every burst's lifetime fits inside it
	pool: number, -- rigs: at most this many of the effect at once
	bursts: { Burst },
}

local WHITE = UiStyle.Colors.Text
local W = UiStyle.World

local function ns(a: number, b: number): NumberSequence
	return NumberSequence.new(a, b)
end

local FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.7, 0.1),
	NumberSequenceKeypoint.new(1, 1),
})

-- Little stars with an ink edge, which reads on the cream floor. The engine's default sparkle in ink looked like hairs.
local function confetti(name: string, color: Color3, count: number): Burst
	return {
		name = name,
		image = "HeadStar",
		count = count,
		lifetime = NumberRange.new(0.35, 0.5),
		colors = { color },
		props = {
			Speed = NumberRange.new(10, 18),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -35, 0),
			Drag = 3,
			Size = ns(0.35, 0.25),
			Squash = ns(0.6, -0.4), -- flat flecks that flutter
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-400, 400),
			Transparency = FADE,
		},
	}
end

-- A soft round puff that ships with the engine (no upload, no licence), so foam reads as foam, not the default
-- sparkle. A custom foam texture replaces it later.
CombatFx.SOFT_SPRITE = "rbxasset://textures/particles/smoke_main.dds"
-- The heavy hit's ring (#23) uses the engine's own shock-ring sprite until the drawn impact_ring is approved and uploaded.
-- Uploaded texture ids (our own drawings, in the group). Empty: the built-in sprites below are used.
CombatFx.Images = {
	Splat = "rbxassetid://86475513777331", -- hit_splat_16.png, 4x4 flipbook: a white flash, a spiky splat, five wedges flying out, three slivers
	Ring = "", -- impact_ring.png
	Burst = "rbxassetid://79375426061767", -- headshot_burst.png, our flat spiky shape
	-- A VelocityParallel particle flies with its picture's right edge first (Studio, 2026-12-23; the docs don't say).
	Spark = "rbxassetid://135674992235632", -- headshot_spark_sharper.png, a bright dart with its point to the right
	Popcorn = "rbxassetid://73007472041170", -- popcorn_puff_4.png, 2x2 flipbook: a cream cloud with an ink edge pops, breaks into three, last crumbs
	HeadStar = "rbxassetid://113966921457962", -- headshot_star.png, white with an ink edge
}
CombatFx.RING_SPRITE = "rbxasset://textures/particles/explosion01_shockwave_main.dds"

-- The flat comic splat of a hit or a shot (#311). It repeats its strongest picture, so that shows longest. White with an
-- ink edge and no glow, so it reads on the cream floor; long to the sides, so a body hit leaves the face free.
local function splat(seconds: number, first: number, last: number): Burst
	return {
		name = "Flash",
		image = "Splat",
		imageProps = {
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		},
		count = 1,
		lifetime = NumberRange.new(seconds),
		colors = { WHITE },
		props = {
			Speed = NumberRange.new(0),
			Size = ns(first, last),
			Rotation = NumberRange.new(-6, 6),
			ZOffset = 1,
		},
	}
end

-- Bold speed lines flying out: the flat spiky shape stretched along its flight. `zOffset` puts them behind the body.
local function streak(name: string, color: Color3, count: number, size: number, zOffset: number): Burst
	return {
		name = name,
		image = "Burst",
		count = count,
		lifetime = NumberRange.new(0.1, 0.18),
		colors = { color },
		props = {
			Speed = NumberRange.new(56, 84),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 10,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, size, size * 0.25), -- a quarter shorter or longer each
				NumberSequenceKeypoint.new(1, size * 0.2, size * 0.05),
			}),
			Squash = ns(-2.8, -2.8), -- VelocityParallel: negative is long along the flight, positive is across it
			ZOffset = zOffset,
		},
	}
end

-- One of a headshot's sparks: `reach` times the usual length and speed. The picture is a long thin dart stored square;
-- Squash pulls it back out along the flight. It brings its own colours, hence the white. Longest a frame in, then it
-- shrinks to nothing: a slow end left bits hanging in the air.
local function spark(name: string, tilt: number, wing: number, reach: number, life: number): Burst
	local size, squash = {}, {}
	for i, key in
		{
			{ 0, 0.72, 0.95 },
			{ 0.11, 1.1, 1.05 },
			{ 0.27, 1, 1 },
			{ 0.45, 0.92, 0.98 },
			{ 0.7, 0.55, 0.85 },
			{ 1, 0.05, 0.1 },
		}
	do
		local long, high = 1.6 * reach * key[2], 0.32 * key[3] -- studs
		-- Squash -s draws a VelocityParallel particle 1 + s times longer and thinner.
		size[i] = NumberSequenceKeypoint.new(key[1], math.sqrt(long * high) / 2)
		squash[i] = NumberSequenceKeypoint.new(key[1], 1 - math.sqrt(long / high))
	end
	return {
		name = name,
		image = "Spark",
		tilt = tilt,
		wing = wing,
		start = 0.45 * reach, -- already out of the head on the first frame
		count = 1,
		lifetime = NumberRange.new(life),
		colors = { WHITE },
		props = {
			Speed = NumberRange.new(25 * reach),
			SpreadAngle = Vector2.zero, -- exactly along the tilt, so its dark edge stays behind it
			Drag = 16,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Size = NumberSequence.new(size),
			Squash = NumberSequence.new(squash),
			ZOffset = 1,
		},
	}
end

-- The dark edge behind a spark on a short screen: the same picture in ink, wider and a little longer, on the same flight.
-- Its own ink is about 1 px there, and it blended into the garden's hedge at 35 studs (Studio, Galaxy A06).
CombatFx.EDGE_WIDE = 1.3 -- times the spark's width: at 1.6 the hit looked black (Studio, Galaxy A06)
CombatFx.EDGE_LONG = 1.12 -- times its length
CombatFx.SHORT_BRIGHT = 2 -- the spark's brightness on a short screen, where its few pixels average out to tan
local function edge(of: Burst): Burst
	local size, squash = {}, {}
	local flat: NumberSequence = of.props.Squash
	for i, key in (of.props.Size :: NumberSequence).Keypoints do
		size[i] = NumberSequenceKeypoint.new(key.Time, key.Value * math.sqrt(CombatFx.EDGE_LONG * CombatFx.EDGE_WIDE))
		local long = (1 - flat.Keypoints[i].Value) * math.sqrt(CombatFx.EDGE_LONG / CombatFx.EDGE_WIDE)
		squash[i] = NumberSequenceKeypoint.new(key.Time, 1 - long)
	end
	local burst = table.clone(of)
	burst.name = `{of.name}Edge`
	burst.short = true
	burst.colors = { UiStyle.Colors.Ink }
	burst.props = table.clone(of.props)
	burst.props.Size = NumberSequence.new(size)
	burst.props.Squash = NumberSequence.new(squash)
	-- Behind the neighbours too: from above or below, one spark's edge is nearer than the next spark (worked out for the
	-- Galaxy A06 at 35 studs: a gap of 0.1 let edges cover over half a spark at 15 degrees, 0.8 nothing up to 25).
	burst.props.ZOffset = of.props.ZOffset - 0.8
	return burst
end

local Recipes: { [string]: Recipe } = {
	Muzzle = {
		life = 0.3,
		pool = 6,
		bursts = {
			splat(0.08, 0.54, MUZZLE_SIZE), -- your own is drawn smaller (OWN_VIEW)
			{
				name = "Puff",
				count = 5,
				lifetime = NumberRange.new(0.15, 0.28),
				colors = { WHITE, W.RubberYellow }, -- the Chicken Blaster's own pale yellow (signature colour)
				props = {
					EmissionDirection = Enum.NormalId.Front,
					Speed = NumberRange.new(6, 12),
					SpreadAngle = Vector2.new(25, 25),
					Drag = 8,
					Size = ns(0.7, 0.1),
					Texture = CombatFx.SOFT_SPRITE,
					Transparency = FADE,
				},
			},
		},
	} :: Recipe,
	Hit = {
		life = 0.5,
		pool = 10,
		bursts = {
			splat(0.15, 1.81, SPLAT_SIZE),
			{
				name = "Foam",
				count = 8,
				lifetime = NumberRange.new(0.2, 0.35),
				colors = { WHITE, W.CreamFloor },
				props = {
					Speed = NumberRange.new(8, 16),
					SpreadAngle = Vector2.new(180, 180),
					Drag = 6,
					Size = ns(0.6, 0.05),
					Texture = CombatFx.SOFT_SPRITE,
					Transparency = FADE,
				},
			},
			confetti("Sky", W.SkyTable, 3),
			confetti("Berry", W.BerryMilk, 3),
			confetti("Butter", W.ButterWall, 4),
		},
	} :: Recipe,
	-- Noodle Sniper and the 2x last noodle (#23): played on top of a bigger Hit, with HitRing and HitLines. These are its
	-- flecks, which settle by 0.5 s; the ring and the lines are gone in 0.3 s, so they never hide the next target.
	HitHeavy = {
		life = 0.5,
		pool = 3,
		bursts = {
			confetti("Gold", W.ButterWall, 4),
			confetti("Sky2", W.SkyTable, 3),
		},
	} :: Recipe,
	-- The heavy hit's sky-to-ink shock ring, opening fast. Apart from HitHeavy because it alone is held to RING_VIEW.
	HitRing = {
		life = 0.26,
		pool = 3,
		bursts = {
			{
				name = "Ring",
				image = "Ring",
				count = 1,
				lifetime = NumberRange.new(0.22, 0.26),
				colors = { W.SkyTable, UiStyle.Colors.Ink }, -- white or butter vanish on the cream floor (Studio check)
				props = {
					Speed = NumberRange.new(0),
					Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.5),
						NumberSequenceKeypoint.new(0.35, 5),
						NumberSequenceKeypoint.new(1, RING_SIZE),
					}),
					Texture = CombatFx.RING_SPRITE,
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(0.4, 0.2),
						NumberSequenceKeypoint.new(1, 1),
					}),
					ZOffset = 1.5,
				},
			},
		},
	} :: Recipe,
	-- The heavy hit's speed lines, apart from HitHeavy so Reduce Motion can leave them out. The hit point is where the
	-- shot first touches the wide body hitbox, up to 1.75 studs in front of its middle (spec), so they start 3 behind it.
	HitLines = {
		life = 0.2,
		pool = 3,
		bursts = {
			streak("White", WHITE, 8, 0.7, -3),
			streak("Ink", UiStyle.Colors.Ink, 6, 0.85, -3.1),
		},
	} :: Recipe,
	-- A shot that ends on a wall (#311): one fat popcorn puff that breaks into crumbs, no flash. The pictures do the
	-- breaking and falling, so it is one particle, the same at any size.
	Wall = {
		life = 0.25,
		pool = 7,
		bursts = {
			{
				name = "Puff",
				image = "Popcorn",
				imageProps = {
					FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2,
					FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
				},
				count = 1,
				lifetime = NumberRange.new(0.24),
				colors = { WHITE },
				props = {
					Speed = NumberRange.new(0),
					Texture = CombatFx.SOFT_SPRITE,
					Rotation = NumberRange.new(-18, 18), -- its shaded side stays below
					Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1.25),
						NumberSequenceKeypoint.new(0.22, 1.95),
						NumberSequenceKeypoint.new(0.5, 1.87),
						NumberSequenceKeypoint.new(0.75, 1.95),
						NumberSequenceKeypoint.new(1, WALL_SIZE),
					}),
					ZOffset = 1.5, -- in front of leaves and trims that stick out of the wall; more covers players near the wall
				},
			},
		},
	} :: Recipe,
	-- A headshot (#115): eight hot sparks shoot up off the head from a small white star. They light about 1.5% of the
	-- screen at most, far under what counts as a flash for the seizure rule, so every headshot gets them.
	Headshot = {
		life = 0.25,
		pool = 2,
		bursts = {
			-- The wings (third number) are uneven on purpose, a long spark next to a short one: matching sides read as a
			-- winged badge. None rises more than 14 degrees, to stay under the player row.
			spark("Spark1", -70, -104, 0.62, 0.115),
			spark("Spark2", -50, -119, 1, 0.14),
			spark("Spark3", -30, -76, 0.8, 0.15),
			spark("Spark4", -9, -89, 1.14, 0.165),
			spark("Spark5", 12, 79, 0.86, 0.15),
			spark("Spark6", 33, 94, 1.06, 0.165),
			spark("Spark7", 51, 121, 0.78, 0.14),
			spark("Spark8", 68, 108, 0.6, 0.115),
			{
				name = "Star",
				image = "HeadStar",
				count = 1,
				lifetime = NumberRange.new(0.08),
				colors = { WHITE },
				props = {
					Speed = NumberRange.new(0),
					Size = NumberSequence.new({ -- biggest at once, gone before the sparks
						NumberSequenceKeypoint.new(0, 0.6),
						NumberSequenceKeypoint.new(0.3, 0.52),
						NumberSequenceKeypoint.new(0.7, 0.32),
						NumberSequenceKeypoint.new(1, 0.05),
					}),
					ZOffset = 1.2,
				},
			},
			{
				name = "Calm",
				still = true,
				image = "HeadStar",
				count = 1,
				lifetime = NumberRange.new(0.2),
				colors = { WHITE },
				props = {
					Speed = NumberRange.new(0),
					Size = ns(0.75, 0.75),
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(0.7, 0),
						NumberSequenceKeypoint.new(1, 1),
					}),
					ZOffset = 1.2,
				},
			},
		},
	} :: Recipe,
}
for _, burst in table.clone(Recipes.Headshot.bursts) do
	if burst.tilt then
		table.insert(Recipes.Headshot.bursts, edge(burst))
	end
end
CombatFx.Recipes = Recipes

local pools: { [string]: VfxPool.Pool } = {}
local last: { [string]: VfxPool.Rig } = {}
local folder: Folder? = nil

local function sequence(colors: { Color3 }): ColorSequence
	if #colors >= 2 then
		return ColorSequence.new(colors[1], colors[2])
	end
	return ColorSequence.new(colors[1])
end

local function buildPool(name: string, recipe: Recipe, parent: Folder): VfxPool.Pool
	return VfxPool.new(name, recipe.pool, function(attachment: Attachment)
		local emitters: { [string]: ParticleEmitter } = {}
		for _, burst in recipe.bursts do
			local emitter = Instance.new("ParticleEmitter")
			emitter.Name = burst.name
			emitter.Rate = 0
			emitter.Lifetime = burst.lifetime
			emitter.Color = sequence(burst.colors)
			emitter.LightInfluence = 0
			for key, value in burst.props do
				(emitter :: any)[key] = value
			end
			local id = if burst.image then CombatFx.Images[burst.image] else nil
			if id and id ~= "" then
				emitter.Texture = id
				local extra: { [string]: any } = burst.imageProps or {}
				for key, value in extra do
					(emitter :: any)[key] = value
				end
			end
			local from = attachment
			if burst.tilt then
				from = Instance.new("Attachment") -- play turns it
				from.Parent = attachment.Parent
			end
			emitter.Parent = from
			emitters[burst.name] = emitter
		end
		return emitters
	end, parent)
end

-- Every pool is made at once on the first effect, so the instance count is fixed from then on.
local function pool(name: string): VfxPool.Pool
	local f = folder
	if f == nil or f.Parent == nil then
		CombatFx.reset()
		local created = Instance.new("Folder")
		created.Name = CombatFx.FOLDER_NAME
		for recipeName, recipe in CombatFx.Recipes do
			pools[recipeName] = buildPool(recipeName, recipe, created)
		end
		created.Parent = Workspace
		folder = created
	end
	return pools[name]
end

-- What the player is using now (not what the device could use): TouchEnabled plus KeyboardEnabled misreads a
-- phone with a keyboard attached, and the emulator reports a keyboard. Read per effect, so switching input applies.
local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function finiteVector(v: any): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	for _, n in { v.X, v.Y, v.Z } do
		if n ~= n or n == math.huge or n == -math.huge then
			return false
		end
	end
	return true
end

-- Whether a burst plays with Reduce Motion as `still` says, for a recipe that has a calm version.
function CombatFx.plays(burst: Burst, still: boolean): boolean
	return (burst.still == true) == still
end

local function scaled(sizes: NumberSequence, by: number): NumberSequence
	local keys = {}
	for i, key in sizes.Keypoints do
		keys[i] = NumberSequenceKeypoint.new(key.Time, key.Value * by, key.Envelope * by)
	end
	return NumberSequence.new(keys)
end

-- Plays `name` at `cframe` if the budget lets it. `still`: the recipe's calm version. `scale`: draws it that many times
-- bigger; a recipe that passes it must do so on every play, since its rigs are reused. `wide`: tilted bursts fly out to
-- the sides (Burst.wing), and short-screen bursts play too. Returns whether it played.
local function play(
	name: string,
	cframe: CFrame,
	important: boolean,
	cameraPosition: Vector3?,
	still: boolean?,
	scale: number?,
	wide: boolean?
): boolean
	local distance = if cameraPosition then (cameraPosition - cframe.Position).Magnitude else nil
	local ok, detail = VfxBudget.decide(distance, important, VfxBudget.quality(touch()))
	if not ok then
		return false
	end
	local recipe = CombatFx.Recipes[name]
	local rig = VfxPool.acquire(pool(name), os.clock(), recipe.life, important)
	if rig == nil then
		return false
	end
	rig.part.CFrame = cframe
	for _, burst in recipe.bursts do
		if CombatFx.plays(burst, still == true) and (wide or not burst.short) then
			local emitter = rig.emitters[burst.name]
			if burst.tilt then
				local tilt = if wide then burst.wing or burst.tilt else burst.tilt
				local start = (burst.start or 0) * (scale or 1);
				(emitter.Parent :: Attachment).CFrame = CFrame.Angles(0, 0, -math.rad(tilt)) * CFrame.new(0, start, 0)
				emitter.Brightness = if wide and not burst.short then CombatFx.SHORT_BRIGHT else 1
			end
			if scale then
				local speed: NumberRange = burst.props.Speed
				emitter.Size = scaled(burst.props.Size, scale)
				emitter.Speed = NumberRange.new(speed.Min * scale, speed.Max * scale)
				emitter.Acceleration = (burst.props.Acceleration or Vector3.zero) * scale
			end
			emitter:Emit(VfxBudget.count(burst.count, detail))
		end
	end
	last[name] = rig
	return true
end

-- HitLanded comes from the server, but a client still checks the shape before it draws anything.
function CombatFx.validHit(payload: any): boolean
	return typeof(payload) == "table"
		and typeof(payload.attacker) == "number"
		and typeof(payload.victim) == "number"
		and finiteVector(payload.position)
end

function CombatFx.validShot(payload: any): boolean
	return typeof(payload) == "table"
		and finiteVector(payload.origin)
		and finiteVector(payload.direction)
		and payload.direction.Magnitude > 1e-3
end

-- Your own hits, landed or taken, are never skipped by the budget.
function CombatFx.hitImportant(payload: any, localUserId: number): boolean
	return payload.attacker == localUserId or payload.victim == localUserId
end

-- How high the camera's view is at `position`, in studs.
local function viewHeight(position: Vector3, cameraPosition: Vector3, fov: number): number
	return 2 * (position - cameraPosition).Magnitude * math.tan(math.rad(fov / 2))
end

-- How many times its size to draw a particle of `size` (half its width, in studs), so close by it stays inside `share` of
-- the view's height (VIEW_MAX without one).
local function fitted(position: Vector3, cameraPosition: Vector3?, fov: number?, size: number, share: number?): number
	if cameraPosition == nil then
		return 1
	end
	return math.min(1, (share or CombatFx.VIEW_MAX) * viewHeight(position, cameraPosition, fov or 70) / (2 * size))
end

local function tooClose(position: Vector3, cameraPosition: Vector3?): boolean
	return cameraPosition ~= nil and (position - cameraPosition).Magnitude < CombatFx.MIN_CAMERA_DISTANCE
end

-- `heavy`: the Noodle Sniper's tier (HitFeel), a bigger hit with the HitHeavy anime burst and, unless `still` (Reduce
-- Motion), its speed lines. `fov`: the camera's field of view. `sparked`: a headshot's sparks played (HeadshotFx), so only those lines join them: the foam, flecks and
-- splat would blur them, and the pistol's own star would sit on theirs. Returns whether the hit showed.
function CombatFx.playHit(
	payload: any,
	localUserId: number,
	cameraPosition: Vector3?,
	heavy: boolean?,
	still: boolean?,
	sparked: boolean?,
	fov: number?
): boolean
	if not CombatFx.validHit(payload) then
		return false
	end
	local position: Vector3 = payload.position
	if cameraPosition and tooClose(position, cameraPosition) then
		local away = position - cameraPosition
		if payload.victim == localUserId or away.Magnitude < 1e-3 then
			return false
		end
		position = cameraPosition + away.Unit * CombatFx.MIN_CAMERA_DISTANCE
	end
	local important = CombatFx.hitImportant(payload, localUserId)
	if PistolFx.isPistol(payload.weaponId) then
		return sparked or PistolFx.hit(position, important, cameraPosition) -- #178: its own small star, no foam burst
	end
	local scale = fitted(position, cameraPosition, fov, SPLAT_SIZE) * (if heavy then HEAVY else 1)
	local at = position
	if payload.attacker == localUserId and payload.victim ~= 0 then -- the Practice Range (victim 0) draws no X
		local up = if cameraPosition then CFrame.lookAt(cameraPosition, position).UpVector else Vector3.yAxis
		at -= up * (BELOW * SPLAT_SIZE * scale)
	end
	local played = sparked or play("Hit", CFrame.new(at), important, cameraPosition, nil, scale)
	if played and heavy then
		if not sparked then
			play("HitHeavy", CFrame.new(position), important, cameraPosition)
			local ring = fitted(position, cameraPosition, fov, RING_SIZE, RING_VIEW)
			play("HitRing", CFrame.new(position), important, cameraPosition, nil, ring)
		end
		if not still then
			play("HitLines", CFrame.new(position), important, cameraPosition)
		end
	end
	return played
end

-- The headshot sparks (#115) from `top`, the top of a head, fanned out to face the camera. `mine`: the local player landed
-- it, so the budget never skips it. `still`: Reduce Motion. `scale`: HeadshotFx.sparkScale. `wide`: a short screen. The
-- caller leaves them out for the victim and for a head behind cover (HeadshotFx.sparks).
function CombatFx.playHeadshot(
	top: Vector3,
	mine: boolean,
	cameraPosition: Vector3?,
	still: boolean,
	scale: number?,
	wide: boolean?
): boolean
	if not finiteVector(top) then
		return false
	end
	local away = if cameraPosition then (top - cameraPosition) * Vector3.new(1, 0, 1) else Vector3.zero
	local cframe = if away.Magnitude > 1e-3 then CFrame.lookAt(top, top + away) else CFrame.new(top)
	return play("Headshot", cframe, mine, cameraPosition, still, scale or 1, wide)
end

-- A shot that ended on a wall (#311), at `position`, puffing out along the wall's `normal`. `mine`: your own shot, which the
-- budget never skips. `fov`: the camera's field of view. Close by, the puff is held to VIEW_MAX of the view's height.
function CombatFx.playWall(
	position: Vector3,
	normal: Vector3,
	mine: boolean,
	cameraPosition: Vector3?,
	fov: number?
): boolean
	if not (finiteVector(position) and finiteVector(normal)) or normal.Magnitude < 1e-3 then
		return false
	elseif cameraPosition and tooClose(position, cameraPosition) then
		return false
	end
	local out = normal.Unit
	local scale = fitted(position, cameraPosition, fov, WALL_SIZE)
	return play("Wall", CFrame.lookAlong(position + out * 0.3, out), mine, cameraPosition, nil, scale)
end

-- Where a shot from the eye (first person, no gun drawn) seems to leave: low and right of the crosshair,
-- MIN_CAMERA_DISTANCE out.
function CombatFx.gunSpot(cameraPosition: Vector3, direction: Vector3): Vector3
	local side = CFrame.lookAlong(cameraPosition, direction):VectorToWorldSpace(CombatFx.GUN_SIDE)
	return cameraPosition + (direction * CombatFx.MIN_CAMERA_DISTANCE + side).Unit * CombatFx.MIN_CAMERA_DISTANCE
end

-- `mine`: the local player's own shot (never skipped). `muzzle`: where the held weapon's muzzle is (#82), if it shows.
-- `fov`: the camera's field of view, so a scope doesn't enlarge your own flash.
function CombatFx.playShot(
	payload: any,
	mine: boolean,
	cameraPosition: Vector3?,
	muzzle: Vector3?,
	boosted: boolean?,
	fov: number?
): boolean
	if not CombatFx.validShot(payload) then
		return false
	end
	local direction: Vector3 = payload.direction.Unit
	local origin: Vector3 = payload.origin
	local towardMuzzle = if mine and cameraPosition and muzzle then muzzle - cameraPosition else nil
	local scale = 1
	if cameraPosition and towardMuzzle and towardMuzzle.Magnitude > 1e-3 then
		local distance = if boosted then CombatFx.BOOSTED_DISTANCE else CombatFx.MIN_CAMERA_DISTANCE
		origin = cameraPosition + towardMuzzle.Unit * distance
	elseif mine and cameraPosition and tooClose(origin, cameraPosition) then
		origin = CombatFx.gunSpot(cameraPosition, direction)
	end
	if mine and cameraPosition and (origin - cameraPosition).Magnitude < CombatFx.MIN_CAMERA_DISTANCE + 0.01 then
		-- never wider than at 70: a wider view brings the muzzle nearer to the crosshair, too
		local view = viewHeight(origin, cameraPosition, math.min(fov or 70, 70))
		scale = OWN_VIEW * view / (2 * MUZZLE_SIZE) * (if boosted then BOOSTED else 1)
	end
	return play("Muzzle", CFrame.lookAt(origin, origin + direction), mine, cameraPosition, nil, scale)
end

-- The rig the last `name` effect used (specs and the Studio preview).
function CombatFx.lastRig(name: string): VfxPool.Rig?
	return last[name]
end

-- Removes every rig and the folder (specs, or a full teardown).
function CombatFx.reset()
	for _, p in pools do
		VfxPool.destroy(p)
	end
	table.clear(pools)
	table.clear(last)
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
end

return CombatFx
