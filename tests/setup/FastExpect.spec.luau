--!strict
-- FastExpect must answer as Jest's own expect does: the same yes or no, in the same words, at the same line. The
-- verdicts here come from Jest's own, so a FastExpect that says yes to everything can't wave itself through.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local called = getmetatable(JestGlobals.expect :: any).__call -- before this file loads FastExpect itself
local FastExpect = require(ReplicatedStorage.Tests.setup.FastExpect)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect: any = JestGlobals.expect

local function own(actual: any): any
	return FastExpect.own(expect, actual)
end

-- "yes", or what the check says instead and where.
local function answer(check: () -> ...any): string
	local passed, problem = pcall(check)
	if passed then
		return "yes"
	end
	return if type(problem) == "table" then `{problem.message}\n{problem.stack}` else tostring(problem)
end

describe("FastExpect", function()
	it("runs before every spec file, or each expect() is slow again", function()
		own(called == FastExpect.own).toBe(false) -- true: not in jest.config.luau, or a new Jest keeps its checks elsewhere
	end)

	it("builds only the check that is asked for", function()
		local built = {}
		for name in FastExpect.only(expect, 3, "toBe") do
			table.insert(built, name)
		end
		table.sort(built)
		own(built).toEqual({ "never", "rejects", "resolves", "toBe" })

		local only, asked = FastExpect.only, {}
		FastExpect.only = function(e: any, actual: any, check: string): any -- so does expect() itself
			table.insert(asked, check)
			return only(e, actual, check)
		end
		expect(3).toBe(3)
		expect(3).never.toBeNil()
		FastExpect.only = only
		own(asked).toEqual({ "toBe", "toBeNil" })
	end)

	it("answers every check as Jest's own does, in the same words", function()
		local values: { any } = {
			3,
			false,
			"a card",
			{ 3 },
			function()
				error("no cards")
			end,
		}
		local different, yes, no = {}, 0, 0
		for name in own(nil) do
			local isCheck = name ~= "never" and name ~= "resolves" and name ~= "rejects"
			if not isCheck or string.find(name, "Snapshot") then -- a snapshot check writes a file
				continue
			end
			for index, value in values do
				for _, never in { false, true } do
					local said = {}
					for who, build in { fast = expect, own = own } :: { [string]: any } do
						said[who] = answer(function()
							local built = build(value)
							local checks = if never then built.never else built
							checks[name](3)
						end)
					end
					if said.fast ~= said.own then
						table.insert(different, `{name}, value {index}, never {never}`)
					end
					yes += if said.own == "yes" then 1 else 0
					no += if said.own == "yes" then 0 else 1
				end
			end
		end
		own(different).toEqual({})
		own(yes).toBeGreaterThan(20)
		own(no).toBeGreaterThan(20)
	end)

	it("refuses a second value, as Jest does", function()
		own(answer(function()
			expect(1, 2)
		end)).toMatch("at most one argument")
	end)
end)
