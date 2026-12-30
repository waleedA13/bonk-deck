--!strict
-- The painted finish on a gun in first person: gloss dashes and soft shade that lie on the model, cost next to nothing
-- and are never left in the air when the gun itself is not drawn.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ViewmodelLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelLook)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SCALE = 0.17
local PIVOT = CFrame.new(3, 5, -2) * CFrame.Angles(0.3, 0.7, -0.2)

-- A gun as Viewmodel builds it: one mesh whose middle is not where the model's pivot is.
local function gun(class: string): (Model, BasePart)
	local model = Instance.new("Model")
	local mesh = Instance.new(class :: any) :: BasePart
	mesh.Name = "Mesh"
	mesh.Size = Vector3.new(0.14, 0.29, 0.43)
	mesh.CFrame = PIVOT * CFrame.new(0, 0.06, -0.09)
	mesh.Parent = model
	model.PrimaryPart = mesh
	mesh.PivotOffset = mesh.CFrame:ToObjectSpace(PIVOT)
	return model, mesh
end

local function painted(id: string): (ViewmodelLook.Paint, BasePart)
	local model, mesh = gun("MeshPart")
	local paint = ViewmodelLook.paint(model, id, SCALE)
	assert(paint, id .. " has no paint")
	return paint, mesh
end

local function enabled(paint: ViewmodelLook.Paint): number
	local count = 0
	for _, beam in paint.beams do
		if beam.Enabled then
			count += 1
		end
	end
	return count
end

describe("ViewmodelLook strips", function()
	it("paints every gun, with gloss and with shade, in 12 strips at most", function()
		for id in WeaponConfig.Weapons do
			local strips = ViewmodelLook.STRIPS[id]
			expect(strips).toBeDefined()
			local kinds = { gloss = 0, shade = 0 }
			for _, strip in strips do
				kinds[strip.kind] += 1
			end
			expect(kinds.gloss).toBeGreaterThan(0)
			expect(kinds.shade).toBeGreaterThan(0)
			expect(#strips).toBeLessThanOrEqual(12)
		end
	end)

	it("has a length and a width that runs across it", function()
		for _, strips in ViewmodelLook.STRIPS do
			for _, strip in strips do
				local along = strip.to - strip.from
				expect(along.Magnitude).toBeGreaterThan(0.03)
				expect(strip.width).toBeGreaterThan(0)
				expect(math.abs(along.Unit:Dot(strip.across.Unit))).toBeLessThan(0.5)
			end
		end
	end)
end)

describe("ViewmodelLook.paint", function()
	it("draws each strip where it is on the gun, at the gun's size", function()
		for id, strips in ViewmodelLook.STRIPS do
			local paint = painted(id)
			expect(#paint.beams).toBe(#strips)
			for i, beam in paint.beams do
				local from, to = beam.Attachment0 :: Attachment, beam.Attachment1 :: Attachment
				local strip = strips[i]
				expect(((PIVOT * (strip.from * SCALE)) - from.WorldPosition).Magnitude).toBeLessThan(1e-4)
				expect(((PIVOT * (strip.to * SCALE)) - to.WorldPosition).Magnitude).toBeLessThan(1e-4)
				expect(beam.Width0).toBeCloseTo(strip.width * SCALE, 5)
				expect(beam.Width1).toBeCloseTo(strip.width * SCALE, 5)
			end
		end
	end)

	it("lies flat on the gun instead of turning to the camera, and needs no picture", function()
		local paint = painted("StarterPistol")
		for i, beam in paint.beams do
			local strip = ViewmodelLook.STRIPS.StarterPistol[i]
			local along = (strip.to - strip.from).Unit
			local across = (strip.across - along * strip.across:Dot(along)).Unit
			local drawn = PIVOT:VectorToObjectSpace((beam.Attachment0 :: Attachment).WorldSecondaryAxis)
			expect(drawn:Dot(across)).toBeCloseTo(1, 3)
			expect(beam.FaceCamera).toBe(false)
			expect(beam.Texture).toBe("")
		end
	end)

	it("keeps a gloss dash solid to both ends and lets a shade run out", function()
		for id, strips in ViewmodelLook.STRIPS do
			for i, beam in painted(id).beams do
				local keys = beam.Transparency.Keypoints
				expect(keys[1].Value).toBeCloseTo(strips[i].clear, 5)
				expect(keys[#keys].Value).toBeCloseTo(if strips[i].kind == "gloss" then strips[i].clear else 1, 5)
			end
		end
	end)

	it("leaves a gun alone that is not our model", function()
		expect(ViewmodelLook.paint((gun("Part")), "StarterPistol", SCALE)).toBeNil()
		expect(ViewmodelLook.paint((gun("MeshPart")), "Spoon", SCALE)).toBeNil()
	end)
end)

describe("ViewmodelLook.update", function()
	it("goes with the gun into the scope and comes back with it", function()
		local paint = painted("NoodleSniper")
		expect(enabled(paint)).toBe(#paint.beams)
		ViewmodelLook.update(paint, 0.3)
		expect(enabled(paint)).toBe(0)
		ViewmodelLook.update(paint, 0)
		expect(enabled(paint)).toBe(#paint.beams)
	end)

	it("is gone while a card hides the gun or squashes it", function()
		local paint, mesh = painted("StarterPistol")
		local size = mesh.Size
		mesh.Transparency = 1
		ViewmodelLook.update(paint, 0)
		expect(enabled(paint)).toBe(0)
		mesh.Transparency = 0
		mesh.Size = size * 1.1
		ViewmodelLook.update(paint, 0)
		expect(enabled(paint)).toBe(0)
		mesh.Size = size
		ViewmodelLook.update(paint, 0)
		expect(enabled(paint)).toBe(#paint.beams)
	end)
end)
