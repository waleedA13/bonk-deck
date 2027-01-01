--!strict
-- Wires the match hand (#109) to input. Owner's call 2026-12-17 (after Friends vs Friends): switch to a card, then
-- use it.
--   PC       mouse wheel switches, keys 3 to 7 jump to a card, F uses it (1 and 2 are the weapons, Q and E taken)
--   Gamepad  D-pad left and right switch, D-pad up uses
--   Touch    tap a card to switch to it, tap the lifted card to use it
-- A phone's hand rests as a small deck (after the playtest of 29 December 2026): the first press only opens it, whatever
-- it was, and it folds again a few seconds after the last one. It opens by itself for a deal and as a round starts.
-- A Curse takes two uses: the first readies it, the second throws it at whoever the crosshair is on (CurseAim, CurseMark).
-- It knows no remotes: HandClient (#105) deals it the server's hand and sends the plays, and the Studio preview
-- (DraftPreview) stands in for both. The bar hides behind the main menu and the draft.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local TouchControls = require(script.Parent.Parent.Parent.Input.TouchControls)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local CardBar = require(script.Parent.CardBar)
local CardBarModel = require(script.Parent.CardBarModel)
local CurseAim = require(script.Parent.CurseAim)
local CurseMark = require(script.Parent.CurseMark)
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
	player: Player,
	bar: CardBar.Bar,
	mark: CurseMark.Mark,
	hand: CardBarModel.Hand,
	send: (cardId: string, target: number?) -> (),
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

local function shape(s: State): CardBarModel.Shape
	return CardBarModel.shape(s.hand, s.bar.gui.AbsoluteSize, os.clock())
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
	local open = #s.hand.ids > 0 and not (playerGui and covered(playerGui))
	s.hand.armed = s.hand.armed and open and not s.blocked
	CardBar.render(s.bar, s.hand, touch or s.player:GetAttribute("Spectating") == true, shape(s))
	s.bar.hint.Visible = CardBarModel.tapHint(s.hand, touch, s.blocked ~= nil)
	s.bar.gui.Enabled = open
	s.context.Enabled = open
	CurseMark.show(s.mark, s.hand.armed, s.bar.lifted)
end

-- See CardBarModel.wake.
local function wake(s: State): boolean
	task.delay(CardBarModel.OPEN_SECONDS + 0.05, function()
		if state == s and s.bar.shape ~= shape(s) then
			redraw(s)
		end
	end)
	return CardBarModel.wake(s.hand, s.bar.gui.AbsoluteSize, os.clock())
end

-- A press that plays no card: the sound for no, and why not.
local function refuse(s: State, reason: string?, back: boolean?)
	if s.bar.gui.Enabled then -- the server's no can come after the awards or a menu covered the hand
		Sfx.play("Refused")
	end
	CardBar.say(s.bar, Refusals.text(reason), back)
end

local function use(s: State)
	if not s.bar.gui.Enabled then
		return
	elseif wake(s) then
		Sfx.play("MenuPress")
		redraw(s)
		return
	end
	if s.blocked then
		refuse(s, s.blocked)
		return
	end
	local press = CurseAim.press(s.hand, function()
		return (CurseMark.aimed())
	end, os.clock())
	if press.refused then
		refuse(s, press.refused)
		return -- nothing changed, and a redraw would end the shake
	elseif press.id then
		CardBar.playBurst(s.bar)
		s.send(press.id, press.target) -- its sound comes with the card (CardFx)
	elseif s.hand.armed then
		Sfx.play("MenuPress") -- a Curse is ready to throw
	end
	redraw(s)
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

-- What you hold now: the server's word (#105), or the preview's stand-in. `dealt`: the cards new in it were just dealt,
-- so they fly in.
function CardBarController.setHand(ids: { string }, character: string?, dealt: boolean?)
	local s = state
	if s then
		local before = s.hand.ids
		CardBarModel.setHand(s.hand, ids, character)
		local places: { number } = if dealt then CardBarModel.dealt(before, s.hand.ids) else {}
		if #places > 0 then
			wake(s) -- so you see what you got
		end
		CardBar.deal(s.bar, s.hand, places)
		redraw(s)
		if s.bar.gui.Enabled then
			for n in places do
				task.delay(CardBarModel.dealStart(n, #places), Sfx.play, "AwardsDeal")
			end
		end
	end
end

-- Why no card can be played now (a Refusals reason), or nil when they can.
function CardBarController.setBlocked(reason: string?)
	local s = state
	if s and s.blocked ~= reason then
		s.blocked = reason
		s.bar.blocked = reason ~= nil
		-- The round starts for you: a new player sees the cards while they can be played (#28). The raised card comes up
		-- under a finger that was about to open the deck, so it doesn't listen at once.
		if reason == nil and wake(s) then
			s.hand.usedAt = os.clock()
		end
		redraw(s)
	end
end

-- The server refused `id` (nil reason: it never answered). Call it after setHand, with the card back in the hand.
-- Says why only when that card is raised again: over another card the line would be wrong.
function CardBarController.giveBack(id: string, reason: string?)
	local s = state
	if s then
		if CardBarModel.giveBack(s.hand, id) then
			if CurseAim.aims(id) then
				CardBarModel.arm(s.hand) -- one more press throws it again
			end
			wake(s)
			redraw(s)
			refuse(s, reason, true)
		end
	end
end

-- Where a played card's id goes, with who a Curse is thrown at (#105's PlayCard; the preview prints it).
function CardBarController.setSender(send: (cardId: string, target: number?) -> ())
	if state then
		state.send = send
	end
end

-- `standIn`: for the spec, which has no local player.
function CardBarController.start(standIn: Instance?)
	if state then
		return
	end
	local player: Player = (standIn :: any) or Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local context = Instance.new("InputContext")
	context.Name = "Cards"
	context.Enabled = false
	local s: State
	s = {
		player = player,
		bar = CardBar.new(playerGui, function(place: number)
			Sfx.play("MenuPress")
			if not wake(s) then
				CardBarModel.select(s.hand, place) -- the raised card is a button of its own (lifted)
			end
			redraw(s)
		end, GuiService.ReducedMotionEnabled),
		mark = CurseMark.new(playerGui),
		hand = CardBarModel.new({}),
		send = function() end,
		blocked = nil,
		context = context,
		connections = {},
	}
	state = s
	local landed, from = 0, Vector3.zero
	s.bar.lifted.InputBegan:Connect(function(input: InputObject)
		if TouchControls.isPress(input.UserInputType, input.UserInputState) then -- not one that slides on
			landed, from = os.clock(), input.Position
		end
	end)
	s.bar.lifted.Activated:Connect(function(input: InputObject)
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if not touch or CardBarModel.isTap(os.clock() - landed, (input.Position - from).Magnitude) then
			use(s)
		end
	end)

	action(context, "Use", USE, function()
		use(s)
	end)
	for name, step in STEPS do
		action(context, name, { step[2] }, function()
			if not wake(s) then
				CardBarModel.scroll(s.hand, step[1])
			end
			redraw(s)
		end)
	end
	for place, key in JUMP do
		action(context, `Card{place}`, { key }, function()
			if wake(s) or CardBarModel.select(s.hand, place) then
				redraw(s)
			end
		end)
	end
	context.Parent = player:WaitForChild("PlayerScripts")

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
				if not wake(s) then
					CardBarModel.scroll(s.hand, if input.Position.Z < 0 then 1 else -1)
				end
				redraw(s)
			end
		end)
	)
	watch(s.bar.gui:GetPropertyChangedSignal("AbsoluteSize"))
	watch(UserInputService:GetPropertyChangedSignal("PreferredInput"))
	watch(player:GetAttributeChangedSignal("Spectating"))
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
	CurseMark.destroy(s.mark)
	CardBar.destroy(s.bar)
	state = nil
end

return CardBarController
