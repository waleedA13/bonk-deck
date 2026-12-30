--!strict
-- The Practice Range on the client (#24): runs only in the range place, where the world's tagged spots are
-- (world / art builds the room; the teleport in and out is the programmer's). Everything here is local practice:
-- the targets, the dummies and their foam lobs exist on this client only, take no server hits and grant nothing.
--   RangeTarget / RangeMiniTarget  a lunch-tray board / cookie mini target per spot; a hit knocks it flat, it
--                                  stands back up after RangeRules.POP_UP_SECONDS
--   RangeDummyTrack (two parts)    the cafeteria buddy strafes between them; hits count, it never goes down
--   RangeLobber                    a buddy that lobs slow, harmless foam balls at a player in reach; a dodge in the
--                                  air (the server's Dodged echo) counts
--   RangeTestPad                   step on it for a timed test: knock down RangeRules.TEST_TARGETS as fast as you can
--   RangeExit                      step on it to go back to the main menu (RangeEntry.leave)
--   RangeShine                     a lamp or window the glossy floor mirrors (RangeLook)
-- Shots are the real ones (FxController.onShot, called next to Remotes.Fire), so accuracy counts only shots the
-- weapon really fired. Stats board: RangeView. Rules: RangeRules (spec).
-- Models come from ReplicatedStorage.Range (TargetBoard, MiniTarget, CafeteriaBuddy, FoamBall: an Animator and an
-- Animations folder inside each); until they're uploaded, plain placeholder parts stand in.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local AimController = require(script.Parent.Parent.Input.AimController)
local FxController = require(script.Parent.Parent.vfx.FxController)
local RangeEntry = require(script.Parent.RangeEntry)
local RangeLook = require(script.Parent.RangeLook)
local RangeRules = require(script.Parent.RangeRules)
local RangeView = require(script.Parent.RangeView)

local RangeController = {}

type Kind = "Board" | "Mini" | "Dummy"
type Target = {
	kind: Kind,
	model: Model,
	tracks: { [string]: AnimationTrack },
	up: boolean,
	upAt: number,
}
type Lob = {
	launchedAt: number,
	landsAt: number,
	from: Vector3,
	to: Vector3,
	ball: BasePart?,
	marker: BasePart?,
	counted: boolean, -- one dodge per lob, though a dodge has 2 charges
}

-- Hit sphere per kind: height of its centre above the model's pivot (the feet or base) and its radius, in studs.
local AIM: { [string]: { height: number, radius: number } } = {
	Board = { height = 3.4, radius = 2.2 },
	Mini = { height = 1.2, radius = 0.75 },
	Dummy = { height = 2.25, radius = 1.6 },
}
local PAD_RADIUS = 4 -- studs from a pad's centre that count as standing on it

local player = Players.LocalPlayer
local stats = RangeRules.newStats()
local test: RangeRules.Test? = nil
local lastTime: number? = nil
local bestTime: number? = nil
local targets: { Target } = {}
local strafer: Target? = nil
local track: { BasePart } = {}
local mirrors: { RangeLook.Mirror } = {}
local lobber: Target? = nil
local lob: Lob? = nil -- the ball in the air, kept after it lands for a late Dodged echo
local pads: { BasePart } = {}
local exits: { BasePart } = {}
local nextLobAt = 0
local clock = 0
local onPad, onExit = false, false
local view: RangeView.View? = nil

local function now(): number
	return Workspace:GetServerTimeNow()
end

-- The gun in hand, by the server's attribute; the starter until it is there.
local function heldWeapon(): string
	local id = player:GetAttribute("Weapon")
	return if typeof(id) == "string" and WeaponConfig.Weapons[id] then id else WeaponConfig.DefaultWeaponId
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- Local-only parts: nothing collides, nothing is hit by real shots or seen by anyone else.
local function quiet(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

local function block(model: Model, size: Vector3, offset: Vector3, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.CFrame = CFrame.new(offset)
	part.Parent = model
	return part
end

-- shortcut: plain parts in the targets' colours until the finished models are uploaded to the group and placed in
-- ReplicatedStorage.Range (pivot at the feet or base, facing -Z).
local function placeholder(kind: Kind): Model
	local model = Instance.new("Model")
	local World = UiStyle.World
	if kind == "Board" then
		block(model, Vector3.new(1.2, 2, 0.6), Vector3.new(0, 1, 0), World.Steel)
		block(model, Vector3.new(5.4, 3.6, 0.4), Vector3.new(0, 3.4, 0), World.SkyTable)
		local bull =
			block(model, Vector3.new(0.2, 3, 3), Vector3.new(0, 3.4, -0.25), World.BerryMilk, Enum.PartType.Cylinder)
		bull.CFrame *= CFrame.Angles(0, math.rad(90), 0)
	elseif kind == "Mini" then
		block(model, Vector3.new(0.5, 0.5, 0.5), Vector3.new(0, 0.25, 0), World.Steel)
		local cookie =
			block(model, Vector3.new(0.3, 1.5, 1.5), Vector3.new(0, 1.2, 0), World.ButterWall, Enum.PartType.Cylinder)
		cookie.CFrame *= CFrame.Angles(0, math.rad(90), 0)
	else
		block(model, Vector3.new(2.6, 4.5, 1.6), Vector3.new(0, 2.25, 0), Color3.new(1, 1, 1))
		local ring =
			block(model, Vector3.new(0.2, 2, 2), Vector3.new(0, 2.25, -0.85), World.BerryMilk, Enum.PartType.Cylinder)
		ring.CFrame *= CFrame.Angles(0, math.rad(90), 0)
	end
	model.WorldPivot = CFrame.new()
	return model
end

local MODEL_NAMES: { [Kind]: string } = { Board = "TargetBoard", Mini = "MiniTarget", Dummy = "CafeteriaBuddy" }

local function asset(name: string): Instance?
	local folder = ReplicatedStorage:FindFirstChild("Range")
	return folder and folder:FindFirstChild(name)
end

local function play(target: Target, name: string)
	local t = target.tracks[name]
	if t then
		t:Play(0.05)
	end
end

local function spawnTarget(kind: Kind, at: CFrame): Target
	local template = asset(MODEL_NAMES[kind])
	local model = if template and template:IsA("Model") then template:Clone() else placeholder(kind)
	model.Name = "Range" .. kind
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			quiet(part)
		end
	end
	model:PivotTo(at)
	model.Parent = Workspace
	local tracks = {}
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	local clips = model:FindFirstChild("Animations")
	if animator and clips then
		for _, animation in clips:GetChildren() do
			if animation:IsA("Animation") then
				tracks[animation.Name] = animator:LoadAnimation(animation)
			end
		end
	end
	local target = { kind = kind, model = model, tracks = tracks, up = true, upAt = 0 }
	local idle = tracks.Strafe or tracks.Idle
	if idle then
		idle.Looped = true
		idle:Play()
	end
	return target
end

-- Where a spot puts its model: the spot's bottom face, turned the way the spot faces.
local function footing(spot: BasePart): CFrame
	quiet(spot) -- the world's marker; the model stands in its place, and shots and players pass through it
	spot.Transparency = 1
	return spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0)
end

local function standUp(target: Target)
	if target.up then
		return
	end
	target.up = true
	play(target, "Up")
	if next(target.tracks) == nil then -- placeholder: undo the fade
		for _, part in target.model:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 0
			end
		end
	end
end

local function knockDown(target: Target, t: number)
	target.up = false
	target.upAt = t + RangeRules.POP_UP_SECONDS
	play(target, "Down")
	if next(target.tracks) == nil then -- placeholder: fade instead of the flip clip
		for _, part in target.model:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 0.75
			end
		end
	end
end

local function resetKey(): string?
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		return "L3"
	elseif input == Enum.PreferredInput.Touch then
		return nil -- the button is on screen
	end
	return "T"
end

local function refresh()
	local v = view
	if v == nil then
		return
	end
	local running = test and not test.over
	local time = if running and test
		then RangeRules.formatTime(now() - test.startedAt)
		else RangeRules.formatTime(lastTime)
	RangeView.show(
		v,
		RangeRules.accuracy(stats),
		stats.downs,
		stats.dodges,
		time,
		RangeRules.formatTime(bestTime),
		resetKey()
	)
end

-- Removes the ball and marker; the lob's times stay, so a Dodged echo that arrives after the landing still counts.
local function clearLob()
	local l = lob
	if l then
		if l.ball then
			l.ball:Destroy()
		end
		if l.marker then
			l.marker:Destroy()
		end
		l.ball, l.marker = nil, nil
	end
end

local function reset()
	stats = RangeRules.newStats()
	test = nil
	lastTime = nil
	if lob then
		lob.counted = true -- a late echo for a ball thrown before the reset stays out of the fresh stats
	end
	for _, target in targets do
		standUp(target)
	end
	refresh()
end

local function centreOf(target: Target): Vector3
	return target.model:GetPivot().Position + Vector3.yAxis * AIM[target.kind].height
end

-- Every target a shot can hit right now, the two buddies too.
local function standing(): { Target }
	local up: { Target } = {}
	local function add(target: Target?)
		if target and target.up then
			table.insert(up, target)
		end
	end
	for _, target in targets do
		add(target)
	end
	add(strafer)
	add(lobber)
	return up
end

local function landHit(target: Target, at: Vector3, weaponId: any)
	local t = now()
	stats.hits += 1
	FxController.practiceHit({ attacker = player.UserId, victim = 0, weaponId = weaponId, position = at })
	if target.kind == "Dummy" then
		play(target, "Flinch")
	else
		play(target, "Hit")
		knockDown(target, t)
		stats.downs += 1
		local finished = if test then RangeRules.testDown(test, t) else nil
		if finished and view then
			lastTime = finished
			bestTime = RangeRules.best(bestTime, finished)
			RangeView.beat(view, "Time", GuiService.ReducedMotionEnabled)
		end
	end
	refresh()
end

-- A shot is judged the moment it is fired (#309), against where the targets are then: like a real player, a strafer is
-- hit with the crosshair on it, never ahead of it.
local function onShot(payload: Types.FirePayload)
	RangeRules.shot(stats, false)
	refresh()
	if payload.direction.Magnitude < 1e-6 then
		return
	end
	local direction = payload.direction.Unit
	local id = heldWeapon()
	local weapon = WeaponConfig.Weapons[id]
	local up = standing()
	local spots: { RangeRules.Spot } = {}
	for _, target in up do
		table.insert(spots, {
			centre = centreOf(target),
			radius = AIM[target.kind].radius + weapon.projectileRadius,
		})
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local wall = Workspace:Raycast(payload.origin, direction * RangeRules.HIT_RANGE, params)
	local index, distance = RangeRules.nearest(payload.origin, direction, spots, wall and wall.Distance)
	if index and distance then
		landHit(up[index], payload.origin + direction * distance, id)
	end
end

local function launchLob(t: number, root: BasePart)
	local thrower = lobber
	if thrower == nil then
		return
	end
	play(thrower, "Throw")
	local from = thrower.model:GetPivot().Position + Vector3.yAxis * (AIM.Dummy.height + 1)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local floor = Workspace:Raycast(root.Position, Vector3.yAxis * -20, params)
	local ground = if floor then floor.Position else root.Position - Vector3.yAxis * 3
	local to = ground + Vector3.yAxis * 0.5 -- the ball lands on the floor where the player stood
	local template = asset("FoamBall")
	local ball: BasePart
	if template and template:IsA("BasePart") then
		ball = template:Clone()
	else
		local part = Instance.new("Part")
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one
		part.Color = UiStyle.World.CreamFloor
		ball = part
	end
	quiet(ball)
	ball.Position = from
	ball.Parent = Workspace
	-- The landing spot, shown for the whole flight: where not to stand.
	local marker = Instance.new("Part")
	marker.Shape = Enum.PartType.Cylinder
	marker.Size = Vector3.new(0.1, 4, 4)
	marker.Color = UiStyle.World.BerryMilk
	marker.Material = Enum.Material.Neon
	marker.Transparency = 0.45
	quiet(marker)
	marker.CFrame = CFrame.new(ground + Vector3.yAxis * 0.05) * CFrame.Angles(0, 0, math.rad(90))
	marker.Parent = Workspace
	lob = {
		launchedAt = t,
		landsAt = t + RangeRules.LOB_SECONDS,
		from = from,
		to = to,
		ball = ball,
		marker = marker :: BasePart, -- Part to BasePart? needs the cast in a table literal
		counted = false,
	}
end

local function near(spots: { BasePart }, position: Vector3): boolean
	for _, spot in spots do
		if ((spot.Position - position) * Vector3.new(1, 0, 1)).Magnitude <= PAD_RADIUS then
			return true
		end
	end
	return false
end

local function update(dt: number)
	local t = now()
	clock += dt
	for _, target in targets do
		if not target.up and t >= target.upAt then
			standUp(target)
		end
	end
	local camera = Workspace.CurrentCamera
	if camera then
		RangeLook.moveMirrors(mirrors, camera.CFrame.Position)
	end
	local root = rootPart()
	local s = strafer
	if s and #track == 2 then
		local a, b = track[1].Position, track[2].Position
		local spot = a:Lerp(b, RangeRules.strafeAlpha(clock)) - Vector3.yAxis * (track[1].Size.Y / 2)
		local face = if root then Vector3.new(root.Position.X, spot.Y, root.Position.Z) else spot - Vector3.zAxis
		s.model:PivotTo(if (face - spot).Magnitude > 0.1 then CFrame.lookAt(spot, face) else CFrame.new(spot))
	end
	local l = lob
	local ball = if l then l.ball else nil
	if l and ball then
		local alpha = math.clamp((t - l.launchedAt) / RangeRules.LOB_SECONDS, 0, 1)
		ball.Position = RangeRules.lobPosition(l.from, l.to, alpha)
		if alpha >= 1 then
			clearLob()
			nextLobAt = t + RangeRules.LOB_EVERY
		end
	end
	if root then
		local thrower = lobber
		if thrower then
			local at = thrower.model:GetPivot().Position
			local face = Vector3.new(root.Position.X, at.Y, root.Position.Z)
			if (face - at).Magnitude > 0.1 then
				thrower.model:PivotTo(CFrame.lookAt(at, face))
			end
			local flying = lob ~= nil and lob.ball ~= nil
			if not flying and t >= nextLobAt and (at - root.Position).Magnitude <= RangeRules.LOB_REACH then
				launchLob(t, root)
			end
		end
		local padNow = near(pads, root.Position)
		if padNow and not onPad then
			test = RangeRules.newTest(t)
			for _, target in targets do
				standUp(target)
			end
		end
		onPad = padNow
		local exitNow = near(exits, root.Position)
		if exitNow and not onExit then
			RangeEntry.leave()
		end
		onExit = exitNow
	end
	if test and not test.over and view then
		RangeView.setTime(view, RangeRules.formatTime(t - test.startedAt)) -- the live timer
	end
end

local function onDodged(payload: any)
	local l = lob
	if l and typeof(payload) == "table" and payload.combatantId == player.UserId then
		local at = if typeof(payload.startedAt) == "number" then payload.startedAt else now()
		if not l.counted and RangeRules.dodgeCounts(at, l.launchedAt, l.landsAt) then
			l.counted = true
			stats.dodges += 1
			refresh()
		end
	end
end

-- Spawns a model on every spot with `tag`, now and as spots stream in. A spot is handled once: one that streams
-- out and back in keeps the model it already has (the models are local, so they never stream out).
local function eachSpot(tag: string, add: (BasePart) -> (), hide: boolean?)
	local seen: { [Instance]: true } = {}
	local function try(spot: Instance)
		if hide and spot:IsA("BasePart") then
			-- every time, since a streamed-in copy loses local changes
			quiet(spot)
			spot.Transparency = 1
		end
		if spot:IsA("BasePart") and not seen[spot] then
			seen[spot] = true
			add(spot)
		end
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(try)
	for _, spot in CollectionService:GetTagged(tag) do
		try(spot)
	end
end

local started = false

local function begin()
	if started then
		return
	end
	started = true
	local playerGui = player:WaitForChild("PlayerGui")
	local v = RangeView.new(playerGui, reset)
	view = v
	local function rescale()
		RangeView.applyScale(v, v.gui.AbsoluteSize)
	end
	v.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()
	v.gui.Enabled = true
	local function showFar()
		RangeView.setFar(v, CardText.farLine(heldWeapon()))
	end
	player:GetAttributeChangedSignal("Weapon"):Connect(showFar)
	showFar()

	eachSpot("RangeTarget", function(spot)
		table.insert(targets, spawnTarget("Board", footing(spot)))
	end, true)
	eachSpot("RangeMiniTarget", function(spot)
		table.insert(targets, spawnTarget("Mini", footing(spot)))
	end, true)
	eachSpot("RangeDummyTrack", function(spot)
		table.insert(track, spot)
		if #track == 2 and strafer == nil then
			local buddy = spawnTarget("Dummy", footing(spot))
			strafer = buddy
			local lines = RangeLook.addSpeedLines(buddy.model)
			local function showLines()
				for _, line in lines do
					line.Enabled = not GuiService.ReducedMotionEnabled
				end
			end
			GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(showLines)
			showLines()
		end
	end, true)
	eachSpot("RangeShine", function(spot)
		table.insert(mirrors, RangeLook.addMirror(spot, Workspace))
	end)
	eachSpot("RangeTestPad", function(spot)
		table.insert(pads, spot)
	end)
	eachSpot("RangeExit", function(spot)
		table.insert(exits, spot)
	end)
	eachSpot("RangeLobber", function(spot)
		if lobber == nil then
			lobber = spawnTarget("Dummy", footing(spot))
		end
	end, true)

	local context = Instance.new("InputContext")
	context.Name = "PracticeRange"
	local action = Instance.new("InputAction")
	action.Name = "Reset"
	action.Type = Enum.InputActionType.Bool
	for _, key in { Enum.KeyCode.T, Enum.KeyCode.ButtonL3 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Parent = context
	context.Parent = player:WaitForChild("PlayerScripts")
	action.Pressed:Connect(reset)

	FxController.onShot = onShot
	AimController.practiceTargets = function() -- auto-fire on touch shoots at them like at players in a match
		local aims: { [Model]: Vector3 } = {}
		for _, target in standing() do
			aims[target.model] = centreOf(target)
		end
		return aims
	end
	RunService.RenderStepped:Connect(update)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		Remotes.Dodged.OnClientEvent:Connect(onDodged)
	end)
	refresh()
end

-- Starts once the first range target spot exists: only the range place has them, so nothing runs elsewhere.
function RangeController.start()
	if #CollectionService:GetTagged("RangeTarget") > 0 then
		begin()
	else
		CollectionService:GetInstanceAddedSignal("RangeTarget"):Once(begin)
	end
end

return RangeController
