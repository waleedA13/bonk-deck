--!strict
-- Ammo and reload, counted only on the server (#4). An empty magazine reloads by itself, and a player can start a
-- reload earlier, with shots left (#351).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Magazine = require(ServerScriptService.Server.Combat.Magazine)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local MAG = 3
local RELOAD = 1.5

describe("Magazine", function()
	it("starts full", function()
		local mag = Magazine.new(MAG)
		expect(mag.ammo).toBe(MAG)
		expect(mag.reloadEndsAt).toBe(nil)
	end)

	it("spends one round per shot and starts reloading when the last one goes", function()
		local mag = Magazine.new(MAG)
		expect((Magazine.tryUse(mag, 10, MAG, RELOAD))).toBe(true)
		expect((Magazine.tryUse(mag, 10.1, MAG, RELOAD))).toBe(true)
		expect(mag.reloadEndsAt).toBe(nil)
		expect((Magazine.tryUse(mag, 10.2, MAG, RELOAD))).toBe(true)
		expect(mag.ammo).toBe(0)
		expect(mag.reloadEndsAt).toBe(10.2 + RELOAD)
	end)

	it("rejects shots during the reload", function()
		local mag = Magazine.new(1)
		expect((Magazine.tryUse(mag, 10, 1, RELOAD))).toBe(true)
		local ok, reason = Magazine.tryUse(mag, 10 + RELOAD - 0.01, 1, RELOAD)
		expect(ok).toBe(false)
		expect(reason).toBe("Reloading")
	end)

	it("is full again once the reload is over", function()
		local mag = Magazine.new(1)
		Magazine.tryUse(mag, 10, MAG, RELOAD)
		Magazine.refresh(mag, 10 + RELOAD, MAG)
		expect(mag.ammo).toBe(MAG)
		expect(mag.reloadEndsAt).toBe(nil)
	end)

	it("finishes the reload by itself when the next shot comes after it", function()
		local mag = Magazine.new(1)
		Magazine.tryUse(mag, 10, MAG, RELOAD)
		expect((Magazine.tryUse(mag, 10 + RELOAD, MAG, RELOAD))).toBe(true)
		expect(mag.ammo).toBe(MAG - 1)
	end)

	it("never fires from an empty magazine that isn't reloading", function()
		local mag = Magazine.new(MAG)
		mag.ammo = 0
		local ok, reason = Magazine.tryUse(mag, 10, MAG, RELOAD)
		expect(ok).toBe(false)
		expect(reason).toBe("Reloading")
		expect(mag.reloadEndsAt).toBe(10 + RELOAD)
	end)
end)

describe("Magazine.reload (#351)", function()
	it("starts with shots missing, blocks every shot and refills only at the end", function()
		local mag = Magazine.new(MAG)
		Magazine.tryUse(mag, 10, MAG, RELOAD)
		expect(Magazine.reload(mag, 11, MAG, RELOAD)).toBe(nil)
		expect(mag.reloadEndsAt).toBe(11 + RELOAD)
		expect(select(2, Magazine.tryUse(mag, 11 + RELOAD - 0.01, MAG, RELOAD))).toBe("Reloading")
		expect(mag.ammo).toBe(MAG - 1)
		Magazine.refresh(mag, 11 + RELOAD, MAG)
		expect(mag.ammo).toBe(MAG)
		expect(mag.reloadEndsAt).toBe(nil)
	end)

	it("doesn't start with a full magazine", function()
		local mag = Magazine.new(MAG)
		expect(Magazine.reload(mag, 10, MAG, RELOAD)).toBe("Full")
		expect(mag.reloadEndsAt).toBe(nil)
	end)

	it("doesn't restart, shorten or extend one that runs", function()
		local mag = Magazine.new(MAG)
		Magazine.tryUse(mag, 10, MAG, RELOAD)
		Magazine.reload(mag, 10, MAG, RELOAD)
		for _, seconds in { RELOAD, 0.1, 9 } do
			expect(Magazine.reload(mag, 11, MAG, seconds)).toBe("Reloading")
			expect(mag.reloadEndsAt).toBe(10 + RELOAD)
		end
	end)

	it("finishes one whose time is up first, so a press right after it finds a full magazine", function()
		local mag = Magazine.new(1)
		Magazine.tryUse(mag, 10, 1, RELOAD)
		expect(Magazine.reload(mag, 10 + RELOAD, 1, RELOAD)).toBe("Full")
		expect(mag.ammo).toBe(1)
	end)
end)

describe("Magazine.pick", function()
	it("keeps one magazine per weapon, so swapping weapons never refills one", function()
		local store = {}
		local blaster = Magazine.pick(store, "ChickenBlaster", MAG)
		Magazine.tryUse(blaster, 10, MAG, RELOAD)
		Magazine.tryUse(blaster, 10.3, MAG, RELOAD)
		local other = Magazine.pick(store, "NoodleSniper", 5)
		expect(other.ammo).toBe(5)
		local back = Magazine.pick(store, "ChickenBlaster", MAG)
		expect(back).toBe(blaster)
		expect(back.ammo).toBe(MAG - 2)
	end)

	it("starts a full magazine the first time a weapon is used", function()
		local store = {}
		expect(Magazine.pick(store, "ChickenBlaster", MAG).ammo).toBe(MAG)
	end)
end)

return nil
