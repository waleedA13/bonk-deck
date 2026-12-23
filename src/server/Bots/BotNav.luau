--!strict
-- Routes for bots over the map's BotNode graph (#6, `BotNode` tag: `NodeId` and `Links`, a comma list of NodeIds
-- with a clear corridor between them), pure. Bots walk node to node, so they stay on lines the map checked and
-- never need PathfindingService. Spec: tests/unit/server/Bots/BotNav.spec.luau
local BotConfig = require(script.Parent.BotConfig)

export type Node = { id: string, position: Vector3, links: { Node } }
export type Graph = { nodes: { Node }, byId: { [string]: Node } }
export type NodeData = { id: string, position: Vector3, links: string }

local WANDER_MIN_HOPS = 2
local WANDER_MAX_HOPS = 5

local BotNav = {}

local function link(a: Node, b: Node)
	if a ~= b and not table.find(a.links, b) then
		table.insert(a.links, b)
	end
end

-- Builds the graph. Links go both ways even if the map lists one side only; links to unknown ids are dropped.
function BotNav.build(data: { NodeData }): Graph
	local graph: Graph = { nodes = {}, byId = {} }
	for _, d in data do
		local node: Node = { id = d.id, position = d.position, links = {} }
		graph.byId[d.id] = node
		table.insert(graph.nodes, node)
	end
	for _, d in data do
		local node = graph.byId[d.id]
		for _, raw in string.split(d.links, ",") do
			local other = graph.byId[string.gsub(raw, "%s", "")]
			if other then
				link(node, other)
				link(other, node)
			end
		end
	end
	return graph
end

-- The nearest node with links. `reachable` (optional) is asked about the `NEAREST_CHECKS` closest ones, nearest
-- first, and the first it accepts wins (a node behind a wall is close but can't be walked to); if it accepts none,
-- the closest one is returned anyway.
BotNav.NEAREST_CHECKS = 3

function BotNav.nearest(graph: Graph, position: Vector3, reachable: ((Node) -> boolean)?): Node?
	local closest: { Node } = {} -- the few nearest, sorted
	local distances: { number } = {}
	local keep = if reachable then BotNav.NEAREST_CHECKS else 1
	for _, node in graph.nodes do
		if #node.links > 0 then
			local d = (node.position - position).Magnitude
			local at = #closest + 1
			while at > 1 and distances[at - 1] > d do
				at -= 1
			end
			if at <= keep then
				table.insert(closest, at, node)
				table.insert(distances, at, d)
				closest[keep + 1], distances[keep + 1] = nil, nil
			end
		end
	end
	if reachable then
		for _, node in closest do
			if reachable(node) then
				return node
			end
		end
	end
	return closest[1]
end

-- The shortest chain of nodes from `from` to `to` (Dijkstra; the graph is about 45 nodes), or nil.
function BotNav.route(_graph: Graph, from: Node, to: Node): { Node }?
	local distance: { [Node]: number } = { [from] = 0 }
	local previous: { [Node]: Node } = {}
	local open: { Node } = { from }
	local closed: { [Node]: boolean } = {}
	while #open > 0 do
		local bestIndex = 1
		for i = 2, #open do
			if distance[open[i]] < distance[open[bestIndex]] then
				bestIndex = i
			end
		end
		local node = table.remove(open, bestIndex) :: Node
		if node == to then
			local route = { node }
			while previous[route[1]] do
				table.insert(route, 1, previous[route[1]])
			end
			return route
		end
		closed[node] = true
		for _, next in node.links do
			if not closed[next] then
				local d = distance[node] + (next.position - node.position).Magnitude
				if distance[next] == nil then
					table.insert(open, next)
				end
				if distance[next] == nil or d < distance[next] then
					distance[next] = d
					previous[next] = node
				end
			end
		end
	end
	return nil
end

-- Nodes by hops from `from` (breadth first, link order), up to `maxHops`, `from` first.
local function byHops(from: Node, maxHops: number): { { node: Node, hops: number } }
	local out = { { node = from, hops = 0 } }
	local seen: { [Node]: boolean } = { [from] = true }
	local i = 1
	while i <= #out do
		local entry = out[i]
		if entry.hops < maxHops then
			for _, next in entry.node.links do
				if not seen[next] then
					seen[next] = true
					table.insert(out, { node = next, hops = entry.hops + 1 })
				end
			end
		end
		i += 1
	end
	return out
end

-- The nearest node (fewest hops) within `maxHops` that `seen` says the threat can't see, or nil.
function BotNav.cover(_graph: Graph, from: Node, seen: (Node) -> boolean, maxHops: number): Node?
	for _, entry in byHops(from, maxHops) do
		if entry.hops > 0 and not seen(entry.node) then
			return entry.node
		end
	end
	return nil
end

-- A node a few hops from `from` to walk to when the bot has nothing to fight.
function BotNav.wander(_graph: Graph, from: Node, rng: Random): Node?
	local far: { Node } = {}
	local near: { Node } = {}
	for _, entry in byHops(from, WANDER_MAX_HOPS) do
		if entry.hops >= WANDER_MIN_HOPS then
			table.insert(far, entry.node)
		elseif entry.hops > 0 then
			table.insert(near, entry.node)
		end
	end
	local pool = if #far > 0 then far else near
	return if #pool > 0 then pool[rng:NextInteger(1, #pool)] else nil
end

-- Is `position` safely inside the storm circle (#168)? Measured on the floor plane, StormMargin studs in, or a quarter
-- of the circle once that is smaller (a fixed margin would leave the last circle no room). With no storm, anywhere is.
function BotNav.insideStorm(position: Vector3, centre: Vector3?, radius: number?): boolean
	if centre == nil or radius == nil then
		return true
	end
	local margin = math.min(BotConfig.Move.StormMargin, radius * 0.25)
	return (Vector3.new(position.X, 0, position.Z) - Vector3.new(centre.X, 0, centre.Z)).Magnitude <= radius - margin
end

return table.freeze(BotNav)
