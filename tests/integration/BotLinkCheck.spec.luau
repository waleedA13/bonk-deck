--!strict
-- BotLinkCheck (#6, #84): every BotNode link in a map must be a clear corridor a bot can walk. Builds small maps
-- in Workspace, because the check queries the real parts.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotLinkCheck = require(ServerScriptService.Server.Bots.BotLinkCheck)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local built: { Instance } = {}

afterEach(function()
	for _, instance in built do
		instance:Destroy()
	end
	table.clear(built)
end)

local function part(parent: Instance, name: string, position: Vector3, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Position = position
	p.Size = size
	p.Parent = parent
	return p
end

local function node(parent: Instance, id: number | string, x: number, z: number, links: string): Part
	local p = part(parent, `BotNode_{id}`, Vector3.new(x, 2.5, z), Vector3.one)
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p:SetAttribute("NodeId", id)
	p:SetAttribute("Links", links)
	CollectionService:AddTag(p, "BotNode")
	return p
end

-- A map far from the origin (so specs never meet each other's parts): a floor and three nodes in a row,
-- 1 - 2 - 3, 10 studs apart, plus the folders a real map has.
type Built = { map: Model, shell: Folder, hooks: Folder, dressing: Folder, nodes: { [number]: Part } }

local function corridorMap(): Built
	local map = Instance.new("Model")
	map.Name = "LinkCheckSpecMap"
	local shell = Instance.new("Folder")
	shell.Name = "01_Shell"
	shell.Parent = map
	local hooks = Instance.new("Folder")
	hooks.Name = "03_Hooks"
	hooks.Parent = map
	local dressing = Instance.new("Folder")
	dressing.Name = "04_Dressing"
	dressing.Parent = map
	part(shell, "Floor", Vector3.new(5000, -0.5, 0), Vector3.new(60, 1, 20))
	local nodes = {
		[1] = node(hooks, 1, 4990, 0, "2"),
		[2] = node(hooks, 2, 5000, 0, "1,3"),
		[3] = node(hooks, 3, 5010, 0, "2"),
	}
	map.Parent = workspace
	table.insert(built, map)
	return { map = map, shell = shell, hooks = hooks, dressing = dressing, nodes = nodes }
end

local function mentions(problems: { string }, ...: string): boolean
	local needles = { ... }
	for _, problem in problems do
		local all = true
		for _, needle in needles do
			if not string.find(problem, needle, 1, true) then
				all = false
				break
			end
		end
		if all then
			return true
		end
	end
	return false
end

describe("BotLinkCheck.run", function()
	it("passes a map whose links are clear, symmetric, short and connected", function()
		local m = corridorMap()
		expect(BotLinkCheck.run(m.map)).toEqual({})
	end)

	it("reports a link blocked by a 03_Hooks part with CanCollide on (the launcher stand-ins, #84)", function()
		local m = corridorMap()
		part(m.hooks, "FoodLauncher_E", Vector3.new(5005, 1.5, 0.5), Vector3.new(2, 3, 2))
		local problems = BotLinkCheck.run(m.map)
		expect(#problems).toBe(1)
		expect(mentions(problems, "2-3", "FoodLauncher_E")).toBe(true)
	end)

	it("reports a part that only grazes the 2.4-stud corridor", function()
		local m = corridorMap()
		-- Its near face is 1 stud from the link's line, inside the corridor's 1.2-stud half width.
		part(m.hooks, "Graze", Vector3.new(5005, 2.5, 2), Vector3.new(2, 2, 2))
		expect(mentions(BotLinkCheck.run(m.map), "2-3", "Graze")).toBe(true)
	end)

	it("reports a wall alongside the whole link, closer than the corridor's half width", function()
		-- A cast starting inside a part can't see it, so a counter running past both nodes 1 stud off the line
		-- slipped through sweeps cast both ways (found in review).
		local m = corridorMap()
		part(m.hooks, "Counter", Vector3.new(5005, 2.5, 2), Vector3.new(40, 5, 2))
		expect(mentions(BotLinkCheck.run(m.map), "2-3", "Counter")).toBe(true)
	end)

	it("reports a part touching a node's end of the corridor, beyond the line", function()
		local m = corridorMap()
		-- Just past node 3 (x = 5010), within 1.2 studs of it, and off every other link.
		part(m.hooks, "Bin", Vector3.new(5011.6, 2.5, 0), Vector3.new(1, 1, 1))
		expect(mentions(BotLinkCheck.run(m.map), "2-3", "Bin")).toBe(true)
	end)

	it("passes a part just outside the corridor's half width", function()
		local m = corridorMap()
		-- Near face 1.3 studs from the line: outside the 1.2-stud half width.
		part(m.hooks, "Clear", Vector3.new(5005, 2.5, 2.3), Vector3.new(2, 2, 2))
		expect(BotLinkCheck.run(m.map)).toEqual({})
	end)

	it("doesn't count parts with CanCollide off (dressing, trigger zones)", function()
		local m = corridorMap()
		local poster = part(m.dressing, "Poster", Vector3.new(4995, 2.5, 0), Vector3.new(2, 3, 2))
		poster.CanCollide = false
		local zone = part(m.hooks, "Zone", Vector3.new(5005, 2.5, 0), Vector3.new(2, 3, 2))
		zone.CanCollide = false
		expect(BotLinkCheck.run(m.map)).toEqual({})
	end)

	it("doesn't count a part from outside the map", function()
		local m = corridorMap()
		local stray = part(workspace, "StrayWall", Vector3.new(5005, 2.5, 0), Vector3.new(2, 3, 2))
		table.insert(built, stray)
		expect(BotLinkCheck.run(m.map)).toEqual({})
	end)

	it("reports a one-way link", function()
		local m = corridorMap()
		m.nodes[3]:SetAttribute("Links", "")
		expect(mentions(BotLinkCheck.run(m.map), "2-3", "one way")).toBe(true)
	end)

	it("reports a link to a node that doesn't exist", function()
		local m = corridorMap()
		m.nodes[1]:SetAttribute("Links", "2,99")
		expect(mentions(BotLinkCheck.run(m.map), "1-99")).toBe(true)
	end)

	it("reports a link longer than MaxLinkLength", function()
		local m = corridorMap()
		local far = BotLinkCheck.MaxLinkLength + 5
		node(m.hooks, 4, 5010, far, "3")
		m.nodes[3]:SetAttribute("Links", "2,4")
		part(m.shell, "FloorNorth", Vector3.new(5010, -0.5, far / 2), Vector3.new(6, 1, far + 4))
		expect(mentions(BotLinkCheck.run(m.map), "3-4", "long")).toBe(true)
	end)

	it("reports nodes the rest of the graph can't reach", function()
		local m = corridorMap()
		node(m.hooks, 4, 4990, 8, "5")
		node(m.hooks, 5, 5000, 8, "4")
		local problems = BotLinkCheck.run(m.map)
		expect(mentions(problems, "can't reach", "4")).toBe(true)
	end)

	it("reads ids the way the bots do: a Links entry has to match a NodeId exactly", function()
		-- BotNav looks links up by the exact text (spaces removed), so "02" never finds node 2 at runtime.
		local m = corridorMap()
		m.nodes[1]:SetAttribute("Links", " 2 ,02")
		expect(BotLinkCheck.run(m.map)).toEqual({ "link 1-02: NodeId 02 doesn't exist" })
	end)

	it("accepts a string NodeId, as the bots do", function()
		local m = corridorMap()
		m.nodes[3]:SetAttribute("NodeId", "3")
		expect(BotLinkCheck.run(m.map)).toEqual({})
	end)

	it("sorts a mix of number and text ids without failing", function()
		local m = corridorMap()
		node(m.hooks, "5a", 4990, 6, "10,9")
		node(m.hooks, 10, 5000, 6, "5a")
		node(m.hooks, 9, 5010, 6, "5a")
		local ok, problems = pcall(BotLinkCheck.run, m.map)
		expect(ok).toBe(true)
		expect(mentions(problems :: { string }, "can't reach")).toBe(true)
	end)

	it("reports a node that collides, which bots would bump into", function()
		local m = corridorMap()
		m.nodes[2].CanCollide = true
		expect(BotLinkCheck.run(m.map)).toEqual({ `{m.nodes[2]:GetFullName()} is a BotNode with CanCollide on` })
	end)

	it("reports a node that links to itself", function()
		local m = corridorMap()
		m.nodes[2]:SetAttribute("Links", "1,2,3")
		expect(mentions(BotLinkCheck.run(m.map), "node 2", "itself")).toBe(true)
	end)

	it("reports a map with no BotNodes", function()
		local map = Instance.new("Model")
		map.Name = "EmptySpecMap"
		map.Parent = workspace
		table.insert(built, map)
		expect(mentions(BotLinkCheck.run(map), "no BotNodes")).toBe(true)
	end)

	it("reports two nodes with the same NodeId", function()
		local m = corridorMap()
		node(m.hooks, 2, 5020, 0, "")
		expect(mentions(BotLinkCheck.run(m.map), "NodeId 2", "twice")).toBe(true)
	end)
end)
