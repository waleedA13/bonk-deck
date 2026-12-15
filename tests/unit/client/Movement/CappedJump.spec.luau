--!strict
-- A capped air jump (#66) lowers JumpHeight for one simulation step and must put the server's value back. Run on a
-- real Humanoid: JumpHeight is stored as a float, so the value read back is not the double that was written.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CappedJump = require(StarterPlayer.StarterPlayerScripts.Client.Movement.CappedJump)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local G = 196.2

-- What the controller passes: the height of the speed AirJumpRules returns (sqrt, then squared back).
local function cappedHeight(headroom: number): number
	local speed = math.sqrt(2 * G * headroom)
	return speed * speed / (2 * G)
end

-- A Humanoid holding the server's JumpHeight, a jump counter and a fake simulation step.
local function setup(serverHeight: number)
	local humanoid = Instance.new("Humanoid")
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = serverHeight
	local queued: { () -> () } = {}
	local jumps = 0
	local function jump()
		jumps += 1
	end
	local function defer(callback: () -> ())
		table.insert(queued, callback)
	end
	local function step()
		local now = queued
		queued = {}
		for _, callback in now do
			callback()
		end
	end
	return humanoid, jump, defer, step, function(): number
		return jumps
	end
end

describe("CappedJump.apply", function()
	it("lowers JumpHeight for the jump and puts the server's value back after the step", function()
		-- Moon Shoes + 1 Triple Jump (7.92 left), 2 Triple Jumps (3.6), the Studio targets (3, 6), a sliver (0.6).
		for _, headroom in { 7.92, 3.6, 3, 6, 0.6, 8.5 } do
			local humanoid, jump, defer, step, jumps = setup(10.08)
			local server = humanoid.JumpHeight
			CappedJump.apply(humanoid, cappedHeight(headroom), jump, defer)
			expect(jumps()).toBe(1)
			expect(humanoid.JumpHeight).toBeCloseTo(headroom, 3)
			step()
			expect(humanoid.JumpHeight).toBe(server)
			humanoid:Destroy()
		end
	end)

	it("keeps a value the server wrote before the step (a card change or a spin)", function()
		local humanoid, jump, defer, step = setup(10.08)
		CappedJump.apply(humanoid, cappedHeight(3.6), jump, defer)
		humanoid.JumpHeight = 0
		step()
		expect(humanoid.JumpHeight).toBe(0)
		humanoid:Destroy()
		-- A Moon Shoes pick mid-window writes a higher value: that one stays too.
		local picked, pickedJump, pickedDefer, pickedStep = setup(10.08)
		CappedJump.apply(picked, cappedHeight(3.6), pickedJump, pickedDefer)
		picked.JumpHeight = 14.112
		local written = picked.JumpHeight
		pickedStep()
		expect(picked.JumpHeight).toBe(written)
		expect(CappedJump.serverHeight(picked)).toBe(written)
		picked:Destroy()
	end)

	it("reads the server's value, not the lowered one, while a capped jump waits for its step", function()
		local humanoid, jump, defer, step = setup(7.2)
		local server = humanoid.JumpHeight
		CappedJump.apply(humanoid, cappedHeight(3.6), jump, defer)
		expect(CappedJump.serverHeight(humanoid)).toBe(server)
		step()
		expect(CappedJump.serverHeight(humanoid)).toBe(server)
		humanoid:Destroy()
	end)

	it("puts the server's value back when two capped presses land before one step", function()
		local humanoid, jump, defer, step, jumps = setup(10.08)
		local server = humanoid.JumpHeight
		CappedJump.apply(humanoid, cappedHeight(6), jump, defer)
		CappedJump.apply(humanoid, cappedHeight(3), jump, defer)
		expect(jumps()).toBe(2)
		expect(humanoid.JumpHeight).toBeCloseTo(3, 3)
		step()
		expect(humanoid.JumpHeight).toBe(server)
		-- A full-height press right after a capped one jumps at the server's value.
		CappedJump.apply(humanoid, cappedHeight(3), jump, defer)
		CappedJump.apply(humanoid, 10.08, jump, defer)
		expect(humanoid.JumpHeight).toBe(server)
		step()
		expect(humanoid.JumpHeight).toBe(server)
		humanoid:Destroy()
	end)

	it("leaves JumpHeight alone for a jump under the cap", function()
		local humanoid, jump, defer, step, jumps = setup(7.2)
		local server = humanoid.JumpHeight
		CappedJump.apply(humanoid, cappedHeight(7.2), jump, defer)
		expect(jumps()).toBe(1)
		expect(humanoid.JumpHeight).toBe(server)
		step()
		expect(humanoid.JumpHeight).toBe(server)
		humanoid:Destroy()
	end)
end)
