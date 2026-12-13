--!strict
-- Chicken Blaster input and placeholder shots on the client (#4). Input and projectile visuals only: feel owns the
-- look, sound, HUD and touch layout.
-- Input uses the Input Action System (an InputContext "Combat" under the Player with a Bool InputAction "Fire":
-- left mouse and the gamepad right trigger). The touch fire button (#18) adds an InputBinding with its UIButton
-- to `Combat.Fire`; nothing else needs to change.
-- Holding Fire shoots at the weapon's pace. Each shot is drawn at once and sent as Remotes.Fire; the server checks
-- it, simulates it and decides hits (HitLanded, Knockout). Other players' shots arrive as Remotes.ShotFired.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local FireGate = require(script.Parent.FireGate)
local ShotVisuals = require(script.Parent.ShotVisuals)

local CHEST_HEIGHT = 1.5 -- above the root part, matches the server's muzzle wall check
local MUZZLE_FORWARD = 2 -- studs in front of the chest the shot starts
local AIM_DISTANCE = 1000

local BlasterController = {}

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isAlive(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- Where the player is aiming: under the mouse on keyboard and mouse, the screen centre otherwise.
local function aimPoint(character: Model): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local screen = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		then UserInputService:GetMouseLocation()
		else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * AIM_DISTANCE
end

local function buildInput(player: Player): InputAction
	local context = Instance.new("InputContext")
	context.Name = "Combat"
	local fire = Instance.new("InputAction")
	fire.Name = "Fire"
	fire.Type = Enum.InputActionType.Bool
	fire.Parent = context
	for _, key in { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = fire
	end
	-- Under the Player, as Server Authority requires; fine without it too.
	context.Parent = player:WaitForChild("PlayerScripts")
	return fire
end

function BlasterController.start()
	local player = Players.LocalPlayer
	local weaponId = WeaponConfig.DefaultWeaponId
	local stats = WeaponConfig.Weapons[weaponId]
	assert(stats, `BlasterController: no config for {weaponId}`)
	local gate = FireGate.new()

	local function pace(): FireGate.Pace
		local magSize = player:GetAttribute("MagSize")
		return {
			fireInterval = stats.fireInterval,
			magSize = if typeof(magSize) == "number" then magSize else stats.magSize,
			reloadSeconds = stats.reloadSeconds,
		}
	end

	player:GetAttributeChangedSignal("ReloadEndsAt"):Connect(function()
		local endsAt = player:GetAttribute("ReloadEndsAt")
		if typeof(endsAt) == "number" then
			FireGate.syncReload(gate, endsAt)
		end
	end)

	local function tryFire()
		local character = player.Character
		local root = rootOf(character)
		if not character or not root or not isAlive(character) then
			return
		end
		local now = workspace:GetServerTimeNow()
		local currentPace = pace()
		if not FireGate.canFire(gate, now, currentPace) then
			return
		end
		local target = aimPoint(character)
		local chest = root.Position + Vector3.new(0, CHEST_HEIGHT, 0)
		if not target or (target - chest).Magnitude < 1 then
			return
		end
		local forward = (target - chest).Unit

		-- Start at the muzzle, but never on the far side of a wall the player is hugging.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		local blocked = workspace:Raycast(chest, forward * MUZZLE_FORWARD, params)
		local origin = if blocked then blocked.Position - forward * 0.1 else chest + forward * MUZZLE_FORWARD
		local direction = if (target - origin).Magnitude > 1 then (target - origin).Unit else forward

		local payload: Types.FirePayload = {
			shotId = FireGate.take(gate, now, currentPace),
			origin = origin,
			direction = direction,
			firedAt = now,
		}
		Remotes.Fire:FireServer(payload)
		ShotVisuals.spawn({
			origin = origin,
			velocity = direction * stats.projectileSpeed,
			gravity = stats.projectileGravity,
			maxRange = stats.maxRange,
			startedAt = now,
			ignore = { character },
		})
	end

	local fire = buildInput(player)
	fire.Pressed:Connect(tryFire)
	RunService.RenderStepped:Connect(function()
		if fire:GetState() == true then
			tryFire()
		end
	end)

	-- Other players' shots. The server built this payload, but check its shape anyway before drawing it.
	Remotes.ShotFired.OnClientEvent:Connect(function(shot: Types.ShotFiredPayload)
		if typeof(shot) ~= "table" or shot.attacker == player.UserId then
			return
		end
		if
			typeof(shot.origin) ~= "Vector3"
			or typeof(shot.direction) ~= "Vector3"
			or typeof(shot.speed) ~= "number"
		then
			return
		end
		local config = WeaponConfig.Weapons[shot.weaponId]
		if not config or typeof(shot.startedAt) ~= "number" then
			return
		end
		local shooter = Players:GetPlayerByUserId(shot.attacker)
		ShotVisuals.spawn({
			origin = shot.origin,
			velocity = shot.direction * shot.speed,
			gravity = config.projectileGravity,
			maxRange = config.maxRange,
			startedAt = shot.startedAt,
			ignore = if shooter and shooter.Character then { shooter.Character } else {},
		})
	end)
end

return BlasterController
