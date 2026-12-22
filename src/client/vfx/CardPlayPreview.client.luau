--!strict
-- Studio-only preview for #138's card effects: plays the card play moment and every held card's effect in turn, on
-- your screen and on a still copy of your character (how others see it), aimed at a target dummy. Turn on with the
-- Workspace boolean attribute CardPlayPreview = true, then press Play. Does nothing in a live server, and nothing
-- without it. If ReplicatedStorage has a CardFxArt folder (the textures packed into modules, nothing uploaded), the
-- effects draw from it instead of asset ids.
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() or Workspace:GetAttribute("CardPlayPreview") ~= true then
	return
end

local CardActiveFx = require(script.Parent.CardActiveFx)
local CardActiveLook = require(script.Parent.CardActiveLook)
local CardBurst = require(script.Parent.CardBurst)
local CardFx = require(script.Parent.CardFx)
local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardFxModel = require(script.Parent.CardFxModel)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)

local art = ReplicatedStorage:FindFirstChild("CardFxArt")
if art then
	for _, m in art:GetChildren() do
		local a = (require :: any)(m)
		local rle = EncodingService:Base64Decode(buffer.fromstring(a.data))
		local px, at = buffer.create(a.w * a.h * 4), 0
		for i = 0, buffer.len(rle) - 6, 6 do
			local n, p = buffer.readu16(rle, i), buffer.readu32(rle, i + 2)
			for _ = 1, n do
				buffer.writeu32(px, at, p)
				at += 4
			end
		end
		local e = AssetService:CreateEditableImage({ Size = Vector2.new(a.w, a.h) })
		e:WritePixelsBuffer(Vector2.zero, e.Size, px)
		CardActiveLook.Content[m.Name] = Content.fromObject(e)
	end
end

-- Particles can't draw a picture from memory, so theirs come from a folder of local files.
local files = Workspace:GetAttribute("CardPlayPreviewFiles") -- "rbxasset://<folder in Studio's content>/"
if type(files) == "string" then
	for name in CardBurst.Images do
		CardBurst.Images[name] = files .. name .. ".png"
	end
end

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local root = character:WaitForChild("HumanoidRootPart") :: BasePart
CardArt.preload() -- the client does this at start; with no server here it never gets that far
CardBurst.preload()
task.wait(3)

-- The effects start on the held weapon, so the preview needs it on screen even in a place with no server scripts.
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
other.Parent = Workspace
local otherRoot = other:WaitForChild("HumanoidRootPart") :: BasePart

local me, them = player.UserId, -1
local cards = CardFxModel.new()
for cardId in CardFxModel.ACTIVE do
	CardFxModel.onPlayed(cards, { playerId = me, cardId = cardId })
end

-- One card's moment as you see it (`mine`) or as others do, toward `target`.
local function show(cardId: string, mine: boolean)
	local from = if mine then root else otherRoot
	local view: CardActiveLook.View = if mine then "own" else "world"
	local target = (if mine then otherRoot else root).Position + Vector3.new(0, 1, 0)
	local muzzle = from.Position + from.CFrame.LookVector * 2 + Vector3.new(0, 1, 0)
	local velocity = (target - muzzle).Unit * 120
	local shot = { muzzle = muzzle, velocity = velocity }
	if cardId == "Zoomies" then
		for _ = 1, 4 do
			CardActiveLook.play("Zoomies", view, from)
			task.wait(16 / CardFxModel.FPS)
		end
	elseif cardId == "MoonShoes" then
		CardActiveLook.play("MoonShoes", view, from)
		task.wait(0.5)
		CardActiveLook.play("MoonShoes", view, from, { clock = "land" })
	elseif cardId == "TripleJump" or cardId == "BiggerMag" then
		CardActiveLook.play(cardId, view, from, { at = if cardId == "BiggerMag" then -5 else 0 })
	elseif cardId == "ThiccSkin" then
		local sockets = if mine then { hit_point = { -0.34, 0.08 } } else nil
		CardActiveLook.play("ThiccSkin", view, from, { hit = from.Position + Vector3.new(1, 1, 0), sockets = sockets })
	elseif mine then -- the shot and hit cards run through the real triggers
		local held = CardFxModel.new()
		CardFxModel.onPlayed(held, { playerId = me, cardId = cardId })
		for _ = 1, if cardId == "SpamClicker" then 4 else 1 do
			CardActiveFx.onShot(held, me, muzzle, velocity)
			task.wait(if cardId == "SpamClicker" then 0.1 else 0.12)
			CardActiveFx.onHit(held, { attacker = me, victim = them, position = target })
		end
	elseif cardId == "RocketNoodles" then
		CardActiveLook.play(cardId, view, from, { clock = "flight", muzzle = muzzle, velocity = velocity, rate = 20 })
		task.wait(0.12)
		CardActiveLook.cancel(from, cardId)
		CardActiveLook.play(cardId, view, from, { clock = "contact", hit = target, key = "RocketNoodlesHit" })
	else
		local fire: CardActiveLook.Options = table.clone(shot)
		fire.maxFrame, fire.at, fire.binding = -1, -3, if cardId == "SpamClicker" then "fire" else nil
		if cardId == "SpamClicker" then
			fire.maxFrame, fire.at = nil, 0
		end
		CardActiveLook.play(cardId, view, from, fire)
		task.wait(0.1)
		local hit: CardActiveLook.Options = { hit = target, minFrame = 0, key = cardId .. "Hit" }
		if cardId == "SpamClicker" then
			hit.binding, hit.at, hit.minFrame = "contact", 2, nil
		end
		CardActiveLook.play(cardId, view, from, hit)
	end
end

local ORDER = {
	"Zoomies",
	"MoonShoes",
	"TripleJump",
	"VampireFangs",
	"ExtraCrispy",
	"ThiccSkin",
	"RocketNoodles",
	"SpamClicker",
	"BiggerMag",
}
-- Workspace attribute CardPlayPreviewOnly = "PlayCard" loops every play moment, "Play:<card id>" one
-- card's, "<card id>" one card's effect while it is active.
while character.Parent do
	local only = Workspace:GetAttribute("CardPlayPreviewOnly")
	local one = if type(only) == "string" then string.match(only, "^Play:(%a+)$") else nil
	for _, cardId in ORDER do -- each card's play moment, then what it leaves behind
		if only == nil or only == "PlayCard" or one == cardId then
			CardFx.play(cardId, me)
			CardFx.play(cardId, them, other)
			task.wait(4)
		end
	end
	for _, cardId in ORDER do
		if only == nil or only == cardId then
			show(cardId, true)
			task.wait(1.2)
			show(cardId, false)
			task.wait(1.2)
		end
	end
	task.wait()
end
