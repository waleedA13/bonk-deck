--!strict
-- Our own uploaded models for an effect: loads them and draws each once, too small to see, because a mesh drawn for
-- the first time comes late (VfxWarm). Yields, so spawn it.
-- Spec: tests/unit/client/vfx/MeshArt.spec.luau

local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")

local VfxWarm = require(script.Parent.VfxWarm)

local MeshArt = {}

MeshArt.TRIES = 5
MeshArt.RETRY = 4 -- seconds between them
-- The upload turns a model file half round (seen on 2026-12-31). Behind a part's place this turns it back, so its face
-- looks along +Z, as in tools/art.
MeshArt.TURN = CFrame.Angles(0, math.pi, 0)

export type Art = { mesh: string, picture: string }
export type Make = (Art) -> BasePart
export type DrawOnce = ({ BasePart }) -> ()

local function make(art: Art): BasePart
	local part =
		AssetService:CreateMeshPartAsync(Content.fromUri(art.mesh), { CollisionFidelity = Enum.CollisionFidelity.Box })
	part.TextureID = art.picture
	return part
end

local function drawFirst(parts: { BasePart })
	local playerGui = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		ContentProvider:PreloadAsync(parts :: { any }) -- first: the warm-up doesn't wait for a slow download
		VfxWarm.start(playerGui, {}, {}, parts :: { any })
		task.wait(VfxWarm.SECONDS)
	end
end

-- A part to clone for each model, or nil when they don't load. `makeModel` and `drawOnce`: only for specs.
function MeshArt.load(arts: { [string]: Art }, makeModel: Make?, drawOnce: DrawOnce?): { [string]: BasePart }?
	local build: Make = makeModel or make
	local draw: DrawOnce = drawOnce or drawFirst
	local why: any
	for try = 1, MeshArt.TRIES do
		if try > 1 then
			task.wait(MeshArt.RETRY)
		end
		local models: { [string]: BasePart }, all = {}, {}
		local ok, problem = pcall(function()
			for name, art in arts do
				local part = build(art)
				part.Name = name
				part.Anchored = true
				part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
				part.Material = Enum.Material.SmoothPlastic
				part.Color = Color3.new(1, 1, 1)
				models[name] = part
				table.insert(all, part)
			end
		end)
		if ok then
			draw(all)
			return models
		end
		why = problem
	end
	warn(`[MeshArt] {next(arts)} and the models with it did not load, so their effect stays off:`, why)
	return nil
end

return MeshArt
