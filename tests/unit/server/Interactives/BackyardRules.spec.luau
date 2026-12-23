--!strict
-- The Backyard pieces' rules (#101), pure: who is on a trampoline, the sprinkler's timer and ring, the gnome's
-- target, wedge and cooldown.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local BackyardRules = require(ServerScriptService.Server.Interactives.BackyardRules)
local LauncherRules = require(ServerScriptService.Server.Interactives.LauncherRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local T, S, G = Config.Trampoline, Config.Sprinkler, Config.GnomeTurret
local STAND = Config.Push.StandHeight
local AT = Vector3.new(10, 0, 20)

local function seesAll(): boolean
	return true
end

describe("trampoline", function()
	it("takes a body standing on the mat, not one beside it or jumping over it", function()
		expect(BackyardRules.onMat(AT, AT + Vector3.new(T.PadRadius - 0.1, STAND, 0))).toBe(true)
		expect(BackyardRules.onMat(AT, AT + Vector3.new(T.PadRadius + 0.1, STAND, 0))).toBe(false)
		expect(BackyardRules.onMat(AT, AT + Vector3.new(0, STAND + 4, 0))).toBe(false)
		expect(BackyardRules.onMat(AT, AT - Vector3.new(0, 5, 0))).toBe(false)
	end)

	it("dips once per step, then takes the same body again only once it has left the mat", function()
		local mat = BackyardRules.newMat()
		local launchesAt = BackyardRules.bounce(mat, 7, 100)
		expect(launchesAt).toBe(100 + T.DipSeconds)
		expect(BackyardRules.bounce(mat, 7, 100.1)).toBeNil()
		expect(BackyardRules.bounce(mat, 8, 100.1)).toBe(100.1 + T.DipSeconds) -- someone else is free to
		-- at a high ping the server still sees the flying body on the mat
		local free = 100 + T.DipSeconds + T.RebounceSeconds
		expect(BackyardRules.bounce(mat, 7, free + 0.3)).toBeNil()
		BackyardRules.watch(mat, AT, 7, AT + Vector3.new(0, STAND + T.Rise - 1, 0), free + 0.35)
		expect(BackyardRules.bounce(mat, 7, free + 0.4)).never.toBeNil()
	end)

	it("doesn't take a body back before RebounceSeconds, even off the mat and on it again", function()
		local mat = BackyardRules.newMat()
		BackyardRules.bounce(mat, 7, 100)
		BackyardRules.watch(mat, AT, 7, AT + Vector3.new(0, STAND + T.Rise - 1, 0), 100 + T.DipSeconds + 0.1)
		expect(BackyardRules.bounce(mat, 7, 100 + T.DipSeconds + T.RebounceSeconds - 0.01)).toBeNil()
	end)

	it("doesn't count a step off the edge or a hop during the dip as having flown", function()
		local mat = BackyardRules.newMat()
		local free = 100 + T.DipSeconds + T.RebounceSeconds
		BackyardRules.bounce(mat, 7, 100)
		BackyardRules.watch(mat, AT, 7, AT + Vector3.new(0, STAND + T.Rise - 1, 0), 100.1)
		BackyardRules.watch(mat, AT, 7, AT + Vector3.new(0, STAND + 7.2, 0), 100 + T.DipSeconds) -- a base jump's top
		BackyardRules.watch(mat, AT, 7, AT + Vector3.new(T.PadRadius + 1, STAND, 0), 100 + T.DipSeconds + 0.1)
		expect(BackyardRules.bounce(mat, 7, free)).toBeNil()
	end)

	it("tries again when a push got lost and the body never left", function()
		local mat = BackyardRules.newMat()
		BackyardRules.bounce(mat, 7, 100)
		expect(BackyardRules.bounce(mat, 7, 103)).never.toBeNil()
	end)

	it("lets a body bounce again when it lands back on the mat", function()
		local airSeconds = 2 * math.sqrt(2 * T.Rise / 196.2)
		expect(T.RebounceSeconds < airSeconds).toBe(true)
	end)
end)

describe("sprinkler", function()
	it("warns WarnSeconds before each burst, the first burst FirstBurstSeconds into the round", function()
		local timer = BackyardRules.newTimer(100)
		local first = 100 + S.FirstBurstSeconds
		expect(BackyardRules.tick(timer, first - S.WarnSeconds - 0.01)).toBeNil()
		expect(BackyardRules.tick(timer, first - S.WarnSeconds)).toBe("Warn")
		expect(timer.burstsAt).toBe(first)
		expect(BackyardRules.tick(timer, first - 0.01)).toBeNil()
		expect(BackyardRules.tick(timer, first)).toBe("Burst")
		expect(timer.burstsAt).toBe(first + S.EverySeconds)
		expect(BackyardRules.tick(timer, first + 0.01)).toBeNil()
		expect(BackyardRules.tick(timer, first + S.EverySeconds - S.WarnSeconds)).toBe("Warn")
	end)

	it("reaches bodies inside the ring, not ones up on tall cover", function()
		expect(BackyardRules.inSpray(AT, AT + Vector3.new(S.Radius, STAND, 0))).toBe(true)
		expect(BackyardRules.inSpray(AT, AT + Vector3.new(S.Radius + 0.1, STAND, 0))).toBe(false)
		expect(BackyardRules.inSpray(AT, AT + Vector3.new(0, 9 + STAND, 0))).toBe(false)
	end)

	it("pushes straight away from the middle, and still picks a way from dead centre", function()
		expect(BackyardRules.outward(AT, AT + Vector3.new(0, 3, -2))).toEqual(Vector3.new(0, 0, -1))
		expect(BackyardRules.outward(AT, AT + Vector3.new(0, 3, 0)).Magnitude).toBe(1)
	end)
end)

describe("gnome", function()
	local function body(id: number, x: number, z: number): LauncherRules.Body
		return { id = id, position = AT + Vector3.new(x, STAND, z) }
	end

	it("aims at the nearest body it can see in range, never the stepper", function()
		local bodies = { body(1, 2, 0), body(2, 20, 0), body(3, 0, 12), body(4, 0, G.Range + 1) }
		expect(BackyardRules.aim(AT, 1, bodies, seesAll)).toEqual(Vector3.zAxis)
		local blocked = BackyardRules.aim(AT, 1, bodies, function(position: Vector3): boolean
			return position ~= bodies[3].position
		end)
		expect(blocked).toEqual(Vector3.xAxis)
	end)

	it("finds nobody when they are hidden, out of range or only the stepper", function()
		expect(BackyardRules.aim(AT, 1, { body(1, 2, 0), body(4, 0, G.Range + 1) }, seesAll)).toBeNil()
		expect(BackyardRules.aim(AT, 1, { body(2, 5, 0) }, function()
			return false
		end)).toBeNil()
	end)

	it("sprays a wedge WedgeDegrees wide out to Range", function()
		local function at(degrees: number, distance: number): Vector3
			local a = math.rad(degrees)
			return AT + Vector3.new(math.cos(a), 0, math.sin(a)) * distance + Vector3.new(0, STAND, 0)
		end
		local half = G.WedgeDegrees / 2
		expect(BackyardRules.inWedge(AT, Vector3.xAxis, at(half - 0.5, 20))).toBe(true)
		expect(BackyardRules.inWedge(AT, Vector3.xAxis, at(half + 0.5, 20))).toBe(false)
		expect(BackyardRules.inWedge(AT, Vector3.xAxis, at(0, G.Range))).toBe(true)
		expect(BackyardRules.inWedge(AT, Vector3.xAxis, at(0, G.Range + 0.1))).toBe(false)
		expect(BackyardRules.inWedge(AT, Vector3.xAxis, at(180, 5))).toBe(false)
	end)

	it("arms, warns, sprays once, and cools down from the spray", function()
		local gnome = BackyardRules.newGnome(100)
		local armed = 100 + G.ArmDelaySeconds
		expect(BackyardRules.gnomeReady(gnome, armed - 0.01)).toBe(false)
		expect(BackyardRules.gnomeReady(gnome, armed)).toBe(true)
		local shot = BackyardRules.trigger(gnome, armed, 7, Vector3.xAxis)
		expect(shot.spraysAt).toBe(armed + G.WarnSeconds)
		expect(shot.readyAt).toBe(shot.spraysAt + G.CooldownSeconds)
		expect(BackyardRules.gnomeReady(gnome, armed + 0.1)).toBe(false)
		expect(BackyardRules.spray(gnome, shot.spraysAt - 0.01)).toBeNil()
		expect(BackyardRules.spray(gnome, shot.spraysAt)).toBe(shot)
		expect(BackyardRules.spray(gnome, shot.spraysAt)).toBeNil()
		expect(BackyardRules.gnomeReady(gnome, shot.readyAt - 0.01)).toBe(false)
		expect(BackyardRules.gnomeReady(gnome, shot.readyAt)).toBe(true)
	end)
end)

return nil
