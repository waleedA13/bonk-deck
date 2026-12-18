--!strict
-- MapLook (#139): a map's look data (its `Look` Configuration) turned into the property sets the server writes to
-- Lighting, pure. Anything a map doesn't set comes from the default (the place's own look, Cafeteria Clash's).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapLook = require(ServerScriptService.Server.Maps.MapLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Cafeteria Clash's look (HANDOFF §6, Lighting round 5)
local function cafeteria(): MapLook.Look
	return {
		lighting = {
			ClockTime = 12.5,
			GeographicLatitude = 23.5,
			Brightness = 1.15,
			ColorShift_Top = Color3.fromHex("FFD9A0"),
			ColorShift_Bottom = Color3.new(0, 0, 0),
			Ambient = Color3.fromHex("807E98"),
			OutdoorAmbient = Color3.fromHex("8E8CA2"),
			ExposureCompensation = 0.12,
		},
		grade = { Brightness = 0.02, Contrast = 0.18, Saturation = 0.24, TintColor = Color3.fromHex("FFF4E4") },
		atmosphere = {
			Density = 0.15,
			Offset = 0.25,
			Color = Color3.fromHex("E8DCC8"),
			Decay = Color3.fromHex("9A8A78"),
			Glare = 0,
			Haze = 0,
		},
		bloom = { Intensity = 0.05, Size = 8, Threshold = 2.5 },
	}
end

describe("MapLook.resolve", function()
	it("gives the default, whole, for a map with no look data", function()
		local look, problems = MapLook.resolve(nil, cafeteria())
		expect(look).toEqual(cafeteria())
		expect(problems).toEqual({})
	end)

	it("takes the map's sun and colour shift and keeps every other property from the default", function()
		local look = MapLook.resolve({
			attributes = { ClockTime = 14, GeographicLatitude = 41, ColorShift_Top = Color3.fromHex("FFEFD0") },
		}, cafeteria())
		local want = cafeteria()
		want.lighting.ClockTime = 14
		want.lighting.GeographicLatitude = 41
		want.lighting.ColorShift_Top = Color3.fromHex("FFEFD0")
		expect(look).toEqual(want)
	end)

	it("takes the map's grade, atmosphere and bloom whole", function()
		local look = MapLook.resolve({
			grade = { Brightness = 0, Contrast = 0.05, Saturation = 0.1, TintColor = Color3.new(1, 1, 1) },
			atmosphere = {
				Density = 0.3,
				Offset = 0,
				Color = Color3.new(1, 1, 1),
				Decay = Color3.new(0.5, 0.5, 0.5),
				Glare = 0,
				Haze = 1,
			},
			bloom = { Intensity = 0.2, Size = 12, Threshold = 2 },
		}, cafeteria())
		expect(look.grade).toEqual({
			Brightness = 0,
			Contrast = 0.05,
			Saturation = 0.1,
			TintColor = Color3.new(1, 1, 1),
		})
		expect((look.atmosphere :: MapLook.Atmosphere).Haze).toBe(1)
		expect(look.bloom).toEqual({ Intensity = 0.2, Size = 12, Threshold = 2 })
		expect(look.lighting).toEqual(cafeteria().lighting)
	end)

	it("keeps no effect the default doesn't have unless the map brings one", function()
		local plain = cafeteria()
		plain.grade = nil
		plain.atmosphere = nil
		plain.bloom = nil
		local look = MapLook.resolve(nil, plain)
		expect(look.grade).toBeNil()
		expect(look.atmosphere).toBeNil()
		expect(look.bloom).toBeNil()
		local graded = MapLook.resolve({
			grade = { Brightness = 0, Contrast = 0.1, Saturation = 0, TintColor = Color3.new(1, 1, 1) },
		}, plain)
		expect(graded.grade).never.toBeNil()
	end)

	it("reports unknown names, wrong types and numbers that aren't finite, and keeps the default for them", function()
		local look, problems = MapLook.resolve({
			attributes = {
				ClockTyme = 9, -- typo
				ClockTime = "noon",
				GeographicLatitude = 0 / 0,
				Brightness = math.huge,
				Ambient = 3,
				ExposureCompensation = -0.5, -- fine
			},
			grade = { Brightness = 0, Contrast = 0 / 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) },
		}, cafeteria())
		local want = cafeteria()
		want.lighting.ExposureCompensation = -0.5
		want.grade = { Brightness = 0, Contrast = 0.18, Saturation = 0, TintColor = Color3.new(1, 1, 1) }
		expect(look).toEqual(want)
		expect(#problems).toBe(6)
		local text = table.concat(problems, "\n")
		for _, name in { "ClockTyme", "ClockTime", "GeographicLatitude", "Brightness", "Ambient", "Contrast" } do
			expect((string.find(text, name, 1, true))).never.toBeNil()
		end
	end)

	it("lets a map turn the grade or bloom off with Enabled, and wants a boolean there", function()
		local look, problems = MapLook.resolve({ bloom = { Enabled = false } }, cafeteria())
		expect((look.bloom :: MapLook.Bloom).Enabled).toBe(false)
		expect((look.bloom :: MapLook.Bloom).Intensity).toBe(0.05) -- the rest stays the place's
		expect(#problems).toBe(0)
		local _, bad = MapLook.resolve({ grade = { Enabled = 0 } }, cafeteria())
		expect(#bad).toBe(1)
		expect((string.find(bad[1], "boolean", 1, true))).never.toBeNil()
	end)

	it("never hands back the default's own tables", function()
		local default = cafeteria()
		local look = MapLook.resolve(nil, default)
		look.lighting.ClockTime = 3
		(look.grade :: MapLook.Grade).Contrast = 1
		expect(default.lighting.ClockTime).toBe(12.5)
		expect((default.grade :: MapLook.Grade).Contrast).toBe(0.18)
	end)
end)

return nil
