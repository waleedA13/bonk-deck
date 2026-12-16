--!strict
-- Studio-only preview for #15's card visuals: plays fake shield and streak events on your character and on a still copy
-- of it (how others see you). Turn on with the Workspace boolean attribute CardFxPreview = true, then press Play.
-- Does nothing in a live server, and nothing without the attribute.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() or Workspace:GetAttribute("CardFxPreview") ~= true then
	return
end

local ShieldPopFx = require(script.Parent.ShieldPopFx)
local StreakGlowFx = require(script.Parent.StreakGlowFx)

local SHIELD, MAX_BONUS, STEP_BONUS = 30, 0.3, 0.05 -- Bubble Wrap Armor and Mewing Streak, 1 copy each

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local root = character:WaitForChild("HumanoidRootPart") :: BasePart
local playerGui = player:WaitForChild("PlayerGui")
task.wait(1) -- the Humanoid has no HipHeight yet on the first frames, and the glow is placed from it

character.Archivable = true
local other = character:Clone()
character.Archivable = false
for _, item in other:GetDescendants() do
	if item:IsA("BaseScript") then
		item:Destroy()
	elseif item:IsA("BasePart") then
		item.Anchored = true
	end
end
other.Name = "CardFxPreviewOther"
other:PivotTo(root.CFrame * CFrame.new(-6, 0, -10) * CFrame.Angles(0, math.pi, 0))
other.Parent = Workspace

local function both(fn: (Model, Instance?) -> ())
	fn(character, playerGui)
	fn(other, nil)
end

while character.Parent do
	-- Shield: round start, then hits of 7 until it breaks. Hits also keep the streak at 0.
	both(function(c, gui)
		StreakGlowFx.set(c, 0, MAX_BONUS, gui)
		ShieldPopFx.set(c, SHIELD, nil, gui)
	end)
	task.wait(2.5)
	for left = SHIELD - 7, -5, -7 do
		both(function(c, gui)
			-- A fake hit somewhere on the front of the body.
			local body = c:FindFirstChild("HumanoidRootPart") :: BasePart
			local hit = body.CFrame * Vector3.new(math.random(-10, 10) / 10, math.random(-10, 15) / 10, -0.8)
			ShieldPopFx.set(c, math.max(left, 0), hit, gui)
		end)
		task.wait(1.6)
	end
	-- Streak: a step every 3 s to the max, hold, then a hit resets it.
	for steps = 1, 6 do
		task.wait(3)
		both(function(c, gui)
			StreakGlowFx.set(c, steps * STEP_BONUS, MAX_BONUS, gui)
		end)
	end
	task.wait(4)
	both(function(c, gui)
		StreakGlowFx.set(c, 0, MAX_BONUS, gui)
	end)
	task.wait(2)
end
