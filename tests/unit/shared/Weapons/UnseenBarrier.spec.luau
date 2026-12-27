--!strict
-- Which invisible parts a shot leaves no mark on (#309).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UnseenBarrier = require(ReplicatedStorage.Shared.Weapons.UnseenBarrier)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function is(name: string, transparency: number): boolean
	local part = Instance.new("Part")
	part.Name, part.Transparency = name, transparency
	local answer = UnseenBarrier.is(part)
	part:Destroy()
	return answer
end

describe("UnseenBarrier.is", function()
	it("is an invisible part named Barrier_...", function()
		expect(is("Barrier_S", 1)).toBe(true)
		expect(is("Barrier_JamJar", 1)).toBe(true)
	end)

	it("isn't an invisible box under a visible model, like the cafeteria's shell walls", function()
		expect(is("Wall_East", 1)).toBe(false)
		expect(is("Old_Barrier_S", 1)).toBe(false)
	end)

	it("isn't a barrier you can see", function()
		expect(is("Barrier_Glass", 0.6)).toBe(false)
	end)

	it("isn't something that is no part", function()
		local folder = Instance.new("Folder")
		folder.Name = "Barrier_S"
		expect(UnseenBarrier.is(folder)).toBe(false)
	end)
end)
