--!strict
-- The round-end log line (#136): why a round ended, read in the server console (F9) after a playtest.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundReport = require(ServerScriptService.Server.Rounds.RoundReport)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("RoundReport.line", function()
	it("names the round, its length, who is left, the timeout and each knockout's cause in order", function()
		local line = RoundReport.line(2, 3.04, 1, false, {
			{ id = -1001, cause = "weapon" },
			{ id = 340641802, cause = "killFloor" },
			{ id = -1003, cause = "storm" },
			{ id = -1004, cause = "noCharacter" },
			{ id = -1005, cause = "left" },
			{ id = -1002, cause = "other" },
		})
		expect(line).toBe(
			"[Rounds] round 2 ended after 3.0s: alive=1, timedOut=false, knockouts: -1001(weapon), 340641802(killFloor), -1003(storm), -1004(noCharacter), -1005(left), -1002(other)"
		)
	end)

	it("says none when nobody was knocked out (the timer ran out)", function()
		expect(RoundReport.line(1, 60, 6, true, {})).toBe(
			"[Rounds] round 1 ended after 60.0s: alive=6, timedOut=true, knockouts: none"
		)
	end)
end)

describe("RoundReport.cause", function()
	it(
		"lets a storm or kill-floor mark win over the cause the caller saw (the step can see the death first)",
		function()
			expect(RoundReport.cause("killFloor", "noCharacter")).toBe("killFloor")
			expect(RoundReport.cause("storm", nil)).toBe("storm")
		end
	)

	it("uses the caller's cause with no mark", function()
		expect(RoundReport.cause(nil, "noCharacter")).toBe("noCharacter")
		expect(RoundReport.cause(nil, "left")).toBe("left")
	end)

	it("uses a weapon mark (set by CombatService.onKnockout)", function()
		expect(RoundReport.cause("weapon", nil)).toBe("weapon")
	end)

	it("counts an unmarked death with no cause as other (reset, fall, or a new damage source)", function()
		expect(RoundReport.cause(nil, nil)).toBe("other")
	end)
end)

describe("RoundReport.markWeapon", function()
	it("turns this round's other entry for the victim into weapon (Died ran before onKnockout)", function()
		local knockouts: { RoundReport.Knockout } = {
			{ id = -1001, cause = "storm" },
			{ id = -1002, cause = "other" },
		}
		expect(RoundReport.markWeapon(knockouts, -1002)).toBe(true)
		expect(knockouts[2].cause).toBe("weapon")
		expect(knockouts[1].cause).toBe("storm")
	end)

	it("leaves another cause alone and says no entry was changed (the caller sets the mark instead)", function()
		local knockouts: { RoundReport.Knockout } = { { id = -1001, cause = "killFloor" } }
		expect(RoundReport.markWeapon(knockouts, -1001)).toBe(false)
		expect(knockouts[1].cause).toBe("killFloor")
		expect(RoundReport.markWeapon(knockouts, -1003)).toBe(false)
		expect(RoundReport.markWeapon({}, -1003)).toBe(false)
	end)
end)
