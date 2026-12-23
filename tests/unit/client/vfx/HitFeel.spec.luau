--!strict
-- Hit feedback tuning (#23): one tier per weapon, the hit-stop budget, and who sees which cue.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HitFeel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ME = 1
local THEM = 2

local function hit(attacker: number, victim: number, weaponId: string, boosted: boolean?): any
	return {
		shotId = 1,
		attacker = attacker,
		victim = victim,
		weaponId = weaponId,
		position = Vector3.zero,
		boosted = boosted,
	}
end

describe("HitFeel.tier", function()
	it("keeps the Chicken Blaster light: a short stop, no shake, no ring", function()
		local t = HitFeel.tier("ChickenBlaster", nil)
		expect(t.name).toBe("Light")
		expect(t.stop <= 0.05).toBe(true)
		expect(t.shake).toBe(0)
		expect(t.ring).toBe(false)
	end)

	it("makes the Noodle Sniper heavy: at least two frames of stop on a 30 fps phone, a ring and a shake", function()
		local t = HitFeel.tier("NoodleSniper", nil)
		expect(t.name).toBe("Heavy")
		expect(t.stop >= 0.066).toBe(true)
		expect(t.ring).toBe(true)
		expect(t.shake > 0).toBe(true)
	end)

	it("makes the 2x last noodle the biggest hit of all", function()
		local heavy = HitFeel.tier("NoodleSniper", nil)
		local finisher = HitFeel.tier("NoodleSniper", true)
		expect(finisher.name).toBe("Finisher")
		expect(finisher.stop > heavy.stop).toBe(true)
		expect(finisher.marker > heavy.marker).toBe(true)
		expect(finisher.burst > heavy.burst).toBe(true)
		expect(finisher.shake > heavy.shake).toBe(true)
	end)

	it("keeps the starter pistol the smallest hit of the three", function()
		local pistol, chicken = HitFeel.tier("StarterPistol", nil), HitFeel.tier("ChickenBlaster", nil)
		expect(pistol.name).toBe("Pop")
		expect(pistol.stop > 0 and pistol.stop < chicken.stop).toBe(true)
		expect(pistol.marker > 1 and pistol.marker < chicken.marker).toBe(true)
		expect(pistol.burst < chicken.burst).toBe(true)
		expect(pistol.shake).toBe(0)
		expect(pistol.ring).toBe(false)
	end)

	it("treats an unknown weapon as light", function()
		expect(HitFeel.tier("Banana", nil).name).toBe("Light")
	end)

	it("never stops longer than the cap", function()
		for _, t in HitFeel.Tiers do
			expect(t.stop <= HitFeel.MAX_STOP).toBe(true)
		end
	end)
end)

describe("HitFeel.allowStop", function()
	it("allows stops until the window's budget is spent", function()
		local budget = HitFeel.newBudget()
		local n = 0
		for i = 1, 10 do
			if HitFeel.allowStop(budget, i * 0.01, 0.04) then
				n += 1
			end
		end
		expect(n).toBe(math.floor(HitFeel.STOP_BUDGET / 0.04 + 1e-6))
	end)

	it("frees the budget once old stops leave the window", function()
		local budget = HitFeel.newBudget()
		for i = 1, 10 do
			HitFeel.allowStop(budget, i * 0.01, 0.04)
		end
		expect(HitFeel.allowStop(budget, 0.11, 0.04)).toBe(false)
		expect(HitFeel.allowStop(budget, 0.11 + HitFeel.STOP_WINDOW, 0.04)).toBe(true)
	end)
end)

describe("HitFeel.plan", function()
	it("shows the hitmarker to the shooter only", function()
		local mine = HitFeel.plan(hit(ME, THEM, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local theirs = HitFeel.plan(hit(THEM, 3, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		expect(mine.marker).toBe(true)
		expect(theirs.marker).toBe(false)
	end)

	it("shakes only the player who got hit, and only on heavy hits", function()
		local light = HitFeel.plan(hit(THEM, ME, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local heavy = HitFeel.plan(hit(THEM, ME, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		local watching = HitFeel.plan(hit(THEM, 3, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		expect(light.shake).toBe(0)
		expect(heavy.shake > 0).toBe(true)
		expect(watching.shake).toBe(0)
		expect(heavy.hurt).toBe(true)
		expect(watching.hurt).toBe(false)
	end)

	it("drops the stop and the shake under Reduced Motion but keeps the marker and the burst", function()
		local p = HitFeel.plan(hit(THEM, ME, "NoodleSniper"), ME, HitFeel.newBudget(), 0, true)
		expect(p.stop).toBe(0)
		expect(p.shake).toBe(0)
		local mine = HitFeel.plan(hit(ME, THEM, "NoodleSniper"), ME, HitFeel.newBudget(), 0, true)
		expect(mine.marker).toBe(true)
		expect(mine.tier.burst > 1).toBe(true)
	end)

	it("plays no stop when the budget is spent", function()
		local budget = HitFeel.newBudget()
		local stops = 0
		for i = 1, 20 do
			local p = HitFeel.plan(hit(ME, THEM, "ChickenBlaster"), ME, budget, i * 0.01, false)
			if p.stop > 0 then
				stops += 1
			end
		end
		expect(stops < 20).toBe(true)
		expect(stops > 0).toBe(true)
	end)

	it("spends no stop budget on hits you only watch or take, so your own hit still freezes", function()
		local budget = HitFeel.newBudget()
		for i = 1, 20 do
			local watched = HitFeel.plan(hit(THEM, 3, "ChickenBlaster"), ME, budget, i * 0.01, false)
			local taken = HitFeel.plan(hit(THEM, ME, "NoodleSniper"), ME, budget, i * 0.01, false)
			expect(watched.stop).toBe(0)
			expect(taken.stop).toBe(0)
		end
		local mine = HitFeel.plan(hit(ME, THEM, "NoodleSniper"), ME, budget, 0.21, false)
		expect(mine.stop > 0).toBe(true)
	end)

	it("plays your own hits louder than other players'", function()
		local mine = HitFeel.plan(hit(ME, THEM, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local others = HitFeel.plan(hit(THEM, 3, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		expect(mine.volume > others.volume).toBe(true)
	end)
end)
