--!strict
-- Mewing Streak's glow (#15): a purple glow under the feet that grows with the stack, and the exact number on screen.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local StreakGlowFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.StreakGlowFx)
local MewingStreak = require(ReplicatedStorage.Shared.Cards.Definitions.MewingStreak)
local Cards = require(ReplicatedStorage.Shared.Cards)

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

local function chipParent(): Folder
	local folder = Instance.new("Folder")
	table.insert(made, folder)
	return folder
end

afterEach(function()
	StreakGlowFx.CONFIG.icon = ""
	for _, thing in made do
		if thing:IsA("Model") then
			StreakGlowFx.clear(thing)
		end
		thing:Destroy()
	end
	table.clear(made)
end)

describe("StreakGlowFx numbers", function()
	it("counts 6 steps to the max, also with 3 copies", function()
		expect(StreakGlowFx.stepsFor(0, 0.3)).toBe(0)
		expect(StreakGlowFx.stepsFor(0.05, 0.3)).toBe(1)
		expect(StreakGlowFx.stepsFor(0.15, 0.3)).toBe(3)
		expect(StreakGlowFx.stepsFor(0.3, 0.3)).toBe(6)
		expect(StreakGlowFx.stepsFor(0.125, 0.75)).toBe(1)
		expect(StreakGlowFx.stepsFor(0.75, 0.75)).toBe(6)
		expect(StreakGlowFx.stepsFor(0.4, 0.3)).toBe(6)
		expect(StreakGlowFx.stepsFor(0.1, 0)).toBe(0)
	end)

	it("writes the exact bonus, with no float noise", function()
		expect(StreakGlowFx.labelFor(0)).toBe("+0%")
		expect(StreakGlowFx.labelFor(0.05)).toBe("+5%")
		expect(StreakGlowFx.labelFor(0.05 * 3)).toBe("+15%")
		expect(StreakGlowFx.labelFor(0.125)).toBe("+12.5%")
		expect(StreakGlowFx.labelFor(0.3)).toBe("+30%")
		expect(StreakGlowFx.labelFor(0.75)).toBe("+75%")
	end)

	it("thickens one ground ring with each step instead of adding rings", function()
		expect(StreakGlowFx.bandFor(0)).toBe(0)
		expect(StreakGlowFx.bandFor(1)).toBeCloseTo(0.13, 6)
		expect(StreakGlowFx.bandFor(6)).toBeCloseTo(0.38, 6)
		expect(StreakGlowFx.bandFor(9)).toBeCloseTo(0.38, 6)
	end)

	it("makes a gain stronger in tiers, with the max on its own", function()
		expect(StreakGlowFx.tierFor(0)).toBe(0)
		expect(StreakGlowFx.tierFor(2)).toBe(1)
		expect(StreakGlowFx.tierFor(4)).toBe(2)
		expect(StreakGlowFx.tierFor(5)).toBe(3)
		expect(StreakGlowFx.tierFor(6)).toBe(4)
	end)
end)

describe("StreakGlowFx on a character", function()
	it("grows the glow with the stack and lights the max only at max", function()
		local character = fakeCharacter()
		StreakGlowFx.set(character, 0.05, 0.3)
		expect(StreakGlowFx.state(character)).toEqual({
			steps = 1,
			band = StreakGlowFx.bandFor(1),
			atMax = false,
			label = "+5%",
		})
		StreakGlowFx.set(character, 0.3, 0.3)
		expect(StreakGlowFx.state(character)).toEqual({
			steps = 6,
			band = StreakGlowFx.bandFor(6),
			atMax = true,
			label = "+30%",
		})
	end)

	it("drops back to nothing on a hit", function()
		local character = fakeCharacter()
		StreakGlowFx.set(character, 0.3, 0.3)
		StreakGlowFx.set(character, 0, 0.3)
		expect(StreakGlowFx.state(character)).toEqual({ steps = 0, band = 0, atMax = false, label = "+0%" })
	end)

	it("shows the chip only where it is asked for, with the number and a filling ring", function()
		local character = fakeCharacter()
		local parent = chipParent()
		StreakGlowFx.set(character, 0.15, 0.3, parent)
		local chip = parent:FindFirstChild("StreakChip", true)
		expect(chip).never.toBeNil()
		task.wait(0.5) -- the number counts up while the ring fills toward the next step
		expect(StreakGlowFx.chipText(parent)).toBe("+15%")
		expect(StreakGlowFx.chipSweep(parent)).toBeGreaterThan(0.1)
		StreakGlowFx.set(character, 0.3, 0.3, parent)
		task.wait(0.1) -- the fill from the last step must not keep running under the max
		expect(StreakGlowFx.chipSweep(parent)).toBe(1) -- full at the max
		StreakGlowFx.set(character, 0, 0.3, parent)
		expect(StreakGlowFx.chipSweep(parent)).toBe(0) -- a hit restarts it
		task.wait(0.5)
		expect(StreakGlowFx.chipText(parent)).toBe("+0%")
	end)

	it("puts the card's picture inside the sweep ring", function()
		StreakGlowFx.CONFIG.icon = "rbxassetid://1"
		local parent = chipParent()
		StreakGlowFx.set(fakeCharacter(), 0.05, 0.3, parent)
		local slot = parent:FindFirstChild("IconSlot", true)
		assert(slot, "no icon slot")
		local art = slot:FindFirstChild("Art", true)
		assert(art and art:IsA("ImageLabel"), "no picture in the ring")
		expect(art.Image).toBe("rbxassetid://1")
		local icon = art.Parent :: Instance
		expect(icon:FindFirstChildWhichIsA("Frame")).toBeNil() -- no jaw chevron over the picture
		local chip = parent:FindFirstChild("Chip", true)
		assert(chip and chip:IsA("Frame"), "no chip")
		expect(chip.BackgroundTransparency).toBe(1) -- no grey box behind the icon
	end)

	it("uses Mewing Streak's own image, or the drawn disc until it has one", function()
		local card = Cards.get("MewingStreak")
		local own = card and card.image
		local parent = chipParent()
		StreakGlowFx.set(fakeCharacter(), 0.05, 0.3, parent)
		local art = parent:FindFirstChild("Art", true)
		if own then
			expect(art and art:IsA("ImageLabel") and art.Image).toBe(own)
		else
			expect(art).toBeNil()
		end
	end)

	it("fills the ring from the last hit, toward the next step", function()
		expect(StreakGlowFx.CONFIG.stepSeconds).toBe((MewingStreak.effects[1] :: any).everySeconds)
		expect(StreakGlowFx.sweepFor(1, nil, 10)).toBe(0)
		expect(StreakGlowFx.sweepFor(0, 10, 11.5)).toBeCloseTo(0.5) -- half way to the first step
		expect(StreakGlowFx.sweepFor(1, 10, 14.5)).toBeCloseTo(0.5)
		expect(StreakGlowFx.sweepFor(2, 10, 17.5)).toBeCloseTo(0.5)
		expect(StreakGlowFx.sweepFor(1, 10, 12.99)).toBe(0) -- the step arrived a moment early: empty, not full
		expect(StreakGlowFx.sweepFor(1, 10, 20)).toBe(1) -- the next step is late: it waits full
		expect(StreakGlowFx.sweepFor(0, 12, 11)).toBe(0) -- clocks a little apart
		expect(StreakGlowFx.sweepFor(6, 10, 11)).toBe(1)
	end)

	it("builds nothing for a character with no streak and no chip", function()
		local character = fakeCharacter()
		StreakGlowFx.set(character, 0, 0.3)
		expect(character:FindFirstChild("StreakGlowFx", true)).toBe(nil)
	end)

	it("leaves nothing behind after a gain and a loss have played out", function()
		local character = fakeCharacter()
		StreakGlowFx.set(character, 0.3, 0.3)
		StreakGlowFx.set(character, 0, 0.3)
		task.wait(1.4)
		local root = character.PrimaryPart :: BasePart
		expect(root:FindFirstChild("StreakWisp")).toBe(nil)
		expect(root:FindFirstChild("Wave", true)).toBe(nil)
		local state = StreakGlowFx.state(character)
		assert(state, "no state")
		expect(state.steps).toBe(0)
	end)

	it("clear removes the glow and the chip", function()
		local character = fakeCharacter()
		local parent = chipParent()
		StreakGlowFx.set(character, 0.3, 0.3, parent)
		StreakGlowFx.clear(character)
		expect(StreakGlowFx.state(character)).toBeNil()
		expect(parent:FindFirstChild("StreakChip", true)).toBeNil()
		expect(character:FindFirstChild("StreakGlowFx", true)).toBeNil()
	end)
end)

return nil
