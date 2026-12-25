--!strict
-- What the Backyard pieces draw (#102): each warning is the server's shape and time, and a round that ends drops it.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, beforeEach, afterEach =
	JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.beforeEach, JestGlobals.afterEach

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

local function shapes(id: string): { [string]: CylinderHandleAdornment }
	local folder = Workspace:FindFirstChild(BackyardFx.FOLDER_NAME) :: Folder
	local anchor = folder and folder:FindFirstChild(id)
	local found = {}
	if anchor then
		for _, child in anchor:GetChildren() do
			if child:IsA("CylinderHandleAdornment") then
				found[child.Name] = child
			end
		end
	end
	return found
end

local function puffed(): boolean
	local folder = Workspace:FindFirstChild(BackyardFx.FOLDER_NAME) :: Folder
	return folder:FindFirstChildWhichIsA("ParticleEmitter", true) ~= nil
end

-- The solid lumps (water, foam, the gnome's bubble) that are in the world now.
local function lumps(id: string): { BasePart }
	local folder = Workspace:FindFirstChild(BackyardFx.FOLDER_NAME) :: Folder
	local anchor = folder and folder:FindFirstChild(id)
	local found = {}
	if anchor then
		for _, child in anchor:GetChildren() do
			if child:IsA("BasePart") and child.Transparency < 1 then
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
		BackyardFx.step(100)
		expect(shapes("Sprinkler").Line.Radius).toBeCloseTo(8)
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
	it("fills the wedge to the server's range by the spray", function()
		gnome(100)
		expect(shapes("GnomeTurret").Base1.Radius).toBeCloseTo(36)
		BackyardFx.step(100.5)
		expect(shapes("GnomeTurret").Fill1.Radius).toBeCloseTo(18)
		BackyardFx.step(101)
		expect(shapes("GnomeTurret").Fill1.Radius).toBeCloseTo(36)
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

	it("puts its floor shapes away once the flash is over, while the Body turns back", function()
		gnome(100)
		BackyardFx.step(101)
		BackyardFx.step(101 + BackyardFxModel.POP_SECONDS + 0.01)
		for _, shape in shapes("GnomeTurret") do
			expect(shape.Visible).toBe(false)
		end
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
		expect(brightness(plate.Color)).toBeLessThan(brightness(PINK) * 0.8)
		BackyardFx.stop()
		expect(plate.Color:ToHex()).toBe(PINK:ToHex())
	end)

	it("lights up again by itself when the cooldown is over", function()
		local model = piece("GnomeTurret", "GnomeTurret")
		local plate = part("Plate", Vector3.new(5, 0.2, 5), AT, model)
		plate.Color = PINK
		model:SetAttribute("ReadyAt", Workspace:GetServerTimeNow() + 0.2)
		BackyardFx.attachPlate(model)
		task.wait(0.4)
		expect(brightness(plate.Color)).toBeGreaterThan(brightness(PINK) * 0.95)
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
		expect(brightness(plate.Color)).toBeLessThan(brightness(PINK) * 0.8)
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

	it("gives the first of two players their puff when the second steps on during the dip", function()
		local model = piece("Trampoline", "Trampoline_A")
		part("Pad", Vector3.new(8, 1, 8), AT, model)
		bounce("Trampoline_A")
		BackyardFx.step(100.1)
		expect(puffed()).toBe(false)
		BackyardFx.onTrampoline(
			{ pieceId = "Trampoline_A", combatantId = 2, steppedAt = 100.1, launchesAt = 100.35 },
			100.1
		)
		expect(puffed()).toBe(true)
	end)

	it("gives no puff for a first throw that is long over, after a client froze", function()
		local model = piece("Trampoline", "Trampoline_A")
		part("Pad", Vector3.new(8, 1, 8), AT, model)
		bounce("Trampoline_A")
		BackyardFx.onTrampoline(
			{ pieceId = "Trampoline_A", combatantId = 2, steppedAt = 101, launchesAt = 101.25 },
			101
		)
		expect(puffed()).toBe(false)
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
		expect(shapes("Sprinkler").Line.Visible).toBe(true)
		expect(shapes("GnomeTurret").Line1.Visible).toBe(true)
		BackyardFx.step(100.01)
		BackyardFx.step(100.1)
		expect(shapes("Sprinkler").Fill.Visible).toBe(true)
		expect(shapes("GnomeTurret").Fill1.Visible).toBe(true)
		expect(#lumps("Sprinkler")).toBe(0)
		expect(#lumps("GnomeTurret")).toBe(0)
		expect(puffed()).toBe(false)
	end)

	it("sinks the mat a quarter as far, and puffs nothing", function()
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
		expect(puffed()).toBe(false)
	end)
end)
