--!strict
-- A stand-in starter pistol (#177) built from a few plain parts, used wherever ReplicatedStorage.Weapons has no
-- `StarterPistol` model yet: the first-person viewmodel and the weapon bar's picture. World / art's real model (#176,
-- built on the kit's shared handle) replaces it simply by being in ReplicatedStorage.Weapons; then this goes unused.
-- It follows the weapon model contract (vault Design/Bonk Deck Weapon Models.md): a Model with a `Mesh` part holding
-- `Grip` and `Muzzle` attachments, the pivot at the grip, the barrel along -Z, attribute `Kind` = "Weapon".
-- Client only, never replicated. Spec: tests/unit/client/Weapons/StandInPistol.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local StandInPistol = {}

local function part(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Massless = true
	p.Parent = parent
	return p
end

-- A new stand-in model (the caller owns it). About 1.4 studs long: the smallest weapon in the kit.
function StandInPistol.model(): Model
	local model = Instance.new("Model")
	model.Name = "StarterPistol"
	model:SetAttribute("Kind", "Weapon")
	model:SetAttribute("StandIn", true) -- #176 replaces it
	local body = part("Mesh", Vector3.new(0.42, 0.5, 1.25), CFrame.new(0, 0.42, -0.45), UiStyle.World.SkyTable, model)
	part("Barrel", Vector3.new(0.26, 0.26, 0.35), CFrame.new(0, 0.5, -1.22), UiStyle.World.Steel, model)
	part("DartTip", Vector3.new(0.2, 0.2, 0.12), CFrame.new(0, 0.5, -1.45), UiStyle.World.BerryMilk, model)
	part(
		"Handle",
		Vector3.new(0.36, 0.72, 0.42),
		CFrame.new(0, 0, 0.02) * CFrame.Angles(math.rad(-12), 0, 0),
		UiStyle.World.ButterWall,
		model
	)
	local grip = Instance.new("Attachment")
	grip.Name = "Grip"
	grip.Parent = body
	grip.WorldPosition = Vector3.zero
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Parent = body
	muzzle.WorldPosition = Vector3.new(0, 0.5, -1.51)
	model.PrimaryPart = body
	body.PivotOffset = body.CFrame:Inverse() -- the model's pivot at the grip (the origin)
	return model
end

return table.freeze(StandInPistol)
