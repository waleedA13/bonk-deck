--!strict
-- Studio-only preview for #138's card effects: plays every card on you and on a still copy of your character (how others
-- see it), then has the ones that stay on it do their work. Turn on with the Workspace boolean attribute
-- CardPlayPreview = true, then press Play; the attribute CardPlayPreviewOnly = "<card id>" loops one card. Does nothing
-- in a live server, and nothing without the attribute.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() or Workspace:GetAttribute("CardPlayPreview") ~= true then
	return
end

local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardFx = require(script.Parent.CardFx)
local CardPieceFx = require(script.Parent.CardPieceFx)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local root = character:WaitForChild("HumanoidRootPart") :: BasePart
CardArt.preload() -- the client does this at start; with no server here it never gets that far
CardFx.preload()
task.wait(3)

-- The cards land on the held weapon, so the preview needs it on screen even in a place with no server scripts.
if player:GetAttribute("Weapon") == nil then
	player:SetAttribute("Weapon", "ChickenBlaster")
end
player.CameraMode = Enum.CameraMode.LockFirstPerson
Viewmodel.start(Instance.new("RemoteEvent")) -- does nothing when the client already started it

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
other.Name = "CardPlayPreviewOther"
other:PivotTo(root.CFrame * CFrame.new(-5, 0, -14) * CFrame.Angles(0, math.rad(150), 0))
local me, them = player.UserId, -1
other:SetAttribute("BotId", them) -- found as a bot is (Fighters), so its looks go where a real one's do
local bots = Workspace:FindFirstChild("Bots") or Instance.new("Folder")
bots.Name = "Bots"
bots.Parent = Workspace
other.Parent = bots

while character.Parent do
	local only = Workspace:GetAttribute("CardPlayPreviewOnly")
	for _, card in Cards.all() do
		if type(only) ~= "string" or only == card.id then
			CardFx.play(card.id, me)
			CardFx.play(card.id, them)
			task.wait(3)
			for _ = 1, 3 do
				CardPieceFx.worked(me, card.id)
				CardPieceFx.worked(them, card.id)
				task.wait(0.6)
			end
		end
	end
	task.wait()
end
