--!strict
-- Gets short effects' pictures on screen in time. PreloadAsync only downloads a picture: it still takes about 0.3 s to
-- appear the first time it is drawn, longer than most of a hit effect, so the first one of a match plays without its
-- pictures (seen in Studio, #115). So each picture is drawn once at the start, too small and faint to see.
-- Labels and particles load apart: a picture a ParticleEmitter uses goes in `sprites`, one a GUI uses in `labels`.
-- Spec: tests/unit/client/vfx/VfxWarm.spec.luau

local ContentProvider = game:GetService("ContentProvider")
local Workspace = game:GetService("Workspace")

local VfxWarm = {}

VfxWarm.GUI_NAME = "FxWarm"
VfxWarm.SECONDS = 3 -- how long the sprites are drawn for
-- shortcut: a picture that takes longer than this to download is drawn too early to help, raise it if slow phones show that
VfxWarm.WAIT = 10
local AHEAD = Vector3.new(0, 0, -5) -- studs from the camera: only what is in view gets drawn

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

-- Warms the pictures (empty ids are skipped) under `playerGui`. Returns at once; call the result to stop and clean up.
function VfxWarm.start(playerGui: Instance, labels: { string }, sprites: { string }): () -> ()
	local gui = Instance.new("ScreenGui")
	gui.Name = VfxWarm.GUI_NAME
	gui.ResetOnSpawn = false
	local spot = Instance.new("Attachment")
	spot.Name = VfxWarm.GUI_NAME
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
		local ends = os.clock() + VfxWarm.SECONDS
		local emitted = false
		while not stopped and os.clock() < ends do
			local camera = Workspace.CurrentCamera
			if camera then
				spot.WorldPosition = camera.CFrame * AHEAD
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
	end)
	return function()
		stopped = true
		gui:Destroy()
		spot:Destroy()
	end
end

return VfxWarm
