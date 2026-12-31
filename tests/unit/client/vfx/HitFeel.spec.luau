--!strict
-- Hit feedback tuning (#23): one tier per weapon, the hit-stop budget, and who sees which cue.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)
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

describe("HitFeel.FIRE_SOUND", function()
	it("gives every gun its own shot sound (#181)", function()
		expect(HitFeel.FIRE_SOUND).toEqual({
			ChickenBlaster = "ChickenFire",
			NoodleSniper = "NoodleFire",
			StarterPistol = "PistolFire",
		})
		for _, name in HitFeel.FIRE_SOUND do
			expect(SoundManifest.Sounds[name]).toBeDefined()
		end
	end)
end)

describe("HitFeel.shotWeapon", function()
	it("takes the gun the shot names, then the one the server says you hold, then the starter pistol (#177)", function()
		local player = Instance.new("Folder")
		expect(HitFeel.shotWeapon("NoodleSniper", player)).toBe("NoodleSniper")
		expect(HitFeel.shotWeapon(nil, player)).toBe("StarterPistol")
		player:SetAttribute("Weapon", "ChickenBlaster")
		expect(HitFeel.shotWeapon(nil, player)).toBe("ChickenBlaster")
		expect(HitFeel.shotWeapon("NoodleSniper", player)).toBe("NoodleSniper")
		expect(HitFeel.shotWeapon(nil, nil)).toBe("StarterPistol")
		player:Destroy()
	end)
end)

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

	it("gives each gun's hit a sound that is in the list, the starter pistol its own (#181)", function()
		expect(HitFeel.tier("StarterPistol", nil).sound).toBe("PopperHit")
		for _, tier in HitFeel.Tiers do
			expect((SoundManifest.Sounds :: any)[tier.sound]).toBeDefined()
		end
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

	it("turns the gun's hit sound down when you are the one it hits, under the thump of being bonked (#181)", function()
		local taken = HitFeel.plan(hit(THEM, ME, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		expect(taken.volume).toBe(HitFeel.OTHER_VOLUME)
	end)

	it("is heard when it shows or is about you, and never behind the menu (#28)", function()
		local mine = HitFeel.plan(hit(ME, 2, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local others = HitFeel.plan(hit(THEM, 3, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		expect(HitFeel.heard(others, true, true)).toBe(true)
		expect(HitFeel.heard(others, false, true)).toBe(false)
		expect(HitFeel.heard(mine, false, true)).toBe(true)
		expect(HitFeel.heard(others, true, false)).toBe(false)
	end)
end)

-- #115: a headshot (`headshot = true` from the server, #114) gets its own X colour, sparks, number and sound.
local function headshot(attacker: number, victim: number, weaponId: string, damage: number?): any
	local payload = hit(attacker, victim, weaponId)
	payload.headshot = true
	payload.damage = damage
	return payload
end

describe("HitFeel.plan headshots", function()
	it("marks a hit as a headshot only when the server sent headshot = true", function()
		local body = HitFeel.plan(hit(ME, THEM, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		local head = HitFeel.plan(headshot(ME, THEM, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		local junk = hit(ME, THEM, "NoodleSniper")
		junk.headshot = "yes"
		expect(body.headshot).toBe(false)
		expect(head.headshot).toBe(true)
		expect(HitFeel.plan(junk, ME, HitFeel.newBudget(), 0, false).headshot).toBe(false)
	end)

	it("shows the sparks to the shooter and onlookers, never to the victim, who can't see their own head", function()
		local mine = HitFeel.plan(headshot(ME, THEM, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local watched = HitFeel.plan(headshot(THEM, 3, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local taken = HitFeel.plan(headshot(THEM, ME, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local body = HitFeel.plan(hit(ME, THEM, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		expect(mine.sparks).toBe(true)
		expect(watched.sparks).toBe(true)
		expect(taken.sparks).toBe(false)
		expect(body.sparks).toBe(false)
	end)

	it("shows the damage number to the shooter only, and only with a real damage value", function()
		local mine = HitFeel.plan(headshot(ME, THEM, "NoodleSniper", 30), ME, HitFeel.newBudget(), 0, false)
		local watched = HitFeel.plan(headshot(THEM, 3, "NoodleSniper", 30), ME, HitFeel.newBudget(), 0, false)
		local missing = HitFeel.plan(headshot(ME, THEM, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		local body = HitFeel.plan(hit(ME, THEM, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		expect(mine.number).toBe("30")
		expect(watched.number).toBe(nil)
		expect(missing.number).toBe(nil)
		expect(body.number).toBe(nil) -- a map piece's hit has no damage
	end)

	-- #311
	it("shows a body hit's damage too, to the shooter only", function()
		local payload = hit(ME, THEM, "ChickenBlaster")
		payload.damage = 20
		expect(HitFeel.plan(payload, ME, HitFeel.newBudget(), 0, false).number).toBe("20")
		expect(HitFeel.plan(payload, ME, HitFeel.newBudget(), 0, true).number).toBe("20") -- Reduced Motion keeps it
		expect(HitFeel.plan(payload, THEM, HitFeel.newBudget(), 0, false).number).toBeNil()
		expect(HitFeel.plan(payload, 3, HitFeel.newBudget(), 0, false).number).toBeNil()
	end)

	it("adds the headshot sting for everyone who hears the hit, even under Reduced Motion", function()
		local taken = HitFeel.plan(headshot(THEM, ME, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local watched = HitFeel.plan(headshot(THEM, 3, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		local still = HitFeel.plan(headshot(THEM, ME, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, true)
		local body = HitFeel.plan(hit(THEM, ME, "ChickenBlaster"), ME, HitFeel.newBudget(), 0, false)
		expect(taken.sting).toBe(HitFeel.HEADSHOT_STING)
		expect(watched.sting).toBe(HitFeel.HEADSHOT_STING)
		expect(still.sting).toBe(HitFeel.HEADSHOT_STING)
		expect(body.sting).toBe(nil)
		expect((SoundManifest.Sounds :: any)[HitFeel.HEADSHOT_STING]).toBeDefined() -- a renamed sound would play nothing
	end)

	it("tells the victim with a badge on their own screen, not with more shake", function()
		local taken = HitFeel.plan(headshot(THEM, ME, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		local body = HitFeel.plan(hit(THEM, ME, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		local mine = HitFeel.plan(headshot(ME, THEM, "NoodleSniper"), ME, HitFeel.newBudget(), 0, false)
		expect(taken.badge).toBe(true)
		expect(taken.shake).toBe(body.shake)
		expect(body.badge).toBe(false)
		expect(mine.badge).toBe(false)
	end)
end)

describe("HitFeel.plan flash", function()
	it("flashes the player you hit at most three times in any second, however fast you fire", function()
		for _, rate in { 3, 4, 8 } do -- the pistol, the Chicken Blaster, and it with fire rate cards
			local budget = HitFeel.newBudget()
			local flashes = {}
			for i = 0, 3 * rate do
				if HitFeel.plan(hit(ME, THEM, "ChickenBlaster"), ME, budget, i / rate, false).flash then
					table.insert(flashes, i / rate)
				end
			end
			expect(flashes[1]).toBe(0) -- the first hit always flashes
			expect(#flashes >= 4).toBe(true) -- and it keeps flashing
			for i, at in flashes do
				local fourth = flashes[i + 3]
				expect(fourth == nil or fourth - at > 1).toBe(true)
			end
		end
	end)

	it("never flashes under Reduced Motion", function()
		expect(HitFeel.plan(hit(ME, THEM, "NoodleSniper"), ME, HitFeel.newBudget(), 0, true).flash).toBe(false)
	end)

	it("flashes only for hits you land, and other players' hits never use yours up", function()
		local budget = HitFeel.newBudget()
		expect(HitFeel.plan(hit(THEM, 3, "ChickenBlaster"), ME, budget, 0, false).flash).toBe(false)
		expect(HitFeel.plan(hit(THEM, ME, "ChickenBlaster"), ME, budget, 0.01, false).flash).toBe(false)
		expect(HitFeel.plan(hit(ME, THEM, "ChickenBlaster"), ME, budget, 0.02, false).flash).toBe(true)
	end)
end)

describe("HitFeel.markerLook", function()
	it("never shows a headshot with the same X as a body hit, not even on the gold 2x noodle", function()
		expect(HitFeel.markerLook(false, false)).toBe("Body")
		expect(HitFeel.markerLook(true, false)).toBe("Gold")
		expect(HitFeel.markerLook(false, true)).toBe("Headshot")
		expect(HitFeel.markerLook(true, true)).toBe("Headshot")
	end)
end)

describe("HitFeel.damageText", function()
	it("rounds to a whole number and never shows less than 1", function()
		expect(HitFeel.damageText(87.5)).toBe("88")
		expect(HitFeel.damageText(30)).toBe("30")
		expect(HitFeel.damageText(0.2)).toBe("1")
	end)

	it("shows nothing for a value that isn't a positive finite number", function()
		expect(HitFeel.damageText(nil)).toBe(nil)
		expect(HitFeel.damageText(0)).toBe(nil)
		expect(HitFeel.damageText(-5)).toBe(nil)
		expect(HitFeel.damageText(0 / 0)).toBe(nil)
		expect(HitFeel.damageText(math.huge)).toBe(nil)
		expect(HitFeel.damageText("30")).toBe(nil)
	end)
end)
