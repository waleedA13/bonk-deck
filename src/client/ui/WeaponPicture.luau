--!strict
-- A side-on picture of a weapon's real model in a ViewportFrame (#82): the weapon bar's slots and the touch swap
-- button (#178) show the same one, and the knockout card (#278) too.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StandInPistol = require(script.Parent.Parent.Weapons.StandInPistol)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local WeaponPicture = {}

local ICON_FOV = 20 -- narrow, so the side view looks flat like a sticker
-- The held slot's box, width over height. The 8% of air below shows it whole in the narrowest one too, the kill
-- feed's 34 x 22.
WeaponPicture.ASPECT = 76 / 46

-- A copy of weapon `id` to show, without its scripts. Nil: nothing to show for that id.
function WeaponPicture.model(id: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("Weapons")
	local source = folder and folder:FindFirstChild(id)
	local model: Model
	if source and source:IsA("Model") then
		model = source:Clone()
	elseif id == WeaponConfig.DefaultWeaponId then
		model = StandInPistol.model() -- #177: until #176's pistol is in ReplicatedStorage.Weapons
	else
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") then
			d:Destroy()
		end
	end
	return model
end

-- A side-on picture of the weapon's real model, barrel to the left. Drawn once; the ViewportFrame only redraws
-- when its contents change.
function WeaponPicture.new(id: string, parent: Instance): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Picture"
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.Ambient = Color3.fromRGB(190, 190, 200)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(0.4, -1, -0.6)
	viewport.Parent = parent
	local model = WeaponPicture.model(id)
	if not model then
		return viewport
	end
	model.Parent = viewport
	local box, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = ICON_FOV
	local half = math.max(size.Y / 2, size.Z / 2 / WeaponPicture.ASPECT) * 1.08
	local distance = half / math.tan(math.rad(ICON_FOV / 2)) + size.X / 2
	-- From the weapon's left (-X) looking right: its barrel (-Z) points left on screen, like Rivals' icons.
	camera.CFrame = CFrame.lookAt((box * CFrame.new(-distance, 0, 0)).Position, box.Position, box.UpVector)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return viewport
end

return WeaponPicture
