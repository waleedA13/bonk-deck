--!strict
-- The Practice Range's floor mirror and speed lines (#24).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RangeLook = require(StarterPlayer.StarterPlayerScripts.Client.Range.RangeLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("RangeLook.spot", function()
	it("puts a light's reflection where its mirror image under the floor crosses the floor", function()
		local eye, light = Vector3.new(3, 5, 8), Vector3.new(-15, 20, -29)
		local at = RangeLook.spot(eye, light)
		-- the straight line from the eye to the light's image (same spot, as far below the floor) goes through it
		local toImage = (Vector3.new(light.X, -light.Y, light.Z) - eye).Unit
		expect((at - eye).Unit:Dot(toImage)).toBeCloseTo(1, 5)
		expect(at.Y).toBeCloseTo(0, 5)
	end)

	it("says how much smaller the reflection is", function()
		local _, scale = RangeLook.spot(Vector3.new(0, 5, 0), Vector3.new(0, 20, -10))
		expect(scale).toBeCloseTo(0.2, 5)
	end)

	it("stays finite with the eye on or under the floor", function()
		local at, scale = RangeLook.spot(Vector3.new(0, -3, 0), Vector3.new(0, 20, -10))
		expect(at.Magnitude).toBeLessThan(11)
		expect(scale).toBeGreaterThan(0)
		expect(scale).toBeLessThan(1)
	end)
end)

describe("RangeLook.pool", function()
	local eye = Vector3.new(0, 5, 10)

	it("mirrors a lamp as the same rectangle made smaller, with a soft edge", function()
		local at, size = RangeLook.pool(eye, CFrame.new(0, 20, -10), Vector3.new(9, 0, 3))
		expect(at.Z).toBeCloseTo(6, 5)
		expect(size.X).toBeCloseTo(9 * 0.2 + RangeLook.SOFT * 0.2, 5)
		expect(size.Z).toBeCloseTo(3 * 0.2 + RangeLook.SOFT * 0.2, 5)
	end)

	it("mirrors a window on either side, from its sill's reflection to its top's", function()
		for _, side in { -1, 1 } do
			local at, size = RangeLook.pool(eye, CFrame.new(side * 25, 15, -10), Vector3.new(0, 10, 40))
			-- sill at y 10: a third of the way; top at y 20: a fifth
			expect(at.X).toBeCloseTo(side * 25 * (1 / 3 + 1 / 5) / 2, 4)
			local scale = (1 / 3 + 1 / 5) / 2
			expect(size.X).toBeCloseTo(RangeLook.SOFT * scale + 25 * (1 / 3 - 1 / 5), 4)
			expect(size.Z).toBeCloseTo((40 + RangeLook.SOFT) * scale + 20 * (1 / 3 - 1 / 5), 4)
		end
	end)
end)

describe("RangeLook mirrors", function()
	local folder: Folder, light: Part
	JestGlobals.beforeEach(function()
		folder, light = Instance.new("Folder"), Instance.new("Part")
		light.Size, light.CFrame, light.Color = Vector3.new(9, 0.2, 3), CFrame.new(0, 20, -10), Color3.new(1, 0.5, 0)
	end)
	JestGlobals.afterEach(function()
		folder:Destroy()
		light:Destroy()
	end)

	it("give a light one glow in its colour that lies on the floor and that nothing can touch", function()
		light:SetAttribute("Fade", 0.45)
		local pool = RangeLook.addMirror(light, folder).pool
		local glow = pool:FindFirstChildWhichIsA("Decal") :: Decal
		expect(#folder:GetChildren()).toBe(1)
		expect(pool.Anchored).toBe(true)
		expect(pool.CanCollide or pool.CanQuery or pool.CanTouch).toBe(false)
		expect(pool.Transparency).toBe(1)
		expect(glow.Face).toBe(Enum.NormalId.Top)
		expect(glow.Color3).toEqual(light.Color)
		expect(glow.Transparency).toBeCloseTo(0.45, 5)
	end)

	it("follow the eye, flat on the floor and as big as the reflection", function()
		local mirror = RangeLook.addMirror(light, folder)
		for _, eye in { Vector3.new(0, 5, 10), Vector3.new(8, 7, 4) } do
			RangeLook.moveMirrors({ mirror }, eye)
			local at, size = RangeLook.pool(eye, light.CFrame, light.Size)
			expect(mirror.pool.Position.X).toBeCloseTo(at.X, 3)
			expect(mirror.pool.Position.Z).toBeCloseTo(at.Z, 3)
			expect(mirror.pool.Position.Y).toBeGreaterThan(0)
			expect(mirror.pool.Position.Y).toBeLessThan(0.05)
			expect(mirror.pool.Size.X).toBeCloseTo(size.X, 3)
			expect(mirror.pool.Size.Z).toBeCloseTo(size.Z, 3)
		end
	end)

	it("are left alone while the eye stands still, and a new one is placed all the same", function()
		local old = RangeLook.addMirror(light, folder)
		local eye = Vector3.new(0, 5, 10)
		RangeLook.moveMirrors({ old }, eye)
		old.pool.Position += Vector3.xAxis * 50
		local moved = old.pool.Position
		local new = RangeLook.addMirror(light, folder)
		RangeLook.moveMirrors({ old, new }, eye + Vector3.xAxis * 0.005)
		expect(old.pool.Position).toEqual(moved)
		expect(new.pool.Position.Z).toBeCloseTo(6, 1)
	end)
end)

describe("RangeLook.addSpeedLines", function()
	it("draws slim lines that fade out behind the model, and none without a part to hold them", function()
		local model = Instance.new("Model")
		expect(#RangeLook.addSpeedLines(model)).toBe(0)
		local body = Instance.new("Part")
		body.Size, body.CFrame = Vector3.new(2.6, 4.5, 1.6), CFrame.new(4, 2.25, -15)
		body.Parent = model
		model.WorldPivot = CFrame.new(4, 0, -15)
		local lines = RangeLook.addSpeedLines(model)
		expect(#lines).toBe(3)
		for _, line in lines do
			local top, bottom = line.Attachment0 :: Attachment, line.Attachment1 :: Attachment
			expect(top.WorldPosition.Y - bottom.WorldPosition.Y).toBeLessThan(0.3) -- slim, so no target hides behind one
			expect(top.WorldPosition.Y).toBeLessThan(4.5)
			expect(bottom.WorldPosition.Y).toBeGreaterThan(0)
			expect(line.Lifetime).toBeLessThan(0.5)
			expect(line.Transparency.Keypoints[#line.Transparency.Keypoints].Value).toBe(1)
		end
		model:Destroy()
	end)
end)
