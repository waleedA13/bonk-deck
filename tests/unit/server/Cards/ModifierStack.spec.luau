--!strict
-- The stat modifier stack (#5): (base + sum(add)) * product(mul), with copies after the 2nd of a card at half value.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ModifierStack = require(ServerScriptService.Server.Cards.ModifierStack)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ModifierStack.resolve", function()
	it("returns the base with no modifiers", function()
		expect(ModifierStack.resolve(100, {})).toBe(100)
	end)

	it("adds every add to the base", function()
		expect(ModifierStack.resolve(100, { { add = 25, copy = 1 }, { add = 10, copy = 1 } })).toBe(135)
	end)

	it("multiplies the base by every mul", function()
		expect(ModifierStack.resolve(16, { { mul = 1.5, copy = 1 }, { mul = 2, copy = 1 } })).toBeCloseTo(48, 6)
	end)

	it("adds before it multiplies: (base + sum(add)) * product(mul)", function()
		expect(ModifierStack.resolve(100, { { mul = 2, copy = 1 }, { add = 25, copy = 1 } })).toBe(250)
	end)

	it("gives the 1st and 2nd copy of a card full value", function()
		local twoCopies = { { mul = 1.2, copy = 1 }, { mul = 1.2, copy = 2 } }
		expect(ModifierStack.resolve(10, twoCopies)).toBeCloseTo(10 * 1.2 * 1.2, 6)
	end)

	it("gives every copy after the 2nd half value, for add", function()
		local mods = { { add = 25, copy = 1 }, { add = 25, copy = 2 }, { add = 25, copy = 3 }, { add = 25, copy = 4 } }
		expect(ModifierStack.resolve(100, mods)).toBe(100 + 25 + 25 + 12.5 + 12.5)
	end)

	it("gives every copy after the 2nd half value, for mul (half of the bonus)", function()
		local mods = { { mul = 1.2, copy = 1 }, { mul = 1.2, copy = 2 }, { mul = 1.2, copy = 3 } }
		expect(ModifierStack.resolve(10, mods)).toBeCloseTo(10 * 1.2 * 1.2 * 1.1, 6)
	end)

	it("halves a drawback the same way (mul below 1)", function()
		local mods = { { mul = 0.9, copy = 1 }, { mul = 0.9, copy = 2 }, { mul = 0.9, copy = 3 } }
		expect(ModifierStack.resolve(10, mods)).toBeCloseTo(10 * 0.9 * 0.9 * 0.95, 6)
	end)

	it("never goes below 0", function()
		expect(ModifierStack.resolve(10, { { add = -25, copy = 1 } })).toBe(0)
	end)
end)

describe("ModifierStack.copyWeight", function()
	it("is 1 for the first two copies and 0.5 after", function()
		expect(ModifierStack.copyWeight(1)).toBe(1)
		expect(ModifierStack.copyWeight(2)).toBe(1)
		expect(ModifierStack.copyWeight(3)).toBe(0.5)
		expect(ModifierStack.copyWeight(7)).toBe(0.5)
	end)
end)

return nil
