--!strict
-- Microwave Kitchen (I-100): the layout rules of plan/gate.py that need real geometry, with raycasts and overlap queries,
-- and the tags and parts the game reads. Run it in Studio (Edit) after any change to the shell, cover or hooks. It checks a
-- copy in Workspace against its own parts only, removes the copy and returns one line per rule. The Model never moves. If a
-- run is cut off, the copy (`_KitchenCheck`) stays in Workspace: the next run removes it, or delete it by hand.
-- MASKS = true also returns the walkable grids (0.5 studs, bodies of 0 and 1.2) for plan/studio_masks.py, which runs the
-- minimum cuts on them.

local MASKS = false
local PROBE, COPY = "_KitchenProbe", "_KitchenCheck"
local EYE, EYE_LOW = 4.7, 8.2
local X, Z = 65, 50
local CAVITY = { x0 = -6.5, x1 = 24.5, z0 = -10.5, z1 = 23.5, top = 22 }
local FRIDGE = { x0 = -74, x1 = -65, z0 = 0, z1 = 18, top = 24 }
local MOUTHS = { { name = "north", z = CAVITY.z0, out = -1 }, { name = "south", z = CAVITY.z1, out = 1 } }

local HOOKS = { Spawn = true, StormCenter = true, BotNode = true, KillFloor = true, Interactive = true }

local NAME = "MicrowaveKitchen"
local storage = game:GetService("ServerStorage")
local models: { Model } = {}
for _, d in storage:GetDescendants() do
	if d.Name == NAME and d:IsA("Model") then
		table.insert(models, d)
	end
end
if #models ~= 1 then
	local stray = workspace:FindFirstChild(NAME) ~= nil
	error(
		`{#models} Models named {NAME} in ServerStorage, want 1. Nothing was checked.{if stray
			then " One is in Workspace: move it back to ServerStorage first."
			else ""}`,
		0
	)
end
local original = models[1]
local out: { string } = {}

local function say(name: string, limit: string, ok: boolean, got: string)
	table.insert(out, `{if ok then "PASS" else "FAIL"} | {name} | {limit} | {got}`)
end
local function info(name: string, got: string)
	table.insert(out, `INFO | {name} | {got}`)
end
local function f1(n: number): string
	return string.format("%.1f", n)
end
local function need(root: Instance, name: string): Instance
	local child = root:FindFirstChild(name, true)
	return child or error(`{name} is missing in {root.Name}`, 0)
end

local function cleanUp()
	for _, root in { workspace, workspace.CurrentCamera } :: { Instance } do
		for _, c in root:GetChildren() do
			if c.Name == PROBE or c.Name == COPY then
				c:Destroy()
			end
		end
	end
end

local function run(map: Model): string?
	local rays = RaycastParams.new()
	rays.FilterType = Enum.RaycastFilterType.Include
	rays.FilterDescendantsInstances = { map }
	local near = OverlapParams.new()
	near.FilterType = Enum.RaycastFilterType.Include
	local hooks = need(map, "03_Hooks")
	local cover, full, low, solid = {} :: { BasePart }, {} :: { BasePart }, {} :: { BasePart }, {} :: { BasePart }
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") then
			local kind = d:GetAttribute("CoverType")
			if kind ~= nil then
				table.insert(cover, d)
				table.insert(if kind == "Full" then full else low, d)
			end
			if d.CanCollide then
				table.insert(solid, d)
			end
		end
	end
	near.FilterDescendantsInstances = cover :: { any }
	local toaster = need(hooks, "Toaster") :: BasePart
	local plate = need(hooks, "SpinningPlate") :: BasePart
	local fridge = need(hooks, "FridgeDoor") :: BasePart
	local function open(a: Vector3, b: Vector3): boolean
		return workspace:Raycast(a, b - a, rays) == nil
	end
	local function top(p: BasePart): number
		local cf, s = p.CFrame, p.Size / 2
		return p.Position.Y
			+ math.abs(cf.RightVector.Y) * s.X
			+ math.abs(cf.UpVector.Y) * s.Y
			+ math.abs(cf.LookVector.Y) * s.Z
	end
	-- a probe body: an upright cylinder tested against the real shapes of the cover pieces
	local probe = Instance.new("Part")
	probe.Name = PROBE
	probe.Shape = Enum.PartType.Cylinder
	probe.Anchored, probe.CanCollide, probe.CanQuery, probe.CanTouch = true, false, false, false
	probe.Parent = workspace.CurrentCamera
	local function blocked(x: number, z: number, radius: number): boolean
		probe.Size = Vector3.new(1, math.max(2 * radius, 0.05), math.max(2 * radius, 0.05))
		probe.CFrame = CFrame.new(x, 1.2, z) * CFrame.Angles(0, 0, math.pi / 2)
		return #workspace:GetPartsInPart(probe, near) > 0
	end
	local count = 0
	local function breathe(n: number)
		count += n
		if count > 40000 then
			count = 0
			task.wait()
		end
	end

	-- 1 contract
	local tags = {}
	for name in HOOKS do
		tags[name] = 0
	end
	local pads, storms, nodes = {} :: { BasePart }, {} :: { BasePart }, {} :: { [number]: BasePart }
	local kinds, loose, primaries, padIds, ids, killTop = {}, {}, 0, 0, 0, math.huge
	for _, d in map:GetDescendants() do
		for _, tag in d:GetTags() do
			if HOOKS[tag] then
				tags[tag] += 1
				if not d:IsA("BasePart") then -- the game skips those
					table.insert(loose, `{d.Name} ({tag} on a {d.ClassName})`)
				end
			end
		end
		if d:IsA("BasePart") then
			local spawnIndex, nodeId = d:GetAttribute("SpawnIndex"), d:GetAttribute("NodeId")
			if d:HasTag("Spawn") and typeof(spawnIndex) == "number" then
				padIds += if pads[spawnIndex] then 0 else 1
				pads[spawnIndex] = d
			elseif d:HasTag("StormCenter") then
				table.insert(storms, d)
				primaries += if d:GetAttribute("Primary") == true then 1 else 0
			elseif d:HasTag("BotNode") and typeof(nodeId) == "number" then
				ids += if nodes[nodeId] then 0 else 1
				nodes[nodeId] = d
			elseif d:HasTag("Interactive") then
				table.insert(kinds, tostring(d:GetAttribute("Kind")))
			elseif d:HasTag("KillFloor") then
				killTop = top(d)
			end
			local path = d:GetFullName()
			local dressing = string.find(path, "04_Dressing", 1, true) ~= nil
			if not d.Anchored or (dressing and (d.CanCollide or d.CanQuery or d.CanTouch)) then
				table.insert(loose, d.Name)
			end
			-- a body has to stop at the shell, the cover, the toaster and the plate; everything else that is solid is cover
			local shell = string.find(path, "01_Shell", 1, true) ~= nil
			local piece = shell or string.find(path, "02_Cover", 1, true) ~= nil or d == toaster or d == plate
			local kind = d:GetAttribute("CoverType")
			if piece and not d.CanCollide then
				table.insert(loose, `{d.Name} (not solid)`)
			elseif
				d.CanCollide
				and not (shell or d == plate or d:HasTag("Spawn"))
				and kind ~= "Full"
				and kind ~= "Low"
			then
				table.insert(loose, `{d.Name} (CoverType {kind})`)
			end
		end
		if d:IsA("LuaSourceContainer") or d:IsA("UnionOperation") or d:IsA("Terrain") then
			table.insert(loose, d:GetFullName())
		elseif d:IsA("MeshPart") then
			-- the art: only in the dressing and on the plate, on Box collision, and nothing that plays
			local path = d:GetFullName()
			local place = string.find(path, "04_Dressing", 1, true) or string.find(path, "SpinningPlate", 1, true)
			if not place or d.CanCollide or d.CanQuery or d.CanTouch then
				table.insert(loose, path)
			end
		end
	end
	for _, d in original:GetDescendants() do -- a copy may lose its CollisionFidelity
		if d:IsA("MeshPart") and d.CollisionFidelity ~= Enum.CollisionFidelity.Box then
			table.insert(loose, `{d.Name} ({d.CollisionFidelity.Name} collision)`)
		end
	end
	table.sort(kinds)
	local kindList = table.concat(kinds, ", ")
	say(
		"tags",
		"6 Spawn, 3 StormCenter with 1 Primary, 1 KillFloor under the worktop, the 3 Interactive, BotNode with its own id each",
		tags.Spawn == 6
			and padIds == 6
			and tags.StormCenter == 3
			and primaries == 1
			and tags.KillFloor == 1
			and killTop < -4
			and tags.Interactive == 3
			and kindList == "FridgeDoor, SpinningPlate, Toaster"
			and ids > 0
			and ids == tags.BotNode,
		`Spawn {tags.Spawn}, StormCenter {tags.StormCenter} ({primaries} Primary), KillFloor {tags.KillFloor} (top {f1(
			killTop
		)}), Interactive {tags.Interactive} ({kindList}), BotNode {tags.BotNode} ({ids} ids)`
	)
	say(
		"anchored parts; solid shell and cover, each cover piece Full or Low; art and dressing without collide, query or touch",
		"0 others",
		#loose == 0,
		`{#loose} {table.concat(loose, ", ")}`
	)
	for i = 1, 6 do
		if not pads[i] then
			error(`no Spawn part has SpawnIndex {i}`, 0)
		end
	end
	-- The menu reads the part's CFrame. 64 studs is the least Roblox keeps streamed in round the map's centre, where a
	-- player in the menu is; Y 10 is over the heads on the counter.
	local menu = hooks:FindFirstChild("MenuCamera", true)
	local menuOk, menuGot = false, "none"
	if menu and menu:IsA("BasePart") then
		local far = (menu.Position - map:GetPivot().Position).Magnitude
		local hidden = menu.Transparency == 1 and not (menu.CanCollide or menu.CanQuery or menu.CanTouch)
		near.FilterDescendantsInstances = { map }
		local clear = #workspace:GetPartBoundsInRadius(menu.Position, 3, near) == 0
		near.FilterDescendantsInstances = cover :: { any }
		local art = OverlapParams.new() -- art has CanQuery off, so only a brute-force look finds it, by bounding box
		art.FilterType = Enum.RaycastFilterType.Include
		art.FilterDescendantsInstances = { map }
		art.BruteForceAllSlow = true
		local boxes = {}
		for _, p in workspace:GetPartBoundsInRadius(menu.Position, 3, art) do
			if p ~= menu then
				table.insert(boxes, p.Name)
			end
		end
		menuOk = hidden and clear and far < 64 and menu.Position.Y >= 10
		menuGot =
			`{f1(far)} studs from the centre, Y {f1(menu.Position.Y)}, hidden {hidden}, clear {clear}; boxes of art within 3 studs, look at these: {if #boxes
					== 0
				then "none"
				else table.concat(boxes, ", ")}`
	end
	say("MenuCamera", "hidden, clear of solid parts, Y 10 or more, under 64 studs from the centre", menuOk, menuGot)
	local lowest, highest, outside = 99, 0, {}
	for _, p in cover do
		local h = top(p)
		if p:GetAttribute("CoverType") == "Full" then
			lowest = math.min(lowest, h)
		else
			highest = math.max(highest, h)
		end
		for _, wall in { Vector3.new(-X, 1, 0), Vector3.new(X, 1, 0), Vector3.new(0, 1, -Z), Vector3.new(0, 1, Z) } do
			local dir = Vector3.new(math.sign(wall.X), 0, math.sign(wall.Z))
			local tip = p:GetClosestPointOnSurface(p.Position + dir * 500)
			if (tip - wall):Dot(dir) > 0.06 then
				table.insert(outside, p.Name)
			end
		end
	end
	say(
		"cover heights",
		"Full 7.5 or more, Low 3.5 or less",
		#full > 0 and #low > 0 and lowest >= 7.5 and highest <= 3.5 + 1e-3,
		`{#full} Full from {f1(lowest)}, {#low} Low to {f1(highest)}`
	)
	say("every piece inside the counter", "none sticks out", #outside == 0, `{#outside} {table.concat(outside, ", ")}`)
	-- Low tops (3.5 or less) and 10-stud tops are meant to be stood on; anything between 10 and 31 is a sniper ledge.
	local ledges, holes = {}, 0
	for x = -X + 0.5, X - 0.5 do
		for z = -Z + 0.5, Z - 0.5 do
			local hit = workspace:Raycast(Vector3.new(x + 0.01, 59, z + 0.01), Vector3.new(0, -59.5, 0), rays) -- off the seams
			holes += if hit then 0 else 1
			if hit and hit.Position.Y > 10.05 and hit.Position.Y < 30.95 then
				ledges[hit.Instance.Name] = (ledges[hit.Instance.Name] or 0) + 1
			end
		end
		breathe(100)
	end
	local ledge = next(ledges)
	say("tops between 10 and 31 studs", "none", ledge == nil, ledge or "none")

	-- 2 pads
	local function five(p: BasePart): { Vector3 }
		local c = Vector3.new(p.Position.X, 0, p.Position.Z)
		return {
			c,
			c + Vector3.new(-3, 0, -3),
			c + Vector3.new(3, 0, -3),
			c + Vector3.new(3, 0, 3),
			c + Vector3.new(-3, 0, 3),
		}
	end
	local lines, seen, closest, pair = 0, 0, 999, ""
	for i = 1, 6 do
		for j = i + 1, 6 do
			local d = ((pads[i].Position - pads[j].Position) * Vector3.new(1, 0, 1)).Magnitude
			if d < closest then
				closest, pair = d, `{i}-{j}`
			end
			for _, eye in { EYE, EYE_LOW } do
				for _, a in five(pads[i]) do
					for _, b in five(pads[j]) do
						lines += 1
						seen += if open(a + Vector3.yAxis * eye, b + Vector3.yAxis * eye) then 1 else 0
					end
				end
			end
		end
	end
	say("spawn pairs blocked at eye 4.7 and 8.2", "0 lines open", seen == 0, `{seen} of {lines} open`)
	say("closest pads", "55 or more", closest >= 55, `{f1(closest)} ({pair})`)

	-- 3 gaps: nearest points between two convex shapes, by going back and forth between them
	local function gap(a: BasePart, b: BasePart): number
		local p = Vector3.new(b.Position.X, 1, b.Position.Z)
		local q = p
		for _ = 1, 200 do -- 60 came out 0.15 too wide between two long faces that are nearly parallel
			q = a:GetClosestPointOnSurface(Vector3.new(p.X, 1, p.Z))
			p = b:GetClosestPointOnSurface(Vector3.new(q.X, 1, q.Z))
		end
		return ((p - q) * Vector3.new(1, 0, 1)).Magnitude
	end
	local small, who = 999, ""
	local jump, jumper = 999, ""
	for i, a in cover do
		for j = i + 1, #cover do
			local b = cover[j]
			if string.find(a.Name, "Microwave_") and string.find(b.Name, "Microwave_") then
				continue
			end
			local d = gap(a, b)
			if d < small then
				small, who = d, `{a.Name}, {b.Name}`
			end
			local one, two = if top(a) < top(b) then a else b, if top(a) < top(b) then b else a
			if one:GetAttribute("CoverType") == "Low" and two:GetAttribute("CoverType") == "Full" then
				if top(one) + 7.2 >= top(two) and d < jump then
					jump, jumper = d, `{one.Name} to {two.Name}`
				end
			end
		end
		for _, wall in { Vector3.new(-X, 1, 0), Vector3.new(X, 1, 0), Vector3.new(0, 1, -Z), Vector3.new(0, 1, Z) } do
			local dir = Vector3.new(math.sign(wall.X), 0, math.sign(wall.Z))
			local d = (wall - a:GetClosestPointOnSurface(a.Position + dir * 500)):Dot(dir)
			if d > 0.06 and d < small then
				small, who = d, `{a.Name}, edge`
			end
		end
		breathe(20000)
	end
	say("narrowest gap", "4 or more", small >= 4, `{string.format("%.2f", small)} ({who})`)
	say(
		"plain jump onto a Full top",
		"8.2 or more from a low top that would allow it",
		jump >= 8.2,
		`{f1(jump)} ({jumper})`
	)

	-- 4 floor points, 2 studs apart, 1.2 clear of all cover
	local floor = {} :: { Vector3 }
	for z = -Z + 1.5, Z - 1.5, 2 do
		for x = -X + 1.5, X - 1.5, 2 do
			if not blocked(x, z, 1.2) then
				table.insert(floor, Vector3.new(x, EYE, z))
			end
		end
		breathe(3000)
	end
	local n = #floor
	-- openness counts the spots on low cover too, as the gate does
	local stand = {} :: { Vector3 }
	near.FilterDescendantsInstances = full :: { any }
	for z = -Z + 1.5, Z - 1.5, 2 do
		for x = -X + 1.5, X - 1.5, 2 do
			if not blocked(x, z, 1.2) then
				table.insert(stand, Vector3.new(x, EYE, z))
			end
		end
		breathe(3000)
	end
	near.FilterDescendantsInstances = cover :: { any }
	local standing = #stand
	local hits = table.create(standing, 1)
	for i = 1, standing do
		for j = i + 1, standing do
			if open(stand[i], stand[j]) then
				hits[i] += 1
				hits[j] += 1
			end
		end
		breathe(standing - i)
	end
	table.sort(hits)
	local typical = 100 * hits[math.ceil(standing / 2)] / standing
	say("openness of a typical spot", "26% or less", typical <= 26, `{f1(typical)}% ({standing} spots)`)
	local sum, spots = 0, 0
	for x = CAVITY.x0 + 1.5, CAVITY.x1 - 1.1, 2 do
		for z = CAVITY.z0 + 2, CAVITY.z1 - 1.1, 2 do
			spots += 1
			for _, p in stand do
				sum += if open(Vector3.new(x, EYE, z), p) then 1 else 0
			end
			breathe(standing)
		end
	end
	say(
		"openness of a spot in the microwave",
		"37% or less",
		100 * sum / standing / spots <= 37,
		`{f1(100 * sum / standing / spots)}%`
	)

	-- 5 lanes: from every open spot on a 1.5-stud grid, the line through it in 360 directions
	local lane, la, lb = 0, Vector3.zero, Vector3.zero
	local ex, ez = X - 1.5, Z - 1.5
	local function reach(p: Vector3, d: Vector3): number
		local tx = if d.X > 1e-9 then (ex - p.X) / d.X elseif d.X < -1e-9 then (-ex - p.X) / d.X else 1e9
		local tz = if d.Z > 1e-9 then (ez - p.Z) / d.Z elseif d.Z < -1e-9 then (-ez - p.Z) / d.Z else 1e9
		local t = math.min(tx, tz)
		local hit = workspace:Raycast(p, d * t, rays)
		return if hit then hit.Distance else t
	end
	for z = -ez, ez, 1.5 do
		for x = -ex, ex, 1.5 do
			local p = Vector3.new(x, EYE, z)
			if blocked(x, z, 0) then
				continue
			end
			for k = 0, 359 do
				local a = k * math.pi / 360
				local d = Vector3.new(math.cos(a), 0, math.sin(a))
				local f = reach(p, d)
				if f < 30 then -- the longer half is found from another spot on the same lane
					continue
				end
				local total = f + reach(p, -d)
				if total > lane then
					lane, la, lb = total, p + d * f, p - d * (total - f)
				end
			end
			breathe(500)
		end
	end
	say(
		"longest open lane found",
		"120 or less",
		lane <= 120,
		`{f1(lane)} from ({f1(la.X)}, {f1(la.Z)}) to ({f1(lb.X)}, {f1(lb.Z)})`
	)
	local through, padLines = 0, {}
	for i, pad in pads do
		local p, long = Vector3.new(pad.Position.X, EYE, pad.Position.Z), 0
		for k = 0, 1799 do
			local a = k * math.pi / 1800
			local d = Vector3.new(math.cos(a), 0, math.sin(a))
			long = math.max(long, reach(p, d) + reach(p, -d))
		end
		through = math.max(through, long)
		table.insert(padLines, `{i} {f1(long)}`)
	end
	say("longest open line over a pad centre", "110 or less", through <= 110, table.concat(padLines, ", "))

	-- 6 tops people can stand on: under 31 and without a blocker (`Barrier_<name>`) above
	local best, bestName, padViews = 0, "", {}
	for _, p in full do
		if top(p) >= 30.95 or map:FindFirstChild(`Barrier_{p.Name}`, true) then
			continue
		end
		local cyl = (p :: Part).Shape == Enum.PartType.Cylinder
		local s = if cyl then Vector3.new(p.Size.Z, 0, p.Size.Z) else p.Size
		local hx, hz = s.X / 2 - 0.5, s.Z / 2 - 0.5
		local flat = CFrame.new(p.Position.X, top(p) + EYE, p.Position.Z)
			* (if cyl then CFrame.identity else p.CFrame.Rotation)
		local mostPads = 0
		for u = -hx, hx + 1e-6, 2 * hx / math.max(2, math.floor(hx)) do
			for v = -hz, hz + 1e-6, 2 * hz / math.max(2, math.floor(hz)) do
				if cyl and math.sqrt(u * u + v * v) > hx then
					continue
				end
				local eye = (flat * CFrame.new(u, 0, v)).Position
				local c = 0
				for _, q in floor do
					c += if open(eye, Vector3.new(q.X, 4, q.Z)) then 1 else 0
				end
				breathe(n)
				if c > best then
					best, bestName = c, p.Name
				end
				local seenPads = 0
				for _, pad in pads do
					seenPads += if open(eye, pad.Position + Vector3.yAxis * 4) then 1 else 0
				end
				mostPads = math.max(mostPads, seenPads)
			end
		end
		table.insert(padViews, `{p.Name} {mostPads}`)
	end
	say(
		"best top anyone can stand on, share of the floor it sees",
		"40% or less",
		#padViews > 0 and 100 * best / n <= 40,
		`{f1(100 * best / n)}% ({bestName}), {#padViews} tops`
	)
	info("most pads seen from one spot on each of those tops", table.concat(padViews, ", "))

	-- 7 toaster: a body 4 wide and 5 tall along every arc, tray spot to landing spot
	local body = Instance.new("Part")
	body.Anchored, body.CanCollide, body.CanQuery, body.CanTouch = true, false, false, false
	body.Name = PROBE
	body.Shape = Enum.PartType.Cylinder
	-- 1 stud of extra room all round and above: the plan asks for that much clearance
	body.Size = Vector3.new(6, 6, 6)
	body.Parent = workspace.CurrentCamera
	local others = {} :: { BasePart }
	for _, p in solid do
		if p ~= toaster and not string.find(p:GetFullName(), "Spawns", 1, true) and top(p) > 0.5 then
			table.insert(others, p)
		end
	end
	local clear = OverlapParams.new()
	clear.FilterType = Enum.RaycastFilterType.Include
	clear.FilterDescendantsInstances = others :: { any }
	local tray = (need(toaster, "Plate") :: Attachment).WorldPosition
	local up = math.sqrt(2 * workspace.Gravity * 14)
	local time = 2 * up / workspace.Gravity
	local touched, land = {}, 999
	for _, name in { "Target", "Target2", "Target3", "Target4", "Target5" } do
		local target = (need(toaster, name) :: Attachment).WorldPosition
		for _, pad in pads do
			land = math.min(land, ((pad.Position - target) * Vector3.new(1, 0, 1)).Magnitude)
		end
		for ox = -4, 4, 1 do
			for oz = -4, 4, 1 do
				local from = tray + Vector3.new(ox, 0, oz)
				for k = 0, 40 do
					local t = k / 40
					local y = up * time * t - 0.5 * workspace.Gravity * (time * t) ^ 2
					local at = from:Lerp(target, t)
					body.CFrame = CFrame.new(at.X, y + 3.05, at.Z) * CFrame.Angles(0, 0, math.pi / 2)
					for _, p in workspace:GetPartsInPart(body, clear) do
						touched[p.Name] = (touched[p.Name] or 0) + 1
					end
				end
				breathe(4000)
			end
		end
	end
	local list = {}
	for name, c in touched do
		table.insert(list, `{name} {c}`)
	end
	say(
		"toaster arcs, body 4 wide with 1 stud of room",
		"0 touches",
		#list == 0,
		if #list == 0 then "0 touches on 405 arcs" else table.concat(list, ", ")
	)
	say("toaster landing to the nearest pad", "25 or more", land >= 25, f1(land))
	body:Destroy()

	local blast = (need(fridge, "Blast") :: Attachment).WorldCFrame.LookVector
	say("the fridge's Blast faces out of the fridge", "east", blast:Dot(Vector3.xAxis) > 0.999, tostring(blast))

	-- 8 triggers and centres
	local trig = { 999, 999, 999 }
	for _, pad in pads do
		local p = pad.Position
		trig[1] = math.min(trig[1], ((p - plate.Position) * Vector3.new(1, 0, 1)).Magnitude - plate.Size.Z / 2)
		trig[2] = math.min(
			trig[2],
			Vector3.new(math.max(math.abs(p.X - tray.X) - 4, 0), 0, math.max(math.abs(p.Z - tray.Z) - 4, 0)).Magnitude
		)
		local d = fridge.CFrame:PointToObjectSpace(p)
		trig[3] = math.min(
			trig[3],
			Vector3.new(
				math.max(math.abs(d.X) - fridge.Size.X / 2, 0),
				0,
				math.max(math.abs(d.Z) - fridge.Size.Z / 2, 0)
			).Magnitude
		)
	end
	say(
		"pad to the edge of the nearest trigger",
		"20 or more",
		math.min(trig[1], trig[2], trig[3]) >= 20,
		`plate {f1(trig[1])}, tray {f1(trig[2])}, cold zone {f1(trig[3])}`
	)
	for _, s in storms do
		local c = s.Position
		local cav = Vector3.new(
			math.max(CAVITY.x0 - c.X, 0, c.X - CAVITY.x1),
			0,
			math.max(CAVITY.z0 - c.Z, 0, c.Z - CAVITY.z1)
		).Magnitude
		local free, all, lowNear, lowName, wall = 0, 0, 999, "", 999
		for u = -10, 10, 0.25 do
			for v = -10, 10, 0.25 do
				if u * u + v * v <= 100 then
					all += 1
					local x, z = c.X + u, c.Z + v
					free += if math.abs(x) < 64 and math.abs(z) < 49 and not blocked(x, z, 1) then 1 else 0
				end
			end
			breathe(1500)
		end
		for _, p in cover do
			local q = p:GetClosestPointOnSurface(Vector3.new(c.X, 1, c.Z))
			local d = ((q - c) * Vector3.new(1, 0, 1)).Magnitude
			if p:GetAttribute("CoverType") == "Low" and d < lowNear then
				lowNear, lowName = d, p.Name
			elseif string.find(p.Name, "Microwave_") then
				wall = math.min(wall, d)
			end
		end
		local far = 0
		for _, corner in
			{
				Vector3.new(-X, 0, -Z),
				Vector3.new(X, 0, -Z),
				Vector3.new(X, 0, Z),
				Vector3.new(-X, 0, Z),
				Vector3.new(-74, 0, 0),
				Vector3.new(-74, 0, 18),
			}
		do
			far = math.max(far, ((corner - c) * Vector3.new(1, 0, 1)).Magnitude)
		end
		say(
			`{s.Name}: 10-stud end circle`,
			"free floor 69% or more, 10 or more from the cavity, 2.5 or less over the body, counter inside 140",
			free / all >= 0.69 and cav >= 10 and 10 - wall <= 2.5 and far <= 140,
			`free {math.round(100 * free / all)}%, cavity {f1(cav)}, body {f1(10 - wall)} in, low cover {lowName} at {f1(
				lowNear
			)}, farthest corner {f1(far)}`
		)
		-- share of the closing circle hidden from its rim
		local late = {}
		for _, r in { 15, 20, 25, 30 } do
			local rim, inside = {} :: { Vector3 }, {} :: { Vector3 }
			for k = 0, 35 do
				local a = k * math.pi / 18
				local p = Vector3.new(c.X + 0.9 * r * math.cos(a), EYE, c.Z + 0.9 * r * math.sin(a))
				if math.abs(p.X) < 64 and math.abs(p.Z) < 49 and not blocked(p.X, p.Z, 1) then
					table.insert(rim, p)
				end
			end
			for u = -r, r, 1 do
				for v = -r, r, 1 do
					local p = Vector3.new(c.X + u, EYE, c.Z + v)
					if
						u * u + v * v <= r * r
						and math.abs(p.X) < 64
						and math.abs(p.Z) < 49
						and not blocked(p.X, p.Z, 1)
					then
						table.insert(inside, p)
					end
				end
				breathe(1500)
			end
			local hidden = 0
			for _, a in rim do
				for _, b in inside do
					hidden += if (a - b).Magnitude > 0.01 and not open(a, b) then 1 else 0
				end
				breathe(#inside)
			end
			table.insert(late, math.round(100 * hidden / (#rim * #inside)))
		end
		say(
			`{s.Name}: hidden share of the closing circle at 15, 20, 25, 30`,
			"3, 30, 54, 52 or more",
			late[1] >= 3 and late[2] >= 30 and late[3] >= 54 and late[4] >= 52,
			table.concat(late, ", ")
		)
	end

	-- 9 mouths
	for _, m in MOUTHS do
		local z0, o = m.z, m.out
		local look, c = 0, 0
		for x = CAVITY.x0 + 0.05, CAVITY.x1, 0.1 do
			c += 1
			look += if open(Vector3.new(x, EYE, z0 + o * 0.05), Vector3.new(x, EYE, z0 + o * 12)) then 1 else 0
		end
		local worst, at, ok = 999, 0, true
		for k = 0.5, 12, 0.5 do
			local width, first, second = 0, 0, 0
			for x = CAVITY.x0 + 0.05, CAVITY.x1 + 0.1, 0.1 do
				if x < CAVITY.x1 and not blocked(x, z0 + o * k, 0) then
					width += 0.1
				else
					if width > first then
						first, second = width, first
					elseif width > second then
						second = width
					end
					width = 0
				end
			end
			breathe(3000)
			ok = ok and (first >= 12 or second >= 8)
			if first < worst then
				worst, at = first, k
			end
		end
		say(
			`{m.name} mouth: clear width to 12 studs out`,
			"12 in one, or two of 8",
			ok,
			`narrowest {f1(worst)} at {f1(at)}, {math.round(100 * look / c)}% looks out 12 or more`
		)
	end

	-- 10 first frames: 320 x 180 rays, FOV 70
	local fy = math.tan(math.rad(35))
	local fx = fy * 16 / 9
	local worstNear, worstFull, worstAll, heroes, frames = 999, 0, 0, 0, {}
	for i, pad in pads do
		local eye = CFrame.new(pad.Position.X, EYE, pad.Position.Z) * pad.CFrame.Rotation
		local closestFull, full30, all30, micro, cavity, total = 999, 0, 0, 0, 0, 320 * 180
		for u = 0, 319 do
			for v = 0, 179 do
				local sx, sy = (u + 0.5) / 160 - 1, 1 - (v + 0.5) / 90
				local d = eye:VectorToWorldSpace(Vector3.new(sx * fx, sy * fy, -1))
				local hit = workspace:Raycast(eye.Position, d * 400, rays)
				local depth = 1e9
				if hit then
					local p = hit.Instance
					depth = hit.Distance / d.Magnitude
					local isFull = p:GetAttribute("CoverType") == "Full" or p.Name == "Microwave_Roof"
					if isFull then
						closestFull = math.min(closestFull, depth)
						full30 += if depth <= 30 then 1 else 0
						micro += if string.find(p.Name, "Microwave_") then 1 else 0
					end
					if isFull or string.find(p.Name, "Wall_") == 1 then
						all30 += if depth <= 30 then 1 else 0
					end
				end
				if math.abs(sx) <= 0.75 then
					for _, m in MOUTHS do
						local t = (m.z - eye.Z) / d.Z
						local at = eye.Position + d * t
						if
							t > 0
							and d.Z * m.out < 0
							and at.X > CAVITY.x0
							and at.X < CAVITY.x1
							and at.Y > 0
							and at.Y < CAVITY.top
							and depth > t + 0.2
						then
							cavity += 1
						end
					end
				end
			end
			breathe(400)
		end
		worstNear = math.min(worstNear, closestFull)
		worstFull, worstAll = math.max(worstFull, full30 / total), math.max(worstAll, all30 / total)
		heroes += if cavity / total >= 0.06 then 1 else 0
		table.insert(
			frames,
			`pad {i}: nearest {f1(closestFull)}, within 30 {f1(100 * full30 / total)}%, microwave {f1(
				100 * micro / total
			)}%, cavity {f1(100 * cavity / total)}%`
		)
	end
	say("nearest Full cover in a first frame", "12 or more", worstNear >= 12, f1(worstNear))
	say("Full cover within 30 studs in a first frame", "25% or less", worstFull <= 0.25, `{f1(100 * worstFull)}%`)
	say("surfaces within 30 studs, walls included", "35% or less", worstAll <= 0.35, `{f1(100 * worstAll)}%`)
	say("first frames looking into the lit cavity", "3 or more of 6", heroes >= 3, tostring(heroes))
	info("frames", table.concat(frames, "; "))

	-- 11 edges: nobody leaves the counter below 40 studs, the fridge room or the floor. `holes` has the open worktop so far;
	-- the microwave's floor lies under its roof, and the west rays pass the fridge room's sides on their way to its back.
	for x = CAVITY.x0 + 0.5, CAVITY.x1 - 0.5 do
		for z = CAVITY.z0 + 0.5, CAVITY.z1 - 0.5 do
			holes += if open(Vector3.new(x, 5, z), Vector3.new(x, -0.5, z)) then 1 else 0
		end
	end
	for x = FRIDGE.x0 + 0.5, FRIDGE.x1 - 0.5 do
		local mid = (FRIDGE.z0 + FRIDGE.z1) / 2
		for y = 1, FRIDGE.top - 1, 2 do
			holes += if open(Vector3.new(x, y, mid), Vector3.new(x, y, FRIDGE.z0 - 3)) then 1 else 0
			holes += if open(Vector3.new(x, y, mid), Vector3.new(x, y, FRIDGE.z1 + 3)) then 1 else 0
		end
		for z = FRIDGE.z0 + 0.5, FRIDGE.z1 - 0.5 do
			holes += if open(Vector3.new(x, 5, z), Vector3.new(x, -0.5, z)) then 1 else 0
			holes += if open(Vector3.new(x, 5, z), Vector3.new(x, FRIDGE.top + 3, z)) then 1 else 0
		end
	end
	local leaks, tried = 0, 0
	for y = 1, 39, 2 do
		for s = -49, 49, 1 do
			tried += 2
			leaks += if open(Vector3.new(60, y, s), Vector3.new(90, y, s)) then 1 else 0
			leaks += if open(Vector3.new(-63, y, s), Vector3.new(-90, y, s)) then 1 else 0
		end
		for s = -64, 64, 1 do
			tried += 2
			leaks += if open(Vector3.new(s, y, -49.9), Vector3.new(s, y, -80)) then 1 else 0
			leaks += if open(Vector3.new(s, y, 49.9), Vector3.new(s, y, 80)) then 1 else 0
		end
	end
	say(
		"shell closed on all four sides to 39 studs, floor and fridge room closed",
		"0 gaps",
		leaks == 0 and holes == 0,
		`{leaks} of {tried} rays, {holes} holes in the floor and the fridge room`
	)

	-- 12 bot links, against everything solid in the Model. A cast misses what it starts inside, so it runs
	-- both ways and each node gets an overlap test.
	near.FilterDescendantsInstances = solid :: { any }
	local links, long, bad, oneWay = 0, 0, {}, 0
	for id, node in nodes do
		if blocked(node.Position.X, node.Position.Z, 1.2) then
			table.insert(bad, tostring(id))
		end
		for _, text in string.split(tostring(node:GetAttribute("Links")), ",") do
			local other = nodes[tonumber(text) :: number]
			if not other or not table.find(string.split(tostring(other:GetAttribute("Links")), ","), tostring(id)) then
				oneWay += 1
			elseif id < (tonumber(text) :: number) then
				links += 1
				local v = other.Position - node.Position
				long = math.max(long, v.Magnitude)
				if
					workspace:Spherecast(node.Position, 1.2, v, rays)
					or workspace:Spherecast(other.Position, 1.2, -v, rays)
				then
					table.insert(bad, `{id}-{text}`)
				end
			end
		end
	end
	say(
		"bot links: both ways, 30 or less, a 1.2 sphere passes",
		"0 blocked",
		links > 0 and #bad == 0 and oneWay == 0 and long <= 30,
		`{ids} nodes, {links} links, {oneWay} one-way, {#bad} blocked {table.concat(bad, " ")}, longest {f1(long)}`
	)

	near.FilterDescendantsInstances = cover :: { any }

	-- 13 grids for the minimum cuts
	if MASKS then
		for _, radius in { 0, 1.2 } do
			local bits, now, len = {}, false, 0
			for x = -X + 0.25, X, 0.5 do
				for z = -Z + 0.25, Z, 0.5 do
					local b = blocked(x, z, radius)
					if b == now then
						len += 1
					else
						table.insert(bits, tostring(len))
						now, len = b, 1
					end
				end
				breathe(2000)
			end
			table.insert(bits, tostring(len))
			table.insert(out, `MASK {radius} {table.concat(bits, ",")}`)
		end
	end
	probe:Destroy()
	return nil
end

cleanUp() -- what a run that was cut off left behind
local copy = original:Clone()
copy.Name = COPY
copy.Parent = workspace
local ok, err = pcall(run, copy)
cleanUp()
if not ok then
	table.insert(out, `FAIL | the check stopped | {err}`)
end
table.insert(out, `INFO | checked a copy of {original:GetFullName()}, the copy is gone again`)
return table.concat(out, "\n")
