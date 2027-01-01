--!strict
-- Pop Quiz (#451), a knockout effect from the shop: whoever its owner knocks out flashes, is one giant kernel for a
-- moment and bursts into popcorn, on every screen. Looks only, on this client: the server's limp body stays where it is, nobody sees it any more.
--   play(model, eye, detail, still, parent)   Knockout calls it in place of the confetti; the shop's preview calls it
--                                             with its own `parent` and a fresh `model` each time: a body stays
--                                             hidden. False: it can't play, so show the normal one.
--   * Only 3D pieces, no particles: a ViewportFrame draws those, so the shop shows exactly what a match shows. Only the
--     flash on the body is a Highlight, which a ViewportFrame leaves out.
--   * Parts are used again, touch nothing, and nothing runs while no popcorn flies.
-- PopQuizLook holds the times and the motion.
-- Spec: tests/unit/client/vfx/PopQuizFx.spec.luau

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MeshArt = require(script.Parent.MeshArt)
local PopQuizLook = require(script.Parent.PopQuizLook)
local VfxBudget = require(script.Parent.VfxBudget)

local PopQuizFx = {}

PopQuizFx.FOLDER = "PopQuizFx"
-- Our own models (tools/art/shop/pop_quiz.py). "" until they are uploaded: then the normal knockout plays.
local PICTURE = ""
PopQuizFx.Art = {
	KernelA = { mesh = "", picture = PICTURE },
	KernelB = { mesh = "", picture = PICTURE },
	KernelC = { mesh = "", picture = PICTURE },
	Crumb = { mesh = "", picture = PICTURE },
	PopStar = { mesh = "", picture = PICTURE },
} :: { [string]: MeshArt.Art }

local BURSTS = 3 -- at once; a fourth is a normal knockout
local HIPS = 3 -- studs from a body's root to the floor
local BEHIND = 1.2 -- studs the star is behind the body's middle
local CHEST = 3.95 -- studs
local FLASH = Color3.fromRGB(255, 244, 196)
local SLOW = 0.05 -- seconds: the most one frame may move a burst on
local LINGER = 0.04 -- seconds the flash outlasts the body: a slow frame still draws a body that was just hidden

type Burst = {
	model: Model,
	frame: CFrame, -- the feet, +Z toward whoever watches
	from: number, -- `clock` time
	still: boolean,
	mirrored: boolean,
	hidden: boolean,
	pieces: { [number]: BasePart },
	star: BasePart?,
}

local folder: Folder? = nil
local models: { [string]: BasePart }? = nil
local spare: { [string]: { BasePart } } = {}
local bursts: { Burst } = {}
local flash: Highlight? = nil
local running: RBXScriptConnection? = nil
local clock = 0 -- seconds, by frames of at most SLOW
local mirrored = false -- every second burst goes the other way round

local function take(name: string, parent: Instance): BasePart
	local free = spare[name]
	local part = if free and #free > 0
		then table.remove(free) :: BasePart
		else (models :: { [string]: BasePart })[name]:Clone()
	part.Transparency = 0
	part.Parent = parent
	return part
end

local function putBack(part: BasePart)
	if part.Parent == nil then
		return -- destroyed with the shop's preview
	end
	part.Transparency = 1
	part.Parent = folder
	spare[part.Name] = spare[part.Name] or {}
	table.insert(spare[part.Name], part)
end

-- For good: a body is only ever knocked out once. Nobody bumps into what they can't see, and no aim stops at it. Your own
-- body stays solid: this client moves it, and it would fall through the floor.
local function hide(model: Model)
	local mine = Players.LocalPlayer ~= nil and Players.LocalPlayer.Character == model
	local function out(item: Instance)
		if item:IsA("BasePart") and not mine then
			item.CanCollide = false
			item.CanQuery = false
		end
		if item:IsA("BasePart") or item:IsA("Decal") then
			(item :: any).LocalTransparencyModifier = 1
		end
	end
	for _, item in model:GetDescendants() do
		out(item)
	end
	model.DescendantAdded:Connect(out) -- a hat that loads late
end

local function unflash(model: Model)
	if flash and flash.Adornee == model then
		flash.Enabled = false
		flash.Adornee = nil
	end
end

local function finish(burst: Burst)
	for _, part in burst.pieces do
		putBack(part)
	end
	if burst.star then
		putBack(burst.star)
	end
	unflash(burst.model)
end

local function draw(burst: Burst): boolean
	local t = clock - burst.from
	if t >= (if burst.still then PopQuizLook.CALM else PopQuizLook.LIFE) then
		return false
	end
	if not burst.hidden and (burst.still or t >= PopQuizLook.BODY) then
		burst.hidden = true
		hide(burst.model)
	end
	if t >= PopQuizLook.BODY + LINGER then
		unflash(burst.model)
	end
	for i, part in burst.pieces do
		local pose, size = PopQuizLook.piece(i, if burst.still then PopQuizLook.CLEAREST else t)
		part.Size = (models :: { [string]: BasePart })[part.Name].Size * math.max(size, 0.01)
		part.CFrame = burst.frame * (if burst.mirrored then CFrame.new(-2 * pose.X, 0, 0) * pose else pose)
	end
	local star = burst.star
	if star then
		local reach = PopQuizLook.star(t)
		if reach then
			star.Size = (models :: { [string]: BasePart }).PopStar.Size * reach
			star.CFrame = burst.frame * CFrame.new(0, CHEST, -BEHIND)
		else
			burst.star = nil
			putBack(star)
		end
	end
	return true
end

-- Draws every burst `dt` seconds on. A knockout can freeze a weak phone for half a second, as long as the whole burst:
-- such a frame counts as SLOW, or it would swallow the flash and the pop. Returns whether any goes on.
function PopQuizFx.step(dt: number): boolean
	clock += math.min(dt, SLOW)
	for i = #bursts, 1, -1 do
		if not draw(bursts[i]) then
			finish(bursts[i])
			table.remove(bursts, i)
		end
	end
	return #bursts > 0
end

-- `eye`: where it is looked at from. `detail`: VfxBudget's. `still`: Reduced Motion.
function PopQuizFx.play(model: Model, eye: Vector3?, detail: number?, still: boolean?, parent: Instance?): boolean
	local root = model:FindFirstChild("HumanoidRootPart")
	local home = folder
	if models == nil or home == nil or not (root and root:IsA("BasePart")) or #bursts >= BURSTS then
		return false -- the normal knockout then
	end
	local feet = root.Position - Vector3.yAxis * HIPS
	local toward = ((eye or feet + Vector3.zAxis) - feet) * Vector3.new(1, 0, 1)
	mirrored = not mirrored
	local burst: Burst = {
		model = model,
		frame = CFrame.lookAt(feet, feet - (if toward.Magnitude > 0.01 then toward else Vector3.zAxis)),
		from = clock,
		still = still == true,
		mirrored = mirrored,
		hidden = false,
		pieces = {},
		star = if still then nil else take("PopStar", parent or home),
	}
	local big = VfxBudget.count(PopQuizLook.BIG, detail or 1)
	local small = VfxBudget.count(PopQuizLook.SMALL, detail or 1)
	for i, piece in PopQuizLook.Pieces do
		if i <= big or (i > PopQuizLook.BIG and i <= PopQuizLook.BIG + small) then
			burst.pieces[i] = take(piece.mesh, parent or home)
		end
	end
	-- shortcut: one Highlight, so of two knockouts in one frame only the second body flashes; both turn into popcorn.
	if flash and not still and parent == nil then
		flash.Adornee = model
		flash.Enabled = true
	end
	table.insert(bursts, burst)
	draw(burst)
	-- RenderStepped exists only on a client; specs run on a server and call step()
	if running == nil and RunService:IsClient() then
		running = RunService.RenderStepped:Connect(function(dt)
			if not PopQuizFx.step(dt) and running then
				running:Disconnect()
				running = nil
			end
		end)
	end
	return true
end

-- `makeModel` and `drawOnce`: only for the spec.
function PopQuizFx.start(makeModel: MeshArt.Make?, drawOnce: MeshArt.DrawOnce?)
	if folder or (makeModel == nil and PICTURE == "") then
		return
	end
	local made = Instance.new("Folder")
	made.Name = PopQuizFx.FOLDER
	made.Parent = Workspace
	folder = made
	local light = Instance.new("Highlight")
	light.FillColor = FLASH
	light.FillTransparency = 0
	light.OutlineColor = UiStyle.Colors.Ink
	light.OutlineTransparency = 0
	light.DepthMode = Enum.HighlightDepthMode.Occluded
	light.Enabled = false
	light.Parent = made
	flash = light
	task.spawn(function()
		local loaded = MeshArt.load(PopQuizFx.Art, makeModel, drawOnce)
		if folder == made then
			models = loaded
		end
	end)
end

function PopQuizFx.stop()
	if running then
		running:Disconnect()
		running = nil
	end
	for _, burst in bursts do
		finish(burst)
	end
	if folder then
		folder:Destroy()
	end
	table.clear(bursts)
	table.clear(spare)
	folder, models, flash = nil, nil, nil
end

return PopQuizFx
