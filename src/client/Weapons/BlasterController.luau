--!strict
-- Weapon input and placeholder shots on the client (#4, #12: both weapons, picks and the Noodle Sniper's scope).
-- Input and projectile visuals only: feel owns the look, sound, HUD and touch layout. Calls into feel's modules
-- (#7), all public functions they expose:
--   HudController.setAmmo(current, max) whenever the predicted magazine changes
--   FxController.shotFired(payload, weaponId) next to Remotes.Fire:FireServer, for your muzzle puff and shot sound
-- and PlayerAnimations.shotFired(weaponId) at the same spot, for the fire clip on your body (#158).
-- First person (#60): the shot starts 2 studs in front of the camera's height and goes where the crosshair (the
-- screen centre) points, so nothing here assumes a third-person camera. Studio's third-person test mode still
-- aims at the mouse.
-- Input is CombatInput's context (Fire, Scope, Weapon1 to Weapon3, NextWeapon, Reload; bindings and the touch note
-- there).
-- Holding Fire shoots at the held weapon's pace; a semi-automatic weapon (#177, the starter pistol) fires once per
-- press, except on touch where holding repeats (FireGate.wantsShot). Each shot is drawn at once and sent as Remotes.Fire; the server
-- checks it and decides what it hit (HitLanded, Knockout). Your own drawn shot ends where this client thinks it lands;
-- other players' shots arrive as Remotes.ShotFired with where the server ended them (#309), and so does what your own
-- did after it turned off a wall (#206): only the server works that out.
-- The held weapon is the server's `Weapon` attribute: a pick key sends Remotes.PickWeapon and waits for it, so the
-- client never fires a weapon the server doesn't think it holds. Scope (Noodle Sniper only) narrows the camera's
-- field of view while held: a client-only view the server never reads.
-- Reload (#351) sends Remotes.Reload with shots missing and no reload running; the server starts it, and its
-- `ReloadEndsAt` attribute is what everything here follows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local UnseenBarrier = require(ReplicatedStorage.Shared.Weapons.UnseenBarrier)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponSlots = require(ReplicatedStorage.Shared.Weapons.WeaponSlots)
local HudController = require(script.Parent.Parent.ui.HudController)
local FxController = require(script.Parent.Parent.vfx.FxController)
local Viewmodel = require(script.Parent.Parent.vfx.Viewmodel.Viewmodel)
local PlayerAnimations = require(script.Parent.Parent.Animation.PlayerAnimations)
local CombatInput = require(script.Parent.CombatInput)
local DeviceReport = require(script.Parent.DeviceReport)
local FireGate = require(script.Parent.FireGate)
local ShotAim = require(script.Parent.ShotAim)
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
-- mouse when it is free on keyboard and mouse (Studio's third-person test mode only). Also the camera's direction there.
local function aimPoint(character: Model): (Vector3?, Vector3)
	local camera = workspace.CurrentCamera
	if not camera then
		return nil, Vector3.zAxis
	end
	local freeMouse = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		and UserInputService.MouseBehavior == Enum.MouseBehavior.Default
	local from, look = ShotAim.ray(camera, if freeMouse then UserInputService:GetMouseLocation() else nil)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(from, look * AIM_DISTANCE, params)
	return if hit then hit.Position else from + look * AIM_DISTANCE, look
end

-- Where a shot from `origin` lands as this client sees it, for the drawing only: the first wall or body in the way, or
-- its full range, and what that was with the wall's normal.
local function landing(
	character: Model,
	origin: Vector3,
	direction: Vector3,
	range: number
): (Vector3, "Player" | "Wall" | "None", Vector3?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(origin, direction * range, params)
	if not hit then
		return origin + direction * range, "None", nil
	end
	local body = hit.Instance:FindFirstAncestorOfClass("Model")
	if body and body:FindFirstChildOfClass("Humanoid") then
		return hit.Position, "Player", nil
	end
	if UnseenBarrier.is(hit.Instance) then
		return hit.Position, "None", nil -- as the server says for other players' shots
	end
	return hit.Position, "Wall", hit.Normal
end

function BlasterController.start()
	local player = Players.LocalPlayer
	local gate = FireGate.new()
	local input = CombatInput.get()

	-- The held weapon: the server's `Weapon` attribute, the starter pistol until it arrives.
	local function heldId(): string
		local id = player:GetAttribute("Weapon")
		return if typeof(id) == "string" and WeaponConfig.Weapons[id] then id else WeaponConfig.DefaultWeaponId
	end
	local function heldStats(): WeaponConfig.Stats
		return WeaponConfig.Weapons[heldId()]
	end

	-- The server publishes the held weapon's numbers with cards (`FireRate`, `ReloadTime`, `MagSize`); the base stats
	-- stand in until they arrive. The server still checks every shot.
	local function served(name: string, base: number): number
		local value = player:GetAttribute(name)
		return if typeof(value) == "number" and value > 0 then value else base
	end
	local currentPace: FireGate.Pace = { fireInterval = 1, magSize = 1, reloadSeconds = 1 }
	local function pace(): FireGate.Pace
		local stats = heldStats()
		currentPace.fireInterval = 1 / served("FireRate", stats.FireRate)
		currentPace.reloadSeconds = served("ReloadTime", stats.ReloadTime)
		currentPace.magSize = served("MagSize", stats.MagSize)
		return currentPace
	end

	-- Scope zoom (Noodle Sniper): the camera's field of view while Scope is held and alive, back to normal
	-- otherwise. Mouse turning slows by the same ratio while zoomed, so aim feels the same on screen.
	local normalFov: number? = nil
	local normalSensitivity = 1
	local function setScoped(on: boolean)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local fov = heldStats().scopeFieldOfView
		local character = player.Character
		if on and fov and character and isAlive(character) then
			if not normalFov then
				normalFov = camera.FieldOfView
				normalSensitivity = UserInputService.MouseDeltaSensitivity
			end
			camera.FieldOfView = fov
			UserInputService.MouseDeltaSensitivity = normalSensitivity * fov / (normalFov or fov)
		elseif normalFov then
			camera.FieldOfView = normalFov
			UserInputService.MouseDeltaSensitivity = normalSensitivity
			normalFov = nil
		end
	end
	input.Scope.Pressed:Connect(function()
		setScoped(true)
	end)
	input.Scope.Released:Connect(function()
		setScoped(false)
	end)
	local function watchCharacter(character: Model)
		setScoped(false)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				setScoped(false) -- knocked out: back to the normal view
			end)
		end
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end

	-- Weapon swaps: ask the server, hold fire until its `Weapon` attribute answers (or FireGate.PickTimeoutSeconds
	-- passes, if it refused), then follow it. The new weapon's magazine is the server's at once, and the next shot
	-- waits out the swap time like the server's. A pick made before that answer counts from the weapon asked for last, not
	-- from the held one (#416, FireGate.wanted), so the last pick always reaches the server.
	-- #177: keys 1 to 3 are the held weapons in slot order: the starter pistol, then the weapon card's weapon (the
	-- server's `CardWeapon` attribute); every weapon while the Practice Range has workspace `AllWeaponsHeld` on. A key
	-- with nothing in its slot does nothing. The server refuses any weapon it didn't grant.
	local function slots(): { string }
		return WeaponSlots.list(player:GetAttribute("CardWeapon"), workspace:GetAttribute("AllWeaponsHeld") == true)
	end
	local function wantedId(): string
		return FireGate.wanted(gate, workspace:GetServerTimeNow(), heldId())
	end
	local function pick(weaponId: string?)
		if weaponId and weaponId ~= wantedId() then
			local payload: Types.PickWeaponPayload = { weaponId = weaponId }
			Remotes.PickWeapon:FireServer(payload)
			FireGate.pickSent(gate, workspace:GetServerTimeNow(), weaponId)
		end
	end
	for key, action in { input.Weapon1, input.Weapon2, input.Weapon3 } do
		action.Pressed:Connect(function()
			pick(WeaponSlots.forKey(slots(), key))
		end)
	end
	input.NextWeapon.Pressed:Connect(function()
		pick(WeaponSlots.nextOf(slots(), wantedId()))
	end)
	local shownWeapon: string? = player:GetAttribute("Weapon") :: string?
	player:GetAttributeChangedSignal("Weapon"):Connect(function()
		local now = workspace:GetServerTimeNow()
		if shownWeapon ~= nil then
			gate.readyAt = math.max(gate.readyAt, now + WeaponConfig.SwapSeconds)
		end
		shownWeapon = heldId()
		FireGate.pickAnswered(gate, heldId())
		gate.lastShotAt = -math.huge -- take the new weapon's magazine from the server straight away
		setScoped(input.Scope:GetState() == true)
	end)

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

	input.Reload.Pressed:Connect(function()
		local character = player.Character
		if not character or not isAlive(character) then
			return
		end
		local now = workspace:GetServerTimeNow()
		syncFromServer(now)
		if FireGate.canReload(gate, now, pace()) then
			Remotes.Reload:FireServer()
			FireGate.reloadSent(gate, now)
		end
	end)

	local report = DeviceReport.new() -- #309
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
		local weaponId = heldId()
		local stats = WeaponConfig.Weapons[weaponId]
		-- The last round in the magazine: the server makes it the boosted shot when the weapon has a multiplier.
		local boosted = FireGate.ammo(gate, now, p) == 1 and stats.lastShotMultiplier > 1
		local target, look = aimPoint(character)
		local chest = root.Position + Vector3.new(0, CHEST_HEIGHT, 0)
		if not target then
			return
		end
		local forward = ShotAim.forward(chest, target, look)

		-- Start at the muzzle, but never on the far side of a wall the player is hugging.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		local blocked = workspace:Raycast(chest, forward * MUZZLE_FORWARD, params)
		local origin = if blocked then blocked.Position - forward * 0.1 else chest + forward * MUZZLE_FORWARD
		local direction = ShotAim.direction(origin, target, forward)

		local payload: Types.FirePayload = {
			shotId = FireGate.take(gate, now, p),
			origin = origin,
			direction = direction,
			aim = target,
			firedAt = now,
		}
		local device =
			DeviceReport.due(report, UserInputService:GetLastInputType(), UserInputService.PreferredInput, now)
		if device then
			local plays: Types.InputDevicePayload = { device = device :: Types.InputDevice }
			Remotes.InputDevice:FireServer(plays)
		end
		Remotes.Fire:FireServer(payload)
		PlayerAnimations.shotFired(weaponId)
		FxController.shotFired(payload, weaponId)
		showAmmo(now)
		local muzzle = Viewmodel.muzzle()
		local endPosition: Vector3, hit: "Player" | "Wall" | "None", normal: Vector3? =
			landing(character, origin, direction, stats.maxRange)
		ShotVisuals.spawn({
			origin = origin,
			muzzle = if muzzle then muzzle.WorldPosition else nil,
			endPosition = endPosition,
			weaponId = weaponId,
			hit = hit,
			normal = normal,
			boosted = boosted,
			id = payload.shotId,
		})
	end

	local fire = input.Fire
	fire.Pressed:Connect(function()
		FireGate.pressed(gate, workspace:GetServerTimeNow())
		tryFire()
	end)
	RunService.RenderStepped:Connect(function()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local semiAuto = heldStats().semiAuto == true
		if FireGate.wantsShot(gate, workspace:GetServerTimeNow(), fire:GetState() == true, semiAuto, touch) then
			tryFire()
		end
		local now = workspace:GetServerTimeNow()
		syncFromServer(now)
		showAmmo(now)
	end)

	-- Other players' shots, and your own that turned. The server built this payload, but check its shape anyway before
	-- drawing it. Their muzzle puff waits on feel's FxController for others' shots (HANDOFF Known issues).
	Remotes.ShotFired.OnClientEvent:Connect(function(shot: Types.ShotFiredPayload)
		if typeof(shot) ~= "table" then
			return
		end
		if typeof(shot.origin) ~= "Vector3" or typeof(shot.endPosition) ~= "Vector3" then
			return
		end
		if not WeaponConfig.Weapons[shot.weaponId] then
			return
		end
		local mine = shot.attacker == player.UserId
		local drawing: ShotVisuals.Spawn = {
			origin = shot.origin,
			endPosition = shot.endPosition,
			weaponId = shot.weaponId,
			hit = shot.hit,
			normal = shot.normal,
			radius = WeaponConfig.Weapons[shot.weaponId].projectileRadius,
			boosted = shot.boosted,
			bounces = shot.bounces,
			id = if mine then shot.shotId else nil,
		}
		if mine then
			ShotVisuals.turned(drawing) -- you saw its first stretch as you fired
		else
			ShotVisuals.spawn(drawing)
		end
	end)
end

return BlasterController
