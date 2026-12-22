--!strict
-- Placeholder fire and hit effects (#7), client only. They stand in until the weapon (#4), its model (#8) and the
-- real hit feedback (#23) land, and they key off the combat payloads, not the weapon:
--   playShot(Types.FirePayload): a foam puff at the shot's origin, facing the shot.
--   playHit(Types.HitLandedPayload): a white foam flash with confetti flecks where the server says the hit landed.
--   playHeadshot(head position): the big spiky burst behind a head (#115), on top of playHit.
-- All ages (HANDOFF Known issues): foam and confetti only, never red; the spec checks every colour.
-- Cheap by construction: two fixed pools (VfxPool), bursts only, short lives, the phone budget (VfxBudget), and
-- the worst case (every rig busy at full quality) is under the phone's live-particle cap (spec).
-- Particles use the engine's default sprite; a soft foam or square confetti texture is a later upload.
-- Spec: tests/unit/client/vfx/CombatFx.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local VfxBudget = require(script.Parent.VfxBudget)
local VfxPool = require(script.Parent.VfxPool)

local CombatFx = {}

CombatFx.FOLDER_NAME = "BonkFx"
-- First person (#60): an effect closer than this to the camera fills the screen. Your own muzzle puff moves out to
-- where a held gun would be; a hit on you this close is skipped (the HUD shows it), any other hit moves out to this
-- distance along the same line, so a hit you land point blank still shows.
CombatFx.MIN_CAMERA_DISTANCE = 3 -- studs
CombatFx.GUN_SIDE = Vector3.new(0.9, -0.7, 0) -- studs right and down from the crosshair, in camera space
-- With the held weapon showing (#82) your puff goes on the line from the camera through its muzzle, so it sits on the
-- muzzle on screen at the size it was made for; the 2x last noodle's puff comes closer, so it reads bigger.
CombatFx.BOOSTED_DISTANCE = 2.2 -- studs

-- shortcut: a wall right behind the head, or nearer than HEADSHOT_NEAR point blank, hides the burst (the ring and
-- sticker still show); size it by distance instead if that turns out to be common.
CombatFx.HEADSHOT_NEAR = 6 -- studs: a closer headshot's burst moves out to here, or it would fill the screen
-- The headshot burst's look: "Berry" (berry shape, white middle, thick shards; a new angle each hit) or "White" (the
-- flat white shape with thin streaks, picked 2026-12-21).
CombatFx.HEADSHOT_LOOK = "Berry" :: "Berry" | "White"
CombatFx.HEADSHOT_GAP = 0.34 -- s between bursts: a big white flash more than 3 times a second is a seizure risk

export type Burst = {
	name: string,
	still: boolean?, -- true: plays only under Reduce Motion, in place of the recipe's other bursts
	image: string?, -- key in CombatFx.Images: once that id is set it replaces props.Texture (with imageProps)
	imageProps: { [string]: any }?,
	turn: number?, -- degrees on top of one random angle per play, so layers with the same turn stay lined up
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

local function confetti(name: string, color: Color3, count: number): Burst
	return {
		name = name,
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
-- sparkle. A custom foam and confetti texture replaces it later.
CombatFx.SOFT_SPRITE = "rbxasset://textures/particles/smoke_main.dds"
-- The heavy hit's anime layers (#23) use the engine's own star and shock-ring sprites until the drawn textures
-- (hit_star_flipbook, impact_ring) are approved and uploaded.
-- Uploaded texture ids (Astra textures, uploaded to the group). Empty: the built-in sprites below are used.
CombatFx.Images = {
	Star = "", -- hit_star_flipbook.png, 2x2 flipbook
	Ring = "", -- impact_ring.png
	Streak = "", -- hit_streak.png
	Burst = "rbxassetid://79375426061767", -- headshot_burst.png, our flat spiky shape
}
CombatFx.STAR_SPRITE = "rbxasset://textures/particles/sparkles_main.dds"
CombatFx.RING_SPRITE = "rbxasset://textures/particles/explosion01_shockwave_main.dds"

-- Anime speed streaks: thin, short and draggy.
-- shortcut: this positive Squash stretches them across their flight, not along it; flip its sign once the hit looks
-- are next checked in Studio (it changes HitHeavy and the White headshot).
local function streak(name: string, color: Color3, count: number, size: number): Burst
	return {
		name = name,
		image = "Streak",
		count = count,
		lifetime = NumberRange.new(0.1, 0.18),
		colors = { color },
		props = {
			Speed = NumberRange.new(28, 44),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 10,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Size = ns(size, 0),
			Squash = ns(2.6, 1.4),
			LightEmission = 0.3,
			ZOffset = 0.5,
		},
	}
end

-- The headshot's spiky shape, drawn behind the head (ZOffset) so the head and the crosshair on it stay readable.
-- The ink copy has to line up with the shape in front to read as its edge: never turned, or both by the same `turn`.
local function headBurst(
	name: string,
	color: Color3,
	zOffset: number,
	size: NumberSequence,
	clear: number,
	turn: number?
): Burst
	return {
		name = name,
		image = "Burst",
		turn = turn,
		count = 1,
		lifetime = NumberRange.new(0.12),
		colors = { color },
		props = {
			Speed = NumberRange.new(0),
			Size = size,
			Texture = CombatFx.STAR_SPRITE,
			-- Only the calm one fades: see-through white looks grey over the map, so the full one shrinks away (pop).
			Transparency = if clear == 0
				then NumberSequence.new(0)
				else NumberSequence.new({
					NumberSequenceKeypoint.new(0, clear),
					NumberSequenceKeypoint.new(0.7, clear),
					NumberSequenceKeypoint.new(1, 1),
				}),
			ZOffset = zOffset,
		},
	}
end

local function pop(size: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.6),
		NumberSequenceKeypoint.new(0.3, size),
		NumberSequenceKeypoint.new(0.7, size * 0.95),
		NumberSequenceKeypoint.new(1, size * 0.2),
	})
end

local calmBurst = headBurst("Calm", WHITE, -0.8, ns(3.4, 3.4), 0.35)
calmBurst.still = true
-- White spikes that shoot out past the shape's edge, from behind the head.
local spikes = streak("Spikes", WHITE, 8, 0.6)
spikes.props.ZOffset = -0.6
spikes.props.Speed = NumberRange.new(60, 85) -- fast enough to clear the shape before they fade
spikes.props.Size = ns(2, 0.6)

-- Thick solid pieces of the same spiky shape, stretched along their flight. They come out from behind it.
local function shards(name: string, color: Color3, count: number): Burst
	local burst = streak(name, color, count, 1)
	burst.image = "Burst"
	burst.props.ZOffset = -1.2
	burst.props.Speed = NumberRange.new(60, 85)
	burst.props.Size = ns(1.5, 0.4)
	burst.props.Squash = ns(-1.2, -1.2) -- VelocityParallel: negative is long along the flight, positive is across it
	burst.props.LightEmission = 0 -- flat colour, like the shape
	return burst
end

local Recipes: { [string]: Recipe } = {
	Muzzle = {
		life = 0.3,
		pool = 6,
		bursts = {
			{
				name = "Flash",
				count = 1,
				lifetime = NumberRange.new(0.05, 0.08),
				colors = { WHITE },
				props = { Speed = NumberRange.new(0), Size = ns(1.4, 1.9), LightEmission = 0.6, ZOffset = 1 },
			},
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
			{
				name = "Flash",
				count = 1,
				lifetime = NumberRange.new(0.06, 0.08),
				colors = { WHITE },
				props = { Speed = NumberRange.new(0), Size = ns(2.2, 2.8), LightEmission = 0.6, ZOffset = 1 },
			},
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
			confetti("Butter", W.ButterWall, 3),
			confetti("Ink", UiStyle.Colors.Ink, 4), -- dark flecks so the burst still reads on the cream floor (2 on touch)
		},
	} :: Recipe,
	-- Noodle Sniper and the 2x last noodle (#23): played on top of Hit. An anime impact frame in three values: a
	-- white star that snaps big for two frames, a sky-to-ink shock ring that opens fast, white streaks with ink streaks
	-- behind them. The flash layers are gone in 0.3 s so they never hide the next target; flecks settle by 0.5 s.
	HitHeavy = {
		life = 0.5,
		pool = 3,
		bursts = {
			{
				name = "Star",
				image = "Star",
				imageProps = {
					FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2,
					FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
					Lifetime = NumberRange.new(0.18, 0.22), -- four frames need longer than the one-frame flash
				},
				count = 1,
				lifetime = NumberRange.new(0.07, 0.09),
				colors = { WHITE },
				props = {
					Speed = NumberRange.new(0),
					Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 2.2),
						NumberSequenceKeypoint.new(0.4, 3),
						NumberSequenceKeypoint.new(1, 0.3),
					}),
					Rotation = NumberRange.new(-20, 20),
					Texture = CombatFx.STAR_SPRITE,
					LightEmission = 0.2, -- more blooms into the cream floor and washes the hit out (Studio check)
					ZOffset = 2,
				},
			},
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
						NumberSequenceKeypoint.new(1, 6.5),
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
			streak("Streak", WHITE, 8, 0.45),
			streak("InkStreak", UiStyle.Colors.Ink, 6, 0.35),
			confetti("Gold", W.ButterWall, 4),
			confetti("Sky2", W.SkyTable, 3),
		},
	} :: Recipe,
}
-- On top of Hit for a headshot (#115), after Friends vs Friends: a big flat burst behind the head for a tenth of a
-- second, its ink edge for pale floors, spikes and a few more flecks. Pool of 2: 17 a rig keeps the worst case under
-- the phone cap (spec).
CombatFx.HeadshotLooks = {
	Berry = {
		life = 0.5,
		pool = 2,
		bursts = {
			headBurst("Berry", W.BerryMilk, -0.8, pop(5.6), 0, 0),
			headBurst("InkEdge", UiStyle.Colors.Ink, -1, pop(6), 0, 0),
			headBurst("Core", WHITE, -0.6, pop(3.7), 0, 25),
			calmBurst,
			shards("Shards", WHITE, 4),
			shards("BerryShards", W.BerryMilk, 3),
			confetti("Gold2", W.ButterWall, 3),
			confetti("Sky3", W.SkyTable, 3),
		},
	},
	White = {
		life = 0.5,
		pool = 2,
		bursts = {
			headBurst("White", WHITE, -0.8, pop(5.6), 0),
			headBurst("InkEdge", UiStyle.Colors.Ink, -1, pop(6), 0),
			calmBurst,
			spikes,
			confetti("Gold2", W.ButterWall, 3),
			confetti("Sky3", W.SkyTable, 3),
		},
	},
} :: { [string]: Recipe }
Recipes.Headshot = CombatFx.HeadshotLooks[CombatFx.HEADSHOT_LOOK]
CombatFx.Recipes = Recipes

local pools: { [string]: VfxPool.Pool } = {}
local last: { [string]: VfxPool.Rig } = {}
local folder: Folder? = nil
local lastHeadshot = -math.huge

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
			emitter.Parent = attachment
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

-- Plays `name` at `cframe` if the budget lets it. `still`: the recipe's calm version. Returns whether it played.
local function play(
	name: string,
	cframe: CFrame,
	important: boolean,
	cameraPosition: Vector3?,
	still: boolean?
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
	local angle = math.random(0, 359)
	for _, burst in recipe.bursts do
		if CombatFx.plays(burst, still == true) then
			if burst.turn then
				rig.emitters[burst.name].Rotation = NumberRange.new(angle + burst.turn)
			end
			rig.emitters[burst.name]:Emit(VfxBudget.count(burst.count, detail))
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

local function tooClose(position: Vector3, cameraPosition: Vector3?): boolean
	return cameraPosition ~= nil and (position - cameraPosition).Magnitude < CombatFx.MIN_CAMERA_DISTANCE
end

-- `heavy`: the Noodle Sniper's tier (HitFeel), which adds the HitHeavy anime burst.
function CombatFx.playHit(payload: any, localUserId: number, cameraPosition: Vector3?, heavy: boolean?): boolean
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
	local played = play("Hit", CFrame.new(position), important, cameraPosition)
	if played and heavy then
		play("HitHeavy", CFrame.new(position), important, cameraPosition)
	end
	return played
end

-- The headshot burst (#115) behind a head at `head`. `mine`: the local player landed it (skipped only by
-- HEADSHOT_GAP). `still`: Reduce Motion. The caller leaves it out for the victim and for a head behind cover (HeadshotFx.burst).
function CombatFx.playHeadshot(head: Vector3, mine: boolean, cameraPosition: Vector3?, still: boolean): boolean
	local now = os.clock()
	if not finiteVector(head) or now - lastHeadshot < CombatFx.HEADSHOT_GAP then
		return false
	end
	local position = head
	if cameraPosition then
		local away = head - cameraPosition
		if away.Magnitude < 1e-3 then
			return false
		end
		position = cameraPosition + away.Unit * math.max(away.Magnitude, CombatFx.HEADSHOT_NEAR)
	end
	local played = play("Headshot", CFrame.new(position), mine, cameraPosition, still)
	if played then
		lastHeadshot = now
	end
	return played
end

-- `mine`: the local player's own shot (never skipped). `muzzle`: where the held weapon's muzzle is (#82), if it shows.
function CombatFx.playShot(
	payload: any,
	mine: boolean,
	cameraPosition: Vector3?,
	muzzle: Vector3?,
	boosted: boolean?
): boolean
	if not CombatFx.validShot(payload) then
		return false
	end
	local direction: Vector3 = payload.direction.Unit
	local origin: Vector3 = payload.origin
	local towardMuzzle = if mine and cameraPosition and muzzle then muzzle - cameraPosition else nil
	if cameraPosition and towardMuzzle and towardMuzzle.Magnitude > 1e-3 then
		local distance = if boosted then CombatFx.BOOSTED_DISTANCE else CombatFx.MIN_CAMERA_DISTANCE
		origin = cameraPosition + towardMuzzle.Unit * distance
	elseif mine and cameraPosition and tooClose(origin, cameraPosition) then
		-- A shot from the eye (first person): put the puff low and right of the crosshair, MIN_CAMERA_DISTANCE out.
		local view = CFrame.lookAt(cameraPosition, cameraPosition + direction)
		local side = view:VectorToWorldSpace(CombatFx.GUN_SIDE)
		origin = cameraPosition + (direction * CombatFx.MIN_CAMERA_DISTANCE + side).Unit * CombatFx.MIN_CAMERA_DISTANCE
	end
	return play("Muzzle", CFrame.lookAt(origin, origin + direction), mine, cameraPosition)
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
	lastHeadshot = -math.huge
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
end

return CombatFx
