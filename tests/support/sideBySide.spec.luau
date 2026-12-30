--!strict
-- sideBySide has to run the bodies at the same time, and still fail each test for its own body only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local sideBySide = require(ReplicatedStorage.Tests.support.sideBySide)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

describe("sideBySide", function()
	local test = sideBySide()
	local frames, second, cleared = 0, false, false

	afterEach(function()
		cleared = true
	end)

	-- It waits for the next one, so one after the other it could never end.
	test("starts the next body while this one waits", function()
		while not second do
			task.wait()
			frames += 1
		end
		expect(cleared).toBe(false)
	end)

	test("starts one body a frame, and clears up only when all are done", function()
		expect(frames).toBeGreaterThan(0)
		second = true
		for _ = 1, 12 do -- frames, not seconds: one long frame must not hide that it cleared up early
			task.wait()
		end
		expect(cleared).toBe(false)
	end)
end)

describe("sideBySide with a body that fails", function()
	local fails = sideBySide(it.failing) -- red when the body passes

	fails("fails for a check, also after a wait", function()
		task.wait()
		expect(1).toBe(2)
	end)

	fails("fails for an error", function()
		error("broken")
	end)
end)

describe("sideBySide around a body that fails", function()
	local SAYS: { [string]: string } = {
		["passes"] = "passed",
		["fails in its own words"] = "broken",
		["never ends"] = "still running after 0.3 s",
		["returns something"] = "a body must not return anything here: nobody waits for a Promise",
	}
	local test: any = sideBySide(function(name: string, run: any)
		it(name, function()
			local passed, problem = pcall(run)
			expect(if passed then "passed" else problem).toBe(SAYS[name])
		end)
	end, 0.3)

	test("passes", function() end)
	test("fails in its own words", function()
		error("broken", 0)
	end)
	test("never ends", function()
		while true do
			task.wait()
		end
	end)
	test("returns something", function()
		return "a Promise, say"
	end)

	it("stops a body at the limit, or it would go on under the next test", function()
		local alive, run = 0, nil :: any
		sideBySide(function(_, declared)
			run = declared
		end, 0.1)("never ends", function()
			while true do
				task.wait()
				alive += 1
			end
		end)
		local passed = pcall(run)
		expect(passed).toBe(false)
		local frames = alive
		expect(frames).toBeGreaterThan(0)
		for _ = 1, 3 do
			task.wait()
		end
		expect(alive).toBe(frames)
	end)
end)
