--!strict
-- Wires the match hand (#109) to input. Owner's call 2026-12-17 (after Friends vs Friends): switch to a card, then
-- use it.
--   PC       mouse wheel switches, keys 3 to 7 jump to a card, F uses it (1 and 2 are the weapons, Q and E taken)
--   Gamepad  D-pad left and right switch, D-pad up uses
--   Touch    tap a card to switch to it, tap the lifted card to use it
-- It knows no remotes: HandClient (#105) deals it the server's hand and sends the plays, and the Studio preview
-- (DraftPreview) stands in for both. The bar hides behind the main menu and the draft.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local CardBar = require(script.Parent.CardBar)
local CardBarModel = require(script.Parent.CardBarModel)
local Refusals = require(script.Parent.Refusals)

local CardBarController = {}

local USE = { Enum.KeyCode.F, Enum.KeyCode.DPadUp }
local STEPS: { [string]: { any } } = {
	Next = { 1, Enum.KeyCode.DPadRight },
	Previous = { -1, Enum.KeyCode.DPadLeft },
}
local JUMP = { Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven }
local COVERS = { "MainMenu", "Draft", "MapVote", "Awards", "Packs", "LeaveBox" } -- ScreenGuis the bar hides behind while they are on
local SETTINGS, SETTINGS_PANEL = "Settings", "Backdrop" -- its gui is always on; its backdrop shows while it is open

type State = {
	bar: CardBar.Bar,
	hand: CardBarModel.Hand,
	send: (cardId: string) -> (),
	blocked: string?, -- why no card can be played now (Refusals); you can still switch and read them
	context: InputContext,
	connections: { RBXScriptConnection },
}

local state: State? = nil

local function covered(playerGui: Instance): boolean
	for _, name in COVERS do
		local gui = playerGui:FindFirstChild(name)
		if gui and gui:IsA("ScreenGui") and gui.Enabled then
			return true
		end
	end
	local settings = playerGui:FindFirstChild(SETTINGS)
	local panel = settings and settings:FindFirstChild(SETTINGS_PANEL)
	return panel ~= nil and panel:IsA("GuiObject") and panel.Visible
end

local function redraw(s: State)
	local playerGui = s.bar.gui.Parent
	CardBar.setKey(
		s.bar,
		if not s.blocked and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
			then UserInputService:GetStringForKeyCode(USE[1])
			else nil
	)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	CardBar.render(s.bar, s.hand, touch or Players.LocalPlayer:GetAttribute("Spectating") == true)
	local open = s.bar.gui.Enabled and not (playerGui and covered(playerGui))
	s.bar.gui.Enabled = open
	s.context.Enabled = open
end

local function use(s: State)
	if not s.bar.gui.Enabled then
		return
	end
	if s.blocked then
		CardBar.say(s.bar, Refusals.text(s.blocked))
		return
	end
	local id = CardBarModel.use(s.hand)
	if id then
		CardBar.playBurst(s.bar)
		s.send(id)
		redraw(s)
	end
end

local function action(context: InputContext, name: string, keys: { Enum.KeyCode }, onPress: () -> ())
	local a = Instance.new("InputAction")
	a.Name = name
	a.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = a
	end
	a.Pressed:Connect(onPress)
	a.Parent = context
end

-- What you hold now: the server's deal (#105), or the preview's stand-in.
function CardBarController.setHand(ids: { string }, character: string?)
	local s = state
	if s then
		CardBarModel.setHand(s.hand, ids, character)
		redraw(s)
	end
end

-- Why no card can be played now (a Refusals reason), or nil when they can.
function CardBarController.setBlocked(reason: string?)
	local s = state
	if s and s.blocked ~= reason then
		s.blocked = reason
		s.bar.blocked = reason ~= nil
		redraw(s)
	end
end

-- The server refused `id` (nil reason: it never answered). Call it after setHand, with the card back in the hand.
-- Says why only when that card is raised again: over another card the line would be wrong.
function CardBarController.giveBack(id: string, reason: string?)
	local s = state
	if s then
		if CardBarModel.giveBack(s.hand, id) then
			redraw(s)
			CardBar.say(s.bar, Refusals.text(reason))
		end
	end
end

-- Where a played card's id goes (#105's PlayCard; the preview prints it).
function CardBarController.setSender(send: (cardId: string) -> ())
	if state then
		state.send = send
	end
end

function CardBarController.start()
	if state then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local context = Instance.new("InputContext")
	context.Name = "Cards"
	context.Enabled = false
	local s: State
	s = {
		bar = CardBar.new(playerGui, function(place: number)
			local id = CardBarModel.tap(s.hand, place)
			if id then
				CardBar.playBurst(s.bar)
				s.send(id)
			end
			redraw(s)
		end, GuiService.ReducedMotionEnabled),
		hand = CardBarModel.new({}),
		send = function() end,
		blocked = nil,
		context = context,
		connections = {},
	}
	state = s
	s.bar.lifted.Activated:Connect(function()
		use(s)
	end)

	action(context, "Use", USE, function()
		use(s)
	end)
	for name, step in STEPS do
		action(context, name, { step[2] }, function()
			CardBarModel.scroll(s.hand, step[1])
			redraw(s)
		end)
	end
	for place, key in JUMP do
		action(context, `Card{place}`, { key }, function()
			if CardBarModel.select(s.hand, place) then
				redraw(s)
			end
		end)
	end
	context.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")

	local function watch(signal: RBXScriptSignal)
		table.insert(
			s.connections,
			signal:Connect(function()
				redraw(s)
			end)
		)
	end
	-- The wheel has no InputBinding, so it is read here; typing or a menu under the cursor swallows it.
	table.insert(
		s.connections,
		UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
			if input.UserInputType == Enum.UserInputType.MouseWheel and not processed and s.bar.gui.Enabled then
				CardBarModel.scroll(s.hand, if input.Position.Z < 0 then 1 else -1)
				redraw(s)
			end
		end)
	)
	watch(s.bar.gui:GetPropertyChangedSignal("AbsoluteSize"))
	watch(UserInputService:GetPropertyChangedSignal("PreferredInput"))
	watch(Players.LocalPlayer:GetAttributeChangedSignal("Spectating"))
	table.insert(
		s.connections,
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			s.bar.reducedMotion = GuiService.ReducedMotionEnabled
		end)
	)
	local function cover(gui: Instance)
		if table.find(COVERS, gui.Name) and gui:IsA("ScreenGui") then
			watch(gui:GetPropertyChangedSignal("Enabled"))
			redraw(s)
		elseif gui.Name == SETTINGS then
			task.spawn(function()
				local panel = gui:WaitForChild(SETTINGS_PANEL, 10)
				if panel and panel:IsA("GuiObject") and state == s then
					watch(panel:GetPropertyChangedSignal("Visible"))
					redraw(s)
				end
			end)
		end
	end
	table.insert(s.connections, playerGui.ChildAdded:Connect(cover))
	for _, gui in playerGui:GetChildren() do
		cover(gui)
	end
end

function CardBarController.stop()
	local s = state
	if s == nil then
		return
	end
	for _, connection in s.connections do
		connection:Disconnect()
	end
	s.context:Destroy()
	CardBar.destroy(s.bar)
	state = nil
end

return CardBarController
