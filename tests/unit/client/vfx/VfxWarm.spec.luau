--!strict
-- The warm-up that gets a short effect's pictures drawn before its first play (#115).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxWarm = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxWarm)

local describe = JestGlobals.describe
local it = JestGlobals.it
local afterEach = JestGlobals.afterEach
local expect = JestGlobals.expect

local PICTURE = "rbxasset://textures/particles/sparkles_main.dds" -- ships with the engine: nothing to download

local function needCamera()
	if Workspace.CurrentCamera == nil then
		local new = Instance.new("Camera")
		new.Parent = Workspace
		local world: any = Workspace
		world.CurrentCamera = new
	end
end

-- In the camera's view, or it isn't drawn, but off the crosshair: nothing covers it in the Practice Range.
local function lowInView(at: Vector3): boolean
	local half = -at.Z * math.tan(math.rad((Workspace.CurrentCamera :: Camera).FieldOfView / 2)) -- studs, half the view
	return at.Z < -1 and at.Z > -20 and math.abs(at.X) < 1 and at.Y < -0.3 * half and at.Y > -0.9 * half
end

describe("VfxWarm.start", function()
	local usualWait = VfxWarm.WAIT
	afterEach(function()
		VfxWarm.WAIT = usualWait
	end)

	it("draws each label picture, too small and faint to see, and skips ids that aren't uploaded yet", function()
		local home = Instance.new("Folder")
		local stop = VfxWarm.start(home, { PICTURE, "" }, {})
		local gui = home:FindFirstChild(VfxWarm.GUI_NAME) :: ScreenGui
		local labels = gui:GetChildren()
		expect(#labels).toBe(1)
		local image = labels[1] :: ImageLabel
		expect(image.Image).toBe(PICTURE)
		expect(image.Visible).toBe(true) -- a hidden label is never drawn
		expect(image.ImageTransparency < 1).toBe(true) -- nor is a fully see-through one
		expect(image.Size.X.Offset <= 4 and image.ImageTransparency > 0.9).toBe(true)
		stop()
	end)

	it("draws particle pictures apart from labels, and leaves nothing behind when stopped", function()
		VfxWarm.WAIT = 0.1 -- on the server in Studio's Play the download never ends
		needCamera()
		local home = Instance.new("Folder")
		local stop = VfxWarm.start(home, {}, { PICTURE, "" })
		local spot: Instance? = nil
		local ends = os.clock() + 5
		while spot == nil and os.clock() < ends do
			task.wait()
			spot = Workspace.Terrain:FindFirstChild(VfxWarm.GUI_NAME)
		end
		expect(spot).never.toBeNil()
		expect(#(spot :: Instance):GetChildren()).toBe(1)
		-- in view, or the particle is never drawn
		local at = (Workspace.CurrentCamera :: Camera).CFrame:PointToObjectSpace((spot :: Attachment).WorldPosition)
		expect(lowInView(at)).toBe(true)
		stop()
		expect(Workspace.Terrain:FindFirstChild(VfxWarm.GUI_NAME)).toBeNil()
		expect(#home:GetChildren()).toBe(0)
	end)

	it("keeps them above the floor at the widest field of view a player can set", function()
		VfxWarm.WAIT = 0.1
		needCamera()
		local camera = Workspace.CurrentCamera :: Camera
		local usual = camera.FieldOfView
		camera.FieldOfView = 110
		local given: { Instance } = { Instance.new("Part") }
		local stop = VfxWarm.start(Instance.new("Folder"), {}, {}, given)
		local folder: Instance? = nil
		local ends = os.clock() + 5
		while folder == nil and os.clock() < ends do
			task.wait()
			folder = Workspace:FindFirstChild(VfxWarm.GUI_NAME)
		end
		local copy = folder and folder:FindFirstChildWhichIsA("BasePart")
		local at = if copy then camera.CFrame:PointToObjectSpace(copy.Position) else Vector3.zero
		local low = lowInView(at)
		camera.FieldOfView = usual
		stop()
		expect(low).toBe(true)
		expect(at.Y > -4).toBe(true) -- your eyes are about 4.5 studs up, and what the floor hides may never be drawn
	end)

	it("draws a tiny copy of each shape in view, that no shot or player can touch", function()
		VfxWarm.WAIT = 0.1
		needCamera()
		local food = Instance.new("Part")
		food.Size = Vector3.new(1, 1, 3)
		local given: { Instance } = { food, Instance.new("Attachment") }
		local stop = VfxWarm.start(Instance.new("Folder"), {}, {}, given)
		local folder: Instance? = nil
		local ends = os.clock() + 5
		while folder == nil and os.clock() < ends do
			task.wait()
			folder = Workspace:FindFirstChild(VfxWarm.GUI_NAME)
		end
		expect(folder).never.toBeNil()
		local shapes = (folder :: Instance):GetChildren()
		expect(#shapes).toBe(1)
		local copy = shapes[1] :: BasePart
		expect(copy.Transparency).toBe(0) -- a see-through one may never be drawn
		expect(copy.Size.Magnitude < 0.05).toBe(true)
		expect(food.Size).toEqual(Vector3.new(1, 1, 3))
		expect(copy.Anchored).toBe(true)
		expect(copy.CanCollide or copy.CanQuery or copy.CanTouch).toBe(false)
		local at = (Workspace.CurrentCamera :: Camera).CFrame:PointToObjectSpace(copy.Position)
		expect(lowInView(at)).toBe(true)
		stop()
		expect(Workspace:FindFirstChild(VfxWarm.GUI_NAME)).toBeNil()
	end)

	it("brings many shapes in a few at a time, the first given first, and then draws them all", function()
		VfxWarm.WAIT = 0.1
		needCamera()
		local given: { Instance } = {}
		for i = 1, 40 do
			local part = Instance.new("Part")
			part.Name = tostring(i)
			table.insert(given, part)
		end
		local stop = VfxWarm.start(Instance.new("Folder"), {}, {}, given)
		local folder: Instance? = nil
		local ends = os.clock() + 5
		while folder == nil and os.clock() < ends do
			task.wait()
			folder = Workspace:FindFirstChild(VfxWarm.GUI_NAME)
		end
		expect(folder).never.toBeNil()
		local home = folder :: Instance
		-- all at once is one long frame
		expect(#home:GetChildren() < 20).toBe(true)
		expect(home:FindFirstChild("1")).never.toBeNil()
		expect(home:FindFirstChild("40")).toBeNil()
		while #home:GetChildren() < 40 and os.clock() < ends do
			task.wait()
		end
		expect(#home:GetChildren()).toBe(40)
		stop()
		expect(Workspace:FindFirstChild(VfxWarm.GUI_NAME)).toBeNil()
	end)
end)
