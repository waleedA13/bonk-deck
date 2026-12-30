--!strict
-- BotJump (#430): a bot hops now and then in a fight, on the way to its next node: down again before the node and
-- inside the storm circle, and only where nothing is in the way. The last part queries real parts, far from the origin.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotJump = require(ServerScriptService.Server.Bots.BotJump)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local function near(actual: number, expected: number)
	expect(math.abs(actual - expected) < 0.01).toBe(true)
end

-- Walking along X at a player's speed, `distance` from the node, with a player's jump: 0.54 s and 8.67 studs.
local function walk(distance: number, changes: { [string]: any }?): BotJump.Walk
	local w: any = {
		position = Vector3.new(0, 3, 0),
		node = Vector3.new(distance, 2.5, 0), -- nodes sit lower than a bot's root
		velocity = Vector3.new(16, 0, 0),
		walkSpeed = 16,
		jumpHeight = 7.2,
		gravity = 196.2,
	}
	local changed: { [string]: any } = changes or {}
	for key, value in changed do
		w[key] = value
	end
	return w
end

describe("BotJump.wants", function()
	local someone = { id = 42, position = Vector3.zero }

	it("jumps in a fight only, and not on the way to cover or while in it", function()
		expect(BotJump.wants(someone, false, { someone })).toBe(true)
		expect(BotJump.wants(someone, true, { someone })).toBe(false)
		expect(BotJump.wants(nil, false, { someone })).toBe(false)
	end)

	it("stays on the ground while a player in their first match stands, whoever it fights itself (#332)", function()
		local new = { id = 43, position = Vector3.zero, firstMatch = true }
		expect(BotJump.wants(new, false, { someone, new })).toBe(false)
		expect(BotJump.wants(someone, false, { someone, new })).toBe(false)
		expect(BotJump.wants(someone, false, { someone })).toBe(true) -- the new player is out
	end)
end)

describe("BotJump.plan", function()
	it("comes down on the line to the node, as far along as the bot walks in that time", function()
		local jump = BotJump.plan(walk(20))
		assert(jump, "expected a jump")
		near(jump.seconds, 0.54)
		near((jump.landing - Vector3.new(8.67, 3, 0)).Magnitude, 0)
		expect(jump.height).toBe(7.2)
	end)

	it("goes higher and farther with Moon Shoes", function()
		local jump = BotJump.plan(walk(20, { jumpHeight = 14.4 }))
		assert(jump, "expected a jump")
		near(jump.landing.X, 12.26)
	end)

	it("never jumps past the node, where its route may turn", function()
		expect(BotJump.plan(walk(9))).never.toBeNil()
		expect(BotJump.plan(walk(8.5))).toBeNil()
		expect(BotJump.plan(walk(0))).toBeNil()
	end)

	it("never lands outside the storm circle, and may jump back in", function()
		-- the circle ends 8 studs before its edge for a bot (BotNav.insideStorm)
		local out = walk(20, { centre = Vector3.new(-30, 0, 0), radius = 40 })
		expect(BotJump.plan(out)).toBeNil()
		local within = walk(20, { centre = Vector3.new(-20, 0, 0), radius = 40 })
		expect(BotJump.plan(within)).never.toBeNil()
		local back = walk(20, { centre = Vector3.new(45, 0, 0), radius = 48 })
		expect(BotJump.plan(back)).never.toBeNil()
	end)

	it("waits until the bot walks straight at the node: from a turn it would come down beside the line", function()
		for _, velocity in { Vector3.zero, Vector3.new(-16, 0, 0), Vector3.new(0, 0, 16), Vector3.new(11.3, 0, 11.3) } do
			expect(BotJump.plan(walk(20, { velocity = velocity }))).toBeNil()
		end
		expect(BotJump.plan(walk(20, { velocity = Vector3.new(15.5, 0, 4) }))).never.toBeNil() -- some 14 degrees off
	end)

	it("doesn't jump while something holds the bot in place", function()
		expect(BotJump.plan(walk(20, { jumpHeight = 0 }))).toBeNil()
		expect(BotJump.plan(walk(20, { walkSpeed = 0 }))).toBeNil()
	end)
end)

describe("BotJump.hasRoom", function()
	local FROM = Vector3.new(5400, 3, 0)
	local built: { Instance } = {}

	-- The plan of a bot at FROM that walks along X.
	local function jump(): BotJump.Jump
		local planned = BotJump.plan(walk(20, { position = FROM, node = FROM + Vector3.new(20, -0.5, 0) }))
		assert(planned, "expected a jump")
		return planned
	end

	-- A part `x` studs along the way, from `bottom` to `top` studs above the floor and `side` studs off the line.
	local function block(x: number, bottom: number, top: number, side: number?): Part
		local part = Instance.new("Part")
		part.Anchored = true
		part.Size = Vector3.new(2, top - bottom, 2)
		part.Position = Vector3.new(FROM.X + x, (bottom + top) / 2, side or 0)
		part.Parent = workspace
		table.insert(built, part)
		return part
	end

	local nobody = Instance.new("Model")

	afterEach(function()
		for _, instance in built do
			instance:Destroy()
		end
		table.clear(built)
	end)

	it("has room on open floor", function()
		local floor = block(4, -1, 0)
		floor.Size = Vector3.new(60, 1, 60)
		floor.Position = Vector3.new(FROM.X, -0.5, 0)
		expect(BotJump.hasRoom(jump(), nobody)).toBe(true)
	end)

	it("has none at a counter or a wall in its way, or beside it where it would brush it", function()
		block(6, 0, 3.5)
		expect(BotJump.hasRoom(jump(), nobody)).toBe(false)
		built[1]:Destroy()
		block(4, 0, 20, 2) -- its face 1 stud from the line
		expect(BotJump.hasRoom(jump(), nobody)).toBe(false)
		built[2]:Destroy()
		block(4, 0, 20, 4)
		expect(BotJump.hasRoom(jump(), nobody)).toBe(true)
	end)

	it("has none under something its head would hit, also right above where it starts", function()
		block(0, 9, 10)
		expect(BotJump.hasRoom(jump(), nobody)).toBe(false)
		built[1]:Destroy()
		block(0, 14, 15) -- higher than its head gets
		expect(BotJump.hasRoom(jump(), nobody)).toBe(true)
	end)

	it("ignores its own body and what nobody can bump into", function()
		local body = Instance.new("Model")
		body.Parent = workspace
		block(0, 1, 5).Parent = body
		block(6, 0, 5).CanCollide = false
		table.insert(built, body)
		expect(BotJump.hasRoom(jump(), body)).toBe(true)
	end)
end)
