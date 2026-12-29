--!strict
-- Draws the two marks beside the crosshair while a Curse is ready to throw (#109), and finds who it would hit: whoever
-- the gun's own ray is on, no wider. The rules are in CurseAim. Pictures only (no Highlight, no particles), and the
-- three looks differ by shape, not only by colour.
-- Spec: tests/unit/client/ui/CardBar/CurseMark.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Client = script.Parent.Parent.Parent
local Curses = require(Client.Curses)
local Fighters = require(Client.Fighters)
local ShotAim = require(Client.Weapons.ShotAim)
local CurseArt = require(script.Parent.Parent.CurseArt)
local CurseAim = require(script.Parent.CurseAim)

local CurseMark = {}

local REACH = 1000 -- studs the gun aims (BlasterController); past the Curse's range it still finds who is too far
local STEP = "BonkCurseMark"
local PART: { [CurseAim.Look]: string } = { Ready = "ready", CanHit = "hit", Cant = "cant" }

export type Mark = {
	gui: ScreenGui,
	left: ImageLabel,
	right: ImageLabel,
	look: CurseAim.Look?,
	since: number, -- when that look began
}

local function rootOf(model: Model?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The mouse when it is free, as in BlasterController (Studio's third-person test mode only).
local function freeMouse(): Vector2?
	local free = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		and UserInputService.MouseBehavior == Enum.MouseBehavior.Default
	return if free then UserInputService:GetMouseLocation() else nil
end

-- Who the crosshair is on, and their root part; nobody through a wall, and nobody who is out.
function CurseMark.aimed(): (CurseAim.Aimed?, BasePart?)
	local camera, character = Workspace.CurrentCamera, Players.LocalPlayer.Character
	local mine = rootOf(character)
	if not camera or not character or not mine then
		return nil, nil
	end
	local from, look = ShotAim.ray(camera, freeMouse())
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = Workspace:Raycast(from, look * REACH, params)
	local id = if hit then Fighters.of(hit.Instance) else nil
	local model = if id then Fighters.find(id) else nil
	local root = rootOf(model)
	local humanoid = if model then model:FindFirstChildOfClass("Humanoid") else nil
	if not id or not root or not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return { id = id, distance = (root.Position - mine.Position).Magnitude, immune = Curses.immune(id) }, root
end

function CurseMark.new(parent: Instance): Mark
	local gui = Instance.new("ScreenGui")
	gui.Name = "CurseMark"
	-- The whole screen, as the crosshair's (ui/Crosshair): its centre is where the camera looks.
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11 -- with the crosshair, under the hitmarker (12)
	gui.Enabled = false
	local function side(name: string): ImageLabel
		local label = CurseArt.label(name, gui, "ready")
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		return label
	end
	local mark: Mark = { gui = gui, left = side("Left"), right = side("Right"), look = nil, since = 0 }
	gui.Parent = parent
	return mark
end

-- One frame: `centre` is the crosshair on a screen `height` px high, `now` any clock in seconds.
function CurseMark.draw(
	mark: Mark,
	look: CurseAim.Look,
	centre: Vector2,
	height: number,
	body: CurseAim.Body?,
	avoid: CurseAim.Box?,
	now: number,
	still: boolean
)
	if mark.look ~= look then
		mark.look, mark.since = look, now
		CurseArt.set(mark.left, PART[look], look == "Ready")
		CurseArt.set(mark.right, PART[look], look == "CanHit")
	end
	local places = CurseAim.places(look, centre, height, body, avoid)
	local rest = CurseAim.places("Ready", centre, height, nil, nil)
	local t = if look == "CanHit" then CurseAim.slide(now - mark.since, still) else 1
	local function put(label: ImageLabel, at: Vector2?, from: Vector2?)
		label.Visible = at ~= nil
		if at and from then
			local spot = from:Lerp(at, t)
			label.Position = UDim2.fromOffset(spot.X, spot.Y)
			label.Size = UDim2.fromOffset(places.size, places.size)
		end
	end
	put(mark.left, places.left, rest.left)
	put(mark.right, places.right, rest.right)
end

-- Turns the marks on or off. `card`: the raised card, which they stay off.
function CurseMark.show(mark: Mark, on: boolean, card: GuiObject)
	if mark.gui.Enabled == on then
		return
	end
	mark.gui.Enabled = on
	if not on then
		mark.look = nil
		RunService:UnbindFromRenderStep(STEP)
		return
	end
	local function step()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local aimed, root = CurseMark.aimed()
		local screen = mark.gui.AbsoluteSize
		local mouse = freeMouse()
		local centre = mouse or screen / 2
		local body = if root
			then CurseAim.body(
				camera.CFrame:PointToObjectSpace(root.Position),
				screen.X / 2,
				screen.Y,
				camera.FieldOfView
			)
			else nil
		local corner = card.AbsolutePosition - mark.gui.AbsolutePosition
		CurseMark.draw(
			mark,
			CurseAim.look(aimed),
			centre,
			screen.Y,
			body,
			{ min = corner, max = corner + card.AbsoluteSize },
			os.clock(),
			GuiService.ReducedMotionEnabled
		)
	end
	step() -- so it doesn't stand where the last one did for a frame
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 3, step) -- after everything that turns it
end

function CurseMark.destroy(mark: Mark)
	if mark.gui.Enabled then
		RunService:UnbindFromRenderStep(STEP)
	end
	mark.gui:Destroy()
end

return CurseMark
