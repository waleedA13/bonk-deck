--!strict
-- The dodge animation (#18, "lean and squash", picked 2026-12-14), played on Remotes.Dodged for everyone: the
-- dodger's body tilts into the dash and dips on push-off (squash), rises a little mid-dash (stretch) and settles.
-- Drawn in code on the Root joint's Transform each PreSimulation (Roblox's way for AnimationConstraint joints, which
-- every R15 avatar gets from February 2027; Motor6D rigs work the same), so there is no animation asset to upload
-- and it composes with whatever walk or idle animation is playing.
-- In first person your own body is hidden, so the dodger's camera rolls a few degrees toward the dash instead
-- (skipped under the Roblox Reduced Motion setting).
-- shortcut: only players' characters lean; bots (#22) need their model found from the combatant id.
-- Spec: tests/unit/client/vfx/DodgeLean.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DodgeLean = {}

DodgeLean.LeanDegrees = 25
DodgeLean.PushSeconds = 0.06 -- lean in and squash
DodgeLean.HoldUntil = 0.2 -- the dash itself (DodgeRules DashSeconds 0.2): rise into the stretch
DodgeLean.Seconds = 0.32 -- settled back
local SQUASH = -0.25 -- studs the body dips on push-off
local STRETCH = 0.12 -- studs it rises mid-dash
local CAMERA_ROLL = 6 -- degrees, the dodger's own camera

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
		return DodgeLean.LeanDegrees * a, SQUASH * a
	elseif t <= DodgeLean.HoldUntil then
		local a = smooth((t - DodgeLean.PushSeconds) / (DodgeLean.HoldUntil - DodgeLean.PushSeconds))
		return DodgeLean.LeanDegrees, SQUASH + (STRETCH - SQUASH) * a
	end
	local a = 1 - smooth((t - DodgeLean.HoldUntil) / (DodgeLean.Seconds - DodgeLean.HoldUntil))
	return DodgeLean.LeanDegrees * a, STRETCH * a
end

-- The Root joint (AnimationConstraint on upgraded R15 avatars, Motor6D on older rigs): both have a Transform.
-- shortcut: typed by that one property because the pinned type definitions don't list AnimationConstraint.Transform
-- yet (the engine docs do); drop the cast when luau-lsp is bumped.
type Joint = { Transform: CFrame }
local function rootJoint(character: Model): Joint?
	local torso = character:FindFirstChild("LowerTorso")
	local joint = torso and torso:FindFirstChild("Root")
	return if joint and (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) then (joint :: any) :: Joint else nil
end

-- The lean playing on each character; a dodge during it restarts it (two charges can come 0.3 s apart).
local playing: { [Model]: { started: number, axis: Vector3 } } = {}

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
	local now = { started = os.clock(), axis = axis.Unit }
	if playing[character] then
		playing[character] = now
		return
	end
	playing[character] = now
	-- What we last wrote and what it was built on: if no animation rewrote the joint since, put the base back.
	local base: CFrame?, written: CFrame? = nil, nil
	local connection: RBXScriptConnection
	connection = RunService.PreSimulation:Connect(function()
		local state = playing[character]
		local t = os.clock() - state.started
		if written and joint.Transform == written then
			joint.Transform = base :: CFrame
		end
		if t >= DodgeLean.Seconds or not character.Parent then
			connection:Disconnect()
			playing[character] = nil
			return
		end
		local degrees, lift = DodgeLean.pose(t)
		base = joint.Transform
		written = CFrame.new(0, lift, 0) * CFrame.fromAxisAngle(state.axis, math.rad(degrees)) * joint.Transform
		joint.Transform = written :: CFrame
	end)
end

local function rollCamera(direction: Vector3)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local side = math.sign(camera.CFrame.RightVector:Dot(direction))
	local started = os.clock()
	local name = "BonkDodgeRoll"
	RunService:UnbindFromRenderStep(name)
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 2, function()
		local t = os.clock() - started
		if t >= DodgeLean.Seconds then
			RunService:UnbindFromRenderStep(name)
			return
		end
		local degrees = DodgeLean.pose(t) / DodgeLean.LeanDegrees * CAMERA_ROLL
		camera.CFrame *= CFrame.Angles(0, 0, math.rad(-side * degrees))
	end)
end

-- `remote` is Remotes.Dodged. The camera roll is skipped when Roblox's own reduced motion setting is on.
function DodgeLean.start(remote: RemoteEvent)
	local me = Players.LocalPlayer
	remote.OnClientEvent:Connect(function(dodged: any)
		if typeof(dodged) ~= "table" or typeof(dodged.direction) ~= "Vector3" then
			return
		end
		local id = dodged.combatantId
		local player = if typeof(id) == "number" then Players:GetPlayerByUserId(id) else nil
		local character = player and player.Character
		if not character then
			return
		end
		lean(character, dodged.direction)
		if player == me and not GuiService.ReducedMotionEnabled then
			rollCamera(dodged.direction)
		end
	end)
end

return DodgeLean
