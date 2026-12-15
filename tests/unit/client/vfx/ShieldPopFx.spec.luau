--!strict
-- Bubble Wrap Armor's shield pop (#15): invisible while up, a flash when hit, a burst of shards when it breaks.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShieldPopFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ShieldPopFx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Instance } = {}

local function fakeCharacter(): Model
	local character = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Anchored = true
	root.Parent = character
	character.PrimaryPart = root
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	table.insert(made, character)
	return character
end

local function rootOf(character: Model): BasePart
	return character.PrimaryPart :: BasePart
end

local function chipParent(): Folder
	local folder = Instance.new("Folder")
	table.insert(made, folder)
	return folder
end

afterEach(function()
	for _, thing in made do
		if thing:IsA("Model") then
			ShieldPopFx.clear(thing)
		end
		thing:Destroy()
	end
	table.clear(made)
end)

describe("ShieldPopFx.eventFor", function()
	it("names what a change in shield means", function()
		expect(ShieldPopFx.eventFor(nil, 30)).toBe("appear")
		expect(ShieldPopFx.eventFor(30, 23)).toBe("hit")
		expect(ShieldPopFx.eventFor(23, 0)).toBe("break")
		expect(ShieldPopFx.eventFor(30, -4)).toBe("break")
	end)

	it("stays quiet when there is nothing to show", function()
		expect(ShieldPopFx.eventFor(nil, 0)).toBeNil()
		expect(ShieldPopFx.eventFor(18, 18)).toBeNil()
	end)

	it("treats a refill as the shield appearing again", function()
		expect(ShieldPopFx.eventFor(10, 30)).toBe("appear")
	end)
end)

describe("ShieldPopFx.labelFor", function()
	it("writes the shield left as a whole number, rounded up", function()
		expect(ShieldPopFx.labelFor(30)).toBe("+30")
		expect(ShieldPopFx.labelFor(17.5)).toBe("+18")
		expect(ShieldPopFx.labelFor(0.2)).toBe("+1")
		expect(ShieldPopFx.labelFor(75)).toBe("+75")
		expect(ShieldPopFx.labelFor(-1e-9)).toBe("+0") -- the count-down can undershoot
	end)
end)

describe("ShieldPopFx on a character", function()
	it("tracks the shield and keeps the body clear while it is up", function()
		local character = fakeCharacter()
		ShieldPopFx.set(character, 30)
		expect(ShieldPopFx.shieldLeft(character)).toBe(30)
		task.wait(0.6)
		local flash = rootOf(character):FindFirstChild("ShieldFlash", true)
		assert(flash and flash:IsA("Highlight"), "no flash")
		expect(flash.Adornee).toBe(character)
		expect(flash.Enabled).toBe(false) -- nothing on the body once the round-start flash is over
	end)

	it("keeps going after a hit and ends on the break", function()
		local character = fakeCharacter()
		ShieldPopFx.set(character, 30)
		ShieldPopFx.set(character, 18, Vector3.new(1, 3, 0))
		expect(ShieldPopFx.shieldLeft(character)).toBe(18)
		ShieldPopFx.set(character, 0)
		expect(ShieldPopFx.shieldLeft(character)).toBe(0)
		expect(ShieldPopFx.isActive(character)).toBe(false)
	end)

	it("does nothing for a character without a shield", function()
		local character = fakeCharacter()
		ShieldPopFx.set(character, 0)
		expect(ShieldPopFx.isActive(character)).toBe(false)
		expect(rootOf(character):FindFirstChild("ShieldPopFx")).toBeNil()
	end)

	it("shows the exact number in the chip where it is asked for", function()
		local character = fakeCharacter()
		local parent = chipParent()
		ShieldPopFx.set(character, 30, nil, parent)
		task.wait(0.1)
		expect(ShieldPopFx.chipText(parent)).toBe("+30")
		ShieldPopFx.set(character, 17.5, nil, parent)
		task.wait(0.4) -- the number counts down to it
		expect(ShieldPopFx.chipText(parent)).toBe("+18")
	end)

	it("does not error when the body is already gone at the break", function()
		local character = fakeCharacter()
		ShieldPopFx.set(character, 30)
		rootOf(character).Parent = nil
		ShieldPopFx.set(character, 0)
		expect(ShieldPopFx.isActive(character)).toBe(false)
	end)

	it("shatters into fragments once and cleans every one of them up", function()
		local character = fakeCharacter()
		ShieldPopFx.set(character, 30)
		ShieldPopFx.set(character, 0)
		local fragments = workspace:FindFirstChild("ShieldPopFxFragments")
		assert(fragments, "no fragments")
		expect(#fragments:GetChildren() > 0).toBe(true)
		ShieldPopFx.set(character, 0) -- a second zero is not a second break
		local folders = 0
		for _, child in workspace:GetChildren() do
			folders += if child.Name == "ShieldPopFxFragments" then 1 else 0
		end
		expect(folders).toBe(1)
		task.wait(ShieldPopFx.CONFIG.life + 0.6)
		expect(workspace:FindFirstChild("ShieldPopFxFragments")).toBe(nil)
		expect(rootOf(character):FindFirstChild("ShieldPopFxBreak")).toBe(nil)
	end)

	it("clear removes the shell and the chip at once (round end)", function()
		local character = fakeCharacter()
		local parent = chipParent()
		ShieldPopFx.set(character, 30, nil, parent)
		ShieldPopFx.clear(character)
		expect(ShieldPopFx.isActive(character)).toBe(false)
		expect(rootOf(character):FindFirstChild("ShieldPopFx")).toBeNil()
		expect(parent:FindFirstChild("ShieldChip")).toBeNil()
	end)

	it("forgets a character that is destroyed", function()
		local character = fakeCharacter()
		ShieldPopFx.set(character, 30)
		character:Destroy()
		task.wait() -- Destroying handlers are deferred
		expect(ShieldPopFx.isActive(character)).toBe(false)
	end)
end)

return nil
