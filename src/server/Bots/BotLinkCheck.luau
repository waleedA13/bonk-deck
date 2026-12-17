--!strict
-- The BotNode link check (#6, #84): every link in a map's bot graph must be a corridor a bot can walk. Bots walk
-- straight from node to node (BotNav), so a collidable part on a link's line stops them dead. Run it on a map that
-- sits in Workspace (the casts need the real parts): in Studio through the MCP or the command bar, after any change
-- to a map's shell, cover, hooks or nodes. It returns a list of problems, empty when the map is fine.
--
-- It checks against every part in the map with CanCollide on, wherever it lives (01_Shell, 02_Cover, 03_Hooks,
-- even 04_Dressing if a dressing part wrongly collides), because a bot bumps into all of them. The old check only
-- cast against 01_Shell and 02_Cover, which is how the food launcher stand-ins in 03_Hooks slipped through (#84).
local BotLinkCheck = {}

-- Half the corridor's width: links need a clear 2.4-stud corridor (the Cafeteria Clash graybox rule), cast at the
-- nodes' own height (knee height, 2.5 above the floor), so floors, spawn pads and rugs don't count.
BotLinkCheck.CorridorRadius = 1.2
-- The longest link allowed (the graybox rule): longer ones cross too much open floor for one straight walk.
BotLinkCheck.MaxLinkLength = 30

type Node = { id: number, part: BasePart, links: { number } }

local function pairName(a: number, b: number): string
	return if a < b then `{a}-{b}` else `{b}-{a}`
end

-- The map's nodes by NodeId, and any problems with the nodes themselves.
local function readNodes(map: Instance, problems: { string }): ({ [number]: Node }, { number })
	local nodes: { [number]: Node } = {}
	local ids: { number } = {}
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d:HasTag("BotNode") then
			local id = d:GetAttribute("NodeId")
			if typeof(id) ~= "number" then
				table.insert(problems, `{d:GetFullName()} has no number NodeId`)
			elseif nodes[id] then
				table.insert(
					problems,
					`NodeId {id} is used twice ({nodes[id].part:GetFullName()} and {d:GetFullName()})`
				)
			else
				local links: { number } = {}
				local raw = d:GetAttribute("Links")
				if typeof(raw) == "string" then
					for _, token in string.split(raw, ",") do
						local trimmed = string.match(token, "^%s*(.-)%s*$") or ""
						if trimmed ~= "" then
							local linked = tonumber(trimmed)
							if linked then
								table.insert(links, linked)
							else
								table.insert(problems, `node {id} has a bad Links entry "{trimmed}"`)
							end
						end
					end
				end
				nodes[id] = { id = id, part = d, links = links }
				table.insert(ids, id)
			end
		end
	end
	table.sort(ids)
	return nodes, ids
end

local function lists(node: Node, id: number): boolean
	return table.find(node.links, id) ~= nil
end

-- The first collidable map part in the corridor from `a` to `b`, cast both ways so a part touching either end
-- (which a cast can't see from inside) is still found.
local function blocker(a: Vector3, b: Vector3, params: RaycastParams): BasePart?
	local hit = workspace:Spherecast(a, BotLinkCheck.CorridorRadius, b - a, params)
		or workspace:Spherecast(b, BotLinkCheck.CorridorRadius, a - b, params)
	return if hit then hit.Instance else nil
end

-- Every problem with `map`'s bot links, or an empty list. `map` must be in Workspace.
function BotLinkCheck.run(map: Instance): { string }
	assert(map:IsDescendantOf(workspace), "BotLinkCheck.run: put the map in Workspace first (the check casts)")
	local problems: { string } = {}

	-- A part that collides but can't be queried blocks bots (and players) while every cast, this check's and the
	-- server's shot casts, passes straight through it.
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and not d.CanQuery then
			table.insert(problems, `{d:GetFullName()} has CanCollide on but CanQuery off, so casts can't see it`)
		end
	end

	local nodes, ids = readNodes(map, problems)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true

	local checked: { [string]: boolean } = {}
	local edges: { [number]: { number } } = {}
	for _, id in ids do
		edges[id] = edges[id] or {}
	end
	for _, id in ids do
		local node = nodes[id]
		for _, otherId in node.links do
			local name = pairName(id, otherId)
			if not checked[name] then
				checked[name] = true
				local other = nodes[otherId]
				if not other then
					table.insert(problems, `link {name}: NodeId {otherId} doesn't exist`)
				else
					table.insert(edges[id], otherId)
					table.insert(edges[otherId], id)
					if not lists(other, id) then
						table.insert(
							problems,
							`link {name} is one way: {id} lists {otherId}, {otherId} doesn't list {id}`
						)
					end
					local a, b = node.part.Position, other.part.Position
					local length = (b - a).Magnitude
					if length > BotLinkCheck.MaxLinkLength then
						table.insert(
							problems,
							string.format(
								"link %s is too long: %.1f studs, over %d",
								name,
								length,
								BotLinkCheck.MaxLinkLength
							)
						)
					end
					local hit = blocker(a, b, params)
					if hit then
						table.insert(problems, `link {name} is blocked by {hit:GetFullName()}`)
					end
				end
			end
		end
	end

	-- One connected graph: a bot anywhere can route to anywhere.
	if #ids > 0 then
		local seen: { [number]: boolean } = { [ids[1]] = true }
		local queue = { ids[1] }
		local head = 1
		while queue[head] do
			for _, next in edges[queue[head]] do
				if not seen[next] then
					seen[next] = true
					table.insert(queue, next)
				end
			end
			head += 1
		end
		local lost: { string } = {}
		for _, id in ids do
			if not seen[id] then
				table.insert(lost, tostring(id))
			end
		end
		if #lost > 0 then
			table.insert(problems, `node {ids[1]} can't reach nodes {table.concat(lost, ", ")}`)
		end
	end

	return problems
end

return BotLinkCheck
