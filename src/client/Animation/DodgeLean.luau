--!strict
-- The dodge animation (#18, "lean and squash", picked 2026-12-14), played on Remotes.Dodged for everyone: the
-- dodger's body tilts into the dash and dips on push-off (squash), rises a little mid-dash (stretch) and settles.
-- Drawn in code on the Root joint's Transform each PreSimulation (Roblox's way for AnimationConstraint joints, which
-- every R15 avatar gets from February 2027; Motor6D rigs work the same), so there is no animation asset to upload
-- and it composes with whatever walk or idle animation is playing.
-- In first person your own body is hidden, so your view tilts a few degrees into the dash instead (#296): `rollCamera`,
-- which DodgeController calls on the press and not on Dodged, so ping never delays it (skipped under the Roblox
-- Reduced Motion setting).
-- Bots (#22) lean too: a negative combatant id is found in workspace.Bots by its BotId attribute.
-- The lean is capped at 12 degrees with a 0.15 stud squash (#158) so the visible head stays inside the server's
-- head zone (#114, CombatConfig HeadOffset and HeadRadius): what you see is what you can hit. Measured on the R15
-- block rig (the Root pivot is 1.0 below the root, the head 1.67 above it) the head moves up to 0.594 studs, so a clip
-- on top during push-off can still carry it past the 0.6 radius for an instant (see the spec).
-- A knockout (`Ragdolled`) ends the lean at once and puts the joint back.
-- Spec: tests/unit/client/Animation/DodgeLean.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DodgeLean = {}

DodgeLean.LeanDegrees = 12
DodgeLean.PushSeconds = 0.06 -- lean in and squash
DodgeLean.HoldUntil = 0.2 -- the dash itself (DodgeRules DashSeconds 0.2): rise into the stretch
DodgeLean.Seconds = 0.32 -- settled back
DodgeLean.Squash = -0.15 -- studs the body dips on push-off
DodgeLean.Stretch = 0.072 -- studs it rises mid-dash (#18's 0.12 scaled with the squash, 0.25 to 0.15)
DodgeLean.TiltDegrees = 4 -- your own view, on a dash straight to the side
DodgeLean.TiltSeconds = 0.28 -- level again

local function smooth(a: number): number
	local x = math.clamp(a, 0, 1)
	return x * x * (3 - 2 * x)
end

-- The pose `t` seconds into a dodge: lean in degrees (0..LeanDegrees) and vertical offset in studs.
function DodgeLean.pose(t: number): (number, number)
	if t <= 0 or t >= DodgeLean.Seconds then
		return 0, 0
	end
	if t <= DodgeLean.PushSeconds then
		local a = smooth(t / DodgeLean.PushSeconds)
		return DodgeLean.LeanDegrees * a, DodgeLean.Squash * a
	elseif t <= DodgeLean.HoldUntil then
		local a = smooth((t - DodgeLean.PushSeconds) / (DodgeLean.HoldUntil - DodgeLean.PushSeconds))
		return DodgeLean.LeanDegrees, DodgeLean.Squash + (DodgeLean.Stretch - DodgeLean.Squash) * a
	end
	local a = 1 - smooth((t - DodgeLean.HoldUntil) / (DodgeLean.Seconds - DodgeLean.HoldUntil))
	return DodgeLean.LeanDegrees * a, DodgeLean.Stretch * a
end

-- The tilt of your own view `t` seconds into a dodge along `direction`, in degrees about the view's axis: negative for
-- a dash to the right, so your head leans the way you go. Only the part of the dash along `right` (the camera's
-- RightVector on the press) counts: straight ahead or back stays level. So does a scoped aim: `scoped` is how far the
-- scope is up, 0 to 1. In over 0.07 s, easing off all through the dash.
function DodgeLean.tilt(t: number, right: Vector3, direction: Vector3, scoped: number): number
	local amount = 0
	if t > 0 and t < 0.07 then
		amount = smooth(t / 0.07)
	elseif t >= 0.07 and t < DodgeLean.HoldUntil then
		amount = 1 - 0.4 * (t - 0.07) / (DodgeLean.HoldUntil - 0.07)
	elseif t >= DodgeLean.HoldUntil then
		amount = 0.6 * (1 - smooth((t - DodgeLean.HoldUntil) / (DodgeLean.TiltSeconds - DodgeLean.HoldUntil)))
	end
	return -right:Dot(direction) * (1 - scoped) * amount * DodgeLean.TiltDegrees
end

-- The Root joint (AnimationConstraint on upgraded R15 avatars, Motor6D on older rigs): both have a Transform.
-- shortcut: typed by that one property because the pinned type definitions don't list AnimationConstraint.Transform
-- yet (the engine docs do); drop the cast when luau-lsp is bumped.
export type Joint = { Transform: CFrame }
local function rootJoint(character: Model): Joint?
	local torso = character:FindFirstChild("LowerTorso")
	local joint = torso and torso:FindFirstChild("Root")
	return if joint and (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) then (joint :: any) :: Joint else nil
end

-- One lean playing on a character. `base` and `written` are what we last wrote on the joint and what it was built
-- on: if no animation rewrote the joint since, the base goes back before the next frame draws on it.
export type Lean = {
	character: Model,
	joint: Joint,
	animator: Animator?,
	started: number, -- os.clock() of the dodge
	axis: Vector3, -- lean axis in the root's axes
	base: CFrame?,
	written: CFrame?,
}

-- One PreSimulation frame of `lean` at clock `now`. Puts back the base we drew on last frame, then draws this frame's
-- pose, or returns false when the lean is over: time is up, the body is gone, or it is ragdolled (Ragdoll.knockOut
-- keeps the Root joint enabled, so a lean still drawing would bend the ragdoll for the rest of its 0.32 s).
function DodgeLean.step(lean: Lean, now: number): boolean
	local joint = lean.joint
	if lean.written and joint.Transform == lean.written then
		joint.Transform = lean.base :: CFrame
	end
	local t = now - lean.started
	local character = lean.character
	if t >= DodgeLean.Seconds or not character.Parent or character:GetAttribute("Ragdolled") == true then
		lean.base, lean.written = nil, nil
		return false
	end
	local animator = lean.animator
	if animator and animator.EvaluationThrottled then
		-- Roblox is skipping this body's animation frames (far away or off screen): don't draw on it either.
		lean.base, lean.written = nil, nil
		return true
	end
	local degrees, lift = DodgeLean.pose(t)
	local base = joint.Transform
	local written = CFrame.new(0, lift, 0) * CFrame.fromAxisAngle(lean.axis, math.rad(degrees)) * base
	lean.base, lean.written = base, written
	joint.Transform = written
	return true
end

-- The lean playing on each character; a dodge during it restarts it (two charges can come 0.3 s apart).
local playing: { [Model]: Lean } = {}

local function lean(character: Model, direction: Vector3)
	local root = character:FindFirstChild("HumanoidRootPart")
	local joint = rootJoint(character)
	if not root or not root:IsA("BasePart") or not joint then
		return
	end
	local flat = root.CFrame:VectorToObjectSpace(direction)
	local up: Vector3 = Vector3.yAxis
	local axis = up:Cross(Vector3.new(flat.X, 0, flat.Z))
	if axis.Magnitude < 1e-3 then
		return
	end
	local current = playing[character]
	if current then
		current.started, current.axis = os.clock(), axis.Unit
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local state: Lean = {
		character = character,
		joint = joint,
		animator = humanoid and humanoid:FindFirstChildOfClass("Animator"),
		started = os.clock(),
		axis = axis.Unit,
		base = nil,
		written = nil,
	}
	playing[character] = state
	local connection: RBXScriptConnection
	connection = RunService.PreSimulation:Connect(function()
		if not DodgeLean.step(state, os.clock()) then
			connection:Disconnect()
			playing[character] = nil
		end
	end)
end

-- Tilts your own view into a dash along `direction` (level, length 1), from now. `scopeAmount` is asked each frame how
-- far the scope is up.
function DodgeLean.rollCamera(direction: Vector3, scopeAmount: () -> number)
	local camera = workspace.CurrentCamera
	if not RunService:IsClient() or GuiService.ReducedMotionEnabled or not camera then
		return
	end
	local right = camera.CFrame.RightVector
	local started = os.clock()
	local name = "BonkDodgeRoll"
	RunService:UnbindFromRenderStep(name)
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 2, function()
		local t = os.clock() - started
		-- Only the player's own camera is drawn afresh each frame; on a scripted one (the menu) every tilt would stay.
		if t >= DodgeLean.TiltSeconds or camera.CameraType ~= Enum.CameraType.Custom then
			RunService:UnbindFromRenderStep(name)
			return
		end
		camera.CFrame *= CFrame.Angles(0, 0, math.rad(DodgeLean.tilt(t, right, direction, scopeAmount())))
	end)
end

-- A bot's body (#22): bots have negative combatant ids and live in workspace.Bots with a `BotId` attribute. The same
-- lookup as CurseFx.characterOf, copied rather than required so this file doesn't load feel's curse visuals.
local function botModel(id: number): Model?
	local bots = workspace:FindFirstChild("Bots")
	if id >= 0 or not bots then
		return nil
	end
	for _, model in bots:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("BotId") == id then
			return model
		end
	end
	return nil
end

-- `remote` is Remotes.Dodged: the bodies lean when the server says who dodged.
function DodgeLean.start(remote: RemoteEvent)
	if not RunService:IsClient() then
		-- client only (OnClientEvent): the spec requires this module on the server for the pure parts
		return
	end
	remote.OnClientEvent:Connect(function(dodged: any)
		if typeof(dodged) ~= "table" or typeof(dodged.direction) ~= "Vector3" then
			return
		end
		local id = dodged.combatantId
		if typeof(id) ~= "number" then
			return
		end
		local player = Players:GetPlayerByUserId(id)
		local character = if player then player.Character else botModel(id)
		if character then
			lean(character, dodged.direction)
		end
	end)
end

return DodgeLean
