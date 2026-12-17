--!strict
-- Where the main menu's backdrop looks (#52) and where the server streams the map for a player with no character
-- (#135): with StreamingEnabled a menu player has no body, so nothing streams in round the backdrop unless the
-- server points their ReplicationFocus at it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MenuBackdrop = require(ReplicatedStorage.Shared.MenuBackdrop)
local MenuModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MenuModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("MenuBackdrop.focusPoint", function()
	it(
		"streams round the middle of the backdrop view on the backdrop's map, so the eye and what it sees load",
		function()
			local point = MenuBackdrop.focusPoint(MenuBackdrop.MAP_NAME, Vector3.new(500, 0, 500))
			expect(point).toEqual((MenuBackdrop.EYE + MenuBackdrop.TARGET) / 2)
			-- both ends sit inside the smallest radius Roblox keeps streamed round a focus (StreamingMinRadius 64)
			expect((MenuBackdrop.EYE - point).Magnitude < 64).toBe(true)
			expect((MenuBackdrop.TARGET - point).Magnitude < 64).toBe(true)
		end
	)

	it("streams round the map's own pivot on any other map", function()
		expect(MenuBackdrop.focusPoint("OtherMap", Vector3.new(40, 2, -10))).toEqual(Vector3.new(40, 2, -10))
	end)

	it("is the spot the client's menu camera uses", function()
		expect(MenuModel.MAP_NAME).toBe(MenuBackdrop.MAP_NAME)
		expect(MenuModel.BACKDROP_EYE).toEqual(MenuBackdrop.EYE)
		expect(MenuModel.BACKDROP_TARGET).toEqual(MenuBackdrop.TARGET)
	end)
end)
