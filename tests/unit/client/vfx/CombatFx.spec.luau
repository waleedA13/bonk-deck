--!strict
-- Placeholder fire and hit effects (#7): which event plays what, the all-ages colours and the phone budget.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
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

	it("leaves someone else's puff where their shot started, even right by your camera", function()
		CombatFx.reset()
		local camera = Vector3.new(0, 5, 0)
		local origin = camera + Vector3.new(0, 0, -1)
		expect(CombatFx.playShot(shot(origin, Vector3.new(0, 0, -1)), false, camera)).toBe(true)
		local rig = CombatFx.lastRig("Muzzle") :: any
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

	it("adds the heavy anime burst (star, shock ring, streaks) on top of the hit for a heavy hit (#23)", function()
		CombatFx.reset()
		local position = Vector3.new(2, 4, 6)
		expect(CombatFx.playHit(hit(ME, OTHER, position), ME, nil, true)).toBe(true)
		local heavy = CombatFx.lastRig("HitHeavy") :: any
		expect(heavy).never.toBeNil()
		expect((heavy.part.Position - position).Magnitude < 0.5).toBe(true)
		CombatFx.reset()
		CombatFx.playHit(hit(ME, OTHER, position), ME, nil)
		expect(CombatFx.lastRig("HitHeavy")).toBeNil()
	end)

	it("draws the heavy burst's star and ring with built-in sprites until the drawn textures are uploaded", function()
		local textures = {}
		for _, burst in CombatFx.Recipes.HitHeavy.bursts do
			textures[burst.name] = burst.props.Texture
		end
		expect(string.sub(textures.Star, 1, 9)).toBe("rbxasset:")
		expect(string.sub(textures.Ring, 1, 9)).toBe("rbxasset:")
	end)

	it("uses an uploaded texture id in place of the built-in sprite, with the star's flipbook", function()
		CombatFx.reset()
		CombatFx.Images.Star = "rbxassetid://1"
		CombatFx.playHit(hit(ME, OTHER, Vector3.zero), ME, nil, true)
		local star = (CombatFx.lastRig("HitHeavy") :: any).emitters.Star
		CombatFx.Images.Star = ""
		CombatFx.reset()
		expect(star.Texture).toBe("rbxassetid://1")
		expect(star.FlipbookLayout).toBe(Enum.ParticleFlipbookLayout.Grid2x2)
		expect(star.Lifetime.Max <= CombatFx.Recipes.HitHeavy.life).toBe(true)
	end)

	it("puts the big headshot burst on the head (#115)", function()
		CombatFx.reset()
		local head = Vector3.new(0, 5, -20)
		expect(CombatFx.playHeadshot(head, true, Vector3.new(0, 5, 0), false)).toBe(true)
		local rig = CombatFx.lastRig("Headshot") :: any
		expect((rig.part.Position - head).Magnitude < 0.01).toBe(true)
	end)

	it("never flashes the headshot burst more than 3 times a second", function()
		CombatFx.reset()
		local head, camera = Vector3.new(0, 5, -20), Vector3.new(0, 5, 0)
		expect(CombatFx.playHeadshot(head, true, camera, false)).toBe(true)
		expect(CombatFx.playHeadshot(head, true, camera, false)).toBe(false)
		expect(CombatFx.playHeadshot(head, true, camera, true)).toBe(false)
		task.wait(CombatFx.HEADSHOT_GAP + 0.05)
		expect(CombatFx.playHeadshot(head, true, camera, false)).toBe(true)
		expect(3 * CombatFx.HEADSHOT_GAP >= 1).toBe(true)
	end)

	it("keeps a point-blank headshot burst from filling the screen", function()
		CombatFx.reset()
		local camera = Vector3.new(0, 5, 0)
		expect(CombatFx.playHeadshot(camera + Vector3.new(0, 0, -2), true, camera, false)).toBe(true)
		local offset = (CombatFx.lastRig("Headshot") :: any).part.Position - camera
		expect(math.abs(offset.Magnitude - CombatFx.HEADSHOT_NEAR) < 0.01).toBe(true)
		expect(CombatFx.playHeadshot(camera, true, camera, false)).toBe(false) -- no direction to push it along
	end)

	-- The shapes behind the head, without the flying pieces.
	local function shapes(look: any): { any }
		local list = {}
		for _, burst in look.bursts do
			if burst.image == "Burst" and burst.props.Speed.Max == 0 then
				table.insert(list, burst)
			end
		end
		return list
	end

	it(
		"calms every headshot look under Reduce Motion: one smaller, see-through shape that never moves or grows",
		function()
			for _, look in CombatFx.HeadshotLooks do
				local calm = 0
				for _, burst in look.bursts do
					if burst.still then
						calm += burst.count
						expect(burst.props.Speed.Max).toBe(0)
						local size: NumberSequence = burst.props.Size
						expect(size.Keypoints[1].Value < look.bursts[1].props.Size.Keypoints[2].Value).toBe(true)
						expect(size.Keypoints[1].Value).toBe(size.Keypoints[#size.Keypoints].Value)
						expect(burst.props.Transparency.Keypoints[1].Value > 0).toBe(true)
					end
				end
				expect(calm).toBe(1)
			end
			expect(CombatFx.plays({ still = true } :: any, true)).toBe(true)
			expect(CombatFx.plays({ still = true } :: any, false)).toBe(false)
			expect(CombatFx.plays({} :: any, true)).toBe(false)
			expect(CombatFx.plays({} :: any, false)).toBe(true)
		end
	)

	it("ends every headshot look by shrinking, not fading: see-through white turns grey over the map", function()
		for _, look in CombatFx.HeadshotLooks do
			local seen = 0
			for _, burst in shapes(look) do
				if not burst.still then
					seen += 1
					for _, key in (burst.props.Transparency :: NumberSequence).Keypoints do
						expect(key.Value).toBe(0)
					end
					local size = (burst.props.Size :: NumberSequence).Keypoints
					expect(size[#size].Value < size[1].Value / 2).toBe(true)
				end
			end
			expect(seen >= 2).toBe(true) -- at least a shape and its ink edge
		end
	end)

	it("draws every headshot look behind the head and gone in about a tenth of a second", function()
		for _, look in CombatFx.HeadshotLooks do
			for _, burst in shapes(look) do
				expect(burst.props.ZOffset < 0).toBe(true)
				expect(burst.lifetime.Max <= 0.13).toBe(true)
			end
		end
	end)

	it("fits every headshot look in the same particle budget, so switching it can't pass the phone cap", function()
		for _, look in CombatFx.HeadshotLooks do
			local count = 0
			for _, burst in look.bursts do
				count += burst.count
			end
			expect(count <= 17).toBe(true)
		end
		expect(CombatFx.Recipes.Headshot).toBe(CombatFx.HeadshotLooks[CombatFx.HEADSHOT_LOOK])
	end)

	it("turns the berry burst's coloured shape and its ink edge by the same angle on every hit", function()
		local active = CombatFx.Recipes.Headshot
		CombatFx.Recipes.Headshot = CombatFx.HeadshotLooks.Berry -- whichever look is switched on
		CombatFx.reset()
		for name, look in CombatFx.HeadshotLooks do
			for _, burst in look.bursts do
				if name == "White" then
					expect(burst.turn).toBeNil()
				end
			end
		end
		expect(CombatFx.playHeadshot(Vector3.new(0, 5, -20), true, Vector3.new(0, 5, 0), false)).toBe(true)
		local emitters = (CombatFx.lastRig("Headshot") :: any).emitters
		expect(emitters.Berry.Rotation.Min).toBe(emitters.InkEdge.Rotation.Min)
		expect(emitters.Core.Rotation.Min == emitters.Berry.Rotation.Min).toBe(false)
		CombatFx.Recipes.Headshot = active
		CombatFx.reset()
	end)

	it("stretches the berry burst's shards along their flight, not across it", function()
		local seen = 0
		for _, burst in CombatFx.HeadshotLooks.Berry.bursts do
			if burst.props.Orientation == Enum.ParticleOrientation.VelocityParallel then
				seen += 1
				for _, key in (burst.props.Squash :: NumberSequence).Keypoints do
					expect(key.Value < 0).toBe(true) -- Roblox's particle guide: negative with VelocityParallel
				end
			end
		end
		expect(seen).toBe(2)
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

	it("uses only style-sheet foam and confetti colours: no red, no reserved danger, curse or reward hues", function()
		for name, recipe in CombatFx.Recipes do
			for _, burst in recipe.bursts do
				for _, color in burst.colors do
					if not isAllowed(color) then
						error(`{name}.{burst.name} uses {color:ToHex()}, which isn't a foam or confetti colour`)
					end
				end
			end
		end
	end)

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
		expect(soft).toBe(2)
		expect(string.sub(CombatFx.SOFT_SPRITE, 1, 9)).toBe("rbxasset:") -- ships with the engine: no upload, no licence
	end)

	it("puts enough dark flecks in a hit to read on the cream floor, even at touch quality", function()
		for _, burst in CombatFx.Recipes.Hit.bursts do
			if burst.name == "Ink" then
				expect(VfxBudget.count(burst.count, VfxBudget.TOUCH_QUALITY) >= 2).toBe(true)
			end
		end
	end)

	it("is short: placeholders flash and clear inside half a second", function()
		for _, recipe in CombatFx.Recipes do
			expect(recipe.life <= 0.6).toBe(true)
		end
	end)
end)
