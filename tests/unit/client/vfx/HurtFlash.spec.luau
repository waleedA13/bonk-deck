--!strict
-- The red screen edge when you are hit (#23): which hits count, how strong, and that quick hits never strobe.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HitFeel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeel)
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

	it("has a strength for every hit tier, the starter pistol's too", function()
		for name in HitFeel.Tiers do
			local strength = HurtFlash.STRENGTH[name]
			if strength == nil or strength <= 0 or strength > 1 then
				error(`the {name} tier has no strength from 0 to 1: {strength}`)
			end
		end
		expect(HurtFlash.strength(hit(ME, "StarterPistol"), ME)).toBe(HurtFlash.STRENGTH.Pop)
	end)

	it("grows with the hit: pistol, then blaster, then sniper, then the 2x last noodle", function()
		local pop = HurtFlash.strength(hit(ME, "StarterPistol"), ME)
		local light = HurtFlash.strength(hit(ME, "ChickenBlaster"), ME)
		local heavy = HurtFlash.strength(hit(ME, "NoodleSniper"), ME)
		local finisher = HurtFlash.strength(hit(ME, "NoodleSniper", { boosted = true }), ME)
		expect(pop > 0.3).toBe(true) -- still easy to see
		expect(light > pop).toBe(true)
		expect(heavy > light).toBe(true)
		expect(finisher > heavy).toBe(true)
		expect(finisher).toBe(1)
	end)

	it("shows a map hazard too: a food launcher's landing hurts like a blaster hit", function()
		local light = HurtFlash.strength(hit(ME, "ChickenBlaster"), ME)
		expect(HurtFlash.strength(hit(ME, "FoodLauncher"), ME)).toBe(light)
	end)

	it("skips a hit that leaves your shield up, and shows the one that breaks it", function()
		expect(HurtFlash.strength(hit(ME, "NoodleSniper", { shieldLeft = 5 }), ME)).toBe(0)
		expect(HurtFlash.strength(hit(ME, "NoodleSniper", { shieldLeft = 0 }), ME) > 0).toBe(true)
	end)
end)

-- Plays hits (time in seconds -> strength) through the rule at 60 fps and returns the level per frame.
type Hit = { at: number, strength: number }
local function play(hits: { Hit }, seconds: number): { number }
	local levels = {}
	local flash: HurtFlash.Flash? = nil
	local nextHit = 1
	for frame = 0, math.floor(seconds * 60) do
		local now = frame / 60
		while hits[nextHit] and hits[nextHit].at <= now do
			flash = HurtFlash.hit(flash, hits[nextHit].strength, now)
			nextHit += 1
		end
		table.insert(levels, if flash then HurtFlash.level(flash, now) else 0)
	end
	return levels
end

-- How often the red comes back after fading, however little, inside the worst single second.
local function worstSecond(levels: { number }): number
	local flashes: { number } = {}
	local before, faded = 0, true
	for frame, level in levels do
		if level < before then
			faded = true
		elseif level > before and faded then
			table.insert(flashes, frame)
			faded = false
		end
		before = level
	end
	local worst = 0
	for i, first in flashes do
		local count = 0
		for j = i, #flashes do
			if flashes[j] - first < 60 then
				count += 1
			end
		end
		worst = math.max(worst, count)
	end
	return worst
end

local STRENGTHS = {
	HurtFlash.STRENGTH.Pop,
	HurtFlash.STRENGTH.Light,
	HurtFlash.STRENGTH.Heavy,
	HurtFlash.STRENGTH.Finisher,
}

describe("HurtFlash.hit and level", function()
	it("is strongest at the hit, about half gone after a quarter second and gone within half a second", function()
		local flash = HurtFlash.hit(nil, 0.8, 10)
		expect(HurtFlash.level(flash, 10)).toBeCloseTo(0.8, 4)
		expect(HurtFlash.level(flash, 10.25) < 0.5).toBe(true)
		expect(HurtFlash.level(flash, 10.25) > 0.25).toBe(true)
		expect(HurtFlash.level(flash, 10.501)).toBe(0)
	end)

	it("never dims a strong flash because a weaker hit follows", function()
		local flash = HurtFlash.hit(HurtFlash.hit(nil, 1, 0), 0.5, 0.05)
		expect(HurtFlash.level(flash, 0.05) > 0.8).toBe(true)
	end)

	it("holds steady under fast fire instead of blinking", function()
		local hits: { Hit } = {}
		for shot = 0, 11 do
			table.insert(hits, { at = shot * 0.25, strength = 0.55 }) -- the Chicken Blaster's 4 a second
		end
		local levels = play(hits, 3)
		for frame = 31, 165 do -- from the third hit to the last one
			expect(levels[frame]).toBeCloseTo(0.55, 4)
		end
	end)

	it("flashes at most 3 times in a second, whatever the rate of fire and the mix of weapons", function()
		for gap = 0.05, 1, 0.01 do
			local hits: { Hit } = {}
			for shot = 0, math.floor(4 / gap) do
				table.insert(hits, { at = shot * gap, strength = STRENGTHS[shot % #STRENGTHS + 1] })
			end
			local worst = worstSecond(play(hits, 5))
			if worst > 3 then
				error(`a hit every {gap} s flashes {worst} times in one second`)
			end
		end
	end)

	it("flashes at most 3 times in a second for uneven hits", function()
		local rng = Random.new(23)
		for _ = 1, 200 do
			local hits: { Hit }, at = {}, 0
			while at < 6 do
				table.insert(hits, { at = at, strength = STRENGTHS[rng:NextInteger(1, #STRENGTHS)] })
				at += if rng:NextNumber() < 0.3 then 0.09 else rng:NextNumber(0.03, 0.7)
			end
			local worst = worstSecond(play(hits, 7))
			if worst > 3 then
				error(`{worst} flashes in one second`)
			end
		end
	end)

	it("holds that limit for the worst timing there is: each hit the moment it can flash again", function()
		-- At any frame rate: 4 flashes take a HOLD and two of the shorter of these.
		expect(HurtFlash.HOLD + 2 * math.min(HurtFlash.LINK, HurtFlash.HOLD + HurtFlash.FADE) >= 1).toBe(true)
		for _, gaps in { { 4, 27, 27 }, { 27, 27, 4 } } do -- frames, at 60 a second
			local hits: { Hit }, frame = { { at = 0, strength = 1 } }, 0
			for _, gap in gaps do
				frame += gap
				table.insert(hits, { at = frame / 60, strength = 1 })
			end
			expect(worstSecond(play(hits, 3)) <= 3).toBe(true)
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
		HurtFlash.show(folder, 1, false)
		expect(edge().Size).toEqual(UDim2.fromScale(1, 1))
		task.wait(0.55) -- past its hold: it is fading, not gone
		HurtFlash.show(folder, HurtFlash.STRENGTH.Light, false)
		expect(edge().Size).toEqual(UDim2.fromScale(1, 1)) -- no jump outward while the strong one still shows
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
