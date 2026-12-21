--!strict
-- The card play moment (#138): `CardFx.play(cardId, playerId)`. On your own screen the card is pulled up from the
-- bottom edge, held face out beside the aim, one black and white impact frame, then the card turns into its own
-- power (CardFxPass3's "P3<card>": Zoomies tears into lightning, Bigger Mag inflates into a magazine...), the
-- power moves into your hand or gun along the bottom of the screen, and what it leaves there stays while the card
-- is the last one you played ("P3<card>Held"). Everyone else sees the main beats on that player's hands. A card
-- with no pass 3 look yet plays the older "PlayCard" burn (CardFxTiming, CardFxModel.heldCard).
-- Today CardPicked calls it; week 2's play-card event calls the same function.
-- The card is the real card face (UiKit.card + CardArt). Nothing here locks the gun: fire stays enabled throughout.
-- The hand that pulls the card is the viewmodel's (#138, not built yet): until Viewmodel.socket("off_hand") exists
-- the card and its effects sit at a fixed place beside the aim.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CardActiveLook = require(script.Parent.CardActiveLook)
local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardFxModel = require(script.Parent.CardFxModel)
local CardFxPass3 = require(script.Parent.CardFxPass3)
local Cards = require(ReplicatedStorage.Shared.Cards)
local UiKit = require(script.Parent.Parent.ui.UiKit)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)

local CardFx = {}

local CARD_ASPECT = 5 / 7
-- The hand under the card, in screen heights from the aim: the ribbon, burn and streak are placed from it.
local HAND = { -0.44, 0.21 }
local CHARGE_FRAME = 42 -- PlayCard's frame where the charge reaches the gun (its "wrap" and "charge_glint" layers)
local P3_CHARGE_FRAME = 17 -- pass 3: the frame a gun card's power lands in the gun
local WORLD_SCALE = 1.7 -- another player's card play, drawn larger than life so it reads across the map
-- On a touch screen the lasting mark moves this far (screen heights) from the hand's place, off the movement stick
local TOUCH_MARK = { 0.2, -0.08 }
local CARD_Z = 25 -- the card's face among the effect layers: lower ZIndex behind it, higher in front
local MIN_X = 0.24 -- screen heights from the left edge: a narrow screen keeps the whole card on it

-- The card's parts and their own transparency, faded together.
type Fade = { { target: Instance, property: string, base: number } }

local holder: Frame? = nil
local fade: Fade = {}
local startedAt = 0
local plays = 0 -- counts plays and stops, so a late gun kick knows it is stale
local gone: number? = nil -- pass 3: the frame the card's face leaves the hand
local connection: RBXScriptConnection? = nil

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
	made.ZIndex = CARD_Z
	made.Parent = CardActiveLook.gui()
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
	local frame = math.floor((os.clock() - startedAt) * CardFxModel.FPS)
	local pose = if gone then CardFxModel.playedCard(frame, gone) else CardFxModel.heldCard(frame)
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
	local p3: { gone: number, loop: number }? = CardFxPass3.cards[cardId]
	local gunCard = CardFxModel.GUN_CARDS[cardId] == true
	local options: CardActiveLook.Options = { key = "CardPlay", tint = CardFxModel.tint(if c then c.rarity else "Mid") }
	if own then
		local camera = Workspace.CurrentCamera
		options.sockets = { off_hand = { handX(if camera then camera.ViewportSize else Vector2.new(16, 9)), HAND[2] } }
		options.screen = not GuiService.ReducedMotionEnabled
	end
	local view: CardActiveLook.View = if own then "own" else "world"
	options.scale = WORLD_SCALE
	if root and root:IsA("BasePart") then
		CardActiveLook.cancel(root, "CardHeld") -- the last card's lasting look ends as the next card comes up
		local started = false
		local look = p3
		if look then
			-- shortcut: the lasting look is the last played card's only and ends with the character (a respawn
			-- drops it), upgrade when the play-card event (week 2) says which cards are live.
			options.after = function()
				local sockets = options.sockets
				if sockets and UserInputService.PreferredInput == Enum.PreferredInput.Touch then
					local hand = sockets.off_hand
					sockets = { off_hand = { hand[1] + TOUCH_MARK[1], hand[2] + TOUCH_MARK[2] } }
				end
				local held: CardActiveLook.Options = {
					key = "CardHeld",
					loop = look.loop,
					sockets = sockets,
					screen = options.screen,
					scale = WORLD_SCALE,
				}
				CardActiveLook.play("P3" .. cardId .. "Held", view, root, held)
			end
			started = CardActiveLook.play("P3" .. cardId, view, root, options)
		end
		if not started then -- no pass 3 look (or its pictures are missing): the older burn
			p3 = nil
			options.after = nil
			-- A card that changes you and not the weapon charges the wrist
			options.alias = if gunCard then nil else { gun_body = "wrist" }
			CardActiveLook.play("PlayCard", view, root, options)
		end
	else
		p3 = nil
	end
	if own then
		clear()
		card(cardId)
		startedAt = os.clock()
		gone = if p3 then p3.gone else nil
		connection = RunService.RenderStepped:Connect(step)
		-- A gun card jolts the weapon as its power lands (the viewmodel's own kick, unboosted so the last-shot
		-- glow is left alone; no gun on screen, no kick).
		plays += 1
		local played = plays
		if gunCard then
			task.delay((if p3 then P3_CHARGE_FRAME else CHARGE_FRAME) / CardFxModel.FPS, function()
				if plays == played then
					Viewmodel.shot(false)
				end
			end)
		end
	end
end

-- Ends the card in hand and every player's lasting look (match end).
function CardFx.stop()
	plays += 1
	clear()
	CardActiveLook.cancelAll("CardPlay")
	CardActiveLook.cancelAll("CardHeld")
end

return CardFx
