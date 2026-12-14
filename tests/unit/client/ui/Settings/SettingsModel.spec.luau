--!strict
-- Player settings (#18): defaults, one-press steps and the value maths.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SettingsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Settings.SettingsModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SettingsModel", function()
	it("gives every setting a default inside its range", function()
		local values = SettingsModel.defaults()
		for _, item in SettingsModel.ITEMS do
			local v = values[item.id]
			expect(v).toBeGreaterThanOrEqual(0)
			expect(v).toBeLessThanOrEqual(if item.kind == "Toggle" then 1 else SettingsModel.STEPS)
		end
	end)

	it("stops sliders at both ends and flips toggles", function()
		local slider = SettingsModel.ITEMS[1]
		expect(SettingsModel.step(slider, 10, 1)).toBe(10)
		expect(SettingsModel.step(slider, 0, -1)).toBe(0)
		expect(SettingsModel.step(slider, 4, 1)).toBe(5)
		local toggle = SettingsModel.ITEMS[4]
		expect(toggle.kind).toBe("Toggle")
		expect(SettingsModel.step(toggle, 1, 1)).toBe(0)
		expect(SettingsModel.step(toggle, 0, -1)).toBe(1)
	end)

	it("maps volume to 0..1 and keeps the middle look speed at exactly 1x", function()
		expect(SettingsModel.volume(0)).toBe(0)
		expect(SettingsModel.volume(10)).toBe(1)
		expect(SettingsModel.sensitivity(5)).toBe(1)
		expect(SettingsModel.sensitivity(0)).toBeCloseTo(0.2)
		expect(SettingsModel.sensitivity(10)).toBe(2)
	end)

	it("names the player attribute a setting is read from", function()
		expect(SettingsModel.attribute("Music")).toBe("SettingMusic")
	end)
end)
