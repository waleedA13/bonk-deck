--!strict
-- For tests that mostly wait (a tween, a fade, a cooldown): together they take as long as the longest one. Use what
-- this returns in place of it(). The first of them runs all the bodies at the same time; each test still passes or
-- fails for its own body only. So each body builds what it checks itself, and none may touch what they all share. That
-- can sit in the game's module too: with one list and one loop for everybody, one body's effect clears up another's.
-- Never together with fake timers: they also stop the clock that this waits on, for every body.
--
--	local test = sideBySide()
--	test("fades in", function() ... end)
--	test("fades out", function() ... end)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

local LIMIT = 4 -- s: a body that never ends fails by name, before Jest gives up on all of them at 5

type Test = { body: () -> (), thread: thread?, ended: boolean, passed: boolean, problem: any }

-- `declare`: what makes the tests, it() by default. `limit`: seconds for all of them together, under Jest's 5.
local function sideBySide(
	declare: ((name: string, run: () -> ()) -> ())?,
	limit: number?
): (name: string, body: () -> ()) -> ()
	local tests: { Test } = {}
	local startedAt: number? = nil
	local seconds = limit or LIMIT

	local function start()
		for _, test in tests do
			test.thread = task.spawn(function()
				test.passed, test.problem = pcall(test.body)
				test.ended = true
			end)
			task.wait() -- one per frame: starting all in one makes that frame long, and the first ones wake up too late
		end
	end

	-- For all of them, so that afterEach never clears up under a body that still runs: one at the limit is stopped.
	local function waitForAll(since: number)
		for _, test in tests do
			while not test.ended and os.clock() - since < seconds do
				task.wait()
			end
			if not test.ended and test.thread then
				task.cancel(test.thread)
				test.thread = nil
			end
		end
	end

	return function(name, body)
		local test: Test = { body = body, ended = false, passed = false, problem = nil }
		table.insert(tests, test)
		local make: any = declare or JestGlobals.it
		make(name, function()
			if not startedAt then
				startedAt = os.clock()
				start()
			end
			waitForAll(startedAt :: number)
			if not test.ended then
				error(`still running after {seconds} s`, 0)
			elseif not test.passed then
				error(test.problem, 0)
			elseif test.problem ~= nil then
				error("a body must not return anything here: nobody waits for a Promise", 0)
			end
		end)
	end
end

return sideBySide
