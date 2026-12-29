--!strict
-- What the Backyard pieces draw (#102): each warning is the server's shape and time, and a round that ends drops it.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, beforeEach, afterEach =
	JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.beforeEach, JestGlobals.afterEach

local Config = require(ReplicatedStorage.Shared.Config)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)
local BackyardFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.BackyardFx)
local BackyardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.BackyardFxModel)

local AT = Vector3.new(1500, 200, 1500) -- away from any map
local made: { Instance } = {}
local cameraBefore: CFrame
local heard: { string } = {} -- the sounds asked for
local silenced: { string } = {} -- the sounds cut short
local play, cut, still = Sfx.play, Sfx.cut, BackyardFx.still

local function part(name: string, size: Vector3, position: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = position
	p.Parent = parent
	return p
end

local function piece(kind: string, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Kind", kind)
	model.Parent = Workspace
	CollectionService:AddTag(model, "Interactive")
	table.insert(made, model)
	return model
end

local function camera(position: Vector3)
	(Workspace.CurrentCamera :: Camera).CFrame = CFrame.new(position)
end

local function shapes(id: string): { [string]: any }
	local folder = Workspace:FindFirstChild(BackyardFx.FOLDER_NAME) :: Folder
	local anchor = folder and folder:FindFirstChild(id)
	local found = {}
	if anchor then
		for _, child in anchor:GetChildren() do
			if child:IsA("HandleAdornment") then
				found[child.Name] = child
			end
		end
	end
	return found
end

local function visible(id: string, name: string): boolean
	local shape = shapes(id)[name]
	return shape ~= nil and shape.Visible
end

-- The bottom and the top of a cylinder.
local function ends(shape: any): (number, number)
	return shape.CFrame.Y - shape.Height / 2, shape.CFrame.Y + shape.Height / 2
end

-- A wall's crest and foot wrap its ends. Two faces at one height would flicker.
local function expectNoFlicker(id: string, name: string)
	local found = shapes(id)
	local bottom, top = ends(found[name])
	local footBottom, footTop = ends(found[`{name}Foot`])
	local capBottom, capTop = ends(found[`{name}Cap`])
	expect(top).toBeLessThan(capTop - 0.02)
	expect(top).toBeGreaterThan(capBottom + 0.02) -- and no gap
	expect(bottom).toBeGreaterThan(footBottom + 0.02)
	expect(bottom).toBeLessThan(footTop - 0.02)
end

-- The solid lumps (clouds, water, foam, the gnome's bubble) that are in the world now, or their ink edges.
local function lumps(id: string, kind: string?): { BasePart }
	local folder = Workspace:FindFirstChild(BackyardFx.FOLDER_NAME) :: Folder
	local anchor = folder and folder:FindFirstChild(id)
	local found = {}
	if anchor then
		for _, child in anchor:GetChildren() do
			if child:IsA("BasePart") and child.Transparency < 1 and child.Name:find(kind or "Lump") then
				table.insert(found, child)
			end
		end
	end
	return found
end

local function shown(id: string): boolean
	if #lumps(id) > 0 then
		return true
	end
	for _, shape in shapes(id) do
		if shape.Visible then
			return true
		end
	end
	return false
end

local function sprinkler(burstsAt: number)
	BackyardFx.onSprinkler({ pieceId = "Sprinkler", centre = AT, radius = 8, burstsAt = burstsAt }, burstsAt - 1.5)
end

local function gnome(steppedAt: number, now: number?)
	BackyardFx.onGnome({
		pieceId = "GnomeTurret",
		origin = AT,
		direction = Vector3.xAxis,
		range = 36,
		degrees = 20,
		steppedAt = steppedAt,
		spraysAt = steppedAt + 1,
		readyAt = steppedAt + 13,
	}, now or steppedAt)
end

beforeEach(function()
	cameraBefore = (Workspace.CurrentCamera :: Camera).CFrame
	camera(AT + Vector3.new(0, 5, 10))
	Sfx.play = function(name: string): boolean
		table.insert(heard, name)
		return true
	end
	Sfx.cut = function(name: string)
		table.insert(silenced, name)
	end
	BackyardFx.still = function() -- whatever this computer's own setting is
		return false
	end
end)

afterEach(function()
	BackyardFx.stop()
	Sfx.play, Sfx.cut, BackyardFx.still = play, cut, still
	table.clear(heard)
	table.clear(silenced);
	(Workspace.CurrentCamera :: Camera).CFrame = cameraBefore
	for _, instance in made do
		instance:Destroy()
	end
	table.clear(made)
end)

describe("BackyardFx sprinkler", function()
	it("shows the server's radius and fills outwards until the burst", function()
		sprinkler(100)
		expect(shapes("Sprinkler").Rim.Radius).toBeCloseTo(8)
		BackyardFx.step(99.25)
		expect(shapes("Sprinkler").Line.Radius).toBeCloseTo(4)
		BackyardFx.step(99.999)
		expect(shapes("Sprinkler").Line.Radius).toBeCloseTo(8, 1)
	end)

	it("flashes white at the burst, then a wave wipes the floor clean out to the ring and no further", function()
		sprinkler(100)
		BackyardFx.step(99.9)
		expect(visible("Sprinkler", "Wave")).toBe(false)
		BackyardFx.step(100.01)
		expect(shapes("Sprinkler").Fill.Color3).toBe(Color3.new(1, 1, 1))
		BackyardFx.step(100.1)
		local found = shapes("Sprinkler")
		expect(found.Fill.Color3).toBe(BackyardFx.PUSH)
		expect(found.Wave.Radius).toBeGreaterThan(5)
		expect(found.Base.InnerRadius).toBeCloseTo(found.Wave.Radius)
		expectNoFlicker("Sprinkler", "Wave")
		expect(found.Rim.Visible).toBe(true) -- solid until the wave is there
		expect(found.Rim.Transparency).toBe(0)
		BackyardFx.step(100.2) -- the wave is past the band and on the rim
		expect(visible("Sprinkler", "Band")).toBe(false)
		expect(visible("Sprinkler", "Rim")).toBe(true)
		BackyardFx.step(100 + BackyardFxModel.SWEEP_SECONDS + 0.01)
		expect(visible("Sprinkler", "Rim")).toBe(false)
		expect(found.Wave.Visible).toBe(true)
		expect(found.Wave.Radius).toBeCloseTo(8)
	end)

	it("stands each shape on the floor, so the ink's side hides the paint under it", function()
		sprinkler(100)
		local found = shapes("Sprinkler")
		local rimFoot, rimTop = ends(found.Rim)
		local baseFoot, baseTop = ends(found.Base)
		expect(rimFoot).toBeCloseTo(baseFoot, 3)
		expect(rimTop - baseTop).toBeGreaterThan(0.03) -- two tops too close together flicker
	end)

	it("lies over the flat marks on a map's floor: paving 0.16 studs high would hide its colour", function()
		sprinkler(100)
		BackyardFx.step(99)
		for _, shape in shapes("Sprinkler") do
			expect(shape.CFrame.Y - shape.Height / 2).toBeGreaterThan(0.16)
		end
	end)

	it("draws rims, band and line over everything, but not the colour that would hide who stands on it", function()
		sprinkler(100)
		gnome(100)
		for _, id in { "Sprinkler", "GnomeTurret" } do
			for name, shape in shapes(id) do
				expect(shape.AlwaysOnTop).toBe(not (name:find("^Base") or name:find("^Fill")))
			end
		end
	end)

	it("gives every drop of water an ink edge", function()
		sprinkler(100)
		BackyardFx.step(100.01)
		BackyardFx.step(100.2)
		expect(#lumps("Sprinkler", "Edge")).toBe(#lumps("Sprinkler"))
	end)

	it("clears itself after the burst", function()
		sprinkler(100)
		BackyardFx.step(100.01)
		expect(shown("Sprinkler")).toBe(true)
		BackyardFx.step(100 + BackyardFxModel.SPLASH_SECONDS + 0.01)
		expect(shown("Sprinkler")).toBe(false)
	end)

	it("throws water at the burst, and none without a burst", function()
		sprinkler(100)
		BackyardFx.step(99.9)
		expect(#lumps("Sprinkler")).toBe(0)
		BackyardFx.step(100.01)
		BackyardFx.step(100.2)
		expect(#lumps("Sprinkler")).toBeGreaterThan(5)
	end)

	it("throws small, thin drops whose ink runs to a point, not eggs", function()
		sprinkler(100)
		BackyardFx.step(100.01)
		BackyardFx.step(100.2)
		expect(#lumps("Sprinkler", "Edge")).toBe(#lumps("Sprinkler"))
		for _, drop in lumps("Sprinkler") do
			local size = drop.Size
			expect(size.X).toBeLessThan(0.6)
			expect(size.Z).toBeGreaterThan(3.5 * size.X)
			local ink = ((drop.Parent :: Instance):FindFirstChild((drop.Name:gsub("Lump", "Edge"))) :: BasePart).Size
			expect(ink.Z - size.Z).toBeGreaterThan(2 * (ink.X - size.X))
			expect((ink.X - size.X) / 2).toBeLessThan(0.17 * size.X) -- a thin line: more water than ink
		end
	end)

	it("shows no late splash when the warning reaches the client long after the burst", function()
		sprinkler(100)
		BackyardFx.step(100 + BackyardFx.LATE_SECONDS + 0.01)
		expect(#lumps("Sprinkler")).toBe(0)
	end)

	it("is skipped while the camera is past EffectRange, and shows once it comes near", function()
		camera(AT + Vector3.new(31, 0, 0))
		sprinkler(100)
		expect(shown("Sprinkler")).toBe(false)
		camera(AT + Vector3.new(20, 0, 0))
		BackyardFx.step(99)
		expect(shown("Sprinkler")).toBe(true)
		BackyardFx.step(100.01)
		BackyardFx.step(100.1)
		expect(#lumps("Sprinkler")).toBeGreaterThan(5)
		camera(AT + Vector3.new(31, 0, 0)) -- thrown out of range in the middle of the splash
		BackyardFx.step(100.15)
		expect(shown("Sprinkler")).toBe(false)
	end)

	it("is dropped when the round ends before the burst", function()
		sprinkler(100)
		BackyardFx.onRoundState({ phase = "Draft" }, 99)
		expect(shown("Sprinkler")).toBe(false)
		BackyardFx.step(100.01)
		expect(shown("Sprinkler")).toBe(false)
	end)

	it("hisses until the burst, or until the round drops the warning", function()
		sprinkler(100)
		BackyardFx.step(99.9)
		expect(heard).toEqual({ "SprinklerHiss" })
		expect(silenced).toEqual({})
		BackyardFx.step(100)
		expect(silenced).toEqual({ "SprinklerHiss" })
		expect(heard).toEqual({ "SprinklerHiss", "SprinklerBurst" })
		sprinkler(200)
		BackyardFx.onRoundState({ phase = "Draft" }, 199)
		expect(silenced).toEqual({ "SprinklerHiss", "SprinklerHiss" })
	end)

	it("cuts a hiss that outlived the whole act on a client that froze, without a late splash", function()
		sprinkler(100)
		BackyardFx.step(105)
		expect(silenced).toEqual({ "SprinklerHiss" })
		expect(heard).toEqual({ "SprinklerHiss" })
		expect(shown("Sprinkler")).toBe(false)
	end)

	it("doesn't hiss when the warning reaches the client after the burst", function()
		BackyardFx.onSprinkler({ pieceId = "Sprinkler", centre = AT, radius = 8, burstsAt = 100 }, 100.1)
		expect(heard).toEqual({})
		BackyardFx.step(100.1)
		expect(heard).toEqual({ "SprinklerBurst" })
	end)

	it("clears a splash that a frozen client never finished when the next warning comes", function()
		sprinkler(100)
		BackyardFx.step(100.01)
		BackyardFx.step(100.2)
		expect(#lumps("Sprinkler")).toBeGreaterThan(5)
		sprinkler(110)
		expect(#lumps("Sprinkler")).toBe(0)
		expect(shapes("Sprinkler").Rim.Visible).toBe(true)
	end)
end)

describe("BackyardFx gnome", function()
	-- Degrees of the wedge that have filled.
	local function filled(): number
		local degrees, slices = 0, 0
		for name, shape in shapes("GnomeTurret") do
			if shape.Visible and name:find("Fill") then
				degrees += shape.Angle
				slices += 1
			end
		end
		return degrees - BackyardFx.SEAM * (slices - 1)
	end

	it("opens from the middle to both sides by the spray, all along the wedge at once", function()
		gnome(100)
		expect(shapes("GnomeTurret").Base1.Radius).toBeCloseTo(36)
		BackyardFx.step(100.5)
		expect(filled()).toBeCloseTo(10)
		expect(visible("GnomeTurret", "Fill3")).toBe(true) -- the middle first
		expect(visible("GnomeTurret", "Fill1")).toBe(false)
		expect(visible("GnomeTurret", "Fill5")).toBe(false)
		for _, name in { "LineLeft", "LineRight" } do
			expect(shapes("GnomeTurret")[name].Visible).toBe(true)
			expect(shapes("GnomeTurret")[name].Size.Z).toBeGreaterThan(34) -- near and far players see the time left
		end
		BackyardFx.step(100.999)
		expect(filled()).toBeCloseTo(20, 1)
		local side = math.sin(math.rad(10))
		expect(shapes("GnomeTurret").LineLeft.CFrame.LookVector.X).toBeCloseTo(-side, 2)
		expect(shapes("GnomeTurret").LineRight.CFrame.LookVector.X).toBeCloseTo(side, 2)
	end)

	it("lays its slices over each other, so no bright seam runs down the wedge, but never past its sides", function()
		gnome(100)
		local found = shapes("GnomeTurret")
		for i = 1, 4 do
			expect(found[`Base{i}`].Angle).toBeCloseTo(4 + BackyardFx.SEAM)
		end
		expect(found.Base1.Transparency).toBe(0) -- see-through paint is brighter where two slices meet
		expect(BackyardFx.SEAM).toBeGreaterThan(0)
		expect(found.Base5.Angle).toBeCloseTo(4)
	end)

	it("pops its bubble white at the spray, and the foam covers the lane at once", function()
		gnome(100)
		BackyardFx.step(100.9)
		local bubble = lumps("GnomeTurret")[1]
		local before = bubble.Size.X
		BackyardFx.step(101.01)
		expect(bubble.Size.X).toBeGreaterThan(before)
		expect(bubble.Color).toBe(Color3.new(1, 1, 1))
		BackyardFx.step(101.1)
		expect(bubble.Transparency).toBe(1)
		expect(#lumps("GnomeTurret", "Edge")).toBe(#lumps("GnomeTurret"))
		local nearest, farthest = math.huge, 0
		for _, lump in lumps("GnomeTurret") do
			local out = lump.Position.X - AT.X
			nearest, farthest = math.min(nearest, out), math.max(farthest, out)
		end
		expect(nearest).toBeLessThan(10)
		expect(farthest).toBeGreaterThan(28)
	end)

	it("mixes three tints of its pink in the foam", function()
		gnome(100)
		BackyardFx.step(101)
		BackyardFx.step(101.1)
		local tints, count = {}, 0
		for _, lump in lumps("GnomeTurret") do
			local tint = lump.Color:ToHex()
			if not tints[tint] then
				tints[tint] = true
				count += 1
			end
		end
		expect(count).toBe(3)
	end)

	it("keeps the wedge as a pale sheet with its ink edge under the foam, then wipes it with the foam", function()
		gnome(100)
		BackyardFx.step(101)
		for _, since in { 0.08, 0.2 } do
			BackyardFx.step(101 + since)
			for i = 1, 5 do
				local sheet = shapes("GnomeTurret")[`Base{i}`]
				expect(sheet.Visible).toBe(true)
				expect(sheet.InnerRadius).toBe(0)
				expect(visible("GnomeTurret", `Rim{i}`)).toBe(true)
				expect(visible("GnomeTurret", `Fill{i}`)).toBe(false) -- the warning's colour would say it still hurts
			end
			expect(visible("GnomeTurret", "Left")).toBe(true)
			expect(visible("GnomeTurret", "LineLeft")).toBe(false)
		end
		BackyardFx.step(101.47)
		expect(shapes("GnomeTurret").Base3.InnerRadius).toBeGreaterThan(18)
		expect(visible("GnomeTurret", "Rim3")).toBe(true)
	end)

	it("throws no foam past the sheet where cover beside a lump cuts it short", function()
		-- Aiming along X, right is Z. Cover on the right only, from X 14 to 16.
		table.insert(made, part("Hedge", Vector3.new(2, 9, 20), AT + Vector3.new(15, 4.5, 11), Workspace))
		gnome(100)
		BackyardFx.step(101)
		BackyardFx.step(101.2)
		expect(shapes("GnomeTurret").Base4.Radius).toBeCloseTo(36) -- open on its inner side: up to 6 degrees right
		expect(shapes("GnomeTurret").Base5.Radius).toBeLessThan(17)
		local beyond, farthest = 0, 0
		for _, lump in lumps("GnomeTurret") do
			local from = lump.Position - AT
			if from.X + lump.Size.Z / 2 > 17 then
				beyond += 1
				farthest = math.max(farthest, from.X + lump.Size.Z / 2)
				expect(from.Z + lump.Size.X / 2).toBeLessThan(from.X * math.tan(math.rad(6)) + 0.4)
			end
		end
		expect(beyond).toBeGreaterThan(3) -- the open side still gets its foam
		expect(farthest).toBeGreaterThan(30) -- to its end
	end)

	it("blows up a bubble on the nozzle through the warning, for players who see the floor edge-on", function()
		gnome(100)
		BackyardFx.step(100.2)
		local early = lumps("GnomeTurret")
		expect(#early).toBe(1)
		local small = early[1].Size.X
		BackyardFx.step(100.9)
		expect(early[1].Size.X).toBeGreaterThan(small)
		expect(early[1].Position.X).toBeGreaterThan(AT.X) -- on the side it aims at
	end)

	it("stops at tall cover and runs over low cover", function()
		local tall = part("Hedge", Vector3.new(2, 9, 40), AT + Vector3.new(15, 4.5, 0), Workspace)
		table.insert(made, tall)
		gnome(100)
		expect(shapes("GnomeTurret").Base3.Radius).toBeLessThan(16)
		tall.Size = Vector3.new(2, 3.5, 40)
		tall.Position = AT + Vector3.new(15, 1.75, 0)
		gnome(200)
		expect(shapes("GnomeTurret").Base3.Radius).toBeCloseTo(36)
	end)

	it("draws the shortened side of the wedge where the cover stands", function()
		-- Aiming along X, right is Z. Cover on the right only.
		table.insert(made, part("Hedge", Vector3.new(2, 9, 20), AT + Vector3.new(15, 4.5, 11), Workspace))
		gnome(100)
		local found = shapes("GnomeTurret")
		expect(found.Base1.Radius).toBeCloseTo(36)
		expect(found.Base5.Radius).toBeLessThan(17)
		-- The engine draws a sector from the shape's X, turning towards its Y.
		local function middle(shape: CylinderHandleAdornment): Vector3
			local half = math.rad(shape.Angle / 2)
			local anchor = shape.Adornee :: BasePart
			return anchor.CFrame * shape.CFrame * Vector3.new(math.cos(half), math.sin(half), 0) - anchor.Position
		end
		expect(middle(found.Base3):Dot(Vector3.xAxis)).toBeGreaterThan(0.99)
		expect(middle(found.Base1).Z).toBeLessThan(-0.1)
		expect(middle(found.Base5).Z).toBeGreaterThan(0.1)
	end)

	it("puts its floor shapes away once they are wiped, while the Body turns back", function()
		gnome(100)
		BackyardFx.step(101)
		BackyardFx.step(101 + BackyardFxModel.FOAM_SECONDS + 0.01)
		for _, shape in shapes("GnomeTurret") do
			expect(shape.Visible).toBe(false)
		end
		expect(#lumps("GnomeTurret")).toBe(0)
		expect(#lumps("GnomeTurret", "Edge")).toBe(0)
	end)

	it("keeps a spray that ended the round, and drops one that never came", function()
		gnome(100)
		BackyardFx.onRoundState({ phase = "MatchEnd" }, 101.01)
		BackyardFx.step(101.02)
		expect(shown("GnomeTurret")).toBe(true)
		gnome(200)
		BackyardFx.onRoundState({ phase = "MatchEnd" }, 200.5)
		expect(shown("GnomeTurret")).toBe(false)
	end)

	it("sounds its lock-on until the spray, and not at all once it has sprayed", function()
		gnome(100)
		expect(heard).toEqual({ "GnomeLock" })
		BackyardFx.step(101)
		expect(silenced).toEqual({ "GnomeLock" })
		expect(heard).toEqual({ "GnomeLock", "GnomeSpray" })
		gnome(200, 201.1)
		expect(heard).toEqual({ "GnomeLock", "GnomeSpray" })
	end)

	it("turns the model's Body to the target and back again", function()
		local model = piece("GnomeTurret", "GnomeTurret")
		local body = part("Body", Vector3.new(2, 3, 2), AT + Vector3.new(0, 1.5, 0), model)
		local rest = body.CFrame
		gnome(100)
		BackyardFx.step(100.9)
		expect(body.CFrame.LookVector:Dot(Vector3.xAxis)).toBeGreaterThan(0.99)
		expect((body.Position - rest.Position).Magnitude).toBeLessThan(0.01)
		BackyardFx.step(101 + BackyardFx.GNOME_SECONDS + 0.01)
		expect(body.CFrame.LookVector:Dot(rest.LookVector)).toBeGreaterThan(0.99)
	end)

	it("puts the Body back when it is stopped half-way", function()
		local model = piece("GnomeTurret", "GnomeTurret")
		local body = part("Body", Vector3.new(2, 3, 2), AT + Vector3.new(0, 1.5, 0), model)
		local rest = body.CFrame
		gnome(100)
		BackyardFx.step(100.9)
		BackyardFx.stop()
		expect(body.CFrame.LookVector:Dot(rest.LookVector)).toBeGreaterThan(0.99)
	end)
end)

describe("BackyardFx plate", function()
	local PINK = Color3.fromRGB(255, 126, 182)

	local function brightness(color: Color3): number
		return color.R + color.G + color.B
	end

	it("is dark while the gnome cools, and gets its own colour back", function()
		local model = piece("GnomeTurret", "GnomeTurret")
		local plate = part("Plate", Vector3.new(5, 0.2, 5), AT, model)
		plate.Color = PINK
		model:SetAttribute("ReadyAt", Workspace:GetServerTimeNow() + 60)
		BackyardFx.attachPlate(model)
		expect(brightness(plate.Color)).toBeLessThan(brightness(PINK) * 0.65)
		BackyardFx.stop()
		expect(plate.Color:ToHex()).toBe(PINK:ToHex())
	end)

	it("lights up again by itself when the cooldown is over", function()
		local model = piece("GnomeTurret", "GnomeTurret")
		local plate = part("Plate", Vector3.new(5, 0.2, 5), AT, model)
		plate.Color = PINK
		model:SetAttribute("ReadyAt", Workspace:GetServerTimeNow() + 0.2)
		BackyardFx.attachPlate(model)
		task.wait(0.25)
		local least, most = math.huge, 0
		for _ = 1, 26 do -- one whole pulse
			local seen = brightness(plate.Color)
			least, most = math.min(least, seen), math.max(most, seen)
			task.wait(0.05)
		end
		expect(most).toBeLessThan(brightness(PINK) * 1.01) -- paler than its own pink is white in the garden's sun
		expect(least).toBeLessThan(brightness(PINK) * 0.9)
		expect(least).toBeGreaterThan(brightness(PINK) * 0.7) -- and never as dark as while it cools
	end)

	it("calms a pulse that is already running when Reduced Motion is switched on", function()
		local model = piece("GnomeTurret", "GnomeTurret")
		local plate = part("Plate", Vector3.new(5, 0.2, 5), AT, model)
		plate.Color = PINK
		model:SetAttribute("ReadyAt", Workspace:GetServerTimeNow() - 1)
		BackyardFx.attachPlate(model)
		BackyardFx.still = function()
			return true
		end
		BackyardFx.refreshPlates()
		local least = math.huge
		for _ = 1, 26 do -- one whole pulse
			least = math.min(least, brightness(plate.Color))
			task.wait(0.05)
		end
		expect(least).toBeGreaterThan(brightness(PINK) * 0.9)
		expect(least).toBeLessThan(brightness(PINK) * 0.99) -- calmer, not gone
	end)

	it("works on a plate that arrives after its gnome, as streaming can do", function()
		local model = piece("GnomeTurret", "GnomeTurret")
		model:SetAttribute("ReadyAt", Workspace:GetServerTimeNow() + 60)
		BackyardFx.attachPlate(model)
		local plate = Instance.new("Part")
		plate.Name = "Plate"
		plate.Anchored = true
		plate.Color = PINK
		plate.Parent = model
		task.wait()
		expect(brightness(plate.Color)).toBeLessThan(brightness(PINK) * 0.65)
	end)
end)

describe("BackyardFx trampoline", function()
	local function bounce(id: string)
		BackyardFx.onTrampoline({ pieceId = id, combatantId = 1, steppedAt = 100, launchesAt = 100.25 }, 100)
	end

	it("dips a Mat nobody stands on, then puts it back", function()
		local model = piece("Trampoline", "Trampoline_A")
		part("Base", Vector3.new(8, 1, 8), AT + Vector3.new(0, 0.5, 0), model)
		local mat = part("Mat", Vector3.new(7, 0.2, 7), AT + Vector3.new(0, 1.1, 0), model)
		mat.CanCollide = false
		local rest = mat.Position.Y
		bounce("Trampoline_A")
		BackyardFx.step(100.25)
		expect(mat.Position.Y).toBeCloseTo(rest - BackyardFxModel.DIP_STUDS, 2)
		BackyardFx.step(102)
		expect(mat.Position.Y).toBeCloseTo(rest, 3)
	end)

	it("goes on sinking from where the mat is when a second player steps on during the dip", function()
		local model = piece("Trampoline", "Trampoline_A")
		local mat = part("Mat", Vector3.new(7, 0.2, 7), AT, model)
		mat.CanCollide = false
		bounce("Trampoline_A")
		BackyardFx.step(100.1)
		local sunk = mat.Position.Y
		expect(sunk).toBeLessThan(AT.Y - 0.2)
		BackyardFx.onTrampoline(
			{ pieceId = "Trampoline_A", combatantId = 2, steppedAt = 100.1, launchesAt = 100.35 },
			100.1
		)
		expect(mat.Position.Y).toBeCloseTo(sunk, 2)
		BackyardFx.step(100.35)
		expect(mat.Position.Y).toBeCloseTo(AT.Y - BackyardFxModel.DIP_STUDS, 2)
		BackyardFx.step(102)
		expect(mat.Position.Y).toBeCloseTo(AT.Y, 3)
	end)

	it("doesn't jerk the mat when a second step's event comes late, while it still swings from the first", function()
		local model = piece("Trampoline", "Trampoline_A")
		local mat = part("Mat", Vector3.new(7, 0.2, 7), AT, model)
		mat.CanCollide = false
		bounce("Trampoline_A")
		for _, stepped in { 100.3, 100.6 } do -- 0.05 s of lag each time
			BackyardFx.step(stepped + 0.05)
			local before = mat.Position.Y
			BackyardFx.onTrampoline(
				{ pieceId = "Trampoline_A", combatantId = 2, steppedAt = stepped, launchesAt = stepped + 0.25 },
				stepped + 0.05
			)
			expect(mat.Position.Y).toBeCloseTo(before, 3)
			BackyardFx.step(stepped + 0.25)
			expect(mat.Position.Y).toBeCloseTo(AT.Y - BackyardFxModel.DIP_STUDS, 2)
		end
		BackyardFx.step(103)
		expect(mat.Position.Y).toBeCloseTo(AT.Y, 3) -- three dips over each other, and still at rest where it began
	end)

	it("closes a ring on the middle of the mat by the throw", function()
		part("Pad", Vector3.new(8, 1, 8), AT, piece("Trampoline", "Trampoline_A"))
		bounce("Trampoline_A")
		expect(shapes("Trampoline_A").Line.Radius).toBeCloseTo(Config.Trampoline.PadRadius)
		BackyardFx.step(100.125)
		expect(shapes("Trampoline_A").Line.Radius).toBeCloseTo(Config.Trampoline.PadRadius / 2)
	end)

	it("shoots its hoops up at the throw, to the height the throw goes, and never before it", function()
		part("Pad", Vector3.new(8, 1, 8), AT, piece("Trampoline", "Trampoline_A"))
		bounce("Trampoline_A")
		BackyardFx.step(100.24)
		expect(visible("Trampoline_A", "Hoop1")).toBe(false)
		expect(visible("Trampoline_A", "Line")).toBe(true)
		BackyardFx.step(100.26)
		expect(visible("Trampoline_A", "Hoop1")).toBe(true)
		expect(visible("Trampoline_A", "Line")).toBe(false)
		expect(visible("Trampoline_A", "Flash")).toBe(true)
		expect(visible("Trampoline_A", "Rim")).toBe(true) -- white on a pale floor needs its ink edge
		expect(shapes("Trampoline_A").Flash.AlwaysOnTop).toBe(false)
		BackyardFx.step(100.4)
		expect(visible("Trampoline_A", "Flash")).toBe(false)
		local all = shapes("Trampoline_A")
		expect(all.Hoop1.CFrame.Y).toBeGreaterThan(all.Hoop2.CFrame.Y)
		expect(all.Hoop2.CFrame.Y).toBeGreaterThan(all.Hoop3.CFrame.Y)
		expect(all.Hoop3.Visible).toBe(true)
		expectNoFlicker("Trampoline_A", "Hoop3")
		BackyardFx.step(100.53)
		local hoop = shapes("Trampoline_A").Hoop1
		expect(hoop.CFrame.Y).toBeGreaterThan(Config.Trampoline.Rise * 0.9)
		expect(hoop.CFrame.Y).toBeLessThan(Config.Trampoline.Rise + 1)
		expect(hoop.Radius).toBeLessThan(Config.Trampoline.PadRadius * 0.7)
		BackyardFx.step(100.8)
		expect(shown("Trampoline_A")).toBe(false)
	end)

	it("keeps the first player's hoops when a second steps on while they rise", function()
		part("Pad", Vector3.new(8, 1, 8), AT, piece("Trampoline", "Trampoline_A"))
		bounce("Trampoline_A")
		BackyardFx.step(100.26)
		BackyardFx.onTrampoline(
			{ pieceId = "Trampoline_A", combatantId = 2, steppedAt = 100.3, launchesAt = 100.55 },
			100.3
		)
		expect(visible("Trampoline_A", "Hoop1")).toBe(true)
		expect(visible("Trampoline_A", "Line")).toBe(true) -- the second player's own warning
		local before = shapes("Trampoline_A").Hoop1.CFrame.Y
		BackyardFx.step(100.4)
		local first = shapes("Trampoline_A").Hoop1.CFrame.Y
		expect(first).toBeGreaterThan(before)
		BackyardFx.step(100.57) -- the second player's own throw
		expect(visible("Trampoline_A", "Hoop1")).toBe(true)
		expect(shapes("Trampoline_A").Hoop1.CFrame.Y).toBeLessThan(first)
	end)

	it("never moves a mat players stand on: it would drop them", function()
		local model = piece("Trampoline", "Trampoline_A")
		local mat = part("Mat", Vector3.new(8, 1, 8), AT + Vector3.new(0, 0.5, 0), model)
		bounce("Trampoline_A")
		BackyardFx.step(100.25)
		expect(mat.Position.Y).toBeCloseTo(AT.Y + 0.5, 3)
		expect(shown("Trampoline_A")).toBe(true) -- the closing ring still warns
	end)

	it("lies on the mat's top, whichever way the piece is turned", function()
		local model = piece("Trampoline", "Trampoline_A")
		local mat = part("Pad", Vector3.new(1, 8, 8), AT, model)
		mat.CFrame = CFrame.new(AT) * CFrame.Angles(0, 0, math.rad(90))
		bounce("Trampoline_A")
		local anchor = (Workspace:FindFirstChild(BackyardFx.FOLDER_NAME) :: Folder):FindFirstChild(
				"Trampoline_A"
			) :: Part
		expect(anchor.Position.Y).toBeCloseTo(AT.Y + 0.5, 1)
	end)

	it("rolls clouds out from under the throw, each with an ink edge, gone before the mat is still", function()
		part("Pad", Vector3.new(8, 1, 8), AT, piece("Trampoline", "Trampoline_A"))
		bounce("Trampoline_A")
		BackyardFx.step(100.24)
		expect(#lumps("Trampoline_A")).toBe(0)
		BackyardFx.step(100.4)
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch -- Studio may be emulating a phone
		expect(#lumps("Trampoline_A")).toBe(BackyardFxModel.counts(touch).Puff)
		expect(#lumps("Trampoline_A", "Edge")).toBe(#lumps("Trampoline_A"))
		BackyardFx.step(100.75)
		expect(#lumps("Trampoline_A")).toBe(0)
	end)

	it("gives the first of two players their puff when the second steps on during the dip", function()
		local model = piece("Trampoline", "Trampoline_A")
		part("Pad", Vector3.new(8, 1, 8), AT, model)
		bounce("Trampoline_A")
		BackyardFx.step(100.1)
		BackyardFx.onTrampoline(
			{ pieceId = "Trampoline_A", combatantId = 2, steppedAt = 100.1, launchesAt = 100.35 },
			100.1
		)
		expect(#lumps("Trampoline_A")).toBe(0)
		BackyardFx.step(100.33)
		expect(#lumps("Trampoline_A")).toBeGreaterThan(0)
	end)

	it("gives no puff for a first throw that is long over, after a client froze", function()
		local model = piece("Trampoline", "Trampoline_A")
		part("Pad", Vector3.new(8, 1, 8), AT, model)
		bounce("Trampoline_A")
		BackyardFx.onTrampoline(
			{ pieceId = "Trampoline_A", combatantId = 2, steppedAt = 101, launchesAt = 101.25 },
			101
		)
		expect(#lumps("Trampoline_A")).toBe(0)
	end)

	it("finishes a dip that the round's end interrupts: the server still throws", function()
		local model = piece("Trampoline", "Trampoline_A")
		part("Pad", Vector3.new(8, 1, 8), AT, model)
		bounce("Trampoline_A")
		BackyardFx.onRoundState({ phase = "Draft" }, 100.1)
		expect(shown("Trampoline_A")).toBe(true)
	end)

	it("measures a tagged part by itself, like the server, not by what hangs on it", function()
		local pad = part("Trampoline_A", Vector3.new(8, 1, 8), AT, Workspace)
		pad:SetAttribute("Kind", "Trampoline")
		CollectionService:AddTag(pad, "Interactive")
		table.insert(made, pad)
		part("Pole", Vector3.new(1, 10, 1), AT + Vector3.new(6, 5, 0), pad)
		bounce("Trampoline_A")
		local anchor = (Workspace:FindFirstChild(BackyardFx.FOLDER_NAME) :: Folder):FindFirstChild(
				"Trampoline_A"
			) :: Part
		expect(anchor.Position.Y).toBeCloseTo(AT.Y + 0.5, 1)
		expect(anchor.Position.X).toBeCloseTo(AT.X, 1)
	end)

	it("does nothing for a piece this client doesn't have", function()
		bounce("Nowhere")
		expect(shown("Nowhere")).toBe(false)
	end)
end)

describe("BackyardFx under Reduced Motion", function()
	it("keeps the warnings and the flash, and drops everything that flies", function()
		BackyardFx.still = function()
			return true
		end
		sprinkler(100)
		gnome(99)
		BackyardFx.step(99.9)
		expect(visible("Sprinkler", "Line")).toBe(true)
		expect(visible("GnomeTurret", "LineLeft")).toBe(true)
		BackyardFx.step(100.01)
		expect(shapes("Sprinkler").Fill.Color3).toBe(Color3.new(1, 1, 1))
		expect(shapes("GnomeTurret").Fill1.Color3).toBe(Color3.new(1, 1, 1))
		BackyardFx.step(100.1)
		expect(visible("Sprinkler", "Fill")).toBe(true)
		expect(visible("Sprinkler", "Wave")).toBe(false)
		expect(#lumps("Sprinkler")).toBe(0)
		expect(#lumps("GnomeTurret")).toBe(0)
	end)

	it("sinks the mat a quarter as far, with no puff and no hoops", function()
		BackyardFx.still = function()
			return true
		end
		local model = piece("Trampoline", "Trampoline_A")
		local mat = part("Mat", Vector3.new(7, 0.2, 7), AT, model)
		mat.CanCollide = false
		BackyardFx.onTrampoline(
			{ pieceId = "Trampoline_A", combatantId = 1, steppedAt = 100, launchesAt = 100.25 },
			100
		)
		BackyardFx.step(100.25)
		expect(mat.Position.Y).toBeCloseTo(AT.Y - BackyardFxModel.DIP_STUDS / 4, 2)
		BackyardFx.step(100.3)
		expect(visible("Trampoline_A", "Flash")).toBe(true)
		expect(#lumps("Trampoline_A")).toBe(0)
		expect(visible("Trampoline_A", "Hoop1")).toBe(false)
	end)
end)
