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
		if Workspace.CurrentCamera == nil then
			local new = Instance.new("Camera")
			new.Parent = Workspace
			local world: any = Workspace
			world.CurrentCamera = new
		end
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
		expect(at.Z < -1 and at.Z > -20 and math.abs(at.X) < 1 and math.abs(at.Y) < 1).toBe(true)
		stop()
		expect(Workspace.Terrain:FindFirstChild(VfxWarm.GUI_NAME)).toBeNil()
		expect(#home:GetChildren()).toBe(0)
	end)
end)
