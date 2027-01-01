--!strict
-- The times and places of Snack Break's biscuit (#207).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local SnackBreakLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.SnackBreakLook)

local HIP = 0.9

local function at(t: number, few: boolean?): { [string]: SnackBreakLook.Piece }
	local found = {}
	for _, piece in SnackBreakLook.pieces(t, HIP, few == true) do
		expect(found[piece.name]).toBeNil() -- one of each
		found[piece.name] = piece
	end
	return found
end

describe("SnackBreakLook.pieces", function()
	it("brings a whole biscuit up from the hip and holds it still at the chest before the bite", function()
		expect(at(0).Biscuit.y).toBeCloseTo(-HIP)
		expect(at(0.2).Biscuit.y).toBeGreaterThan(at(0.12).Biscuit.y)
		local ready = at(0.29)
		expect(ready.Biscuit.y).toBeCloseTo(0)
		expect(ready.Biscuit.size).toBeCloseTo(1)
		expect(ready.Bitten).toBeNil()
		expect(ready.Heart).toBeNil()
	end)

	it("bites, pops the heart and throws the crumbs in one frame, without the biscuit jumping", function()
		local before, bite = at(0.29).Biscuit, at(SnackBreakLook.BITE)
		expect(bite.Biscuit).toBeNil()
		for _, name in { "Heart", "Glint", "CrumbPink", "CrumbGold", "CrumbCream" } do
			expect(bite[name]).never.toBeNil()
		end
		expect(bite.Bitten.x).toBeCloseTo(before.x)
		expect(bite.Bitten.y).toBeCloseTo(before.y)
		expect(bite.Bitten.size).toBeCloseTo(before.size)
		expect(bite.Bitten.turn).toBeCloseTo(before.turn)
	end)

	it("keeps the bitten biscuit and the heart in sight for most of the second, apart from each other", function()
		for _, t in { 0.55, 0.75, 0.94 } do
			local now, count = at(t), 0
			for _ in now do
				count += 1
			end
			expect(count).toBe(2)
			expect(now.Heart.y - now.Bitten.y).toBeGreaterThan(0.8)
			expect(now.Bitten.fade + now.Heart.fade).toBe(0)
		end
	end)

	it("is gone at the end of the second, so the next biscuit starts clean", function()
		local last = at(0.999)
		expect(last.Bitten.fade).toBeGreaterThan(0.9)
		expect(last.Heart.fade).toBeGreaterThan(0.9)
		expect(#SnackBreakLook.pieces(SnackBreakLook.LOOP, HIP, false)).toBe(0)
	end)

	it("never has more than six pieces, and leaves the small ones out far away", function()
		for i = 0, 99 do
			expect(#SnackBreakLook.pieces(i / 100, HIP, false)).toBeLessThanOrEqual(6)
			expect(#SnackBreakLook.pieces(i / 100, HIP, true)).toBeLessThanOrEqual(2)
		end
		expect(at(0.32, true).Heart).never.toBeNil()
	end)
end)

describe("SnackBreakLook.wide", function()
	it("grows with the distance, so it stays the same on the screen from 16 to 32 studs", function()
		expect(SnackBreakLook.wide(5)).toBeCloseTo(SnackBreakLook.wide(16))
		expect(SnackBreakLook.wide(24) / 24).toBeCloseTo(SnackBreakLook.wide(16) / 16)
		expect(SnackBreakLook.wide(90)).toBeCloseTo(SnackBreakLook.wide(32))
	end)
end)

describe("SnackBreakLook.mine", function()
	it("waits whole for the health to come, however late, and bites when it does", function()
		for _, late in { 0.28, 0.5, 3 } do
			expect(SnackBreakLook.mine(late, nil)).toBeLessThan(SnackBreakLook.BITE)
			expect(at(SnackBreakLook.mine(late, nil)).Biscuit.y).toBeCloseTo(0)
		end
		expect(SnackBreakLook.mine(0.5, 0)).toBeCloseTo(SnackBreakLook.BITE)
		expect(SnackBreakLook.mine(1.2, 0.7)).toBeCloseTo(SnackBreakLook.LOOP)
	end)
end)

describe("SnackBreakLook.edge", function()
	it("flashes once, quickly, never more than half there", function()
		expect(SnackBreakLook.edge(0)).toBeCloseTo(0)
		expect(SnackBreakLook.edge(0.06)).toBeCloseTo(0.5)
		expect(SnackBreakLook.edge(0.2)).toBeLessThan(0.4)
		expect(SnackBreakLook.edge(0.4)).toBeCloseTo(0)
		expect(SnackBreakLook.edge(9)).toBe(0)
	end)
end)
