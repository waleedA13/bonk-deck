--!strict
-- Guard for #85: keeps Cafeteria Clash's join small. Run it in Studio (Edit) through the Studio MCP
-- or the command bar after any map art change; it returns "ok" or the list of problems.
--
-- A union's render mesh replicates with the join (each art union here was about 30 KB), and a
-- MeshPart left on Default collision builds a hull that replicates too (about 0.3 MB for this map).
-- So: no art unions except the 3 textured shell wall faces, and every art MeshPart on Box collision
-- with collide, query and touch off.

local ALLOWED_UNIONS = {
	WallFace_E = true,
	WallFace_S = true,
	WallFace_W = true,
}

local function check(): string
	local map = workspace:FindFirstChild("CafeteriaClash")
	assert(map ~= nil, "Workspace.CafeteriaClash not found")
	local problems = {}
	for _, d in map:GetDescendants() do
		if d:IsA("UnionOperation") and not ALLOWED_UNIONS[d.Name] then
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
