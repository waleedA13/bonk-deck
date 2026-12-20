--!strict
-- Per-map lighting (#139): when MapService loads a map, the map's look goes on Lighting; a map with no look gets
-- the place's own look back (Cafeteria Clash's), so a swap leaves nothing from the old map. Runs on the real
-- Lighting with a cafeteria-like look set up first, a spec folder in place of ServerStorage.Maps, and puts
-- Lighting back as it found it.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapService = require(ServerScriptService.Server.Maps.MapService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local PROPS = {
	"ClockTime",
	"GeographicLatitude",
	"Brightness",
	"ColorShift_Top",
	"ColorShift_Bottom",
	"Ambient",
	"OutdoorAmbient",
	"ExposureCompensation",
}

local saved: { [string]: any } = {}
local added: { Instance } = {}
local aside: { Instance } = {} -- the place's own effects, out of the way while a test runs
local folder: Folder

local function lightingNow(): { [string]: any }
	local now: { [string]: any } = {}
	for _, name in PROPS do
		now[name] = (Lighting :: any)[name]
	end
	return now
end

local function cafeteriaGrade(): ColorCorrectionEffect
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "CafeteriaGrade"
	grade.Brightness = 0.02
	grade.Contrast = 0.18
	grade.Saturation = 0.24
	grade.TintColor = Color3.fromHex("FFF4E4")
	grade.Parent = Lighting
	table.insert(added, grade)
	return grade
end

local function map(name: string, look: Configuration?): Model
	local model = Instance.new("Model")
	model.Name = name
	if look then
		look.Parent = model
	end
	model.Parent = folder
	return model
end

local function backyardLook(): Configuration
	local look = Instance.new("Configuration")
	look.Name = "Look"
	look:SetAttribute("ClockTime", 14.5)
	look:SetAttribute("GeographicLatitude", 41)
	look:SetAttribute("ColorShift_Top", Color3.fromHex("FFF0D8"))
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Brightness = 0
	grade.Contrast = 0.06
	grade.Saturation = 0.1
	grade.TintColor = Color3.fromHex("F4FAFF")
	grade.Parent = look
	return look
end

-- loads maps until `id` plays (two maps alternate)
local function play(id: string)
	for _ = 1, 3 do
		if MapService.current() == id then
			return
		end
		MapService.loadForMatch()
	end
	assert(MapService.current() == id, `{id} never loaded`)
end

beforeEach(function()
	MapService.unload() -- first: a look left from before goes back before anything is saved
	for _, name in PROPS do
		saved[name] = (Lighting :: any)[name]
	end
	-- each test brings its own effects; a place that already has some (a copy of BONK DECK Test) keeps them aside
	for _, child in Lighting:GetChildren() do
		if child:IsA("PostEffect") or child:IsA("Atmosphere") then
			table.insert(aside, child)
			child.Parent = nil
		end
	end
	-- the place's own look, as Cafeteria Clash's (HANDOFF §6)
	Lighting.ClockTime = 12.5
	Lighting.GeographicLatitude = 23.5
	Lighting.Brightness = 1.15
	Lighting.ColorShift_Top = Color3.fromHex("FFD9A0")
	Lighting.ColorShift_Bottom = Color3.new(0, 0, 0)
	Lighting.Ambient = Color3.fromHex("807E98")
	Lighting.OutdoorAmbient = Color3.fromHex("8E8CA2")
	Lighting.ExposureCompensation = 0.12
	folder = Instance.new("Folder")
	folder.Name = "SpecLookMaps"
	MapService.useFolder(folder)
end)

afterEach(function()
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
	for _, instance in added do
		instance:Destroy()
	end
	table.clear(added)
	for name, value in saved do
		(Lighting :: any)[name] = value
	end
	for _, instance in aside do
		instance.Parent = Lighting
	end
	table.clear(aside)
end)

describe("per-map lighting", function()
	it("puts the map's sun, colour shift and grade on, and the place's own look back for a map without one", function()
		local grade = cafeteriaGrade()
		local cafe = lightingNow()
		map("SpecBackyard", backyardLook())
		map("SpecCafeteria")

		play("SpecBackyard")
		expect(Lighting.ClockTime).toBe(14.5)
		expect(Lighting.GeographicLatitude).toBe(41)
		expect(Lighting.ColorShift_Top).toEqual(Color3.fromHex("FFF0D8"))
		expect(Lighting.Brightness).toBeCloseTo(1.15, 5) -- not set by the map: the place's own
		expect(grade.Contrast).toBeCloseTo(0.06, 5) -- the place's grade object carries the map's grade
		expect(grade.TintColor).toEqual(Color3.fromHex("F4FAFF"))
		local grades = 0
		for _, child in Lighting:GetChildren() do
			if child:IsA("ColorCorrectionEffect") then
				grades += 1
			end
		end
		expect(grades).toBe(1) -- no second grade stacked on top

		play("SpecCafeteria")
		expect(lightingNow()).toEqual(cafe)
		expect(grade.Brightness).toBeCloseTo(0.02, 5)
		expect(grade.Contrast).toBeCloseTo(0.18, 5)
		expect(grade.Saturation).toBeCloseTo(0.24, 5)
		expect(grade.TintColor).toEqual(Color3.fromHex("FFF4E4"))
	end)

	it("adds an effect the place doesn't have for the map that brings one, and takes it away after", function()
		local look = Instance.new("Configuration")
		look.Name = "Look"
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.42
		atmosphere.Parent = look
		map("SpecHazy", look)
		map("SpecPlain")
		local before = Lighting:FindFirstChildOfClass("Atmosphere")

		play("SpecHazy")
		local live = Lighting:FindFirstChildOfClass("Atmosphere")
		assert(live, "expected an Atmosphere on Lighting")
		expect(live.Density).toBeCloseTo(0.42, 5)

		play("SpecPlain")
		expect(Lighting:FindFirstChildOfClass("Atmosphere")).toBe(before) -- nil: the added one is gone
	end)

	it("reuses the place's own Atmosphere and Bloom, and a map can turn the bloom off", function()
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.15
		atmosphere.Color = Color3.fromHex("E8DCC8")
		atmosphere.Parent = Lighting
		table.insert(added, atmosphere)
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.05
		bloom.Parent = Lighting
		table.insert(added, bloom)
		local look = Instance.new("Configuration")
		look.Name = "Look"
		local hazy = Instance.new("Atmosphere")
		hazy.Density = 0.42
		hazy.Color = Color3.fromHex("D8E8F0")
		hazy.Parent = look
		local noBloom = Instance.new("BloomEffect")
		noBloom.Enabled = false
		noBloom.Parent = look
		map("SpecHazy", look)
		map("SpecPlain")
		play("SpecPlain")

		play("SpecHazy")
		expect(atmosphere.Density).toBeCloseTo(0.42, 5) -- the place's own object, no second one
		expect(atmosphere.Color).toEqual(Color3.fromHex("D8E8F0"))
		expect(bloom.Enabled).toBe(false)
		local count = 0
		for _, child in Lighting:GetChildren() do
			if child:IsA("Atmosphere") or child:IsA("BloomEffect") then
				count += 1
			end
		end
		expect(count).toBe(2)

		play("SpecPlain")
		expect(atmosphere.Density).toBeCloseTo(0.15, 5)
		expect(atmosphere.Color).toEqual(Color3.fromHex("E8DCC8"))
		expect(bloom.Enabled).toBe(true)
		expect(bloom.Intensity).toBeCloseTo(0.05, 5)
	end)

	it("puts the map's grade on CafeteriaGrade when Lighting has another ColorCorrectionEffect too", function()
		local decoy = Instance.new("ColorCorrectionEffect")
		decoy.Name = "AAADecoy"
		decoy.Contrast = 0.5
		decoy.Parent = Lighting
		table.insert(added, decoy)
		local grade = cafeteriaGrade()
		map("SpecBackyard", backyardLook())
		map("SpecCafeteria")
		play("SpecBackyard")
		expect(grade.Contrast).toBeCloseTo(0.06, 5)
		expect(decoy.Contrast).toBeCloseTo(0.5, 5)
	end)

	it("adds the map's grade back if the place's own was taken away after the look was read", function()
		local grade = cafeteriaGrade()
		map("SpecBackyard", backyardLook())
		map("SpecCafeteria")
		play("SpecCafeteria")
		grade:Destroy()
		play("SpecBackyard")
		expect(MapService.current()).toBe("SpecBackyard")
		local live = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
		assert(live, "expected the map's grade on Lighting")
		expect(live.Contrast).toBeCloseTo(0.06, 5)
		expect(Lighting.ClockTime).toBe(14.5)
	end)

	it("loads a map whose Look isn't a Configuration, with the place's look", function()
		local look = Instance.new("Folder")
		look.Name = "Look"
		look:SetAttribute("ClockTime", 18)
		map("SpecFolderLook", look :: any)
		map("SpecFine")
		play("SpecFolderLook")
		expect(MapService.current()).toBe("SpecFolderLook")
		expect(Lighting.ClockTime).toBe(12.5)
	end)

	it("keeps the place's look for a map whose look data is broken, and still loads the map", function()
		local look = Instance.new("Configuration")
		look.Name = "Look"
		look:SetAttribute("ClockTime", "noon")
		look:SetAttribute("Sunshine", 3)
		look:SetAttribute("GeographicLatitude", 10)
		map("SpecBroken", look)
		map("SpecFine")
		play("SpecBroken")
		expect(MapService.current()).toBe("SpecBroken")
		expect(Lighting.ClockTime).toBe(12.5)
		expect(Lighting.GeographicLatitude).toBe(10) -- the good value still counts
	end)

	it("leaves Lighting alone in a place with no map folder", function()
		local before = lightingNow()
		MapService.loadForMatch() -- the spec folder is empty
		expect(lightingNow()).toEqual(before)
	end)
end)

return nil
