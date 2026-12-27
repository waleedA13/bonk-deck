--!strict
-- The settings window's size (#18): every row, tab and the X stay big enough for a thumb on the smallest phone. Not
-- covered: in a match BACK TO MENU beside the window takes width, and there they are about 41 px on that phone.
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

describe("SettingsPanel", function()
	it("keeps its rows at least 44 px tall on the smallest phone", function()
		for _, tab in SettingsModel.TABS do
			-- a touch-only toggle shares a line (below), so a keyboard's rows are every device's lines
			local lines = #SettingsModel.itemsIn(tab, Enum.PreferredInput.KeyboardAndMouse)
			local scale = SettingsPanel.scale(PHONE, SettingsPanel.height(lines), 0)
			expect(SettingsPanel.ROW * scale).toBeGreaterThanOrEqual(UiStyle.MinTouch)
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
