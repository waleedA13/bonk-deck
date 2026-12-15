--!strict
-- Applies the camera policy (#60) to StarterPlayer and every player, so the server, not the client, sets it.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CameraLock = require(ServerScriptService.Server.CameraLock)
local CameraPolicy = require(ReplicatedStorage.Shared.CameraPolicy)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Stands in for a Player or StarterPlayer: the same three properties, where min and max zoom clamp each other
-- the way the engine does (a min above max pulls max up, a max below min pulls min down).
local function target(mode: Enum.CameraMode, minZoom: number, maxZoom: number): any
	local t = { CameraMode = mode, CameraMinZoomDistance = minZoom, CameraMaxZoomDistance = maxZoom }
	return setmetatable({}, {
		__index = t,
		__newindex = function(_, key, value)
			if key == "CameraMinZoomDistance" then
				t.CameraMaxZoomDistance = math.max(t.CameraMaxZoomDistance, value)
			elseif key == "CameraMaxZoomDistance" then
				t.CameraMinZoomDistance = math.min(t.CameraMinZoomDistance, value)
			end
			t[key] = value
		end,
	})
end

describe("CameraLock.apply", function()
	it("locks a default camera into first person with no zoom", function()
		local p = target(Enum.CameraMode.Classic, 0.5, 128)
		CameraLock.apply(p, CameraPolicy.settings(false))
		expect(p.CameraMode).toBe(Enum.CameraMode.LockFirstPerson)
		expect(p.CameraMinZoomDistance).toBe(0.5)
		expect(p.CameraMaxZoomDistance).toBe(0.5)
	end)

	it("ends with the asked zoom range whatever range it starts from", function()
		local zoomedOut = target(Enum.CameraMode.Classic, 20, 400)
		CameraLock.apply(zoomedOut, CameraPolicy.settings(false))
		expect(zoomedOut.CameraMinZoomDistance).toBe(0.5)
		expect(zoomedOut.CameraMaxZoomDistance).toBe(0.5)

		local locked = target(Enum.CameraMode.LockFirstPerson, 0.5, 0.5)
		local testing = CameraPolicy.settings(true)
		CameraLock.apply(locked, testing)
		expect(locked.CameraMode).toBe(Enum.CameraMode.Classic)
		expect(locked.CameraMinZoomDistance).toBe(testing.minZoom)
		expect(locked.CameraMaxZoomDistance).toBe(testing.maxZoom)
	end)
end)
