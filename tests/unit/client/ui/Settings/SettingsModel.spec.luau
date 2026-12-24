--!strict
-- Player settings (#18): the list, tabs, defaults, slider steps and the text shown next to each.
-- Shared with the main menu's Settings page (#52), which opens the same panel.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SettingsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Settings.SettingsModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function item(id: string): SettingsModel.Item
	local found = SettingsModel.item(id)
	assert(found, id)
	return found
end

local function idsIn(tab: string, device: Enum.PreferredInput): { string }
	local ids = {}
	for _, entry in SettingsModel.itemsIn(tab, device) do
		table.insert(ids, entry.id)
	end
	return ids
end

local Mouse = Enum.PreferredInput.KeyboardAndMouse
local Touch = Enum.PreferredInput.Touch
local Gamepad = Enum.PreferredInput.Gamepad

describe("SettingsModel", function()
	it("has two tabs, Game and Audio, and no aim assist", function()
		expect(SettingsModel.TABS).toEqual({ "Game", "Audio" })
		expect(idsIn("Game", Mouse)).toEqual({ "FieldOfView", "Sensitivity", "ScopeSensitivity", "MemeMode" })
		expect(idsIn("Audio", Mouse)).toEqual({ "Master", "Music", "Sfx" })
		expect(SettingsModel.item("AimAssist")).toBeNil()
		expect(SettingsModel.item("Nope")).toBeNil()
	end)

	it("has no announcer volume: an old SettingAnnouncer value has no row and no default", function()
		expect(SettingsModel.item("Announcer")).toBeNil()
		expect(SettingsModel.defaults().Announcer).toBeNil()
	end)

	it("shows Auto-fire only on touch, the only place it works", function()
		expect(idsIn("Game", Touch)).toEqual({
			"FieldOfView",
			"Sensitivity",
			"ScopeSensitivity",
			"MemeMode",
			"AutoFire",
		})
		expect(idsIn("Game", Gamepad)).toEqual(idsIn("Game", Mouse))
	end)

	it("starts every setting on a legal value that changes nothing about today's game", function()
		local values = SettingsModel.defaults()
		for _, entry in SettingsModel.ITEMS do
			expect(SettingsModel.read(entry.id, values[entry.id])).toBe(values[entry.id])
		end
		expect(values.FieldOfView).toBe(70) -- the camera's own default
		expect(values.Sensitivity).toBe(1)
		expect(values.ScopeSensitivity).toBe(1)
		expect(values.MemeMode).toBe(1)
		expect(values.AutoFire).toBe(1)
	end)

	it("steps sliders, stops at both ends and flips toggles", function()
		local fov = item("FieldOfView")
		expect(SettingsModel.step(fov, 70, 1)).toBe(71)
		expect(SettingsModel.step(fov, fov.min, -1)).toBe(fov.min)
		expect(SettingsModel.step(fov, fov.max, 1)).toBe(fov.max)
		expect(SettingsModel.step(item("Sensitivity"), 1, 1)).toBeCloseTo(1.05, 5)
		expect(SettingsModel.step(item("MemeMode"), 1, 1)).toBe(0)
		expect(SettingsModel.step(item("MemeMode"), 0, -1)).toBe(1)
	end)

	it("turns a place on the bar into a value on a step, and back", function()
		local fov = item("FieldOfView")
		expect(SettingsModel.fromFraction(fov, 0)).toBe(fov.min)
		expect(SettingsModel.fromFraction(fov, 1)).toBe(fov.max)
		expect(SettingsModel.fromFraction(fov, 2)).toBe(fov.max)
		expect(SettingsModel.fromFraction(fov, -1)).toBe(fov.min)
		expect(SettingsModel.fromFraction(item("Music"), 0.513)).toBe(50)
		expect(SettingsModel.fraction(item("Music"), 25)).toBeCloseTo(0.25, 5)
	end)

	it("shows each value the way players know it", function()
		expect(SettingsModel.text(item("FieldOfView"), 85)).toBe("85")
		expect(SettingsModel.text(item("Sensitivity"), 1)).toBe("1.00")
		expect(SettingsModel.text(item("Sensitivity"), 0.35)).toBe("0.35")
		expect(SettingsModel.text(item("Music"), 80)).toBe("80")
		expect(SettingsModel.text(item("MemeMode"), 1)).toBe("ON")
		expect(SettingsModel.text(item("MemeMode"), 0)).toBe("OFF")
	end)

	it("maps volumes to 0..1 under the master volume", function()
		expect(SettingsModel.volume(50, 100)).toBeCloseTo(0.5, 5)
		expect(SettingsModel.volume(50, 50)).toBeCloseTo(0.25, 5)
		expect(SettingsModel.volume(80, 0)).toBe(0)
	end)

	it("reads a setting from a player attribute and falls back to the default for junk", function()
		expect(SettingsModel.attribute("Music")).toBe("SettingMusic")
		expect(SettingsModel.read("Music", 35)).toBe(35)
		expect(SettingsModel.read("Music", nil)).toBe(item("Music").default)
		expect(SettingsModel.read("Music", "loud")).toBe(item("Music").default)
		expect(SettingsModel.read("Music", 0 / 0)).toBe(item("Music").default)
		expect(SettingsModel.read("FieldOfView", 500)).toBe(item("FieldOfView").max)
		expect(SettingsModel.read("MemeMode", 7)).toBe(1)
	end)
end)
