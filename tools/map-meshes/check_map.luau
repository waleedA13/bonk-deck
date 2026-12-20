--!strict
-- Guard for #85: keeps what a map replicates small (at join while the map sits in Workspace, at the
-- round load once maps are cloned from ServerStorage.Maps). Run it in Studio (Edit) through the Studio MCP or the
-- command bar after any map art change; it returns "ok" or the list of problems. Set MAP_NAME to the
-- map Model's name first: it is found at ServerStorage.Maps.<MAP_NAME>, else Workspace.<MAP_NAME>.
--
-- A union's render mesh replicates with the map (each Cafeteria Clash art union was about 30 KB),
-- and a MeshPart left on Default collision builds a hull that replicates too (about 0.3 MB there).
-- So: no art unions except those listed for the map in ALLOWED_UNIONS (Cafeteria Clash: its 3
-- textured shell wall faces; other maps none), and every art MeshPart on Box collision with
-- collide, query and touch off.

local MAP_NAME = "CafeteriaClash"

local ALLOWED_UNIONS: { [string]: { [string]: boolean } } = {
	CafeteriaClash = {
		WallFace_E = true,
		WallFace_S = true,
		WallFace_W = true,
	},
}

local function findMap(name: string): Instance
	local maps = game:GetService("ServerStorage"):FindFirstChild("Maps")
	local map = if maps ~= nil then maps:FindFirstChild(name) else nil
	if map == nil then
		map = workspace:FindFirstChild(name)
	end
	assert(map ~= nil, `map {name} not found at ServerStorage.Maps.{name} or Workspace.{name}`)
	return map
end

local function check(): string
	local map = findMap(MAP_NAME)
	local allowed = ALLOWED_UNIONS[MAP_NAME] or {}
	local problems = {}
	for _, d in map:GetDescendants() do
		if d:IsA("UnionOperation") and not allowed[d.Name] then
			table.insert(problems, `union {d:GetFullName()}: make it parts or an uploaded MeshPart`)
		end
	end
	local dressing = map:FindFirstChild("04_Dressing")
	if dressing ~= nil then
		for _, d in dressing:GetDescendants() do
			if d:IsA("MeshPart") then
				if d.CollisionFidelity ~= Enum.CollisionFidelity.Box then
					table.insert(problems, `{d:GetFullName()}: CollisionFidelity {d.CollisionFidelity.Name}, want Box`)
				end
				if d.CanCollide or d.CanQuery or d.CanTouch then
					table.insert(problems, `{d:GetFullName()}: dressing must not collide, query or touch`)
				end
			end
		end
	end
	if #problems == 0 then
		return "ok"
	end
	return `{#problems} problems:\n{table.concat(problems, "\n")}`
end

return check()
