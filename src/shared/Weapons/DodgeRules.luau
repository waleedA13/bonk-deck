--!strict
-- Dodge (#12): 2 charges, a recharge, a short dash and short i-frames (plan: "Dodge (2 charges, short i-frames)",
-- Shift / dodge button / B). Pure rules, no services: the server runs them as the authority (charges, gap and the
-- i-frame window decide what a hit does) and the client runs the same rules only to predict its own charges.
-- The client moves its own character (Automatic authority); the server never trusts that movement, it only owns
-- the charges and the window. Times are server time (workspace:GetServerTimeNow()).
--
-- I-frame window: a dodge the server accepts at time T makes its combatant ignore every hit at a server time in
-- [T, T + IFrameSeconds], ends included. A weapon shot's time is when it reached the server (#309), not its backdated
-- fire time, so a dodge the server accepted never loses to an older shot from a lagging player. T is the server's
-- receive time too, not a client claim, so a lagging client can't stretch its window back over shots already applied.
-- A new dodge keeps the previous window too, for a map hazard: it is judged at the moment it landed, which can be a
-- little before the frame that handles it.
-- Recharge: one charge comes back RechargeSeconds after the first charge spent, then the next one RechargeSeconds
-- later, never past MaxCharges.
-- PLACEHOLDER NUMBERS: the plan gives only the 2 charges. Every other number is a starting guess for #26.
-- Spec: tests/unit/shared/Weapons/DodgeRules.spec.luau

local DodgeRules = {}

DodgeRules.Config = table.freeze({
	placeholder = true, -- all but MaxCharges wait for the balance pass (#26)
	MaxCharges = 2, -- the plan
	RechargeSeconds = 3, -- PLACEHOLDER: per charge
	GapSeconds = 0.4, -- PLACEHOLDER: shortest time between two dodges (the client's spacing)
	-- The server takes a dodge this much early: the client spaces presses by GapSeconds, but the network can bunch
	-- two requests together. At most GapSeconds - IFrameSeconds, so two windows never overlap, but they can butt
	-- together: two dodges chain into up to 2 x IFrameSeconds (0.6 s) of cover, inside the 2-charge budget.
	GapGraceSeconds = 0.1,
	IFrameSeconds = 0.3, -- PLACEHOLDER: hits in this window after the server accepts the dodge do nothing
	DashSeconds = 0.2, -- PLACEHOLDER: how long the client pushes its character
	DashSpeed = 60, -- PLACEHOLDER: studs per second during the dash (12 studs of push; about 16 measured with momentum)
	RequestsPerSecond = 6, -- server request limit for Dodge, well above 1 / GapSeconds
})

export type State = {
	charges: number,
	rechargeAt: number, -- server time the next charge comes back, 0 when full
	nextAt: number, -- the earliest next dodge
	invulnerableFrom: number,
	invulnerableUntil: number,
	previousFrom: number, -- the dodge before it, kept for map hazards
	previousUntil: number,
}

function DodgeRules.new(): State
	return {
		charges = DodgeRules.Config.MaxCharges,
		rechargeAt = 0,
		nextAt = -math.huge,
		invulnerableFrom = math.huge,
		invulnerableUntil = -math.huge,
		previousFrom = math.huge,
		previousUntil = -math.huge,
	}
end

-- Gives back every charge whose time is up at `now`.
function DodgeRules.refresh(state: State, now: number)
	local c = DodgeRules.Config
	while state.rechargeAt > 0 and now >= state.rechargeAt do
		state.charges += 1
		state.rechargeAt = if state.charges < c.MaxCharges then state.rechargeAt + c.RechargeSeconds else 0
	end
end

-- Spends a charge at `now` and opens the i-frame window. Returns false and why when the dodge isn't allowed.
-- `grace` (the server passes Config.GapGraceSeconds; the client none) lets a dodge come that much before the gap ends.
function DodgeRules.tryUse(state: State, now: number, grace: number?): (boolean, ("NoCharges" | "TooSoon")?)
	if now ~= now then
		return false, "TooSoon"
	end
	local c = DodgeRules.Config
	DodgeRules.refresh(state, now)
	if now < state.nextAt - (grace or 0) then
		return false, "TooSoon"
	end
	if state.charges < 1 then
		return false, "NoCharges"
	end
	state.charges -= 1
	if state.rechargeAt == 0 then
		state.rechargeAt = now + c.RechargeSeconds
	end
	state.nextAt = now + c.GapSeconds
	state.previousFrom = state.invulnerableFrom
	state.previousUntil = state.invulnerableUntil
	state.invulnerableFrom = now
	state.invulnerableUntil = now + c.IFrameSeconds
	return true, nil
end

-- True when a hit at server time `t` falls inside the last two dodges' i-frame windows.
function DodgeRules.invulnerableAt(state: State, t: number): boolean
	return (t >= state.invulnerableFrom and t <= state.invulnerableUntil)
		or (t >= state.previousFrom and t <= state.previousUntil)
end

-- Client prediction: takes the server's published charges and recharge time, minus `pending` dodges sent and not
-- yet answered, so a late answer to dodge 1 can't hand back the charge dodge 2 already spent.
function DodgeRules.sync(state: State, serverCharges: number, serverRechargeAt: number, pending: number)
	state.charges = math.max(serverCharges - pending, 0)
	state.rechargeAt = serverRechargeAt
end

return DodgeRules
