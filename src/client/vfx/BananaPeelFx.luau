--!strict
-- Banana Drop's peel as everyone sees it (#28). The server drops a plain yellow block and decides who slips on it
-- (server/Movement/BananaPeels); each client hides that block and draws the banana of the card's picture in its place,
-- a little smaller than the area that trips you, with its face to this player's camera.
--   * The block goes: a body near it that has just begun to spin (`SpinEndsAt`) stepped on it, so the peel shoots out
--     from under them and stars circle their head. Not over one you look out of: that view turns already. Otherwise its
--     time was up. One dropped right under somebody comes and goes in one server step, so no block of it ever gets here:
--     then the spin alone throws one out from under their feet.
--   * No model yet, or it can't load: the block stays in sight. A trap is never invisible.
--   * Parts are used again, touch nothing, and nothing runs while every peel lies still.
-- Spec: tests/unit/client/vfx/BananaPeelFx.spec.luau. The model and its picture: tools/art/cards/banana_peel.py

local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)
local Fighters = require(script.Parent.Parent.Fighters)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local BananaPeelLook = require(script.Parent.BananaPeelLook)
local MelonHead = require(script.Parent.MelonHead)
local HazardFx = require(script.Parent.HazardFx)
local HitFeel = require(script.Parent.HitFeel)
local VfxWarm = require(script.Parent.VfxWarm)

local BananaPeelFx = {}

-- Uploaded for this game, owned by the group (third_party/LICENSES.md). `middle`: of the mesh, from the point it stands on
export type Art = { mesh: string, picture: string, middle: Vector3 }
local PICTURE = "rbxassetid://124610073909683"
BananaPeelFx.Peel = table.freeze({
	mesh = "rbxassetid://79879266734764",
	picture = PICTURE,
	middle = Vector3.new(-0.042, 0.902, -0.016),
}) :: Art
BananaPeelFx.Star =
	table.freeze({ mesh = "rbxassetid://79625832632587", picture = PICTURE, middle = Vector3.new(0, 0.053, 0) }) :: Art

local FOLDER, BLOCKS = "BananaPeelFx", "BananaPeels" -- the second is the server's
local TURN = CFrame.Angles(0, math.pi, 0) -- the model's face looks along +Z
local TRIES, RETRY = 5, 4 -- times to load the models, seconds between
local REACH = 12 -- studs: your own body is ahead of the server's by your ping, and a dash is fast
local DROPPED = 20 -- studs, for the same reason: a whole dash (about 16) and a few steps
local FIND = 0.2 -- seconds the spin may come after the peel is gone
local ALONE = 0.05 -- seconds a spin waits for the peel it came from, which goes in the same server step
local SMALLER = 0.8 -- of the model: at full size, as wide as the area that trips you, it looked too big (playtest)
local HIPS = 3 -- studs from a body's root to the floor
local OWN = 3 -- studs from your camera to a peel under your own feet, at most

type Peel = {
	part: BasePart,
	stand: CFrame, -- on the floor, its face along -Z
	from: number,
	leftAt: number?,
	slipped: boolean?,
}
type Dizzy = { body: Model, from: number, endsAt: number, stars: { BasePart } }

local connections: { RBXScriptConnection } = {}
local models: { Peel: BasePart, Star: BasePart }? = nil
local folder: Folder? = nil
local spare: { [string]: { BasePart } } = {}
local lying: { [BasePart]: Peel } = {} -- by the server's block
local leaving: { Peel } = {}
local dizzy: { Dizzy } = {}
local spun: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any -- the last spin of each body with a peel
local bodies: { [Model]: { RBXScriptConnection } } = {} -- in the world now
local running: RBXScriptConnection? = nil
local stopWarm: (() -> ())? = nil

local function make(art: Art): BasePart
	local part =
		AssetService:CreateMeshPartAsync(Content.fromUri(art.mesh), { CollisionFidelity = Enum.CollisionFidelity.Box })
	part.TextureID = art.picture
	return part
end

local function take(name: "Peel" | "Star"): BasePart?
	local free = spare[name]
	local before = if free then table.remove(free) else nil
	if before then
		before.Transparency = 0
		return before
	elseif models == nil then
		return nil
	end
	local part = (models :: any)[name]:Clone() :: BasePart
	part.Name = name
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.new(1, 1, 1)
	part.Parent = folder
	return part
end

local function putBack(part: BasePart)
	part.Transparency = 1
	spare[part.Name] = spare[part.Name] or {}
	table.insert(spare[part.Name], part)
end

local function place(name: "Peel" | "Star", part: BasePart, frame: CFrame, wide: number, tall: number)
	local size = Vector3.new(wide, tall, wide)
	part.Size = (models :: any)[name].Size * size
	part.CFrame = frame * CFrame.new((BananaPeelFx[name] :: Art).middle * size)
end

local function placePeel(peel: Peel, pose: BananaPeelLook.Pose)
	local wide, tall = pose.wide * SMALLER, pose.tall * SMALLER
	-- It turns over round its own middle, not round the floor
	local middle = Vector3.yAxis * BananaPeelFx.Peel.middle.Y * tall
	local frame = peel.stand
		* CFrame.new(0, pose.up, -pose.along)
		* CFrame.new(middle)
		* CFrame.Angles(math.rad(-pose.pitch), 0, 0)
		* CFrame.new(-middle)
	place("Peel", peel.part, frame * TURN, wide, tall)
end

local function flat(direction: Vector3): Vector3
	local level = direction * Vector3.new(1, 0, 1)
	return if level.Magnitude > 0.01 then level.Unit else -Vector3.zAxis
end

-- Whether another peel that just went lies nearer to `at` than `away`.
local function nearerPeel(at: Vector3, away: number): boolean
	for _, other in leaving do
		if other.slipped == nil and (at - other.stand.Position).Magnitude < away then
			return true
		end
	end
	return false
end

-- Whoever just began to spin nearest to `point`, and until when.
local function slipper(point: Vector3): (Model?, BasePart?, number)
	local now = Workspace:GetServerTimeNow()
	local found: Model?, foundRoot: BasePart?, ends, nearest = nil, nil, 0, REACH
	for body in bodies do
		local endsAt = body:GetAttribute("SpinEndsAt")
		local root = body:FindFirstChild("HumanoidRootPart")
		if SpinRules.isSpinning(endsAt, now) and spun[body] ~= endsAt and root and root:IsA("BasePart") then
			local away = (root.Position - point).Magnitude
			if away < nearest and not nearerPeel(root.Position, away) then
				found, foundRoot, ends, nearest = body, root, endsAt :: number, away
			end
		end
	end
	return found, foundRoot, ends
end

-- Which way a peel shoots out from under a body: seen from the side, so the hop reads and never comes at your face.
-- To the left, away from your gun, unless they look to the right. The way you look when it is that close: under
-- yourself, under whoever you look out of, or under somebody right in front of you.
local function outWay(from: Vector3, facing: Vector3): Vector3
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return facing
	end
	local view = (from - camera.CFrame.Position) * Vector3.new(1, 0, 1)
	if view.Magnitude < OWN then
		return flat(camera.CFrame.LookVector)
	end
	local side = view.Unit:Cross(Vector3.yAxis)
	return if side:Dot(facing) > 0.3 then side else -side
end

local function stepLeaving(peel: Peel, now: number, calm: boolean): boolean
	if peel.slipped == nil then
		local body, root, endsAt = slipper(peel.stand.Position)
		local leftAt = peel.leftAt :: number
		if body and root then
			spun[body] = endsAt
			peel.slipped, peel.leftAt = true, now
			if not calm then -- it only shrinks where it lies
				local at = peel.stand.Position
				peel.stand = CFrame.lookAlong(at, outWay(at, flat(root.CFrame.LookVector)))
			end
			if Players.LocalPlayer == nil or body ~= Players.LocalPlayer.Character then
				local stars = {}
				for _ = 1, BananaPeelLook.STARS do
					table.insert(stars, take("Star") :: BasePart)
				end
				table.insert(dizzy, { body = body, from = now, endsAt = endsAt, stars = stars })
				HazardFx.sound("BananaSlip", root.Position, HitFeel.OTHER_VOLUME)
			else
				Sfx.play("BananaSlip")
			end
		elseif now >= leftAt + FIND then
			peel.slipped, peel.leftAt = false, leftAt + FIND
		else
			return true
		end
	end
	local t = now - peel.leftAt :: number
	local pose = if peel.slipped then BananaPeelLook.slip(t, calm) else BananaPeelLook.gone(t)
	if pose then
		placePeel(peel, pose)
	end
	return pose ~= nil
end

local function stepDizzy(one: Dizzy, now: number, calm: boolean): boolean
	local head = one.body:FindFirstChild("Head")
	local left = one.endsAt - Workspace:GetServerTimeNow()
	if
		left <= 0
		or one.body:GetAttribute("Ragdolled") == true -- a knockout has stars of its own
		or not one.body:IsDescendantOf(Workspace)
		or not (head and head:IsA("BasePart"))
		or head.LocalTransparencyModifier >= 1 -- Spectate hides whoever you look out of
	then
		return false
	end
	local camera = Workspace.CurrentCamera
	local facing = if camera then camera.CFrame.Rotation else CFrame.identity
	local big = MelonHead.scaleOf(one.body:GetAttribute(MelonHead.ATTRIBUTE))
	for i, part in one.stars do
		local star = BananaPeelLook.star(i, now - one.from, left, calm)
		place("Star", part, CFrame.new(head.Position + star.at * big) * facing, star.size, star.size)
	end
	return true
end

-- Draws everything that moves as it is at `now` (os.clock time). Returns whether anything still moves.
function BananaPeelFx.step(now: number): boolean
	local calm = GuiService.ReducedMotionEnabled
	local moving = false
	for _, peel in lying do
		if peel.from > -math.huge then
			local t = now - peel.from
			placePeel(peel, BananaPeelLook.land(t, calm))
			if t >= BananaPeelLook.LAND then
				peel.from = -math.huge -- lies still from here on
			else
				moving = true
			end
		end
	end
	for i = #leaving, 1, -1 do
		if stepLeaving(leaving[i], now, calm) then
			moving = true
		else
			putBack(leaving[i].part)
			table.remove(leaving, i)
		end
	end
	for i = #dizzy, 1, -1 do
		if stepDizzy(dizzy[i], now, calm) then
			moving = true
		else
			for _, star in dizzy[i].stars do
				putBack(star)
			end
			table.remove(dizzy, i)
		end
	end
	return moving
end

local function run()
	if running == nil then
		running = RunService.Heartbeat:Connect(function()
			if not BananaPeelFx.step(os.clock()) and running then
				running:Disconnect()
				running = nil
			end
		end)
	end
end

-- Whether whoever dropped `block` is still beside it. If not, it lay there before: it came into view, or the model did.
local function justDropped(block: BasePart): boolean
	local owner = block:GetAttribute("Owner")
	local body = if type(owner) == "number" then Fighters.find(owner) else nil
	local root = body and body:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	return ((root.Position - block.Position) * Vector3.new(1, 0, 1)).Magnitude < DROPPED -- a jump may be high above it
end

-- Draws a peel in place of the server's block.
local function adopt(block: Instance)
	if not block:IsA("BasePart") or lying[block] then
		return
	end
	local part = take("Peel")
	if part == nil then
		return
	end
	block.LocalTransparencyModifier = 1
	local foot = block.Position - Vector3.yAxis * block.Size.Y / 2
	local camera = Workspace.CurrentCamera
	local toCamera = flat(if camera then camera.CFrame.Position - foot else -Vector3.zAxis)
	local falls = justDropped(block)
	local from = if falls then os.clock() else -math.huge
	local peel: Peel = { part = part, stand = CFrame.lookAlong(foot, toCamera), from = from }
	lying[block] = peel
	placePeel(peel, BananaPeelLook.land(if falls then 0 else BananaPeelLook.LAND, GuiService.ReducedMotionEnabled))
	if falls then
		run()
		task.delay(BananaPeelLook.FALL, function()
			if lying[block] == peel then
				HazardFx.sound("BananaPlop", foot)
			end
		end)
	end
end

local function leave(block: Instance)
	local peel = lying[block :: any]
	if peel then
		lying[block :: any] = nil
		peel.leftAt = os.clock()
		table.insert(leaving, peel)
		run()
	end
end

local function watch(blocks: Instance)
	if blocks.Name == BLOCKS then
		table.insert(connections, blocks.ChildAdded:Connect(adopt))
		table.insert(connections, blocks.ChildRemoved:Connect(leave))
		for _, block in blocks:GetChildren() do
			adopt(block)
		end
	end
end

-- A spin no peel here was the reason for.
local function onSpin(body: Model)
	local mine = folder
	task.wait(ALONE)
	if folder ~= mine then
		return
	end
	BananaPeelFx.step(os.clock()) -- after a long frame this comes before the step that gives the spin to its peel
	local endsAt = body:GetAttribute("SpinEndsAt")
	local root = body:FindFirstChild("HumanoidRootPart")
	if
		spun[body] == endsAt
		or not SpinRules.isSpinning(endsAt, Workspace:GetServerTimeNow())
		or not (root and root:IsA("BasePart"))
	then
		return
	end
	local part = take("Peel")
	if part then
		local foot = root.Position - Vector3.yAxis * HIPS
		table.insert(leaving, { part = part, stand = CFrame.new(foot), from = -math.huge, leftAt = os.clock() })
		run()
	end
end

local function unwatchBody(body: Model)
	local watching = bodies[body]
	bodies[body] = nil
	if watching then
		for _, c in watching do
			c:Disconnect()
		end
	end
end

local function watchBody(body: Model)
	if not bodies[body] then
		bodies[body] = {
			body:GetAttributeChangedSignal("SpinEndsAt"):Connect(function()
				onSpin(body)
			end),
			-- An old body may only be unparented, not destroyed: held on to, they pile up with every knockout
			body.AncestryChanged:Connect(function()
				if body.Parent == nil then
					unwatchBody(body)
				end
			end),
		}
	end
end

local function watchPlayer(player: Player)
	table.insert(connections, player.CharacterAdded:Connect(watchBody))
	if player.Character then
		watchBody(player.Character)
	end
end

-- A mesh drawn for the first time comes late (VfxWarm): draws them low in view, too small to see, until that is over.
local function drawFirst(parts: { BasePart })
	local playerGui = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		local mine = folder
		ContentProvider:PreloadAsync(parts :: { any }) -- first: the warm-up doesn't wait for a slow download
		if folder ~= mine then
			return -- stopped meanwhile
		end
		stopWarm = VfxWarm.start(playerGui, {}, {}, parts :: { any })
		task.wait(VfxWarm.SECONDS)
	end
end

local function load(makeModel: (Art) -> BasePart, drawOnce: ({ BasePart }) -> ())
	local mine = connections
	for _ = 1, TRIES do
		local ok, peel, star = pcall(function()
			return makeModel(BananaPeelFx.Peel), makeModel(BananaPeelFx.Star)
		end)
		if connections ~= mine then
			return -- stopped meanwhile
		elseif ok then
			drawOnce({ peel, star })
			if connections ~= mine then
				return
			end
			models = { Peel = peel, Star = star }
			local blocks = Workspace:FindFirstChild(BLOCKS)
			for _, block in (if blocks then blocks:GetChildren() else {}) :: { Instance } do
				adopt(block)
			end
			return
		end
		task.wait(RETRY)
		if connections ~= mine then
			return
		end
	end
	warn("[BananaPeelFx] no peel model, the server's yellow blocks stay in sight")
end

-- `makeModel` and `drawOnce`: only for the spec.
function BananaPeelFx.start(makeModel: ((Art) -> BasePart)?, drawOnce: (({ BasePart }) -> ())?)
	if folder then
		return
	end
	local made = Instance.new("Folder")
	made.Name = FOLDER
	made.Parent = Workspace
	folder = made
	connections = {
		Workspace.ChildAdded:Connect(function(child)
			watch(child)
			if child:IsA("Model") and Players:GetPlayerFromCharacter(child) then
				watchBody(child) -- streamed out and back
			end
		end),
		Players.PlayerAdded:Connect(watchPlayer),
	}
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Fighters.watchBots(connections, function(_id, body)
		watchBody(body)
	end)
	local blocks = Workspace:FindFirstChild(BLOCKS)
	if blocks then
		watch(blocks)
	end
	task.spawn(load, makeModel or make, drawOnce or drawFirst)
end

function BananaPeelFx.stop()
	for _, c in connections do
		c:Disconnect()
	end
	connections = {}
	for body in bodies do
		unwatchBody(body)
	end
	if running then
		running:Disconnect()
		running = nil
	end
	if stopWarm then
		stopWarm()
		stopWarm = nil
	end
	for block in lying do
		block.LocalTransparencyModifier = 0
	end
	table.clear(lying)
	table.clear(leaving)
	table.clear(dizzy)
	table.clear(spare)
	models = nil
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return BananaPeelFx
