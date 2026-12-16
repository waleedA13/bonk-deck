--!strict
-- A bot's body (#22): a default R15 rig in its own colours, in `workspace.Bots`, with the attributes clients read
-- (#19): `BotId` (its combatant id, the `victim` / `attacker` in Remotes.Knockout), `DisplayName` and `InRound`.
-- The server owns its physics, and plays its idle and run animations itself (a LocalScript Animate never runs in
-- a model no player owns). An AlignOrientation named `BotFacing` on the root turns it toward a target while it
-- walks (setting the root's CFrame every frame would stop the walk); its attachment is `BotFacingAttachment`.
local Players = game:GetService("Players")

local BotBody = {}

-- Flat, bright body colours (no red, which reads as damage), one per bot slot.
local COLOURS = {
	Color3.fromRGB(255, 196, 61),
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(150, 110, 255),
	Color3.fromRGB(70, 200, 140),
	Color3.fromRGB(255, 140, 200),
	Color3.fromRGB(255, 150, 70),
}

local template: Model? = nil
local building = false
local folder: Folder? = nil

local function botsFolder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local found = workspace:FindFirstChild("Bots")
	local made: Folder = if found and found:IsA("Folder") then found else Instance.new("Folder")
	made.Name = "Bots"
	made.Parent = workspace
	folder = made
	return made
end

-- The rig every bot is cloned from, built once (it yields to load the default avatar); spawns that ask while it
-- builds wait for it. The idle and run Animations move out of the Animate LocalScript (which never runs in a
-- model no player owns) into a `BotAnimations` folder, and the script goes.
local function getTemplate(): Model?
	while building do
		task.wait()
	end
	if template then
		return template
	end
	building = true
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	building = false
	if not ok or model == nil then
		warn(`[Bots] couldn't build the bot rig: {model}`)
		return nil
	end
	-- no health regeneration (GDD), like players (CombatService drops theirs)
	local regen = model:FindFirstChild("Health")
	if regen then
		regen:Destroy()
	end
	local animations = Instance.new("Folder")
	animations.Name = "BotAnimations"
	local animateScript = model:FindFirstChild("Animate")
	for _, name in { "idle", "run" } do
		local holder = animateScript and animateScript:FindFirstChild(name)
		local animation = holder and holder:FindFirstChildOfClass("Animation")
		if animation then
			local copy = animation:Clone()
			copy.Name = name
			copy.Parent = animations
		end
	end
	if animateScript then
		animateScript:Destroy()
	end
	animations.Parent = model
	template = model
	return model
end

-- Plays the rig's own idle and run animations from the server while it stands or moves.
local function animate(model: Model, humanoid: Humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local animations = model:FindFirstChild("BotAnimations")
	local function track(name: string): AnimationTrack?
		local animation = animations and animations:FindFirstChild(name)
		if not animation or not animation:IsA("Animation") then
			return nil
		end
		local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
		return if ok then loaded else nil
	end
	local idle, run = track("idle"), track("run")
	if idle then
		idle.Looped = true
		idle:Play()
	end
	if run then
		run.Looped = true
	end
	humanoid.Running:Connect(function(speed: number)
		if not run then
			return
		end
		if speed > 0.5 and not run.IsPlaying then
			run:Play(0.15)
		elseif speed <= 0.5 and run.IsPlaying then
			run:Stop(0.15)
		end
	end)
end

-- A new body for bot `id` standing at `at`, parented to workspace.Bots. nil if the rig couldn't be built. Yields
-- the first time.
function BotBody.new(id: number, name: string, slot: number, at: CFrame): Model?
	local base = getTemplate()
	if not base then
		return nil
	end
	local model = base:Clone()
	model.Name = name
	model:SetAttribute("BotId", id)
	model:SetAttribute("DisplayName", name)
	model:SetAttribute("InRound", false)
	local colour = COLOURS[(slot - 1) % #COLOURS + 1]
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.Color = colour
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		model:Destroy()
		return nil
	end
	humanoid.DisplayName = name
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	model:PivotTo(at)
	model.Parent = botsFolder()
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "BotFacingAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "BotFacing"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = 1e6
	align.Responsiveness = 35
	align.Enabled = false
	align.Parent = root
	-- the server moves it; no client gets its physics. pcall: this throws once Server Authority is on (week 2)
	pcall(root.SetNetworkOwner, root, nil)
	animate(model, humanoid)
	return model
end

-- For the Studio check and specs: forget the cached rig.
function BotBody.reset()
	if template then
		template:Destroy()
	end
	template = nil
end

return table.freeze(BotBody)
