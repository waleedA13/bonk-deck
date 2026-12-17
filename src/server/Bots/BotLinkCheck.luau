--!strict
-- The BotNode link check (#6, #84): every link in a map's bot graph must be a corridor a bot can walk. Bots walk
-- straight from node to node (BotNav), so a collidable part on a link's line stops them dead. Run it on a map that
-- sits in Workspace (the queries need the real parts): in Studio through the MCP or the command bar, after any
-- change to a map's shell, cover, hooks or nodes. It returns a list of problems, empty when the map is fine.
--
-- It checks against every part in the map with CanCollide on, wherever it lives (01_Shell, 02_Cover, 03_Hooks,
-- even 04_Dressing if a dressing part wrongly collides), because a bot bumps into all of them. The old check only
-- cast against 01_Shell and 02_Cover, which is how the food launcher stand-ins in 03_Hooks slipped through (#84).
-- Not checked: Terrain (maps here are parts only), and anything outside the corridor's height band (1.3 to 3.7
-- studs over the floor), such as a curb below it or a beam at head height; every node is on flat floor today.
local BotLinkCheck = {}

-- Half the corridor's width: links need a clear 2.4-stud corridor (the Cafeteria Clash graybox rule), taken at the
-- nodes' own height (knee height, 2.5 above the floor), so floors, spawn pads and rugs don't count.
BotLinkCheck.CorridorRadius = 1.2
-- The longest link allowed (the graybox rule): longer ones cross too much open floor for one straight walk.
BotLinkCheck.MaxLinkLength = 30

-- Ids are read exactly as BotService and BotNav read them: the NodeId as text, and each Links entry as text with
-- its spaces removed, matched exactly. So "02" never finds node 2 here, as it never does at runtime.
type Node = { id: string, part: BasePart, links: { string } }

-- Number ids first, in number order, then any text ids in text order (a strict order, so sorting can't fail).
local function before(a: string, b: string): boolean
	local na, nb = tonumber(a), tonumber(b)
	if na and nb then
		if na ~= nb then
			return na < nb
		end
		return a < b
	elseif na or nb then
		return na ~= nil
	end
	return a < b
end

local function pairName(a: string, b: string): string
	return if before(b, a) then `{b}-{a}` else `{a}-{b}`
end

-- The map's nodes by id (in order), and any problems with the nodes themselves.
local function readNodes(map: Instance, problems: { string }): ({ [string]: Node }, { string })
	local nodes: { [string]: Node } = {}
	local ids: { string } = {}
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d:HasTag("BotNode") then
			local raw = d:GetAttribute("NodeId")
			if raw == nil then
				table.insert(problems, `{d:GetFullName()} has no NodeId`)
			else
				local id = tostring(raw)
				local existing = nodes[id]
				if existing then
					table.insert(
						problems,
						`NodeId {id} is used twice ({existing.part:GetFullName()} and {d:GetFullName()})`
					)
				else
					local links: { string } = {}
					local text = d:GetAttribute("Links")
					if typeof(text) == "string" then
						for _, entry in string.split(text, ",") do
							local linked = string.gsub(entry, "%s", "")
							if linked ~= "" then
								table.insert(links, linked)
							end
						end
					end
					nodes[id] = { id = id, part = d, links = links }
					table.insert(ids, id)
				end
			end
		end
	end
	table.sort(ids, before)
	return nodes, ids
end

local function probe(shape: Enum.PartType, cframe: CFrame, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = "BotLinkCheckProbe"
	p.Shape = shape
	p.CFrame = cframe
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	return p
end

-- The collidable map parts in the corridor from `a` to `b`: a capsule of CorridorRadius around the segment, built
-- from a cylinder along it and a ball at each end. Overlap queries, not casts: a cast can't see a part it starts
-- inside, so a counter running alongside the whole link 1 stud off the line slipped through casts (review, #84).
-- The probes go in Workspace for the query (a query part must share the WorldRoot with what it queries); they
-- don't collide and the filter only includes the map, and they are destroyed even if a query errors.
local function blockers(a: Vector3, b: Vector3, params: OverlapParams): { BasePart }
	local found: { [BasePart]: boolean } = {}
	local list: { BasePart } = {}
	local diameter = BotLinkCheck.CorridorRadius * 2
	local probes = {
		probe(Enum.PartType.Ball, CFrame.new(a), Vector3.one * diameter),
		probe(Enum.PartType.Ball, CFrame.new(b), Vector3.one * diameter),
	}
	local along = b - a
	if along.Magnitude > 1e-3 then
		-- A cylinder's axis is its X: build a frame whose X runs from a to b.
		local x = along.Unit
		local up = if math.abs(x.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
		local z = x:Cross(up).Unit
		local y = z:Cross(x).Unit
		local frame = CFrame.fromMatrix((a + b) / 2, x, y, z)
		table.insert(probes, probe(Enum.PartType.Cylinder, frame, Vector3.new(along.Magnitude, diameter, diameter)))
	end
	local ok, err = pcall(function()
		for _, p in probes do
			p.Parent = workspace
			for _, hit in workspace:GetPartsInPart(p, params) do
				if not found[hit] then
					found[hit] = true
					table.insert(list, hit)
				end
			end
		end
	end)
	for _, p in probes do
		p:Destroy()
	end
	if not ok then
		error(err, 0)
	end
	table.sort(list, function(l: BasePart, r: BasePart): boolean
		return l:GetFullName() < r:GetFullName()
	end)
	return list
end

-- Every problem with `map`'s bot links, or an empty list. `map` must be in Workspace.
function BotLinkCheck.run(map: Instance): { string }
	assert(map:IsDescendantOf(workspace), "BotLinkCheck.run: put the map in Workspace first (the check queries it)")
	local problems: { string } = {}
	local nodes, ids = readNodes(map, problems)
	if #ids == 0 then
		table.insert(problems, `{map:GetFullName()} has no BotNodes`)
		return problems
	end

	-- A node that collides is in the way itself; report it once here rather than on every link it touches.
	for _, id in ids do
		if nodes[id].part.CanCollide then
			table.insert(problems, `{nodes[id].part:GetFullName()} is a BotNode with CanCollide on`)
		end
	end

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true

	local checked: { [string]: boolean } = {}
	local edges: { [string]: { string } } = {}
	for _, id in ids do
		edges[id] = {}
	end
	for _, id in ids do
		local node = nodes[id]
		for _, otherId in node.links do
			local name = pairName(id, otherId)
			if otherId == id then
				table.insert(problems, `node {id} links to itself`)
			elseif not checked[name] then
				checked[name] = true
				local other = nodes[otherId]
				if not other then
					table.insert(problems, `link {name}: NodeId {otherId} doesn't exist`)
				else
					table.insert(edges[id], otherId)
					table.insert(edges[otherId], id)
					if not table.find(other.links, id) then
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
					for _, hit in blockers(a, b, params) do
						if not hit:HasTag("BotNode") then
							table.insert(problems, `link {name} is blocked by {hit:GetFullName()}`)
						end
					end
				end
			end
		end
	end

	-- One connected graph: a bot anywhere can route to anywhere.
	local seen: { [string]: boolean } = { [ids[1]] = true }
	local queue = { ids[1] }
	local head = 1
	while queue[head] do
		for _, neighbour in edges[queue[head]] do
			if not seen[neighbour] then
				seen[neighbour] = true
				table.insert(queue, neighbour)
			end
		end
		head += 1
	end
	local lost: { string } = {}
	for _, id in ids do
		if not seen[id] then
			table.insert(lost, id)
		end
	end
	if #lost > 0 then
		table.insert(problems, `node {ids[1]} can't reach nodes {table.concat(lost, ", ")}`)
	end

	return problems
end

return BotLinkCheck
