--!strict
-- The Pop Quiz knockout on screen (#451): the body gives way to popcorn, on this client only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local PopQuizFx = require(Client.vfx.PopQuizFx)
local PopQuizLook = require(Client.vfx.PopQuizLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local EYE = Vector3.new(0, 5, 20)
local made: { Instance } = {}

local function fake(): BasePart
	return Instance.new("Part")
end

local function ready()
	PopQuizFx.start(fake, function() end)
	task.wait()
end

local function body(at: Vector3?): Model
	local model = Instance.new("Model")
	for name, up in { HumanoidRootPart = 3, Head = 4.5 } :: { [string]: number } do
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Position = (at or Vector3.zero) + Vector3.yAxis * up
		part.Parent = model
	end
	local face = Instance.new("Decal")
	face.Parent = model:FindFirstChild("Head")
	model.Parent = Workspace
	table.insert(made, model)
	return model
end

local function shown(within: Instance?): { BasePart }
	local found: { BasePart } = {}
	for _, part in (within or Workspace:FindFirstChild(PopQuizFx.FOLDER) :: Instance):GetChildren() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			table.insert(found, part)
		end
	end
	return found
end

local function seen(model: Model): number
	local count = 0
	for _, item in model:GetDescendants() do
		if (item:IsA("BasePart") or item:IsA("Decal")) and (item :: any).LocalTransparencyModifier < 1 then
			count += 1
		end
	end
	return count
end

-- The body the flash is on, nil for none.
local function flashed(): Instance?
	local light = (Workspace:FindFirstChild(PopQuizFx.FOLDER) :: Instance):FindFirstChildOfClass(
			"Highlight"
		) :: Highlight
	return if light.Enabled then light.Adornee else nil
end

-- `seconds` go by at 50 frames a second. Returns whether any burst goes on.
local function pass(seconds: number): boolean
	local on = true
	for _ = 1, math.round(seconds * 50) do
		on = PopQuizFx.step(0.02)
	end
	return on
end

afterEach(function()
	PopQuizFx.stop()
	for _, thing in made do
		thing:Destroy()
	end
	table.clear(made)
end)

describe("PopQuizFx.play", function()
	it("the body turns into popcorn and stays gone", function()
		ready()
		local loser = body()
		expect(PopQuizFx.play(loser, EYE)).toBe(true)
		expect(seen(loser)).toBe(3) -- flashes first
		expect(flashed()).toBe(loser)
		pass(PopQuizLook.BODY + 0.04)
		expect(seen(loser)).toBe(0)
		local root = loser:FindFirstChild("HumanoidRootPart") :: BasePart
		expect(root.CanCollide or root.CanQuery).toBe(false) -- no aim stops at it
		pass(0.04)
		expect(flashed()).toBeNil()
		expect(#shown()).toBeGreaterThanOrEqual(#PopQuizLook.Pieces)
		expect(pass(PopQuizLook.LIFE)).toBe(false)
		expect(#shown()).toBe(0)
		expect(seen(loser)).toBe(0)
	end)

	it("a frame the game froze for swallows neither the flash nor the pop", function()
		ready()
		local loser = body()
		PopQuizFx.play(loser, EYE)
		expect(PopQuizFx.step(0.7)).toBe(true)
		expect(seen(loser)).toBe(3)
		expect(flashed()).toBe(loser)
		expect(PopQuizFx.step(0.7)).toBe(true)
		expect(seen(loser)).toBe(0)
		expect(#shown()).toBeGreaterThanOrEqual(#PopQuizLook.Pieces)
	end)

	it("a hat that loads late is gone too", function()
		ready()
		local loser = body()
		PopQuizFx.play(loser, EYE)
		pass(PopQuizLook.BODY + 0.04)
		local hat = Instance.new("Part")
		hat.Parent = loser
		task.wait()
		expect(seen(loser)).toBe(0)
	end)

	it("does nothing until its models are there, so the normal knockout can play", function()
		local loser = body()
		expect(PopQuizFx.play(loser, EYE)).toBe(false)
		expect(seen(loser)).toBe(3)
	end)

	it("does nothing without a body that is loaded", function()
		ready()
		expect(PopQuizFx.play(Instance.new("Model"), EYE)).toBe(false)
	end)

	it("shows fewer pieces at a phone's quality", function()
		ready()
		PopQuizFx.play(body(), EYE, 0.6)
		pass(0.24)
		expect(#shown()).toBe(11) -- 6 big ones and 5 crumbs
	end)

	it("the smile looks at whoever watches", function()
		ready()
		PopQuizFx.play(body(Vector3.new(30, 0, 0)), Vector3.new(60, 8, 0))
		pass(0.2)
		local folder = Workspace:FindFirstChild(PopQuizFx.FOLDER) :: Instance
		local smile = folder:FindFirstChild("KernelB") :: BasePart
		expect(smile.CFrame.ZVector.X).toBeGreaterThan(0.8)
	end)

	it("goes the other way round every second time", function()
		ready()
		local sides: { number } = {}
		for _ = 1, 2 do
			PopQuizFx.play(body(), EYE)
			pass(PopQuizLook.POP + 0.2)
			for _, part in shown() do
				if part.Name == "KernelB" then
					table.insert(sides, part.Position.X)
				end
			end
			pass(PopQuizLook.LIFE)
		end
		expect(#sides).toBe(2)
		expect(math.abs(sides[1])).toBeGreaterThan(1)
		expect(sides[1] + sides[2]).toBeCloseTo(0, 1)
	end)

	it("uses its parts again, touches nothing, and never has more than three bursts", function()
		ready()
		for i = 1, 5 do
			expect(PopQuizFx.play(body(), EYE)).toBe(i <= 3) -- the normal knockout for the others
		end
		pass(0.2)
		local folder = Workspace:FindFirstChild(PopQuizFx.FOLDER) :: Instance
		local parts = #folder:GetChildren()
		expect(#shown()).toBeLessThanOrEqual(3 * (#PopQuizLook.Pieces + 1))
		pass(1)
		PopQuizFx.play(body(), EYE)
		pass(0.2)
		expect(#folder:GetChildren()).toBe(parts)
		for _, part in shown() do
			expect(part.Anchored).toBe(true)
			expect(part.CanCollide or part.CanTouch or part.CanQuery or part.CastShadow).toBe(false)
		end
	end)

	it("goes on to its end when the body is taken away in the middle", function()
		ready()
		local loser = body()
		PopQuizFx.play(loser, EYE)
		pass(0.02)
		loser:Destroy()
		expect(pass(0.2)).toBe(true)
		expect(#shown()).toBeGreaterThanOrEqual(#PopQuizLook.Pieces)
		expect(pass(PopQuizLook.LIFE)).toBe(false)
		expect(#shown()).toBe(0)
		expect(flashed()).toBeNil()
	end)

	it("Reduced Motion: no flash and no burst, the popcorn stands there and goes", function()
		ready()
		local loser = body()
		PopQuizFx.play(loser, EYE, 1, true)
		expect(seen(loser)).toBe(0)
		local folder = Workspace:FindFirstChild(PopQuizFx.FOLDER) :: Instance
		expect(#shown()).toBe(#PopQuizLook.Pieces) -- no star
		expect(flashed()).toBeNil()
		local smile = folder:FindFirstChild("KernelB") :: BasePart
		local before = smile.CFrame
		pass(0.3)
		expect(smile.CFrame).toEqual(before)
		expect(pass(PopQuizLook.CALM)).toBe(false)
		expect(#shown()).toBe(0)
	end)

	it("plays in the shop's preview too", function()
		ready()
		local shop = Instance.new("Folder")
		shop.Parent = Workspace
		table.insert(made, shop)
		PopQuizFx.play(body(), EYE, 1, false, shop)
		pass(0.2)
		expect(#shown(shop)).toBeGreaterThanOrEqual(#PopQuizLook.Pieces)
		expect(#shown()).toBe(0)
	end)

	it("a shop closed in the middle of the preview takes nothing from the next knockouts", function()
		ready()
		local shop = Instance.new("Folder")
		shop.Parent = Workspace
		PopQuizFx.play(body(), EYE, 1, false, shop)
		pass(0.2)
		shop:Destroy()
		expect(pass(PopQuizLook.LIFE)).toBe(false)
		expect(PopQuizFx.play(body(), EYE)).toBe(true)
		pass(0.2)
		expect(#shown()).toBeGreaterThanOrEqual(#PopQuizLook.Pieces)
	end)
end)
