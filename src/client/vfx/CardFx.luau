--!strict
-- The card play moment (#138): `CardFx.play(cardId, playerId)`. On your own screen the card comes up in your off
-- hand under a "YOU PLAYED" ribbon, is held beside the aim, then burns into a streak that charges your gun (or your
-- wrist, for a card that changes you and not the weapon). Everyone else sees the burn and the streak on that
-- player's hands. Today CardPicked calls it; week 2's play-card event calls the same function.
-- The card is the real card face (UiKit.card + CardArt); the ribbon, burn and streak are CardActiveLook's
-- "PlayCard" effect (CardFxTiming), and the card's own pose is CardFxModel.heldCard. Fire stays enabled throughout.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CardActiveLook = require(script.Parent.CardActiveLook)
local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardFxModel = require(script.Parent.CardFxModel)
local Cards = require(ReplicatedStorage.Shared.Cards)
local UiKit = require(script.Parent.Parent.ui.UiKit)

local CardFx = {}

CardFx.LABEL = "YOU PLAYED"
local CARD_ASPECT = 5 / 7
-- The hand under the card, in screen heights from the aim: the ribbon, burn and streak are placed from it.
local HAND = { -0.44, 0.21 }
local MIN_X = 0.24 -- screen heights from the left edge: a narrow screen keeps the whole card on it

-- The card's parts and their own transparency, faded together.
type Fade = { { target: Instance, property: string, base: number } }

local screenGui: ScreenGui? = nil
local holder: Frame? = nil
local fade: Fade = {}
local startedAt = 0
local connection: RBXScriptConnection? = nil

local function screen(): ScreenGui
	if screenGui and screenGui.Parent then
		return screenGui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "CardFx"
	g.DisplayOrder = -1 -- over the play effect's layers (CardActiveLook, -2), under every HUD
	g.IgnoreGuiInset = true
	g.ScreenInsets = Enum.ScreenInsets.None
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.ResetOnSpawn = false
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	screenGui = g
	return g
end

local function clear()
	if holder then
		holder:Destroy()
		holder = nil
	end
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

local function card(cardId: string)
	local c = Cards.get(cardId)
	local info = {
		name = if c then c.name else cardId,
		tier = CardFxModel.tier(if c then c.rarity else "Mid"),
	}
	-- A plain Frame, not a CanvasGroup: a CanvasGroup redraws the moving card late and clips its outline. Its parts
	-- fade one by one instead.
	local made = Instance.new("Frame")
	made.Name = "PlayedCard"
	made.BackgroundTransparency = 1
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.Visible = false
	made.Parent = screen()
	local frame = UiKit.card("Card", made, info, { compact = true })
	frame.Size = UDim2.fromScale(1, 1)
	local art = frame:FindFirstChild("ArtWindow")
	if art and art:IsA("GuiObject") then
		CardArt.apply(art, cardId)
	end
	fade = {}
	local function add(target: Instance, property: string, base: number)
		table.insert(fade, { target = target, property = property, base = base })
	end
	for _, part in frame:GetDescendants() do
		if part:IsA("UIStroke") then
			add(part, "Transparency", part.Transparency)
		elseif part:IsA("ImageLabel") then
			add(part, "ImageTransparency", part.ImageTransparency)
		elseif part:IsA("TextLabel") then
			add(part, "TextTransparency", part.TextTransparency)
		end
		-- The art window's fill is CardArt's (shown until the picture loads), so it is left alone
		if part:IsA("GuiObject") and part ~= art then
			add(part, "BackgroundTransparency", part.BackgroundTransparency)
		end
	end
	add(frame, "BackgroundTransparency", frame.BackgroundTransparency)
	holder = made
end

-- Where the hand under the card is, in screen heights from the aim, on this viewport.
local function handX(viewport: Vector2): number
	local shift = math.max(0, MIN_X - (viewport.X / 2 / viewport.Y - 0.48))
	return HAND[1] + shift
end

local function step()
	local camera = Workspace.CurrentCamera
	local pose = CardFxModel.heldCard((os.clock() - startedAt) * CardFxModel.FPS)
	local object = holder
	if pose == nil or object == nil or camera == nil then
		clear()
		return
	end
	local viewport = camera.ViewportSize
	local unit = viewport.Y
	local x = viewport.X / 2 + (pose.x + handX(viewport) - HAND[1]) * unit
	object.Position = UDim2.fromOffset(x, viewport.Y / 2 + pose.y * unit)
	object.Size = UDim2.fromOffset(pose.height * CARD_ASPECT * unit, pose.height * pose.stretch * unit)
	object.Rotation = pose.angle
	for _, f in fade do
		(f.target :: any)[f.property] = f.base + (1 - f.base) * pose.fade
	end
	object.Visible = true
end

-- Plays the card's moment for `playerId` (a Player.UserId). `character` overrides the player's own (the Studio
-- preview's stand-in), and is always seen from outside.
function CardFx.play(cardId: string, playerId: number, character: Model?)
	local me = Players.LocalPlayer
	local own = playerId == me.UserId and character == nil
	local player = Players:GetPlayerByUserId(playerId)
	local model = character or (player and player.Character)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	local c = Cards.get(cardId)
	local options: CardActiveLook.Options = {
		tint = CardFxModel.tint(if c then c.rarity else "Mid"),
		-- A card that changes you and not the weapon charges the wrist
		alias = if CardFxModel.GUN_CARDS[cardId] then nil else { gun_body = "wrist" },
	}
	if own then
		clear()
		card(cardId)
		startedAt = os.clock()
		connection = RunService.RenderStepped:Connect(step)
		local camera = Workspace.CurrentCamera
		options.label = CardFx.LABEL
		options.sockets = { off_hand = { handX(if camera then camera.ViewportSize else Vector2.new(16, 9)), HAND[2] } }
		options.screen = not GuiService.ReducedMotionEnabled
	end
	if root and root:IsA("BasePart") then
		CardActiveLook.play("PlayCard", if own then "own" else "world", root, options)
	end
end

function CardFx.stop()
	clear()
	if screenGui then
		screenGui:Destroy()
		screenGui = nil
	end
end

return CardFx
