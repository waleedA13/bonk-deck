--!strict
-- Player animations (#158): which slot plays when, how it plays and what it stops. Pure rules shared by the
-- client's PlayerAnimations and the server's bots; the tracks themselves are checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationIds = require(ReplicatedStorage.Shared.Animation.AnimationIds)
local AnimationRules = require(ReplicatedStorage.Shared.Animation.AnimationRules)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NAN = 0 / 0
local INF = math.huge

local ALL_SLOTS = {
	"Idle",
	"Walk",
	"Run",
	"Jump",
	"Fall",
	"Land",
	"FireBlaster",
	"FireSniper",
	"ReloadBlaster",
	"ReloadSniper",
	"FlinchFront",
	"FlinchBack",
	"FlinchLeft",
	"FlinchRight",
	"CardPlay",
}

local function sorted(list: { AnimationIds.Slot }): { string }
	local copy: { string } = {}
	for _, slot in list do
		table.insert(copy, slot)
	end
	table.sort(copy)
	return copy
end

describe("AnimationIds", function()
	it("has exactly the slots of the slot table, in that order", function()
		expect(AnimationIds.Order).toEqual(ALL_SLOTS)
		local count = 0
		for slot in AnimationIds.Slots do
			count += 1
			expect(table.find(ALL_SLOTS, slot)).never.toBeNil()
		end
		expect(count).toBe(#ALL_SLOTS)
	end)

	it("gives every slot an rbxassetid and a one-line source", function()
		for _, slot in ALL_SLOTS do
			local entry = AnimationIds.Slots[slot :: AnimationIds.Slot]
			expect(string.match(entry.id, "^rbxassetid://%d+$")).never.toBeNil()
			expect(#entry.source > 0).toBe(true)
			expect((string.find(entry.source, "\n", 1, true))).toBeNil()
		end
	end)

	it("credits the pack for Idle, Walk, Run and Jump and marks every other clip as ours", function()
		for _, slot in { "Idle", "Walk", "Run", "Jump" } do
			local source = AnimationIds.Slots[slot :: AnimationIds.Slot].source
			expect((string.find(source, "LihFolk Asset Pack", 1, true))).never.toBeNil()
			expect((string.find(source, `Locomotion/{slot}.rbxmx`, 1, true))).never.toBeNil()
		end
		for _, slot in ALL_SLOTS do
			if not table.find({ "Idle", "Walk", "Run", "Jump" }, slot) then
				local source = AnimationIds.Slots[slot :: AnimationIds.Slot].source
				expect((string.find(source, `tools/anim/clips/{slot}.json`, 1, true))).never.toBeNil()
			end
		end
	end)

	it("is frozen", function()
		expect(table.isfrozen(AnimationIds.Slots)).toBe(true)
		expect(table.isfrozen(AnimationIds.Slots[ALL_SLOTS[1] :: AnimationIds.Slot])).toBe(true)
		expect(table.isfrozen(AnimationIds.Order)).toBe(true)
	end)
end)

describe("AnimationRules.Playback", function()
	it("has a frozen playback spec for every slot and nothing else", function()
		expect(table.isfrozen(AnimationRules.Playback)).toBe(true)
		local count = 0
		for slot, spec in AnimationRules.Playback do
			count += 1
			expect(AnimationIds.Slots[slot :: AnimationIds.Slot]).never.toBeNil()
			expect(table.isfrozen(spec)).toBe(true)
			expect(spec.fadeIn >= 0 and spec.fadeOut >= 0).toBe(true)
			expect(spec.length == nil or spec.length > 0).toBe(true)
		end
		expect(count).toBe(#ALL_SLOTS)
	end)

	it("matches the slot table's priority, loop, fades and body layer", function()
		local P = Enum.AnimationPriority
		type Row = { Enum.AnimationPriority | boolean | number | string }
		local want: { [string]: Row } = {
			Idle = { P.Idle, true, 0.2, 0.2, "full" },
			Walk = { P.Movement, true, 0.15, 0.15, "full" },
			Run = { P.Movement, true, 0.15, 0.15, "full" },
			Jump = { P.Movement, false, 0.1, 0.1, "full" },
			Fall = { P.Movement, true, 0.2, 0.2, "full" },
			Land = { P.Action, false, 0.05, 0.15, "legs" },
			FireBlaster = { P.Action2, false, 0, 0.1, "upper" },
			FireSniper = { P.Action2, false, 0, 0.15, "upper" },
			ReloadBlaster = { P.Action3, false, 0.1, 0.15, "upper" },
			ReloadSniper = { P.Action3, false, 0.1, 0.15, "upper" },
			FlinchFront = { P.Action4, false, 0, 0.15, "neck" },
			FlinchBack = { P.Action4, false, 0, 0.15, "neck" },
			FlinchLeft = { P.Action4, false, 0, 0.15, "neck" },
			FlinchRight = { P.Action4, false, 0, 0.15, "neck" },
			CardPlay = { P.Action4, false, 0.05, 0.15, "upper" },
		}
		for slot, row in want do
			local spec = AnimationRules.Playback[slot :: AnimationIds.Slot]
			expect(spec.priority).toBe(row[1])
			expect(spec.looped).toBe(row[2])
			expect(spec.fadeIn).toBe(row[3])
			expect(spec.fadeOut).toBe(row[4])
			expect(spec.layer).toBe(row[5])
		end
	end)

	it("keeps the slot table's clip lengths", function()
		local want: { [string]: number } = {
			Idle = 4.0,
			Jump = 1.1333,
			Fall = 0.5,
			Land = 0.22,
			FireBlaster = 0.36,
			FireSniper = 0.35,
			ReloadBlaster = 1.6,
			ReloadSniper = 2.2,
			FlinchFront = 0.28,
			FlinchBack = 0.28,
			FlinchLeft = 0.28,
			FlinchRight = 0.28,
			CardPlay = 0.55,
		}
		for slot, length in want do
			expect(AnimationRules.Playback[slot :: AnimationIds.Slot].length).toBeCloseTo(length, 3)
		end
	end)

	it("keeps the head-zone limit and the land threshold as named numbers", function()
		expect(AnimationRules.MaxHeadOffset).toBe(0.2)
		expect(AnimationRules.LandMinFallSeconds).toBe(0.25)
		expect(AnimationRules.RagdollStopFade).toBe(0)
	end)
end)

describe("AnimationRules.fireSlot", function()
	it("picks the fire clip of each weapon", function()
		expect(AnimationRules.fireSlot("ChickenBlaster")).toBe("FireBlaster")
		expect(AnimationRules.fireSlot("NoodleSniper")).toBe("FireSniper")
		expect(AnimationRules.fireSlot("StarterPistol")).toBe("FireBlaster") -- #177: the Blaster's clip until its own
	end)

	it("returns nil for an unknown or missing weapon", function()
		expect(AnimationRules.fireSlot("Banana")).toBeNil()
		expect(AnimationRules.fireSlot("")).toBeNil()
		expect(AnimationRules.fireSlot(nil)).toBeNil()
	end)
end)

describe("AnimationRules.reloadSlot", function()
	it("picks the reload clip of each weapon", function()
		expect(AnimationRules.reloadSlot("ChickenBlaster")).toBe("ReloadBlaster")
		expect(AnimationRules.reloadSlot("NoodleSniper")).toBe("ReloadSniper")
		expect(AnimationRules.reloadSlot("StarterPistol")).toBe("ReloadBlaster")
	end)

	it("returns nil for an unknown or missing weapon", function()
		expect(AnimationRules.reloadSlot("chickenblaster")).toBeNil()
		expect(AnimationRules.reloadSlot(nil)).toBeNil()
	end)
end)

describe("AnimationRules.reloadSpeed", function()
	it("plays the clip so it ends with the reload: length / remaining", function()
		expect(AnimationRules.reloadSpeed(1.6, 1.6)).toBeCloseTo(1, 6)
		expect(AnimationRules.reloadSpeed(1.6, 0.8)).toBeCloseTo(2, 6)
		expect(AnimationRules.reloadSpeed(2.2, 4.4)).toBeCloseTo(0.5, 6)
	end)

	it("clamps very short and very long reloads", function()
		expect(AnimationRules.reloadSpeed(1.6, 0.01)).toBe(AnimationRules.MaxReloadSpeed)
		expect(AnimationRules.reloadSpeed(1.6, 1000)).toBe(AnimationRules.MinReloadSpeed)
		expect(AnimationRules.MinReloadSpeed > 0).toBe(true)
		expect(AnimationRules.MaxReloadSpeed > 1).toBe(true)
	end)

	it("plays at 1 when nothing is left or a number is broken", function()
		expect(AnimationRules.reloadSpeed(1.6, 0)).toBe(1)
		expect(AnimationRules.reloadSpeed(1.6, -2)).toBe(1)
		expect(AnimationRules.reloadSpeed(1.6, NAN)).toBe(1)
		expect(AnimationRules.reloadSpeed(1.6, INF)).toBe(1)
		expect(AnimationRules.reloadSpeed(1.6, -INF)).toBe(1)
		expect(AnimationRules.reloadSpeed(0, 1)).toBe(1)
		expect(AnimationRules.reloadSpeed(-1, 1)).toBe(1)
		expect(AnimationRules.reloadSpeed(NAN, 1)).toBe(1)
		expect(AnimationRules.reloadSpeed(INF, 1)).toBe(1)
	end)
end)

describe("AnimationRules.flinchSlot", function()
	-- A victim at (10, 3, 10) facing -Z (CFrame default), and the same victim turned to face +X.
	local facingMinusZ = CFrame.new(10, 3, 10)
	local facingPlusX = CFrame.lookAt(Vector3.new(10, 3, 10), Vector3.new(20, 3, 10))

	it("names the side the hit came from, relative to the victim's facing", function()
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(10, 3, 0))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(10, 3, 20))).toBe("FlinchBack")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(20, 3, 10))).toBe("FlinchRight")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(0, 3, 10))).toBe("FlinchLeft")
	end)

	it("turns with the victim", function()
		expect(AnimationRules.flinchSlot(facingPlusX, Vector3.new(20, 3, 10))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(facingPlusX, Vector3.new(0, 3, 10))).toBe("FlinchBack")
		expect(AnimationRules.flinchSlot(facingPlusX, Vector3.new(10, 3, 20))).toBe("FlinchRight")
		expect(AnimationRules.flinchSlot(facingPlusX, Vector3.new(10, 3, 0))).toBe("FlinchLeft")
	end)

	it("ignores height: a hit from far above in front is still from the front", function()
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(10, 50, 9))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(10, -50, 11))).toBe("FlinchBack")
	end)

	it("uses the nearer axis on a diagonal, front and back winning an exact tie", function()
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(13, 3, 9))).toBe("FlinchRight")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(11, 3, 7))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(12, 3, 8))).toBe("FlinchFront")
	end)

	it("reads facing from the flat look even when the root is tilted", function()
		local tilted = facingMinusZ * CFrame.Angles(math.rad(30), 0, 0)
		expect(AnimationRules.flinchSlot(tilted, Vector3.new(10, 3, 0))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(tilted, Vector3.new(20, 3, 10))).toBe("FlinchRight")
	end)

	it("falls back to FlinchFront for a zero direction, a root facing straight up or broken numbers", function()
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(10, 3, 10))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(10, 40, 10))).toBe("FlinchFront")
		local lookingUp = CFrame.lookAt(Vector3.zero, Vector3.new(0, 1, 0), Vector3.new(0, 0, -1))
		expect(AnimationRules.flinchSlot(lookingUp, Vector3.new(0, 0, 10))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(NAN, 3, 0))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(facingMinusZ, Vector3.new(INF, 3, 0))).toBe("FlinchFront")
		expect(AnimationRules.flinchSlot(CFrame.new(NAN, 0, 0), Vector3.new(0, 0, 10))).toBe("FlinchFront")
	end)
end)

describe("AnimationRules.shouldFlinch", function()
	it("flinches only on a hit that neither knocks out nor lands on a ragdoll", function()
		expect(AnimationRules.shouldFlinch(false, false)).toBe(true)
		expect(AnimationRules.shouldFlinch(true, false)).toBe(false)
		expect(AnimationRules.shouldFlinch(false, true)).toBe(false)
		expect(AnimationRules.shouldFlinch(true, true)).toBe(false)
	end)
end)

describe("AnimationRules.isAmmoShot", function()
	it("counts a drop of exactly one round as a shot (Magazine.tryUse spends one per shot)", function()
		expect(AnimationRules.isAmmoShot(6, 5, false, false)).toBe(true)
		expect(AnimationRules.isAmmoShot(12, 11, false, false)).toBe(true)
	end)

	it("ignores a drop of more than one round: a card build trimming the magazine is not a shot", function()
		-- CombatService.setBuild trims a magazine above the new size, e.g. Bigger Mag's 15 back to 12 at
		-- DraftService.reset
		expect(AnimationRules.isAmmoShot(15, 12, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(6, 4, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(4, 0, false, false)).toBe(false)
	end)

	it("counts the shot that empties the magazine, even though it starts the reload", function()
		expect(AnimationRules.isAmmoShot(1, 0, false, false)).toBe(true)
	end)

	it("ignores a refill, no change and a fractional drop", function()
		expect(AnimationRules.isAmmoShot(0, 6, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(5, 5, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(5, 4.5, false, false)).toBe(false)
	end)

	it("ignores a drop that comes from a weapon switch", function()
		expect(AnimationRules.isAmmoShot(6, 2, false, true)).toBe(false)
	end)

	it("ignores a drop while a reload was already running (nobody fires mid-reload)", function()
		expect(AnimationRules.isAmmoShot(3, 2, true, false)).toBe(false)
	end)

	it("ignores missing or broken numbers", function()
		expect(AnimationRules.isAmmoShot(nil, 5, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(6, nil, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(NAN, 5, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(6, NAN, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(INF, 5, false, false)).toBe(false)
		expect(AnimationRules.isAmmoShot(6, -INF, false, false)).toBe(false)
	end)
end)

describe("AnimationRules.stopsOnStart", function()
	it("stops fire and reload when the card play pose starts", function()
		expect(sorted(AnimationRules.stopsOnStart("CardPlay"))).toEqual(
			sorted({ "FireBlaster", "FireSniper", "ReloadBlaster", "ReloadSniper" })
		)
	end)

	it("never stops fire when a reload starts (the reload waits for the fire clip, reloadDelay)", function()
		expect(AnimationRules.stopsOnStart("ReloadBlaster")).toEqual({})
		expect(AnimationRules.stopsOnStart("ReloadSniper")).toEqual({})
	end)

	it("stops nothing for the other slots, and the lists are frozen", function()
		for _, slot in { "Idle", "Run", "Jump", "Land", "FireBlaster", "FireSniper", "FlinchLeft" } do
			expect(AnimationRules.stopsOnStart(slot :: AnimationIds.Slot)).toEqual({})
		end
		expect(table.isfrozen(AnimationRules.stopsOnStart("CardPlay"))).toBe(true)
		expect(table.isfrozen(AnimationRules.stopsOnStart("Idle"))).toBe(true)
	end)
end)

describe("AnimationRules.reloadDelay", function()
	it("starts a reload once the fire clip still playing has ended", function()
		expect(AnimationRules.reloadDelay(0.12)).toBeCloseTo(0.12, 6)
		expect(AnimationRules.reloadDelay(0.35)).toBeCloseTo(0.35, 6)
	end)

	it("starts at once when no fire clip is playing or a number is broken", function()
		expect(AnimationRules.reloadDelay(0)).toBe(0)
		expect(AnimationRules.reloadDelay(-0.5)).toBe(0)
		expect(AnimationRules.reloadDelay(-INF)).toBe(0)
		expect(AnimationRules.reloadDelay(NAN)).toBe(0)
		expect(AnimationRules.reloadDelay(INF)).toBe(0)
	end)

	it("never waits longer than the longest fire clip", function()
		local longest = math.max(
			AnimationRules.Playback["FireBlaster" :: AnimationIds.Slot].length :: number,
			AnimationRules.Playback["FireSniper" :: AnimationIds.Slot].length :: number
		)
		expect(AnimationRules.reloadDelay(30)).toBeCloseTo(longest, 6)
	end)

	it("plays the last shot, then its reload after the recoil, ending with the server", function()
		-- The last round of a 1.6 s Chicken Blaster reload: the fire clip (0.36 s, kick then held aim) starts on
		-- the shot, the server's Ammo 0 and ReloadEndsAt (shot + 1.6) arrive 0.06 s later with 0.30 s of it left.
		local fireLeft = (AnimationRules.Playback["FireBlaster" :: AnimationIds.Slot].length :: number) - 0.06
		local delay = AnimationRules.reloadDelay(fireLeft)
		expect(delay).toBeCloseTo(0.30, 6)
		-- When the reload clip starts, the reload has 1.6 - 0.06 - 0.30 s left: the clip plays a little fast.
		local reloadLeft = 1.6 - 0.06 - delay
		expect(AnimationRules.reloadSpeed(1.6, reloadLeft)).toBeCloseTo(1.6 / 1.24, 6)
		-- and nothing the reload starts cuts the fire clip
		expect(table.find(AnimationRules.stopsOnStart("ReloadBlaster"), "FireBlaster")).toBeNil()
	end)
end)

describe("AnimationRules.shouldPlayLand", function()
	it("lands only after a real fall, not a small step", function()
		expect(AnimationRules.shouldPlayLand(0.1, 0)).toBe(false)
		expect(AnimationRules.shouldPlayLand(0.24, 0)).toBe(false)
		expect(AnimationRules.shouldPlayLand(0.25, 0)).toBe(true)
		expect(AnimationRules.shouldPlayLand(1.5, 0)).toBe(true)
	end)

	it("lands standing or nearly so, not while running on (the legs would freeze while the body slides)", function()
		local max = AnimationRules.LandMaxGroundSpeed
		expect(AnimationRules.shouldPlayLand(1, max)).toBe(true)
		expect(AnimationRules.shouldPlayLand(1, max + 0.01)).toBe(false)
		expect(AnimationRules.shouldPlayLand(1, 16)).toBe(false)
	end)

	it("never lands on broken numbers", function()
		expect(AnimationRules.shouldPlayLand(-1, 0)).toBe(false)
		expect(AnimationRules.shouldPlayLand(NAN, 0)).toBe(false)
		expect(AnimationRules.shouldPlayLand(INF, 0)).toBe(false)
		expect(AnimationRules.shouldPlayLand(1, NAN)).toBe(false)
		expect(AnimationRules.shouldPlayLand(1, INF)).toBe(false)
		expect(AnimationRules.shouldPlayLand(1, -1)).toBe(false)
	end)
end)

describe("AnimationRules.groundSpeed", function()
	it("ignores vertical speed", function()
		expect(AnimationRules.groundSpeed(Vector3.new(3, -80, 4))).toBe(5)
		expect(AnimationRules.groundSpeed(Vector3.new(0, 50, 0))).toBe(0)
	end)
end)

describe("AnimationRules.hitSource", function()
	local from = Vector3.new(0, 3, -40)
	local at = Vector3.new(1, 3, 0)

	it("takes where the hit came from over where it landed", function()
		expect(AnimationRules.hitSource(from, at)).toBe(from)
	end)

	it("falls back to where it landed for a payload with no `from`", function()
		expect(AnimationRules.hitSource(nil, at)).toBe(at)
		expect(AnimationRules.hitSource("left", at)).toBe(at)
		expect(AnimationRules.hitSource(Vector3.new(NAN, 0, 0), at)).toBe(at)
	end)

	it("gives nil when neither is a finite Vector3", function()
		expect(AnimationRules.hitSource(nil, nil)).toBe(nil)
		expect(AnimationRules.hitSource({}, Vector3.new(0, INF, 0))).toBe(nil)
	end)

	it("picks the shooter's side for a strafing target, where the contact point would not", function()
		-- Facing -Z, shot from straight ahead; the contact was checked a rewind ago, 1.6 studs to the left of where
		-- the strafing body is now, so it reads as a hit from the left.
		local root = CFrame.new(1.6, 3, 0)
		local contact = Vector3.new(0, 3, -1.3)
		expect(AnimationRules.flinchSlot(root, contact)).toBe("FlinchLeft")
		expect(AnimationRules.flinchSlot(root, AnimationRules.hitSource(Vector3.new(0, 3, -40), contact) :: Vector3)).toBe(
			"FlinchFront"
		)
	end)
end)
