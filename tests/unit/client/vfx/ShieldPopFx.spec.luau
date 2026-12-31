--!strict
-- Bubble Wrap Armor's shield pop (#15): invisible while up, a flash when hit, a burst of shards when it breaks.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShieldPopFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ShieldPopFx)
local Cards = require(ReplicatedStorage.Shared.Cards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Instance } = {}
-- The game's own, put back after each test: a fixed value there would hide a wrong one in the game.
local gameIcon, timeScale = ShieldPopFx.CONFIG.icon, ShieldPopFx.CONFIG.timeScale
-- Half its time: the effect and the wait for its end alike, so one that lasts too long still fails. A bare task.wait()
-- follows each wait for an end: a slow server's last frame can be longer than all the room that is left.
local HALF = 0.5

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
	ShieldPopFx.CONFIG.icon, ShieldPopFx.CONFIG.timeScale = gameIcon, timeScale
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
		ShieldPopFx.CONFIG.timeScale = timeScale * HALF
		local character = fakeCharacter()
		ShieldPopFx.set(character, 30)
		expect(ShieldPopFx.shieldLeft(character)).toBe(30)
		task.wait(0.6 * HALF)
		task.wait()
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

	it("puts the card's picture in the chip, and cracks it on the break", function()
		ShieldPopFx.CONFIG.icon = "rbxassetid://1"
		local character = fakeCharacter()
		local parent = chipParent()
		ShieldPopFx.set(character, 30, nil, parent)
		local art = parent:FindFirstChild("Art", true)
		assert(art and art:IsA("ImageLabel"), "no picture in the chip")
		expect(art.Image).toBe("rbxassetid://1")
		expect(parent:FindFirstChild("Crack", true)).toBeNil()
		local chip = parent:FindFirstChild("Chip", true)
		assert(chip and chip:IsA("Frame"), "no chip")
		expect(chip.BackgroundTransparency).toBe(1) -- no grey box behind the icon
		ShieldPopFx.set(character, 10, nil, parent) -- its number is still counting when the shield breaks
		ShieldPopFx.set(character, 0, nil, parent)
		expect(parent:FindFirstChild("Shard", true)).never.toBeNil() -- glass flies off the icon
		expect((parent:FindFirstChild("Amount", true) :: TextLabel).Text).toBe("0")
		task.wait(0.1)
		local cracked = parent:FindFirstChild("Art", true)
		assert(cracked and cracked:IsA("ImageLabel"), "the picture is gone after the break")
		expect(parent:FindFirstChild("Crack", true)).never.toBeNil()
	end)

	it("uses Bubble Wrap Armor's own image, or a drawn shield until it has one", function()
		local card = Cards.get("BubbleWrapArmor")
		local own = card and card.image
		local character = fakeCharacter()
		local parent = chipParent()
		ShieldPopFx.set(character, 30, nil, parent)
		local art = parent:FindFirstChild("Art", true)
		if own then
			expect(art and art:IsA("ImageLabel") and art.Image).toBe(own)
		else
			expect(art).toBeNil()
			local icon = parent:FindFirstChild("Icon", true)
			assert(icon, "no icon")
			expect(icon:FindFirstChildWhichIsA("Frame")).never.toBeNil() -- the drawn shield
		end
	end)

	it("keeps rapid fire to one ripple per gap, with the number exact, and a break in the same frame", function()
		local character = fakeCharacter()
		local parent = chipParent()
		ShieldPopFx.set(character, 30, nil, parent)
		local left = 30
		for _ = 1, 12 do -- sprayed: twelve hits in one frame
			left -= 2
			ShieldPopFx.set(character, left, rootOf(character).Position, parent)
		end
		local ripples = 0
		for _, child in rootOf(character):GetDescendants() do
			ripples += if child.Name == "HitRipple" then 1 else 0
		end
		expect(ripples <= 1).toBe(true)
		expect(ShieldPopFx.shieldLeft(character)).toBe(6)
		ShieldPopFx.set(character, 0, rootOf(character).Position, parent) -- the break lands the same frame
		expect(ShieldPopFx.isActive(character)).toBe(false)
		ShieldPopFx.CONFIG.timeScale = timeScale * 0.1 -- all checked: end the shatter, the next test counts fragments
		task.wait(0.2)
		task.wait()
	end)

	it("does not error when the body is already gone at the break", function()
		local character = fakeCharacter()
		ShieldPopFx.set(character, 30)
		rootOf(character).Parent = nil
		ShieldPopFx.set(character, 0)
		expect(ShieldPopFx.isActive(character)).toBe(false)
	end)

	it("shatters into fragments once and cleans every one of them up", function()
		ShieldPopFx.CONFIG.timeScale = timeScale * HALF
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
		task.wait((ShieldPopFx.CONFIG.life + 0.6) * HALF)
		task.wait()
		expect(workspace:FindFirstChild("ShieldPopFxFragments")).toBe(nil)
		expect(rootOf(character):FindFirstChild("ShieldPopFxBreak")).toBe(nil)
	end)

	it("cracks from the hit, then drops the shard meshes into a ring on the floor", function()
		local character = fakeCharacter()
		local root = rootOf(character)
		local camera = workspace.CurrentCamera
		local here = (if camera then camera.CFrame.Position else Vector3.zero) + Vector3.new(0, 100, 20) -- in effect range
		root.CFrame = CFrame.new(here)
		local floor = Instance.new("Part")
		floor.Anchored = true
		floor.Size = Vector3.new(40, 1, 40)
		floor.CFrame = CFrame.new(here - Vector3.new(0, 3.5, 0)) -- top 3 studs under the root
		floor.Parent = workspace
		table.insert(made, floor)
		ShieldPopFx.set(character, 30)
		ShieldPopFx.set(character, 0, root.Position + Vector3.new(0, 0.5, -1))
		local burst = root:FindFirstChild("ShieldPopFxBurst", true)
		assert(burst, "no burst emitters")
		expect(burst.Parent and burst.Parent:IsA("BasePart")).toBe(true) -- an Attachment only emits on a part
		local cracks = root:FindFirstChild("Cracks", true)
		assert(cracks and cracks:IsA("ImageHandleAdornment"), "no cracks")
		expect(cracks.Image).toBe(ShieldPopFx.CONFIG.cracksImage)
		local folder = workspace:FindFirstChild("ShieldPopFxFragments")
		assert(folder, "no shards")
		local shards = folder:GetChildren()
		expect(#shards >= 5 and #shards <= #ShieldPopFx.CONFIG.shardMeshes).toBe(true)
		for _, shard in shards do
			local mesh = shard:FindFirstChildOfClass("SpecialMesh")
			assert(mesh, "a shard without its mesh")
			expect(table.find(ShieldPopFx.CONFIG.shardMeshes, mesh.MeshId) ~= nil).toBe(true)
		end
		expect(ShieldPopFx.CONFIG.settleAt).toBeLessThan(ShieldPopFx.CONFIG.life)
		task.wait(ShieldPopFx.CONFIG.settleAt + 0.02) -- landed and flat, not yet faded
		local ring = ShieldPopFx.CONFIG.landRadius
		for _, shard in shards do
			local position = (shard :: BasePart).Position
			local out = Vector2.new(position.X - here.X, position.Z - here.Z).Magnitude
			expect(out > ring.Min - 0.05 and out < ring.Max + 0.05).toBe(true)
			expect(math.abs(position.Y - (here.Y - 3)) < 0.3).toBe(true)
		end
		task.wait(ShieldPopFx.CONFIG.life - ShieldPopFx.CONFIG.settleAt + 0.2)
		task.wait()
		expect(workspace:FindFirstChild("ShieldPopFxFragments")).toBe(nil)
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
