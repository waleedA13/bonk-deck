--!strict
-- The red screen edge when you are hit (#23): which hits count, how strong, and that quick hits never strobe.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HurtFlash = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HurtFlash)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

local ME = 1
local THEM = 2

local function hit(victim: number, weaponId: string, extra: { [string]: any }?): any
	local payload: { [string]: any } = { shotId = 1, attacker = THEM, victim = victim, weaponId = weaponId }
	for key, value in (extra or {}) :: { [string]: any } do
		payload[key] = value
	end
	return payload
end

describe("HurtFlash.strength", function()
	it("is nothing when someone else is hit", function()
		expect(HurtFlash.strength(hit(THEM, "NoodleSniper"), ME)).toBe(0)
	end)

	it("grows with the hit: blaster, then sniper, then the 2x last noodle", function()
		local light = HurtFlash.strength(hit(ME, "ChickenBlaster"), ME)
		local heavy = HurtFlash.strength(hit(ME, "NoodleSniper"), ME)
		local finisher = HurtFlash.strength(hit(ME, "NoodleSniper", { boosted = true }), ME)
		expect(light > 0.3).toBe(true) -- still easy to see
		expect(heavy > light).toBe(true)
		expect(finisher > heavy).toBe(true)
		expect(finisher).toBe(1)
	end)

	it("shows a map hazard too: a food launcher's landing hurts like a blaster hit", function()
		local light = HurtFlash.strength(hit(ME, "ChickenBlaster"), ME)
		expect(HurtFlash.strength(hit(ME, "FoodLauncher"), ME)).toBe(light)
	end)

	it("skips a hit the shield takes whole, and shows the one that breaks it", function()
		expect(HurtFlash.strength(hit(ME, "NoodleSniper", { shieldLeft = 5 }), ME)).toBe(0)
		expect(HurtFlash.strength(hit(ME, "NoodleSniper", { shieldLeft = 0 }), ME) > 0).toBe(true)
	end)
end)

-- Plays hits (times in seconds, all of one strength) through the rule at 60 fps and returns the level per frame.
local function play(times: { number }, strength: number, seconds: number): { number }
	local levels = {}
	local flash: HurtFlash.Flash? = nil
	local nextHit = 1
	for frame = 0, math.floor(seconds * 60) do
		local now = frame / 60
		while times[nextHit] and times[nextHit] <= now do
			flash = HurtFlash.hit(flash, strength, now)
			nextHit += 1
		end
		table.insert(levels, if flash then HurtFlash.level(flash, now) else 0)
	end
	return levels
end

-- How often the red visibly brightens inside the worst single second.
local function worstSecond(levels: { number }): number
	local rises: { number } = {}
	local low = 0
	for frame, level in levels do
		low = math.min(low, level)
		if level - low > 0.1 then
			table.insert(rises, frame)
			low = level
		elseif level < (levels[frame - 1] or 0) then
			low = level
		end
	end
	local worst = 0
	for i, first in rises do
		local count = 0
		for j = i, #rises do
			if rises[j] - first < 60 then
				count += 1
			end
		end
		worst = math.max(worst, count)
	end
	return worst
end

describe("HurtFlash.hit and level", function()
	it("is strongest at the hit, about half gone after 0.2 s and gone within half a second", function()
		local flash = HurtFlash.hit(nil, 0.8, 10)
		expect(HurtFlash.level(flash, 10)).toBeCloseTo(0.8, 4)
		expect(HurtFlash.level(flash, 10.2) < 0.5).toBe(true)
		expect(HurtFlash.level(flash, 10.2) > 0.25).toBe(true)
		expect(HurtFlash.level(flash, 10.5)).toBe(0)
	end)

	it("never dims a strong flash because a weaker hit follows", function()
		local flash = HurtFlash.hit(HurtFlash.hit(nil, 1, 0), 0.5, 0.05)
		expect(HurtFlash.level(flash, 0.05) > 0.8).toBe(true)
	end)

	it("holds steady under fast fire instead of blinking", function()
		local times = {}
		for shot = 0, 11 do
			table.insert(times, shot * 0.25) -- the Chicken Blaster's 4 a second
		end
		local levels = play(times, 0.55, 3)
		for frame = 31, 165 do -- from the third hit to the last one
			expect(levels[frame]).toBeCloseTo(0.55, 4)
		end
	end)

	it("never brightens more than 3 times in a second, whatever the rate of fire", function()
		for gap = 0.05, 1, 0.01 do
			local times = {}
			for shot = 0, math.floor(4 / gap) do
				table.insert(times, shot * gap)
			end
			local worst = worstSecond(play(times, 1, 5))
			if worst > 3 then
				error(`a hit every {gap} s brightens {worst} times in one second`)
			end
		end
	end)

	it("never brightens more than 3 times in a second for uneven hits", function()
		local rng = Random.new(23)
		for _ = 1, 200 do
			local times, at = {}, 0
			while at < 6 do
				table.insert(times, at)
				at += if rng:NextNumber() < 0.3 then 0.09 else rng:NextNumber(0.03, 0.7)
			end
			local worst = worstSecond(play(times, 1, 7))
			if worst > 3 then
				error(`{worst} brightenings in one second for hits at {table.concat(times, ", ")}`)
			end
		end
	end)
end)

describe("HurtFlash on screen", function()
	local folder: Folder
	beforeEach(function()
		folder = Instance.new("Folder")
	end)
	afterEach(function()
		HurtFlash.clear()
		folder:Destroy()
	end)

	local function gui(): ScreenGui
		return folder:FindFirstChildOfClass("ScreenGui") :: ScreenGui
	end

	it("sits under the HUD, reaches every edge and takes no taps", function()
		HurtFlash.show(folder, 1, false)
		local screen = gui()
		expect(screen.Enabled).toBe(true)
		expect(screen.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(screen.DisplayOrder < 4).toBe(true) -- the kill feed is 4, the card row and buffs 5, the HUD 10
		for _, item in screen:GetDescendants() do
			if item:IsA("GuiObject") then
				expect(item.Active).toBe(false)
				expect(item.Interactable).toBe(false)
			end
		end
	end)

	it("fills the screen, and a weaker hit reaches less far in", function()
		local function edge(): ImageLabel
			return gui():FindFirstChildOfClass("ImageLabel") :: ImageLabel
		end
		HurtFlash.show(folder, 1, false)
		expect(edge().Size).toEqual(UDim2.fromScale(1, 1))
		HurtFlash.clear()
		HurtFlash.show(folder, HurtFlash.STRENGTH.Light, false)
		expect(edge().Size.X.Scale > 1.05).toBe(true) -- its outer part is off screen
	end)

	it("is softer under Reduced Motion", function()
		HurtFlash.show(folder, 1, false)
		local full = HurtFlash.shown()
		HurtFlash.clear()
		HurtFlash.show(folder, 1, true)
		expect(HurtFlash.shown() < full).toBe(true)
		expect(HurtFlash.shown() > 0).toBe(true)
	end)

	it("leaves nothing on screen after its fade, and clears at once when told to", function()
		HurtFlash.show(folder, 1, false)
		task.wait(0.7)
		expect(HurtFlash.shown()).toBe(0)
		expect(gui().Enabled).toBe(false)
		HurtFlash.show(folder, 1, false)
		HurtFlash.clear()
		expect(HurtFlash.shown()).toBe(0)
		expect(gui().Enabled).toBe(false)
	end)
end)
