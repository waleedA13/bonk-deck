--!strict
-- The settings window's size (#18): every row, tab and the X stay big enough for a thumb on the smallest phone, also in
-- a match, where BACK TO MENU stands beside the window.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local SettingsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Settings.SettingsModel)
local SettingsPanel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Settings.SettingsPanel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PHONE = Vector2.new(568, 262) -- 568x320 under the top bar

-- The window as a match shows it on a safe area of `size`.
local function inMatch(size: Vector2): (ScreenGui, SettingsPanel.Panel, TextButton)
	local gui = Instance.new("ScreenGui")
	local safeArea = Instance.new("Frame")
	safeArea.Size = UDim2.fromOffset(size.X, size.Y)
	safeArea.Parent = gui
	local panel = SettingsPanel.new(safeArea, function() end, function() end, function() end)
	panel.show(SettingsModel.defaults(), true)
	return gui, panel, panel.frame:FindFirstChild("BackToMenu", true) :: TextButton
end

describe("SettingsPanel", function()
	it("keeps its rows at least 44 px tall on the smallest phone", function()
		for _, tab in SettingsModel.TABS do
			-- a touch-only toggle shares a line (below), so a keyboard's rows are every device's lines
			local lines = #SettingsModel.itemsIn(tab, Enum.PreferredInput.KeyboardAndMouse)
			local scale = SettingsPanel.scale(PHONE, SettingsPanel.height(lines), 0)
			expect(SettingsPanel.ROW * scale).toBeGreaterThanOrEqual(UiStyle.MinTouch)
		end
	end)

	it("keeps its rows at least 44 px tall in a match too, with BACK TO MENU beside it", function()
		for _, size in { PHONE, Vector2.new(568, 320), Vector2.new(640, 302) } do
			local gui, panel, back = inMatch(size)
			local window = panel.frame:FindFirstChild("Window", true) :: Frame
			local scale = window.AbsoluteSize.X / panel.frame.Size.X.Offset
			expect(SettingsPanel.ROW * scale).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			expect(back.AbsoluteSize.X).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			expect(back.AbsolutePosition.X + back.AbsoluteSize.X).toBeLessThanOrEqual(size.X)
			-- "BACK TO" is 52 px wide at the smallest text, and MENU is the second line
			local words = back:FindFirstChild("Label") :: TextLabel
			expect(words.AbsoluteSize.X).toBeGreaterThanOrEqual(52)
			expect(words.AbsoluteSize.Y).toBeGreaterThanOrEqual(2 * UiStyle.MinText)
			gui:Destroy()
		end
	end)

	it("keeps BACK TO MENU square where there is room for it", function()
		for _, size in { Vector2.new(705, 280), Vector2.new(1080, 752), Vector2.new(1920, 1022) } do
			local gui, _, back = inMatch(size)
			expect(back.Size.X.Offset).toBe(back.Size.Y.Offset)
			gui:Destroy()
		end
	end)

	it("keeps the tabs and the shadow on the smallest phone's screen", function()
		local parent = Instance.new("Frame")
		local noop = function() end
		local new: any = SettingsPanel.new
		local panel = new(parent, noop, noop, noop)
		panel.show(SettingsModel.defaults(), false) -- fits it to the screen, which places it
		local drop = panel.frame.Position.Y.Offset
		local lines = #SettingsModel.itemsIn(SettingsModel.TABS[1], Enum.PreferredInput.KeyboardAndMouse)
		local height = SettingsPanel.height(lines)
		local scale = SettingsPanel.scale(PHONE, height, 0)
		local free = (PHONE.Y - height * scale) / 2 -- above and below the window, before it moves down
		expect(free + drop).toBeGreaterThanOrEqual(SettingsPanel.ROW / 2 * scale) -- half a tab is above the window
		expect(free - drop).toBeGreaterThanOrEqual(7 * scale) -- the shadow is below it
		parent:Destroy()
	end)

	it("puts Auto fire beside Meme Mode instead of on a fifth line", function()
		local parent = Instance.new("Frame")
		local noop = function() end
		local new: any = SettingsPanel.new -- loose, so a new callback doesn't break a check on the rows
		local panel = new(parent, noop, noop, noop)
		local meme = panel.frame:FindFirstChild("MemeMode", true)
		local auto = panel.frame:FindFirstChild("AutoFire", true)
		local fieldOfView = panel.frame:FindFirstChild("FieldOfView", true)
		assert(meme and auto and fieldOfView, "the rows are built")
		expect(auto.Parent).toBe(meme.Parent)
		expect(auto.Parent).never.toBe(fieldOfView.Parent) -- a line of their own, not just the same page
		expect(meme.Size.X.Scale).toBe(if auto.Visible then 0.5 else 1) -- half each on touch, else Meme Mode alone
		parent:Destroy()
	end)
end)
