--!strict
-- Headshots (#115): the sparks' size on screen, and when the sparks and the damage number are left out.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local CombatFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CombatFx)
local HeadshotFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HeadshotFx)
local HitFeedback = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeedback)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

describe("HeadshotFx.sparkScale", function()
	-- How far the longest spark reaches from the top of the head, in px.
	local function reach(viewportY: number, depth: number, mine: boolean, fov: number?): number
		local degrees = fov or 70
		local perStud = viewportY / (2 * depth * math.tan(math.rad(degrees) / 2))
		return HeadshotFx.sparkScale(viewportY, depth, degrees, mine) * CombatFx.SPARK_REACH * perStud
	end

	it("never fills the screen, however close the head is", function()
		for _, viewportY in { 320, 338, 736, 1080 } do
			for _, depth in { 0.5, 1.6, 3, 6, 15, 107 } do
				expect(reach(viewportY, depth, true) <= 0.321 * viewportY).toBe(true)
			end
		end
	end)

	it("shows your own hit past the X from across the map (107 studs is 30 m), scoped or not", function()
		for _, depth in { 25, 50, 107, 200 } do
			for _, fov in { 35, 70 } do
				for _, viewportY in { 338, 390, 430, 1080 } do
					local x = HitFeedback.MARKER_SIZE * HitFeedback.markerScale(viewportY)
					expect(reach(viewportY, depth, true, fov) > 1.5 * x).toBe(true)
				end
			end
		end
	end)

	it("is half again life size in between, and far away for a hit you only watch", function()
		expect(HeadshotFx.sparkScale(1080, 15, 70, true)).toBeCloseTo(1.5)
		expect(HeadshotFx.sparkScale(1080, 107, 70, false)).toBeCloseTo(1.5)
	end)

	it("draws them smaller on a far target than on a near one on a phone (Galaxy A06, 338 px)", function()
		expect(reach(338, 35, true) < 0.8 * reach(338, 12, true)).toBe(true)
	end)

	it("falls back to life size for a head behind the camera or a broken view", function()
		for _, depth in { 0, -5, 0 / 0, math.huge } do
			expect(HeadshotFx.sparkScale(1080, depth, 70, true)).toBe(1)
		end
		expect(HeadshotFx.sparkScale(0, 20, 70, true)).toBe(1)
	end)
end)

describe("HeadshotFx on a head", function()
	local made: { Instance } = {}
	local cameraHome: CFrame? = nil

	local function target(): Model
		if workspace.CurrentCamera == nil then
			local new = Instance.new("Camera")
			new.Parent = workspace
			local world: any = workspace
			world.CurrentCamera = new
		end
		local camera = workspace.CurrentCamera :: Camera
		cameraHome = cameraHome or camera.CFrame
		camera.CFrame = CFrame.new(0, 5000, 0) -- clear of the map
		local model = Instance.new("Model")
		local head = Instance.new("Part")
		head.Name = "Head"
		head.Anchored = true
		head.CFrame = camera.CFrame * CFrame.new(0, 0, -20)
		head.Parent = model
		model.Parent = workspace
		table.insert(made, model)
		return model
	end

	afterEach(function()
		HeadshotFx.reset()
		CombatFx.reset()
		if cameraHome then
			-- Every spec shares this camera: left up here, effects that skip far targets drew nothing (ShieldPopFx).
			(workspace.CurrentCamera :: Camera).CFrame = cameraHome
			cameraHome = nil
		end
		for _, thing in made do
			thing:Destroy()
		end
		table.clear(made)
	end)

	it("starts the sparks at the top of the head, so they grow with a Melon Head", function()
		local model = target()
		local head = (model :: any).Head :: BasePart
		head.Size = Vector3.new(2.4, 2.4, 2.4)
		expect(HeadshotFx.sparks(model, true)).toBe(true)
		local at = (CombatFx.lastRig("Headshot") :: any).part.Position - head.Position
		expect(at.Y > 0.8 and at.Y < 1.2).toBe(true)
	end)

	it("opens the sparks wide on a short view only", function()
		expect(HeadshotFx.sparks(target(), true)).toBe(true)
		local rig = CombatFx.lastRig("Headshot") :: any
		local highest = 0
		for _, burst in CombatFx.Recipes.Headshot.bursts do
			if burst.tilt then
				local up = (rig.emitters[burst.name].Parent :: Attachment).WorldCFrame.UpVector
				highest = math.max(highest, up.Y)
			end
		end
		-- A view's size can't be set from a script, so this checks the side of the limit the test runs on.
		local height = (workspace.CurrentCamera :: Camera).ViewportSize.Y
		expect(highest < 0.25).toBe(height < HeadshotFx.SHORT_SCREEN)
	end)

	it("draws nothing over a head hidden behind cover, so it never gives away where a player hides", function()
		local model = target()
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(6, 6, 1)
		wall.CFrame = (workspace.CurrentCamera :: Camera).CFrame * CFrame.new(0, 0, -10)
		wall.Parent = workspace
		table.insert(made, wall)
		task.wait()
		expect(HeadshotFx.number(model, "30")).toBe(false)
		expect(HeadshotFx.sparks(model, false)).toBe(false)
		wall:Destroy()
		task.wait()
		expect(HeadshotFx.sparks(model, false)).toBe(true) -- the same head in the open
	end)

	it("draws nothing when the camera is inside the head: you are spectating the player who got hit", function()
		local model = target()
		local head = (model :: any).Head :: BasePart
		head.CFrame = (workspace.CurrentCamera :: Camera).CFrame * CFrame.new(0, 0, -0.3) -- they moved since that frame
		expect(HeadshotFx.number(model, "30")).toBe(false)
		expect(HeadshotFx.sparks(model, false)).toBe(false)
	end)

	it("starts the number past the wide sparks, under the player row, on a short view only", function()
		-- Galaxy A06 at 12 studs. The code gets a reach of 69 px from the camera's view, which leaves out the system bar;
		-- on the glass the spark reaches 74.
		local start, low = HeadshotFx.numberSpot(26, 69, true)
		expect(start > 74).toBe(true)
		expect(start < 74 + 8).toBe(true) -- and still beside the head
		-- Between the row, 22 px above the crosshair, and the pistol, 42 below: 35 px high text with its stroke.
		expect(low * 35 - 20.5 >= -22 and low * 35 + 20.5 <= 42).toBe(true)
		expect(low > 0.3).toBe(true) -- room to rise under the row
		start, low = HeadshotFx.numberSpot(26, 74, false)
		expect(start).toBe(34)
		expect(low).toBe(0)
	end)

	it("puts the number at the spot for this view", function()
		local model = target()
		local camera = workspace.CurrentCamera :: Camera
		expect(HeadshotFx.number(model, "99")).toBe(true)
		local label: TextLabel? = nil
		for _, gui in (workspace:FindFirstChild(HeadshotFx.FOLDER_NAME) :: Folder):GetChildren() do
			if (gui :: BillboardGui).Enabled then
				label = (gui :: any).Number
			end
		end
		local head, height, fov = (model :: any).Head :: BasePart, camera.ViewportSize.Y, camera.FieldOfView
		local depth = (head.Position - camera.CFrame.Position):Dot(camera.CFrame.LookVector)
		local perStud = height / (2 * depth * math.tan(math.rad(fov / 2)))
		local reach = HeadshotFx.sparkScale(height, depth, fov, true) * CombatFx.SPARK_REACH * perStud
		-- A view's size can't be set from a script, so this checks the side of the limit the test runs on.
		local start, low = HeadshotFx.numberSpot(head.Size.X * perStud, reach, height < HeadshotFx.SHORT_SCREEN)
		local at, size = (label :: TextLabel).Position, (label :: TextLabel).Size
		expect(at.X.Offset).toBeCloseTo(start + 1.12 * size.X.Offset / 2, -0.5)
		expect(at.Y.Offset).toBeCloseTo((0.4 + low) * (label :: TextLabel).TextSize, -0.5)
	end)

	it("draws the number over the held gun and cover, and only where the head can be seen", function()
		-- In the world, the rubber chicken hid half of it on a phone, and a pillar or hedge beside the target all of it.
		local model = target()
		local head = (model :: any).Head :: BasePart
		expect(HeadshotFx.number(model, "99")).toBe(true)
		local shown: BillboardGui? = nil
		for _, gui in (workspace:FindFirstChild(HeadshotFx.FOLDER_NAME) :: Folder):GetChildren() do
			if (gui :: BillboardGui).Enabled then
				shown = gui :: BillboardGui
			end
		end
		expect((shown :: BillboardGui).AlwaysOnTop).toBe(true)
		local function off(from: Vector3): number
			local at = (shown :: BillboardGui).Adornee
			return ((if at and at:IsA("Attachment") then at.WorldPosition else (at :: BasePart).Position) - from).Magnitude
		end
		expect(off(head.Position) < 0.01).toBe(true)
		head.CFrame += Vector3.new(3, 0, 0) -- running in the open: it stays beside the head
		task.wait(0.1)
		local seen = head.Position
		expect(off(seen) < 0.01).toBe(true)
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(6, 6, 1)
		wall.CFrame = (workspace.CurrentCamera :: Camera).CFrame * CFrame.new(6, 0, -10)
		wall.Parent = workspace
		table.insert(made, wall)
		head.CFrame += Vector3.new(9, 0, 0) -- behind it: the number stays where the head was seen
		task.wait(0.1)
		expect(off(seen) < 0.01).toBe(true)
		wall:Destroy()
		task.wait(0.1)
		expect(off(seen) < 0.01).toBe(true) -- also when the head shows again
		HeadshotFx.reset()
		expect(workspace.Terrain:FindFirstChild("HeadshotSpot1")).toBeNil()
	end)

	it("shows the whole number at any height", function()
		expect(HeadshotFx.number(target(), "99")).toBe(true)
		local folder = workspace:FindFirstChild(HeadshotFx.FOLDER_NAME) :: Folder
		for _, gui in folder:GetChildren() do
			if (gui :: BillboardGui).Enabled then
				local label = (gui :: any).Number :: TextLabel
				local reach = math.abs(label.Position.Y.Offset) + 1.12 * label.Size.Y.Offset / 2
				expect(reach <= (gui :: BillboardGui).Size.Y.Offset / 2).toBe(true)
			end
		end
	end)

	it("restarts on the same target, even while the last number is fading out", function()
		local model = target()
		expect(HeadshotFx.number(model, "30")).toBe(true)
		task.wait(0.55) -- the exit runs from 0.5 to 0.66 s
		expect(HeadshotFx.number(model, "30")).toBe(true)
		task.wait(0.2) -- past the first exit's end, well before the second's start
		local folder = workspace:FindFirstChild(HeadshotFx.FOLDER_NAME) :: Folder
		local shown = 0
		for _, gui in folder:GetChildren() do
			if (gui :: BillboardGui).Enabled then
				shown += 1
				expect(((gui :: any).Number :: TextLabel).TextTransparency).toBe(0)
			end
		end
		expect(shown).toBe(1)
	end)

	-- #311
	it("draws a body hit's number smaller and white, a headshot's yellow, in one place per target", function()
		local model = target()
		local function shown(): TextLabel
			local folder = workspace:FindFirstChild(HeadshotFx.FOLDER_NAME) :: Folder
			local labels: { TextLabel } = {}
			for _, gui in folder:GetChildren() do
				if (gui :: BillboardGui).Enabled then
					table.insert(labels, (gui :: any).Number)
				end
			end
			expect(#labels).toBe(1)
			return labels[1]
		end
		HeadshotFx.number(model, "30")
		local headshot = shown().TextSize
		expect(shown().TextColor3).toEqual(UiStyle.Colors.Action)
		HeadshotFx.number(model, "20", true)
		expect(shown().Text).toBe("20")
		expect(shown().TextColor3).toEqual(UiStyle.Colors.Text)
		expect(shown().TextSize < headshot).toBe(true)
		HeadshotFx.number(model, "30")
		expect(shown().TextColor3).toEqual(UiStyle.Colors.Action)
		expect(shown().TextSize).toBe(headshot)
	end)

	it("puts a body hit's number at the height it landed on a phone, under the player row", function()
		local model = target()
		local head = (model :: any).Head :: BasePart
		local short = (workspace.CurrentCamera :: Camera).ViewportSize.Y < HeadshotFx.SHORT_SCREEN
		local low = if short then 1.5 else 0
		expect(HeadshotFx.number(model, "20", true, head.Position - Vector3.yAxis * 1.5)).toBe(true)
		head.CFrame += Vector3.new(1, 0, 0) -- and keeps it on a running target
		task.wait(0.1)
		local spot = workspace.Terrain:FindFirstChild("HeadshotSpot1") :: Attachment
		expect((spot.WorldPosition - (head.Position - Vector3.yAxis * low)).Magnitude < 0.01).toBe(true)
		head.CFrame -= Vector3.yAxis * 5 -- hit in a jump, lands again: never under the floor
		task.wait(0.1)
		expect((spot.WorldPosition - head.Position).Magnitude < 0.01).toBe(true)
	end)

	it("shows a number as far as the longest gun reaches", function()
		for _, weapon in WeaponConfig.Weapons do
			expect(HeadshotFx.MAX_DISTANCE >= weapon.maxRange).toBe(true)
		end
	end)

	it("puts a body hit's number where it landed when the target has ducked since", function()
		local model = target()
		local camera = workspace.CurrentCamera :: Camera
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(4, 4, 1)
		wall.CFrame = camera.CFrame * CFrame.new(0, 0, -10)
		wall.Parent = workspace
		table.insert(made, wall)
		task.wait()
		local landed = (camera.CFrame * CFrame.new(8, 0, -20)).Position
		expect(HeadshotFx.number(model, "30", false, landed)).toBe(false) -- a headshot's stays with the head
		expect(HeadshotFx.number(model, "20", true, (camera.CFrame * CFrame.new(0, 0, -20)).Position)).toBe(false)
		expect(HeadshotFx.number(model, "20", true, landed)).toBe(true)
		for _, gui in (workspace:FindFirstChild(HeadshotFx.FOLDER_NAME) :: Folder):GetChildren() do
			local adornee = (gui :: BillboardGui).Adornee
			if (gui :: BillboardGui).Enabled and adornee then
				expect(((adornee :: Attachment).WorldPosition - landed).Magnitude < 0.01).toBe(true)
			end
		end
	end)
end)
