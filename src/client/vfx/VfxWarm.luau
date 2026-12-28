--!strict
-- Gets short effects' pictures on screen in time. PreloadAsync only downloads a picture: it still takes about 0.3 s to
-- appear the first time it is drawn, longer than most of a hit effect, so the first one of a match plays without its
-- pictures (seen in Studio, #115). So each picture is drawn once at the start, too small and faint to see.
-- Labels and particles load apart: a picture a ParticleEmitter uses goes in `sprites`, one a GUI uses in `labels`.
-- A mesh is as late, and a shot has landed by then: the first one flew without its food (#311). Those go in `shapes`.
-- Spec: tests/unit/client/vfx/VfxWarm.spec.luau

local ContentProvider = game:GetService("ContentProvider")
local Workspace = game:GetService("Workspace")

local VfxWarm = {}

VfxWarm.GUI_NAME = "FxWarm"
VfxWarm.SECONDS = 3 -- how long the sprites and shapes are drawn for
-- shortcut: a picture that takes longer than this to download is drawn too early to help, raise it if slow phones show that
VfxWarm.WAIT = 10
local PER_FRAME = 4 -- shapes brought in each frame: 123 at once was one frame of 86 ms on a PC (Studio, #311)
local DEPTH = 5 -- studs from the camera

-- In view, or it isn't drawn, but low and off the crosshair: in the Practice Range no menu covers it.
local function ahead(camera: Camera): Vector3
	-- studs, half the view's height; no more than at 70, or a wide view puts them under the floor
	local half = DEPTH * math.tan(math.rad(math.min(camera.FieldOfView, 70) / 2))
	return camera.CFrame * Vector3.new(0, -0.75 * half, -DEPTH)
end

local function label(id: string): ImageLabel
	local image = Instance.new("ImageLabel") -- also what PreloadAsync needs: it can't tell what a bare id is
	image.Image = id
	image.Size = UDim2.fromOffset(2, 2)
	image.BackgroundTransparency = 1
	image.ImageTransparency = 0.99
	return image
end

local function sprite(id: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = id
	emitter.Enabled = false
	emitter.Speed = NumberRange.new(0)
	emitter.Lifetime = NumberRange.new(VfxWarm.SECONDS)
	emitter.Size = NumberSequence.new(0.05)
	emitter.Transparency = NumberSequence.new(0.98)
	emitter.LockedToPart = true
	return emitter
end

-- Solid: a nearly see-through copy did not help (Studio, #311).
local function speck(shape: BasePart): BasePart
	local copy = shape:Clone()
	copy.Size *= 0.03 / copy.Size.Magnitude
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.CastShadow = false
	return copy
end

-- Warms the pictures (empty ids are skipped) under `playerGui`, and the parts among `shapes`. Returns at once; call the
-- result to stop and clean up.
function VfxWarm.start(playerGui: Instance, labels: { string }, sprites: { string }, shapes: { Instance }?): () -> ()
	local gui = Instance.new("ScreenGui")
	gui.Name = VfxWarm.GUI_NAME
	gui.ResetOnSpawn = false
	local spot = Instance.new("Attachment")
	spot.Name = VfxWarm.GUI_NAME
	local specks = Instance.new("Folder")
	specks.Name = VfxWarm.GUI_NAME
	local copies: { BasePart } = {}
	local downloads: { Instance } = {}
	for _, id in labels do
		if id ~= "" then
			local image = label(id)
			image.Parent = gui -- stays, so the picture isn't dropped again
			table.insert(downloads, image)
		end
	end
	for _, id in sprites do
		if id ~= "" then
			sprite(id).Parent = spot
			table.insert(downloads, label(id))
		end
	end
	for _, shape in (shapes or {}) :: { Instance } do
		if shape:IsA("BasePart") then
			local copy = speck(shape)
			table.insert(copies, copy)
			table.insert(downloads, copy)
		end
	end
	gui.Parent = playerGui

	local stopped = false
	task.spawn(function()
		-- PreloadAsync may never return (on the server in Studio's Play it doesn't), and one stuck picture must not cost
		-- the others their warm-up.
		local done = false
		task.spawn(function()
			ContentProvider:PreloadAsync(downloads)
			done = true
		end)
		local giveUp = os.clock() + VfxWarm.WAIT
		while not (done or stopped) and os.clock() < giveUp do
			task.wait()
		end
		if stopped then
			return
		end
		spot.Parent = Workspace.Terrain
		specks.Parent = Workspace
		local ends = os.clock() + VfxWarm.SECONDS
		local emitted = false
		local shown = 0
		while not stopped and os.clock() < ends do
			local camera = Workspace.CurrentCamera
			if camera then
				spot.WorldPosition = ahead(camera)
				if shown < #copies then
					shown = math.min(shown + PER_FRAME, #copies)
					ends = os.clock() + VfxWarm.SECONDS -- the last ones get their time too, also at a low frame rate
				end
				for i = 1, shown do
					copies[i].Position = spot.WorldPosition
					copies[i].Parent = specks
				end
				if not emitted then
					emitted = true
					for _, emitter in spot:GetChildren() do
						(emitter :: ParticleEmitter):Emit(1)
					end
				end
			end
			task.wait()
		end
		spot:Destroy()
		specks:Destroy()
	end)
	return function()
		stopped = true
		gui:Destroy()
		spot:Destroy()
		specks:Destroy()
	end
end

return VfxWarm
