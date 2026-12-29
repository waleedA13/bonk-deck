--!strict
-- Jest loads this before every spec file (setupFilesAfterEnv in jest.config.luau). Jest builds all 48 of its checks on
-- every expect(), and the specs call it some 180,000 times. This builds only the check that is asked for: still Jest's
-- own, with the same message at the same line, in about a seventh of the time. `resolves` and `rejects`, which no spec
-- uses, still build all 48.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

-- Jest keeps its checks in _G under a symbol, so look for the shape.
local store: any = nil
-- selene: allow(global_usage)
for _, value in _G do
	if type(value) == "table" and type(value.matchers) == "table" and type(value.state) == "table" then
		store = value
	end
end

local meta: any = getmetatable(JestGlobals.expect)
local own: any = meta and meta.__call

local FastExpect = { own = own }

-- Jest's own expect(actual), with no other check in it.
function FastExpect.only(expect: any, actual: any, check: string): any
	local all = store.matchers
	store.matchers = { [check] = all[check] }
	local built = own(expect, actual)
	store.matchers = all
	return built
end

-- No checks found means that a new Jest keeps them elsewhere: expect() then stays as it is, and the spec says so.
if store and own then
	meta.__call = function(expect: any, actual: any, ...: any): any
		if select("#", ...) > 0 then
			return own(expect, actual, ...) -- one value too many: Jest says so
		end
		return setmetatable({}, {
			__index = function(_, name: string): any
				if name == "never" then
					return setmetatable({}, {
						__index = function(_, check: string): any
							return FastExpect.only(expect, actual, check).never[check]
						end,
					})
				elseif name == "resolves" or name == "rejects" then
					return own(expect, actual)[name]
				end
				return FastExpect.only(expect, actual, name)[name]
			end,
		})
	end
end

return FastExpect
