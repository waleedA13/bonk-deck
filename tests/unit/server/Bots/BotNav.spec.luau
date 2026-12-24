--!strict
-- BotNav (#22): routes over the map's BotNode graph (#6) and picking cover, pure. A square with a tail:
--   1 --- 2
--   |     |      5 hangs off 4; 6 has no links (a node the map left alone)
--   3 --- 4 --- 5
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)
local BotNav = require(ServerScriptService.Server.Bots.BotNav)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function graph(): BotNav.Graph
	return BotNav.build({
		{ id = "1", position = Vector3.new(0, 0, 0), links = "2,3" },
		{ id = "2", position = Vector3.new(20, 0, 0), links = "1, 4" },
		{ id = "3", position = Vector3.new(0, 0, 20), links = "1,4" },
		{ id = "4", position = Vector3.new(20, 0, 20), links = "2,3,5,99" }, -- 99 doesn't exist
		{ id = "5", position = Vector3.new(40, 0, 20), links = "4" },
		{ id = "6", position = Vector3.new(80, 0, 80), links = "" },
	})
end

describe("BotNav.build", function()
	it("links both ways, trims spaces and drops links to nodes that don't exist", function()
		local g = graph()
		expect(#g.nodes).toBe(6)
		local four = g.byId["4"]
		local names = {}
		for _, n in four.links do
			table.insert(names, n.id)
		end
		table.sort(names)
		expect(names).toEqual({ "2", "3", "5" })
		expect(#g.byId["6"].links).toBe(0)
	end)

	it("makes a one-way link two-way, so the graph never strands a bot", function()
		local g = BotNav.build({
			{ id = "a", position = Vector3.zero, links = "b" },
			{ id = "b", position = Vector3.new(10, 0, 0), links = "" },
		})
		expect(#g.byId["b"].links).toBe(1)
	end)
end)

describe("BotNav.nearest", function()
	it("finds the closest node, skipping nodes with no links", function()
		local g = graph()
		expect((BotNav.nearest(g, Vector3.new(18, 0, 3)) :: BotNav.Node).id).toBe("2")
		expect((BotNav.nearest(g, Vector3.new(79, 0, 79)) :: BotNav.Node).id).toBe("5")
	end)

	it("skips nodes the bot can't walk straight to, and falls back to the closest when none pass", function()
		local g = graph()
		local position = Vector3.new(18, 0, 3) -- 2 is closest, then 1 and 4
		local function notTwo(n: BotNav.Node): boolean
			return n.id ~= "2" -- a wall between the bot and 2
		end
		expect((BotNav.nearest(g, position, notTwo) :: BotNav.Node).id).toBe("4")
		local function none(_n: BotNav.Node): boolean
			return false
		end
		expect((BotNav.nearest(g, position, none) :: BotNav.Node).id).toBe("2")
	end)

	it("checks only the few closest nodes", function()
		local g = graph()
		local asked = 0
		local function count(_n: BotNav.Node): boolean
			asked += 1
			return false
		end
		BotNav.nearest(g, Vector3.new(18, 0, 3), count)
		expect(asked).toBe(BotNav.NEAREST_CHECKS)
	end)
end)

describe("BotNav.route", function()
	it("returns the shortest chain of nodes, both ends included", function()
		local g = graph()
		local route = BotNav.route(g, g.byId["1"], g.byId["5"]) :: { BotNav.Node }
		expect(#route).toBe(4)
		expect(route[1].id).toBe("1")
		expect(route[4].id).toBe("5")
		expect(route[3].id).toBe("4")
	end)

	it("returns the start alone for a route to itself, and nil when there is no way", function()
		local g = graph()
		expect(#(BotNav.route(g, g.byId["3"], g.byId["3"]) :: { BotNav.Node })).toBe(1)
		expect(BotNav.route(g, g.byId["1"], g.byId["6"])).toBeNil()
	end)
end)

describe("BotNav.cover", function()
	it("picks the nearest node the threat can't see, within the hops allowed", function()
		local g = graph()
		local hidden: { [string]: boolean } = { ["5"] = true, ["3"] = true }
		local function seen(n: BotNav.Node): boolean
			return not hidden[n.id]
		end
		local from = g.byId["4"]
		expect((BotNav.cover(g, from, seen, 2) :: BotNav.Node).id).toBe("3") -- 3 and 5 are both 1 hop; 3 comes first
		hidden["3"] = nil
		expect((BotNav.cover(g, from, seen, 2) :: BotNav.Node).id).toBe("5")
	end)

	it("returns nil when every node in reach is seen", function()
		local g = graph()
		expect(BotNav.cover(g, g.byId["1"], function()
			return true
		end, 3)).toBeNil()
	end)
end)

describe("BotNav.wander", function()
	it("picks a node a few hops away, never the start, the same for the same seed", function()
		local g = graph()
		for seed = 1, 30 do
			local goal = BotNav.wander(g, g.byId["1"], Random.new(seed)) :: BotNav.Node
			expect(goal.id).never.toBe("1")
			expect(goal.id).never.toBe("6")
		end
		local a = BotNav.wander(g, g.byId["1"], Random.new(5)) :: BotNav.Node
		local b = BotNav.wander(g, g.byId["1"], Random.new(5)) :: BotNav.Node
		expect(a.id).toBe(b.id)
	end)
end)

-- #168: a bot keeps a margin inside the storm circle (StormMargin, a quarter of the circle once it is smaller).
describe("BotNav.insideStorm", function()
	local MARGIN = BotConfig.Move.StormMargin
	local CENTRE = Vector3.new(10, 0, 10)

	it("counts everywhere as inside when there is no storm", function()
		expect(BotNav.insideStorm(Vector3.new(1000, 0, 1000), nil, nil)).toBe(true)
		expect(BotNav.insideStorm(Vector3.new(1000, 0, 1000), CENTRE, nil)).toBe(true)
		expect(BotNav.insideStorm(Vector3.new(1000, 0, 1000), nil, 50)).toBe(true)
	end)

	it("keeps StormMargin studs inside a big circle", function()
		local radius = 100
		expect(BotNav.insideStorm(CENTRE + Vector3.new(radius - MARGIN, 0, 0), CENTRE, radius)).toBe(true)
		expect(BotNav.insideStorm(CENTRE + Vector3.new(radius - MARGIN + 0.1, 0, 0), CENTRE, radius)).toBe(false)
		expect(BotNav.insideStorm(CENTRE + Vector3.new(0, 0, -(radius - MARGIN + 0.1)), CENTRE, radius)).toBe(false)
	end)

	it("keeps a quarter of a small circle as the margin, so the last circle still has room in it", function()
		local radius = 10 -- the last circle: 8 studs of margin would leave only 2
		expect(BotNav.insideStorm(CENTRE + Vector3.new(radius * 0.75, 0, 0), CENTRE, radius)).toBe(true)
		expect(BotNav.insideStorm(CENTRE + Vector3.new(radius * 0.75 + 0.1, 0, 0), CENTRE, radius)).toBe(false)
	end)

	it("measures on the floor plane, so height never puts a bot outside", function()
		expect(BotNav.insideStorm(CENTRE + Vector3.new(0, 500, 0), CENTRE, 20)).toBe(true)
		expect(BotNav.insideStorm(CENTRE + Vector3.new(5, -40, 0), CENTRE + Vector3.new(0, 30, 0), 20)).toBe(true)
	end)
end)
