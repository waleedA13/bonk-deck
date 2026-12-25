--!strict
-- Every tween the main menu plays (#52), as named tokens, plus the button feel: grow on hover or gamepad focus,
-- sink on press, spring back on release. Touch has no hover, so its press gets the same sink and spring.
-- Under reduced motion nothing moves: goals are set at once, and buttons keep only the kit's colour and lip
-- press. Timings follow the vault's motion rules: feedback 0.07 to 0.2 s, entrances up to 0.42 s, exits faster
-- and without overshoot.

local TweenService = game:GetService("TweenService")

local MenuMotion = {}

MenuMotion.reduced = false -- MenuController keeps this in step with GuiService.ReducedMotionEnabled

MenuMotion.HOVER_SCALE = 1.1
MenuMotion.PRESS_SCALE = 0.93

local Style, Direction = Enum.EasingStyle, Enum.EasingDirection

export type Token = "Hover" | "Press" | "Release" | "Pop" | "SlideIn" | "SlideOut" | "Splat"

local TOKENS: { [Token]: TweenInfo } = {
	Hover = TweenInfo.new(0.15, Style.Back, Direction.Out),
	Press = TweenInfo.new(0.07, Style.Quad, Direction.Out),
	Release = TweenInfo.new(0.3, Style.Back, Direction.Out),
	Pop = TweenInfo.new(0.42, Style.Back, Direction.Out), -- big reveals: logo, buttons, mode cards
	SlideIn = TweenInfo.new(0.3, Style.Quart, Direction.Out),
	SlideOut = TweenInfo.new(0.18, Style.Quad, Direction.In),
	Splat = TweenInfo.new(0.32, Style.Quad, Direction.Out),
}

-- Moves `object` to `goal`. `done` runs when it gets there, not when a newer tween cut it short, so a hide on
-- arrival can't fire for a move the player already reversed.
function MenuMotion.to(object: Instance, token: Token, goal: { [string]: any }, done: (() -> ())?)
	if MenuMotion.reduced then
		for property, value in goal do
			(object :: any)[property] = value
		end
		if done then
			done()
		end
		return
	end
	local tween = TweenService:Create(object, TOKENS[token], goal)
	if done then
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				done()
			end
		end)
	end
	tween:Play()
end

-- Hover, focus and press feel for one button. `scale` is a UIScale on the button's centred holder.
function MenuMotion.bind(button: GuiButton, scale: UIScale, onHover: (() -> ())?, hover: number?)
	local hovered, pressed = false, false
	local function update(token: Token)
		local target = if pressed then MenuMotion.PRESS_SCALE elseif hovered then hover or MenuMotion.HOVER_SCALE else 1
		if MenuMotion.reduced then
			scale.Scale = 1
		else
			MenuMotion.to(scale, token, { Scale = target })
		end
	end
	local function enter()
		if not hovered and button.Interactable then
			hovered = true
			if onHover then
				onHover()
			end
			update("Hover")
		end
	end
	local function leave()
		hovered, pressed = false, false
		update("Hover")
	end
	button.MouseEnter:Connect(enter)
	button.SelectionGained:Connect(enter)
	button.MouseLeave:Connect(leave)
	button.SelectionLost:Connect(leave)
	button:GetPropertyChangedSignal("Visible"):Connect(leave)
	button:GetPropertyChangedSignal("Interactable"):Connect(leave) -- PICK switches itself off under the pointer
	button.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if button.Interactable and (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) then
			pressed = true
			update("Press")
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			pressed = false
			if t == Enum.UserInputType.Touch then
				hovered = false -- a finger never hovers
			end
			update("Release")
		end
	end)
end

-- An idle effect: eases `object` to `goal` and back, forever, after `delay` seconds. The caller pauses the
-- returned tween while the menu is hidden.
function MenuMotion.loop(object: Instance, seconds: number, delay: number, goal: { [string]: any }): Tween
	local info = TweenInfo.new(seconds, Style.Sine, Direction.InOut, -1, true, delay)
	local tween = TweenService:Create(object, info, goal)
	tween:Play()
	return tween
end

local SPLAT_REACH = 64 -- design px a dot flies

-- The press effect: the pooled dots burst outward from `at` (in the layer's own px) and shrink away.
function MenuMotion.splat(dots: { Frame }, at: Vector2)
	if MenuMotion.reduced then
		return
	end
	for i, dot in dots do
		local angle = (i / #dots) * math.pi * 2 + 0.4
		local reach = SPLAT_REACH * (0.7 + 0.3 * (i % 3))
		local size = 12 + 5 * (i % 3)
		dot.Position = UDim2.fromOffset(at.X, at.Y)
		dot.Size = UDim2.fromOffset(size, size)
		dot.Visible = true
		MenuMotion.to(dot, "Splat", {
			Position = UDim2.fromOffset(at.X + math.cos(angle) * reach, at.Y + math.sin(angle) * reach),
			Size = UDim2.fromOffset(0, 0),
		}, function()
			dot.Visible = false
		end)
	end
end

return MenuMotion
