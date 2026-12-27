--!strict
-- Dodge charges, recharge and i-frame windows (#12). Pure rules shared by the server (the authority) and the
-- client (prediction only). Times are passed in, so nothing waits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local C = DodgeRules.Config

describe("DodgeRules config", function()
	it("gives 2 charges, as the plan says, and keeps the i-frames shorter than the gap between dodges", function()
		expect(C.MaxCharges).toBe(2)
		expect(C.IFrameSeconds > 0).toBe(true)
		expect(C.IFrameSeconds < C.GapSeconds).toBe(true)
		-- The server's grace for network jitter must not let two i-frame windows touch.
		expect(C.GapGraceSeconds >= 0).toBe(true)
		expect(C.IFrameSeconds <= C.GapSeconds - C.GapGraceSeconds).toBe(true)
		expect(C.GapSeconds < C.RechargeSeconds).toBe(true)
		expect(C.DashSeconds > 0 and C.DashSpeed > 0).toBe(true)
		expect(C.placeholder).toBe(true)
		expect(table.isfrozen(C :: any)).toBe(true)
	end)
end)

describe("DodgeRules charges", function()
	it("starts full", function()
		local state = DodgeRules.new()
		expect(state.charges).toBe(C.MaxCharges)
		expect(state.rechargeAt).toBe(0)
	end)

	it("spends one charge per dodge and refuses a third with none left", function()
		local state = DodgeRules.new()
		expect((DodgeRules.tryUse(state, 10))).toBe(true)
		expect(state.charges).toBe(1)
		expect((DodgeRules.tryUse(state, 10 + C.GapSeconds))).toBe(true)
		expect(state.charges).toBe(0)
		local ok, reason = DodgeRules.tryUse(state, 10 + 2 * C.GapSeconds)
		expect(ok).toBe(false)
		expect(reason).toBe("NoCharges")
	end)

	it("refuses a dodge sooner than the gap after the last one, and spends nothing for it", function()
		local state = DodgeRules.new()
		DodgeRules.tryUse(state, 10)
		local ok, reason = DodgeRules.tryUse(state, 10 + C.GapSeconds / 2)
		expect(ok).toBe(false)
		expect(reason).toBe("TooSoon")
		expect(state.charges).toBe(1)
	end)

	it(
		"lets the server accept a dodge up to GapGraceSeconds early (two honest presses bunched by the network)",
		function()
			local early = 10 + C.GapSeconds - C.GapGraceSeconds / 2
			local strict = DodgeRules.new()
			DodgeRules.tryUse(strict, 10)
			expect((DodgeRules.tryUse(strict, early))).toBe(false)
			local lenient = DodgeRules.new()
			DodgeRules.tryUse(lenient, 10, C.GapGraceSeconds)
			expect((DodgeRules.tryUse(lenient, early, C.GapGraceSeconds))).toBe(true)
			local tooEarly = DodgeRules.new()
			DodgeRules.tryUse(tooEarly, 10, C.GapGraceSeconds)
			expect((DodgeRules.tryUse(tooEarly, 10 + C.GapSeconds - 2 * C.GapGraceSeconds, C.GapGraceSeconds))).toBe(
				false
			)
		end
	)

	it(
		"keeps the previous dodge's window when a new one opens (a map hazard that landed inside it is still dodged)",
		function()
			local state = DodgeRules.new()
			DodgeRules.tryUse(state, 10)
			DodgeRules.tryUse(state, 10 + C.GapSeconds)
			expect(DodgeRules.invulnerableAt(state, 10 + 0.1)).toBe(true)
			expect(DodgeRules.invulnerableAt(state, 10 + C.GapSeconds + 0.1)).toBe(true)
			expect(DodgeRules.invulnerableAt(state, 10 + C.IFrameSeconds + 0.05)).toBe(false) -- the hole between them
		end
	)

	it("lets two dodges chain into at most 2 x IFrameSeconds of cover, within the 2-charge budget", function()
		local state = DodgeRules.new()
		DodgeRules.tryUse(state, 0, C.GapGraceSeconds)
		expect((DodgeRules.tryUse(state, C.GapSeconds - C.GapGraceSeconds + 1e-6, C.GapGraceSeconds))).toBe(true)
		expect(DodgeRules.invulnerableAt(state, C.IFrameSeconds)).toBe(true)
		expect(DodgeRules.invulnerableAt(state, C.IFrameSeconds + 1e-5)).toBe(true)
		expect(DodgeRules.invulnerableAt(state, 2 * C.IFrameSeconds + 0.01)).toBe(false)
		expect((DodgeRules.tryUse(state, 1, C.GapGraceSeconds))).toBe(false) -- no third charge
	end)

	it("predicts the client's charges as the server's minus dodges sent and not yet answered, never below 0", function()
		local state = DodgeRules.new()
		DodgeRules.sync(state, 1, 50, 2)
		expect(state.charges).toBe(0)
		expect(state.rechargeAt).toBe(50)
		DodgeRules.sync(state, 2, 0, 1)
		expect(state.charges).toBe(1)
		DodgeRules.sync(state, 2, 0, 0)
		expect(state.charges).toBe(2)
	end)

	it("recharges one charge per RechargeSeconds, counted from the first dodge, never past the max", function()
		local state = DodgeRules.new()
		DodgeRules.tryUse(state, 10)
		DodgeRules.tryUse(state, 10 + C.GapSeconds)
		expect(state.rechargeAt).toBe(10 + C.RechargeSeconds)

		DodgeRules.refresh(state, 10 + C.RechargeSeconds - 0.01)
		expect(state.charges).toBe(0)
		DodgeRules.refresh(state, 10 + C.RechargeSeconds)
		expect(state.charges).toBe(1)
		expect(state.rechargeAt).toBe(10 + 2 * C.RechargeSeconds)
		DodgeRules.refresh(state, 10 + 10 * C.RechargeSeconds)
		expect(state.charges).toBe(C.MaxCharges)
		expect(state.rechargeAt).toBe(0)
	end)

	it("lets a recharged charge be used", function()
		local state = DodgeRules.new()
		DodgeRules.tryUse(state, 10)
		DodgeRules.tryUse(state, 10 + C.GapSeconds)
		expect((DodgeRules.tryUse(state, 10 + C.RechargeSeconds))).toBe(true)
		expect(state.charges).toBe(0)
	end)

	it("never lets a bad clock (NaN) spend a charge", function()
		local state = DodgeRules.new()
		expect((DodgeRules.tryUse(state, 0 / 0))).toBe(false)
		expect(state.charges).toBe(C.MaxCharges)
	end)
end)

describe("DodgeRules i-frame window", function()
	it("is [dodge time, dodge time + IFrameSeconds], ends included", function()
		local state = DodgeRules.new()
		DodgeRules.tryUse(state, 10)
		expect(DodgeRules.invulnerableAt(state, 10 - 0.001)).toBe(false)
		expect(DodgeRules.invulnerableAt(state, 10)).toBe(true)
		expect(DodgeRules.invulnerableAt(state, 10 + C.IFrameSeconds / 2)).toBe(true)
		expect(DodgeRules.invulnerableAt(state, 10 + C.IFrameSeconds)).toBe(true)
		expect(DodgeRules.invulnerableAt(state, 10 + C.IFrameSeconds + 0.001)).toBe(false)
	end)

	it("has no window before the first dodge, and a refused dodge opens none", function()
		local state = DodgeRules.new()
		expect(DodgeRules.invulnerableAt(state, 0)).toBe(false)
		DodgeRules.tryUse(state, 10)
		DodgeRules.tryUse(state, 10 + C.GapSeconds / 2) -- too soon: refused
		expect(DodgeRules.invulnerableAt(state, 10 + C.GapSeconds / 2 + C.IFrameSeconds)).toBe(false)
	end)
end)

return nil
