--!strict
-- Placeholder fire and hit effects (#7): which event plays what, the all-ages colours and the phone budget.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local CombatFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CombatFx)
local VfxBudget = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxBudget)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local ME = 1001
local OTHER = 2002

local function hit(attacker: number, victim: number, position: Vector3): any
	return { shotId = 1, attacker = attacker, victim = victim, weaponId = "ChickenBlaster", position = position }
end

local function shot(origin: Vector3, direction: Vector3): any
	return { shotId = 1, origin = origin, direction = direction, firedAt = 0 }
end

afterAll(function()
	CombatFx.reset()
end)

describe("CombatFx payload checks", function()
	it("accepts a well-formed HitLanded payload and rejects broken ones", function()
		expect(CombatFx.validHit(hit(OTHER, ME, Vector3.zero))).toBe(true)
		expect(CombatFx.validHit(nil)).toBe(false)
		expect(CombatFx.validHit({ attacker = OTHER, victim = ME })).toBe(false)
		expect(CombatFx.validHit(hit(OTHER, ME, Vector3.new(0 / 0, 0, 0)))).toBe(false)
		expect(CombatFx.validHit({ attacker = "x", victim = ME, position = Vector3.zero })).toBe(false)
	end)

	it("accepts a well-formed Fire payload and rejects a zero or broken direction", function()
		expect(CombatFx.validShot(shot(Vector3.zero, Vector3.new(0, 0, -1)))).toBe(true)
		expect(CombatFx.validShot(shot(Vector3.zero, Vector3.zero))).toBe(false)
		expect(CombatFx.validShot(shot(Vector3.new(math.huge, 0, 0), Vector3.xAxis))).toBe(false)
		expect(CombatFx.validShot({ origin = Vector3.zero })).toBe(false)
	end)
end)

describe("CombatFx event to effect", function()
	it("marks a hit important when you landed it or took it, so the budget never skips it", function()
		expect(CombatFx.hitImportant(hit(ME, OTHER, Vector3.zero), ME)).toBe(true)
		expect(CombatFx.hitImportant(hit(OTHER, ME, Vector3.zero), ME)).toBe(true)
		expect(CombatFx.hitImportant(hit(OTHER, 3003, Vector3.zero), ME)).toBe(false)
	end)

	it("plays a hit burst at the hit position from the pool", function()
		CombatFx.reset()
		local position = Vector3.new(5, 3, 7)
		expect(CombatFx.playHit(hit(OTHER, ME, position), ME, nil)).toBe(true)
		local rig = CombatFx.lastRig("Hit") :: any
		expect((rig.part.Position - position).Magnitude < 0.5).toBe(true)
	end)

	-- #311: a shot that ends on a wall.
	it("puffs off a wall, but not in your face or far away", function()
		CombatFx.reset()
		local at = Vector3.new(0, 0, -20)
		expect(CombatFx.playWall(at, Vector3.zAxis, false, Vector3.zero)).toBe(true)
		local rig = CombatFx.lastRig("Wall") :: any
		expect(rig.part.CFrame.LookVector:Dot(Vector3.zAxis) > 0.999).toBe(true) -- away from the wall
		expect((rig.part.Position - at):Dot(Vector3.zAxis) > 0).toBe(true)
		expect(CombatFx.playWall(Vector3.new(0, 0, -1), Vector3.zAxis, true, Vector3.zero)).toBe(false)
		local far = Vector3.new(VfxBudget.CULL_DISTANCE * 2, 0, 0)
		expect(CombatFx.playWall(far, -Vector3.xAxis, false, Vector3.zero)).toBe(false)
		expect(CombatFx.playWall(far, -Vector3.xAxis, true, Vector3.zero)).toBe(true)
	end)

	it("pops one popcorn puff off a wall that breaks apart in four pictures, in front of leaves and trims", function()
		local bursts = CombatFx.Recipes.Wall.bursts
		expect(#bursts).toBe(1)
		local puff = bursts[1]
		expect(puff.count).toBe(1)
		expect(puff.image).toBe("Popcorn")
		local sheet = puff.imageProps :: { [string]: any }
		expect(sheet.FlipbookLayout).toBe(Enum.ParticleFlipbookLayout.Grid2x2)
		expect(sheet.FlipbookMode).toBe(Enum.ParticleFlipbookMode.OneShot)
		expect(puff.lifetime.Min >= 0.2 and puff.lifetime.Max <= 0.3).toBe(true) -- two frames of a slow phone each
		expect(puff.props.Rotation.Min >= -20 and puff.props.Rotation.Max <= 20).toBe(true) -- its shade stays below
		expect(puff.props.ZOffset > 1 and puff.props.ZOffset < 2).toBe(true) -- 1 is cut by leaves, more covers players near the wall
	end)

	it("skips someone else's hit far from the camera, but never yours", function()
		CombatFx.reset()
		local far = Vector3.new(VfxBudget.CULL_DISTANCE * 2, 0, 0)
		expect(CombatFx.playHit(hit(OTHER, 3003, far), ME, Vector3.zero)).toBe(false)
		expect(CombatFx.playHit(hit(ME, 3003, far), ME, Vector3.zero)).toBe(true)
	end)

	it("plays the muzzle puff at the shot's origin, facing the shot", function()
		CombatFx.reset()
		local origin = Vector3.new(0, 4, 0)
		expect(CombatFx.playShot(shot(origin, Vector3.new(1, 0, 0)), true, nil)).toBe(true)
		local rig = CombatFx.lastRig("Muzzle") :: any
		expect((rig.part.Position - origin).Magnitude < 1.5).toBe(true)
		expect(rig.part.CFrame.LookVector:Dot(Vector3.xAxis) > 0.99).toBe(true)
	end)

	it("moves your own first-person puff out of the camera to the gun side (#60: it whited out the screen)", function()
		CombatFx.reset()
		local camera = Vector3.new(0, 5, 0)
		local forward = Vector3.new(0, 0, -1)
		-- In first person the shot starts at the eye: the puff would sit 0.4 studs in front of the lens.
		expect(CombatFx.playShot(shot(camera + forward * 0.4, forward), true, camera)).toBe(true)
		local rig = CombatFx.lastRig("Muzzle") :: any
		local offset = rig.part.Position - camera
		expect(offset.Magnitude >= CombatFx.MIN_CAMERA_DISTANCE - 0.01).toBe(true)
		expect(offset:Dot(forward) > 0).toBe(true) -- still in front
		expect(offset.X > 0 and offset.Y < 0).toBe(true) -- low and to the right, where a held gun is, off the crosshair
		expect(rig.part.CFrame.LookVector:Dot(forward) > 0.99).toBe(true) -- still along the shot
	end)

	it("puts your puff on the held weapon's muzzle on screen, closer for the 2x last noodle (#82)", function()
		CombatFx.reset()
		local camera = Vector3.new(0, 5, 0)
		local forward = Vector3.new(0, 0, -1)
		local muzzle = camera + Vector3.new(0.3, -0.3, -1.2)
		expect(CombatFx.playShot(shot(camera, forward), true, camera, muzzle, false)).toBe(true)
		local offset = (CombatFx.lastRig("Muzzle") :: any).part.Position - camera
		expect(offset.Magnitude).toBeCloseTo(CombatFx.MIN_CAMERA_DISTANCE)
		expect(offset.Unit:Dot((muzzle - camera).Unit)).toBeCloseTo(1) -- same screen spot as the muzzle
		CombatFx.playShot(shot(camera, forward), true, camera, muzzle, true)
		local boosted = (CombatFx.lastRig("Muzzle") :: any).part.Position - camera
		expect(boosted.Magnitude).toBeCloseTo(CombatFx.BOOSTED_DISTANCE)
		expect(CombatFx.BOOSTED_DISTANCE < CombatFx.MIN_CAMERA_DISTANCE).toBe(true) -- nearer reads bigger
	end)

	it("keeps your own flash a fifth of the view high and off the crosshair, which it hid (#311)", function()
		local camera = Vector3.new(0, 5, 0)
		local forward = Vector3.new(0, 0, -1)
		local muzzle = camera + Vector3.new(0.193, -0.102, -1.2) -- where the noodle's shows (Studio film, 2026-12-27)
		CombatFx.reset()
		for _, case in { { fov = 70 }, { fov = 70, boosted = true }, { fov = 110 }, { fov = 35, scoped = true } } do
			local at = if case.scoped then nil else muzzle -- no gun is drawn through the scope
			CombatFx.playShot(shot(camera, forward), true, camera, at, case.boosted, case.fov)
			local rig = CombatFx.lastRig("Muzzle") :: any
			local offset = rig.part.Position - camera
			local view = 2 * -offset.Z * math.tan(math.rad(case.fov / 2))
			local reach = {}
			for _, name in { "Flash", "Puff" } do
				local widest = 0
				for _, point in rig.emitters[name].Size.Keypoints do
					widest = math.max(widest, point.Value) -- a particle's Size is half its width
				end
				reach[name] = widest
				expect(widest < Vector2.new(offset.X, offset.Y).Magnitude).toBe(true) -- the crosshair stays free
			end
			if case.fov <= 70 then
				local share = 2 * reach.Flash / view
				expect(share > 0.15 and share < 0.25).toBe(true) -- still a flash on a Galaxy A06
			end
		end
	end)

	it("leaves someone else's puff where their shot started, even right by your camera", function()
		CombatFx.reset()
		local camera = Vector3.new(0, 5, 0)
		local origin = camera + Vector3.new(0, 0, -1)
		expect(CombatFx.playShot(shot(origin, Vector3.new(0, 0, -1)), false, camera)).toBe(true)
		local rig = CombatFx.lastRig("Muzzle") :: any
		expect(rig.emitters.Flash.Size.Keypoints[2].Value).toBeCloseTo(0.64) -- full size: theirs is seen from far
		expect((rig.part.Position - origin).Magnitude < 0.01).toBe(true)
	end)

	it("leaves a puff that is already away from the camera where the shot started", function()
		CombatFx.reset()
		local origin = Vector3.new(0, 4, -20)
		expect(CombatFx.playShot(shot(origin, Vector3.new(1, 0, 0)), true, Vector3.new(0, 5, 0))).toBe(true)
		local rig = CombatFx.lastRig("Muzzle") :: any
		expect((rig.part.Position - origin).Magnitude < 0.01).toBe(true)
	end)

	it("skips a hit burst that would play inside the camera (you were hit, first person)", function()
		CombatFx.reset()
		local camera = Vector3.new(0, 5, 0)
		expect(CombatFx.playHit(hit(OTHER, ME, camera + Vector3.new(0, -1.5, 0)), ME, camera)).toBe(false)
		expect(CombatFx.playHit(hit(ME, OTHER, camera + Vector3.new(0, 0, -6)), ME, camera)).toBe(true)
	end)

	it("still shows a hit you land up close, pushed out to the edge of the camera's space", function()
		CombatFx.reset()
		local camera = Vector3.new(0, 5, 0)
		local position = camera + Vector3.new(0, 0, -2)
		expect(CombatFx.playHit(hit(ME, OTHER, position), ME, camera)).toBe(true)
		local rig = CombatFx.lastRig("Hit") :: any
		local offset = rig.part.Position - camera
		expect(math.abs(offset.Magnitude - CombatFx.MIN_CAMERA_DISTANCE) < 0.01).toBe(true)
		expect(offset.Unit:Dot(Vector3.new(0, 0, -1)) > 0.99).toBe(true) -- same direction as the real hit
	end)

	it("flashes a hit and a shot with our own flat splat, never the engine's soft glow (#311)", function()
		for _, name in { "Hit", "Muzzle" } do
			local flash = nil
			for _, burst in CombatFx.Recipes[name].bursts do
				flash = if burst.name == "Flash" then burst else flash
			end
			local splat = flash :: any
			expect(splat.image).toBe("Splat")
			expect(splat.count).toBe(1)
			expect(splat.imageProps.FlipbookLayout).toBe(Enum.ParticleFlipbookLayout.Grid4x4)
			expect(splat.imageProps.FlipbookMode).toBe(Enum.ParticleFlipbookMode.OneShot)
			expect(splat.props.LightEmission or 0).toBe(0)
			expect(splat.props.Rotation.Min >= -6 and splat.props.Rotation.Max <= 6).toBe(true) -- off the face
		end
	end)

	it("gives every burst a picture of ours or a named one, so none falls back to the engine's sparkle", function()
		for name, recipe in CombatFx.Recipes do
			for _, burst in recipe.bursts do
				local id = if burst.image then CombatFx.Images[burst.image] else nil
				local texture = if id and id ~= "" then id else burst.props.Texture
				if texture == nil or string.find(texture, "sparkles_main", 1, true) then
					error(`{name}.{burst.name} draws the engine's sparkle`)
				end
			end
		end
	end)

	it("holds the splat to its share of the view near the camera, and draws it full size far off", function()
		local function share(studs: number, heavy: boolean?): number
			CombatFx.reset()
			CombatFx.playHit(hit(ME, OTHER, Vector3.new(0, 0, -studs)), ME, Vector3.zero, heavy, nil, nil, 70)
			local widest = 0
			for _, point in (CombatFx.lastRig("Hit") :: any).emitters.Flash.Size.Keypoints do
				widest = math.max(widest, 2 * point.Value) -- a particle's Size is half its width
			end
			return widest / (2 * studs * math.tan(math.rad(35)))
		end
		for _, studs in { 3, 12, 35 } do
			expect(share(studs) <= CombatFx.VIEW_MAX + 1e-3).toBe(true)
			expect(share(studs, true) > 1.2 * share(studs)).toBe(true) -- a heavy hit is the bigger one everywhere
			expect(share(studs, true) < 0.2).toBe(true)
		end
		expect(share(35) > 0.06).toBe(true) -- 20 px on a Galaxy A06
	end)

	it("holds a heavy hit's ring to a third of the view near the camera, and opens it all the way far off", function()
		local function width(studs: number, fov: number): number
			CombatFx.reset()
			CombatFx.playHit(hit(ME, OTHER, Vector3.new(0, 0, -studs)), ME, Vector3.zero, true, nil, nil, fov)
			local rig = CombatFx.lastRig("HitRing") :: any
			if rig == nil then
				error("a heavy hit has a ring of its own")
			end
			local widest = 0
			for _, point in rig.emitters.Ring.Size.Keypoints do
				widest = math.max(widest, 2 * point.Value) -- a particle's Size is half its width
			end
			return widest
		end
		for _, fov in { 35, 70, 80 } do -- 35: through the scope
			for _, studs in { 3, 12, 25 } do
				local share = width(studs, fov) / (2 * studs * math.tan(math.rad(fov / 2)))
				expect(share > 0.2 and share < 0.34).toBe(true)
			end
		end
		expect(width(60, 70)).toBeCloseTo(13)
	end)

	-- How far the splat of your own hit at `position` sits under it on the screen, in its own widths. The camera is at zero.
	local function drop(position: Vector3, heavy: boolean?): number
		CombatFx.reset()
		CombatFx.playHit(hit(ME, OTHER, position), ME, Vector3.zero, heavy, nil, nil, 70)
		local rig = CombatFx.lastRig("Hit") :: any
		local width = 0
		for _, point in rig.emitters.Flash.Size.Keypoints do
			width = math.max(width, 2 * point.Value) -- a particle's Size is half its width
		end
		return -CFrame.lookAt(Vector3.zero, position):PointToObjectSpace(rig.part.Position).Y / width
	end

	it("sits your own hit's splat a little below the hit, where the X marker is (#311)", function()
		for _, studs in { 3, 12, 40 } do
			for _, heavy in { false, true } do
				local below = drop(Vector3.new(0, 0, -studs), heavy)
				expect(below > 0.16 and below < 0.19).toBe(true) -- at none both ran into one white clump on a Galaxy A06
			end
		end
	end)

	it("keeps that gap on the screen when you look steeply down or up (#311)", function()
		for _, pitch in { -80, -60, 60, 80 } do
			local below = drop(CFrame.Angles(math.rad(pitch), 0, 0).LookVector * 12)
			expect(below > 0.16 and below < 0.19).toBe(true)
		end
		expect(math.abs(drop(Vector3.new(0, -12, 0))) < 0.19).toBe(true) -- straight down: still a number, still close
	end)

	it("leaves the splat on the hit where no X is drawn: someone else's hit, the Practice Range (#311)", function()
		local at = Vector3.new(0, 0, -12)
		for _, payload in { hit(OTHER, ME, at), hit(OTHER, 3003, at), hit(ME, 0, at) } do -- the Range's targets are victim 0
			CombatFx.reset()
			CombatFx.playHit(payload, ME, Vector3.zero, nil, nil, nil, 70)
			expect((CombatFx.lastRig("Hit") :: any).part.Position).toEqual(at)
		end
	end)

	it("keeps the shape of a hit's confetti burst close by, where it is drawn smaller", function()
		local function fall(studs: number): number
			CombatFx.reset()
			CombatFx.playHit(hit(ME, OTHER, Vector3.new(0, 0, -studs)), ME, Vector3.zero, nil, nil, nil, 70)
			local flecks = (CombatFx.lastRig("Hit") :: any).emitters.Sky
			return flecks.Acceleration.Y / flecks.Speed.Max
		end
		expect(fall(5)).toBeCloseTo(fall(40)) -- else the flecks drop in a clump instead of flying out
	end)

	it("adds the heavy anime burst (shock ring, streaks) on top of the hit for a heavy hit (#23)", function()
		CombatFx.reset()
		local position = Vector3.new(2, 4, 6)
		expect(CombatFx.playHit(hit(ME, OTHER, position), ME, nil, true)).toBe(true)
		local heavy = CombatFx.lastRig("HitHeavy") :: any
		expect(heavy).never.toBeNil()
		expect((heavy.part.Position - position).Magnitude < 0.5).toBe(true)
		expect(((CombatFx.lastRig("HitRing") :: any).part.Position - position).Magnitude < 0.5).toBe(true)
		CombatFx.reset()
		CombatFx.playHit(hit(ME, OTHER, position), ME, nil)
		expect(CombatFx.lastRig("HitHeavy")).toBeNil()
		expect(CombatFx.lastRig("HitRing")).toBeNil()
	end)

	it(
		"shoots bold lines out on a heavy hit, but keeps them still under Reduce Motion: only the splat and ring",
		function()
			CombatFx.reset()
			CombatFx.playHit(hit(ME, OTHER, Vector3.zero), ME, nil, true)
			expect(CombatFx.lastRig("HitLines")).never.toBeNil()
			CombatFx.reset()
			CombatFx.playHit(hit(ME, OTHER, Vector3.zero), ME, nil, true, true)
			expect(CombatFx.lastRig("HitRing")).never.toBeNil()
			expect(CombatFx.lastRig("HitLines")).toBeNil()
			CombatFx.playHit(hit(ME, OTHER, Vector3.zero), ME, nil)
			expect(CombatFx.lastRig("HitLines")).toBeNil() -- a light hit has none
		end
	)

	it("draws the heavy hit's lines behind the body, so they never cross the target", function()
		-- The server's hit point is where the noodle first touches the wide body hitbox, this far before its middle.
		local ahead = CombatConfig.HitboxRadius + WeaponConfig.Weapons.NoodleSniper.projectileRadius
		for _, burst in CombatFx.Recipes.HitLines.bursts do
			expect(burst.props.ZOffset + ahead < 0).toBe(true)
		end
	end)

	it(
		"lets a headshot's sparks stand in for the hit's foam and splat: only the heavy hit's lines stay (#115)",
		function()
			CombatFx.reset()
			expect(CombatFx.playHit(hit(ME, OTHER, Vector3.zero), ME, nil, true, false, true)).toBe(true) -- true: it still sounds
			expect(CombatFx.lastRig("Hit")).toBeNil()
			expect(CombatFx.lastRig("HitHeavy")).toBeNil()
			expect(CombatFx.lastRig("HitRing")).toBeNil()
			expect(CombatFx.lastRig("HitLines")).never.toBeNil()
		end
	)

	it("draws the heavy burst's ring with a built-in sprite until the drawn texture is uploaded", function()
		expect(CombatFx.Images.Ring).toBe("")
		expect(string.sub(CombatFx.Recipes.HitRing.bursts[1].props.Texture, 1, 9)).toBe("rbxasset:")
	end)

	it("uses an uploaded picture's flipbook only once it is there", function()
		local before = CombatFx.Images.Splat
		for _, id in { "rbxassetid://1", "" } do
			CombatFx.reset()
			CombatFx.Images.Splat = id
			CombatFx.playHit(hit(ME, OTHER, Vector3.zero), ME, nil)
			local flash = (CombatFx.lastRig("Hit") :: any).emitters.Flash
			expect(flash.Texture == id).toBe(id ~= "")
			expect(flash.FlipbookLayout == Enum.ParticleFlipbookLayout.Grid4x4).toBe(id ~= "")
		end
		CombatFx.Images.Splat = before
		CombatFx.reset()
	end)

	it("puts the headshot sparks where it is told, fanned out toward whoever watches (#115)", function()
		CombatFx.reset()
		local top, camera = Vector3.new(4, 5, -20), Vector3.new(24, 9, -20) -- seen from the side
		expect(CombatFx.playHeadshot(top, true, camera, false)).toBe(true)
		local part = (CombatFx.lastRig("Headshot") :: any).part :: BasePart
		expect((part.Position - top).Magnitude < 0.01).toBe(true)
		expect(part.CFrame.UpVector.Y > 0.999).toBe(true) -- up is up, even seen from above
		expect(part.CFrame.RightVector.Z < -0.999).toBe(true) -- the fan's right is the screen's right
		CombatFx.reset()
		expect(CombatFx.playHeadshot(top, true, top + Vector3.new(0, 9, 0), false)).toBe(true) -- from right above
	end)

	it("shoots every spark upward, off to both sides, never two along the same line", function()
		CombatFx.reset()
		CombatFx.playHeadshot(Vector3.new(0, 5, -20), true, Vector3.new(0, 5, 0), false)
		local rig = CombatFx.lastRig("Headshot") :: any
		local sides: { number } = {}
		for _, burst in CombatFx.Recipes.Headshot.bursts do
			if burst.tilt and not burst.short then
				local up = (rig.emitters[burst.name].Parent :: Attachment).WorldCFrame.UpVector
				expect(up.Y > 0.3 and math.abs(up.Z) < 0.001).toBe(true)
				expect(math.abs(up.X - math.sin(math.rad(burst.tilt))) < 0.001).toBe(true)
				table.insert(sides, up.X)
			end
		end
		table.sort(sides)
		expect(#sides).toBe(8)
		expect(sides[1] < -0.7 and sides[8] > 0.7).toBe(true)
		for i = 2, #sides do
			expect(sides[i] - sides[i - 1] > 0.1).toBe(true)
		end
	end)

	it(
		"opens the fan into two wings on a short screen, clear of the player row above, and closes it on the next hit",
		function()
			local top, camera = Vector3.new(0, 5, -20), Vector3.new(0, 5, 0)
			CombatFx.reset()
			for i, wide in { true, false, true } do -- the same rig each time
				if i > 1 then
					task.wait(CombatFx.Recipes.Headshot.life + 0.05)
				end
				CombatFx.playHeadshot(top, true, camera, false, 1, wide)
				local rig = CombatFx.lastRig("Headshot") :: any
				local highest, left, right = 0, 0, 0
				local heights: { number }, even = {}, false
				for _, burst in CombatFx.Recipes.Headshot.bursts do
					if burst.tilt and not burst.short then
						local up = (rig.emitters[burst.name].Parent :: Attachment).WorldCFrame.UpVector
						highest = math.max(highest, up.Y)
						left += if up.X < -0.85 then 1 else 0
						right += if up.X > 0.85 then 1 else 0
						for _, other in heights do
							even = even or math.abs(other - up.Y) < 0.02
						end
						table.insert(heights, up.Y)
					end
				end
				-- Galaxy A06: the row ends 17 px above the head's top and the longest spark is 108 px, so 0.16 is level with it;
				-- past the row's end (about 70 px out) a spark may go higher.
				expect(highest < 0.25).toBe(wide)
				expect(left == 4 and right == 4).toBe(wide)
				expect(wide and even).toBe(false) -- no two sparks of the wings mirror each other
			end
		end
	)

	it("puts a dark edge right behind every spark on a short screen, and none on a tall one", function()
		local top, camera = Vector3.new(0, 5, -20), Vector3.new(0, 5, 0)
		local sparks: { [string]: any }, edges = {}, 0
		for _, burst in CombatFx.Recipes.Headshot.bursts do
			sparks[burst.name] = burst
		end
		for _, wide in { true, false } do
			CombatFx.reset()
			CombatFx.playHeadshot(top, true, camera, false, 1, wide)
			local rig = CombatFx.lastRig("Headshot") :: any
			for name, burst in sparks do
				if burst.short then
					edges += 1
					local of = sparks[string.gsub(name, "Edge$", "")]
					local dark, light = rig.emitters[name], rig.emitters[of.name]
					if wide then
						expect(dark.Parent.CFrame).toEqual(light.Parent.CFrame) -- the same flight
						expect(dark.Speed).toEqual(light.Speed)
					else
						expect(dark.Parent.CFrame).toEqual(CFrame.identity) -- never played
					end
					expect(light.Brightness).toBe(if wide then CombatFx.SHORT_BRIGHT else 1)
					expect(dark.Brightness).toBe(1) -- ink stays ink
					expect(dark.Lifetime).toEqual(light.Lifetime)
					expect(dark.Drag).toBe(light.Drag)
					expect(dark.SpreadAngle).toEqual(Vector2.zero) -- a random turn would part them
					expect(light.SpreadAngle).toEqual(Vector2.zero)
					expect(light.ZOffset - dark.ZOffset > 0.7).toBe(true) -- behind the next sparks too, seen from above
					expect(burst.colors).toEqual({ UiStyle.Colors.Ink })
					for i, key in burst.props.Size.Keypoints do
						local s, q = of.props.Size.Keypoints[i].Value, 1 - of.props.Squash.Keypoints[i].Value
						local edgeQ = 1 - burst.props.Squash.Keypoints[i].Value
						expect(key.Value * edgeQ).toBeCloseTo(s * q * CombatFx.EDGE_LONG, 3)
						expect(key.Value / edgeQ).toBeCloseTo(s / q * CombatFx.EDGE_WIDE, 3)
					end
				end
			end
		end
		expect(edges).toBe(16) -- eight, looked at twice
	end)

	it("draws the sparks at the scale they are given, and at life size again on the next hit", function()
		local top, camera = Vector3.new(0, 5, -20), Vector3.new(0, 5, 0)
		local first = CombatFx.Recipes.Headshot.bursts[1]
		local peak = (first.props.Size :: NumberSequence).Keypoints[2].Value
		CombatFx.reset()
		local rigs = {}
		for i, scale in { 2.5, 0.4, 1 } do -- the first rig is free again each time; the last hit leaves the scale out
			if i > 1 then
				task.wait(CombatFx.Recipes.Headshot.life + 0.05)
			end
			local size = if scale == 1 then nil else scale
			expect(CombatFx.playHeadshot(top, true, camera, false, size, i == 1)).toBe(true) -- a short screen, then tall
			rigs[i] = CombatFx.lastRig("Headshot") :: any
			local emitter = rigs[i].emitters[first.name]
			expect(emitter.Brightness).toBe(if i == 1 then CombatFx.SHORT_BRIGHT else 1)
			expect(math.abs(emitter.Size.Keypoints[2].Value - peak * scale) < 0.001).toBe(true)
			expect(math.abs(emitter.Speed.Max - first.props.Speed.Max * scale) < 0.01).toBe(true)
			local from = emitter.Parent :: Attachment -- starts that far out, along its own flight
			expect((from.Position - from.CFrame.UpVector * (first.start or 0) * scale).Magnitude < 0.001).toBe(true)
		end
		expect(rigs[3]).toBe(rigs[1])
	end)

	it("knows how far the longest spark really reaches, which its on-screen size is worked out from", function()
		local far = 0
		for _, burst in CombatFx.Recipes.Headshot.bursts do
			if burst.tilt and not burst.short then
				local size: NumberSequence, squash: NumberSequence = burst.props.Size, burst.props.Squash
				local slow = burst.props.Drag * math.log(2) -- Drag: speed halves that many times a second
				for i, key in size.Keypoints do
					local flown = burst.props.Speed.Max * (1 - math.exp(-slow * key.Time * burst.lifetime.Max)) / slow
					far = math.max(far, burst.start + flown + key.Value * (1 - squash.Keypoints[i].Value))
				end
			end
		end
		expect(math.abs(far - CombatFx.SPARK_REACH) < 0.05).toBe(true)
	end)

	it("calms a headshot under Reduce Motion: one star that never moves or grows", function()
		local calm = 0
		for _, burst in CombatFx.Recipes.Headshot.bursts do
			if burst.still then
				calm += burst.count
				expect(burst.props.Speed.Max).toBe(0)
				local size: NumberSequence = burst.props.Size
				for _, key in size.Keypoints do
					expect(key.Value).toBe(size.Keypoints[1].Value)
				end
			end
		end
		expect(calm).toBe(1)
		expect(CombatFx.plays({ still = true } :: any, true)).toBe(true)
		expect(CombatFx.plays({ still = true } :: any, false)).toBe(false)
		expect(CombatFx.plays({} :: any, true)).toBe(false)
		expect(CombatFx.plays({} :: any, false)).toBe(true)
	end)

	it("clears a headshot's sparks away before the pistol's next shot could hit, by shrinking", function()
		for _, burst in CombatFx.Recipes.Headshot.bursts do
			expect(burst.lifetime.Max <= CombatFx.Recipes.Headshot.life).toBe(true)
			if not burst.still then
				expect(burst.lifetime.Max <= 0.17).toBe(true)
				local size = (burst.props.Size :: NumberSequence).Keypoints
				expect(size[#size].Value < size[2].Value / 2).toBe(true)
			end
		end
	end)

	it("stretches every flying line along its flight, not across it", function()
		local seen = 0
		for _, recipe in CombatFx.Recipes do
			for _, burst in recipe.bursts do
				if burst.props.Orientation == Enum.ParticleOrientation.VelocityParallel then
					seen += 1
					for _, key in (burst.props.Squash :: NumberSequence).Keypoints do
						expect(key.Value < 0).toBe(true) -- Roblox's particle guide: negative with VelocityParallel
					end
				end
			end
		end
		expect(seen).toBe(18) -- the headshot's eight sparks, their edges and the heavy hit's two colours of lines
	end)

	it("ignores broken payloads without erroring", function()
		expect(CombatFx.playHit({ attacker = 1 } :: any, ME, nil)).toBe(false)
		expect(CombatFx.playShot({} :: any, true, nil)).toBe(false)
	end)

	it("keeps its rigs in one folder under Workspace and never adds instances per effect", function()
		CombatFx.reset()
		CombatFx.playHit(hit(ME, OTHER, Vector3.zero), ME, nil)
		-- lihfolk-ignore: findfirstchild-chain (a missing folder should fail the spec)
		local folder = Workspace:FindFirstChild(CombatFx.FOLDER_NAME) :: Folder
		expect(folder).never.toBeNil()
		local before = #folder:GetDescendants()
		for i = 1, 40 do
			CombatFx.playHit(hit(ME, OTHER, Vector3.new(i, 0, 0)), ME, nil)
			CombatFx.playShot(shot(Vector3.new(i, 0, 0), Vector3.zAxis), true, nil)
		end
		expect(#folder:GetDescendants()).toBe(before)
	end)
end)

describe("CombatFx recipes", function()
	local allowed = {
		UiStyle.Colors.Text,
		UiStyle.Colors.Ink,
		UiStyle.World.SkyTable,
		UiStyle.World.BerryMilk,
		UiStyle.World.ButterWall,
		UiStyle.World.RubberYellow,
		UiStyle.World.CreamFloor,
	}

	local function isAllowed(color: Color3): boolean
		for _, ok in allowed do
			if ok == color then
				return true
			end
		end
		return false
	end

	it(
		"tints with style-sheet foam and confetti colours only: no red, no reserved danger, curse or reward hues",
		function()
			for name, recipe in CombatFx.Recipes do
				for _, burst in recipe.bursts do
					for _, color in burst.colors do
						if not isAllowed(color) then
							error(`{name}.{burst.name} uses {color:ToHex()}, which isn't a foam or confetti colour`)
						end
					end
				end
			end
		end
	)

	it("keeps every particle's life inside its effect's life, so a reused rig never cuts one short", function()
		for name, recipe in CombatFx.Recipes do
			for _, burst in recipe.bursts do
				if burst.lifetime.Max > recipe.life then
					error(`{name}.{burst.name} lives {burst.lifetime.Max} s, longer than the effect's {recipe.life} s`)
				end
			end
		end
	end)

	it("can't pass the phone's live-particle cap even with every pooled rig busy at full quality", function()
		local worst = 0
		for _, recipe in CombatFx.Recipes do
			local per = 0
			for _, burst in recipe.bursts do
				per += burst.count
			end
			worst += per * recipe.pool
		end
		expect(worst <= VfxBudget.TOUCH_MAX_LIVE).toBe(true)
	end)

	it("draws foam and puffs with a soft built-in sprite, not the default sparkle", function()
		local soft = 0
		for _, recipe in CombatFx.Recipes do
			for _, burst in recipe.bursts do
				if burst.name == "Foam" or burst.name == "Puff" then
					expect(burst.props.Texture).toBe(CombatFx.SOFT_SPRITE)
					soft += 1
				end
			end
		end
		expect(soft).toBe(3) -- the muzzle, a hit and a wall
		expect(string.sub(CombatFx.SOFT_SPRITE, 1, 9)).toBe("rbxasset:") -- ships with the engine: no upload, no licence
	end)

	it("gives every piece of a hit's confetti the ink edge that reads on the cream floor", function()
		local pieces = 0
		for _, recipe in { CombatFx.Recipes.Hit, CombatFx.Recipes.HitHeavy } do
			for _, burst in recipe.bursts do
				if not table.find({ "Flash", "Foam" }, burst.name) then
					expect(burst.image).toBe("HeadStar")
					expect(burst.colors).never.toContain(UiStyle.Colors.Ink) -- a dark speck reads as dirt
					pieces += burst.count
				end
			end
		end
		expect(pieces).toBe(17) -- 10 on every hit, 7 more on a heavy one
	end)

	it("is short: placeholders flash and clear inside half a second", function()
		for _, recipe in CombatFx.Recipes do
			expect(recipe.life <= 0.6).toBe(true)
		end
	end)
end)
