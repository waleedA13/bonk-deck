--!strict
-- Chicken Blaster input and placeholder shots on the client (#4). Input and projectile visuals only: feel owns the
-- look, sound, HUD and touch layout. Calls into feel's modules (#7), all public functions they expose:
--   HudController.setAmmo(current, max) whenever the predicted magazine changes
--   FxController.shotFired(payload)     next to Remotes.Fire:FireServer, for the local muzzle puff
-- First person (#60): the shot starts 2 studs in front of the camera's height and goes where the crosshair (the
-- screen centre) points, so nothing here assumes a third-person camera. Studio's third-person test mode still
-- aims at the mouse.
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
local HudController = require(script.Parent.Parent.ui.HudController)
local FxController = require(script.Parent.Parent.vfx.FxController)
local FireGate = require(script.Parent.FireGate)
local ShotVisuals = require(script.Parent.ShotVisuals)

-- The same muzzle the server builds (CombatConfig.ChestHeight and MuzzleForward): the server fires from its own,
-- so these only have to be close for the local shot to line up with the real one.
local CHEST_HEIGHT = 1.5 -- above the root part; about the first-person camera's height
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

-- Where the player is aiming: the crosshair at the screen centre (first person locks the mouse there), or the
-- mouse when it is free on keyboard and mouse (Studio's third-person test mode only).
local function aimPoint(character: Model): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local freeMouse = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		and UserInputService.MouseBehavior == Enum.MouseBehavior.Default
	local screen = if freeMouse then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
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

	-- Card stats (#12) will change these on the server; until it publishes them, the base stats are the truth
	-- except the magazine size, which the server already publishes.
	local currentPace: FireGate.Pace = {
		fireInterval = 1 / stats.FireRate,
		magSize = stats.MagSize,
		reloadSeconds = stats.ReloadTime,
	}
	local function pace(): FireGate.Pace
		local magSize = player:GetAttribute("MagSize")
		currentPace.magSize = if typeof(magSize) == "number" then magSize else stats.MagSize
		return currentPace
	end

	-- The HUD's ammo readout, rewritten only when the shown numbers change.
	local shownAmmo, shownMax = -1, -1
	local function showAmmo(now: number)
		local p = pace()
		local ammo = FireGate.ammo(gate, now, p)
		if ammo ~= shownAmmo or p.magSize ~= shownMax then
			shownAmmo, shownMax = ammo, p.magSize
			HudController.setAmmo(ammo, p.magSize)
		end
	end

	-- The server's magazine wins once no shot of ours is still on its way (FireGate.syncAmmo); a reload the
	-- server starts is followed at once.
	local function syncFromServer(now: number)
		local ammo = player:GetAttribute("Ammo")
		local endsAt = player:GetAttribute("ReloadEndsAt")
		if typeof(ammo) == "number" and typeof(endsAt) == "number" then
			FireGate.syncAmmo(gate, ammo, endsAt, now)
		end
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
		syncFromServer(now)
		local p = pace()
		if not FireGate.canFire(gate, now, p) then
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
			shotId = FireGate.take(gate, now, p),
			origin = origin,
			direction = direction,
			firedAt = now,
		}
		Remotes.Fire:FireServer(payload)
		FxController.shotFired(payload)
		showAmmo(now)
		ShotVisuals.spawn({
			origin = origin,
			velocity = direction * stats.ProjectileSpeed,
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
		local now = workspace:GetServerTimeNow()
		syncFromServer(now)
		showAmmo(now)
	end)

	-- Other players' shots. The server built this payload, but check its shape anyway before drawing it. Their
	-- muzzle puff waits on feel's FxController for others' shots (HANDOFF Known issues).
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
