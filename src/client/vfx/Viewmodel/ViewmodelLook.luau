--!strict
-- The painted finish on the held gun, first person only: gloss dashes along the edges that catch the light, and soft
-- shade where two parts meet. Real reflections, ambient occlusion and soft shadows of that size are not drawn on most
-- phones; painted ones look the same on all of them.
-- Flat, untextured strips (Beams) on the model's own faces: no uploads, no lights, nothing that moves per frame.
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelLook.spec.luau

local ViewmodelLook = {}

-- In the weapon model's own studs from its pivot, a hair above the face it lies on. `gloss` is solid; `shade` is darkest
-- at `from` and runs out at `to`. `clear` is the transparency where the strip is strongest.
export type Strip = {
	kind: "gloss" | "shade",
	from: Vector3,
	to: Vector3,
	across: Vector3, -- which way the width runs, along the face
	width: number,
	color: Color3,
	clear: number,
}

export type Paint = {
	part: MeshPart,
	size: Vector3, -- the part's own size: a card squashes it, and the strips can't follow that
	beams: { Beam },
	on: boolean,
}

local V = Vector3.new

local function gloss(color: string, clear: number, width: number, across: Vector3, from: Vector3, to: Vector3): Strip
	return table.freeze({
		kind = "gloss" :: "gloss",
		from = from,
		to = to,
		across = across,
		width = width,
		color = Color3.fromHex(color),
		clear = clear,
	})
end

local function shade(color: string, clear: number, width: number, across: Vector3, from: Vector3, to: Vector3): Strip
	return table.freeze({
		kind = "shade" :: "shade",
		from = from,
		to = to,
		across = across,
		width = width,
		color = Color3.fromHex(color),
		clear = clear,
	})
end

local MINT, ICE, SKY, PINK, WHITE = "#B8FFF0", "#C4F1FF", "#8FB4FF", "#FFC9E6", "#FFFFFF"
local X, Z = Vector3.xAxis, Vector3.zAxis
local BEVEL = V(1, 1, 0) -- up a 45 degree edge on the player's side

-- Measured on the models of 2026-12: a changed model needs its strips checked in Studio.
ViewmodelLook.STRIPS = table.freeze({
	StarterPistol = table.freeze({
		gloss(MINT, 0.1, 0.05, V(0.065, 0.07, 0), V(-0.268, 0.971, -0.44), V(-0.268, 0.971, -1.08)), -- slide, side edge
		gloss(MINT, 0.1, 0.05, V(0.065, 0.07, 0), V(-0.268, 0.971, -1.15), V(-0.268, 0.971, -1.27)),
		gloss(MINT, 0.1, 0.03, V(0, -0.62, 0.78), V(-0.21, 1.046, 0.642), V(0.08, 1.046, 0.642)), -- slide, back edge
		gloss(MINT, 0.1, 0.03, V(0, -0.62, 0.78), V(0.12, 1.046, 0.642), V(0.18, 1.046, 0.642)),
		gloss("#FFE2B0", 0.05, 0.03, V(-1, 1, 0), V(-0.075, 0.795, 0.737), V(-0.01, 0.868, 0.737)), -- button
		gloss("#FFD58A", 0.2, 0.08, V(0.924, 0.383, 0), V(-0.1435, 1.0955, -1.54), V(-0.1435, 1.0955, -1.74)), -- cap
		shade("#045249", 0.35, 0.66, Z, V(-0.299, 0.532, 0.17), V(-0.299, 0.8, 0.17)), -- slide, over the thumb
		shade("#7D78A6", 0.25, 1.1, Z, V(-0.323, 0.552, -0.8), V(-0.323, 0.72, -0.8)), -- white panel
		shade("#023B35", 0.2, 0.4, X, V(0, 0.962, 0.614), V(0, 0.84, 0.614)), -- back plate, under its rim
	}),
	ChickenBlaster = table.freeze({
		gloss(WHITE, 0.1, 0.055, V(0.3, -0.2, 0.25), V(-0.3, 1.683, -1.156), V(-0.182, 1.783, -1.156)), -- head
		gloss(WHITE, 0.1, 0.06, V(0.8, 0.6, 0), V(-0.3155, 1.494, -0.59), V(-0.348, 1.5045, -0.31)), -- back
		gloss(WHITE, 0.1, 0.06, V(0.8, 0.6, 0), V(-0.345, 1.4995, -0.24), V(-0.33, 1.488, -0.13)),
		gloss("#FFCF8A", 0.1, 0.045, V(0.33, -0.36, 0.5), V(-0.3547, 1.3805, 0.0855), V(-0.198, 1.501, 0.0855)), -- folds
		gloss("#FFCF8A", 0.1, 0.04, V(0.33, -0.36, 0.5), V(-0.2925, 1.389, 0.312), V(-0.1635, 1.489, 0.312)),
		gloss("#FFA894", 0.1, 0.035, V(0.4, 0.1, 0.85), V(-0.1285, 2.128, -1.373), V(-0.1005, 2.211, -1.345)), -- comb
		gloss(SKY, 0.1, 0.045, Z, V(-0.2689, 1.534, -1.03), V(-0.1395, 1.628, -1.03)), -- collar
		shade("#0A1A4A", 0.25, 0.125, BEVEL, V(-0.4585, 0.7985, -0.94), V(-0.4585, 0.7785, 0.28)), -- under the belly
	}),
	NoodleSniper = table.freeze({
		gloss(ICE, 0.1, 0.05, BEVEL, V(-0.2735, 1.0635, 0.36), V(-0.2735, 1.0635, -0.72)), -- receiver, side edge
		gloss(ICE, 0.1, 0.05, BEVEL, V(-0.2735, 1.0635, -0.82), V(-0.2735, 1.0635, -0.98)),
		gloss(ICE, 0.1, 0.045, BEVEL, V(-0.2485, 1.0625, 0.55), V(-0.2485, 1.0475, 0.85)), -- stock
		gloss(SKY, 0.1, 0.045, BEVEL, V(-0.154, 1.944, 0.39), V(-0.154, 1.944, 0.22)), -- eyepiece
		gloss(PINK, 0.15, 0.06, V(0.8725, 0.4886, 0), V(-0.148, 1.0345, -1.46), V(-0.148, 1.0345, -2.12)), -- noodle
		gloss(PINK, 0.1, 0.035, X, V(-0.21, 0.99, 1.184), V(-0.21, 0.66, 1.184)), -- butt pad
		gloss(PINK, 0.1, 0.035, X, V(-0.21, 0.6, 1.184), V(-0.21, 0.54, 1.184)),
		shade("#A3195F", 0.35, 0.52, X, V(0, 0.095, 1.183), V(0, 0.6, 1.183)),
		shade("#0A3F86", 0.35, 1.52, Z, V(-0.3235, 0.435, -0.36), V(-0.3235, 0.82, -0.36)), -- receiver, low on its side
		shade("#0A3F86", 0.35, 1.5, Z, V(0.12, 1.1135, -0.33), V(-0.215, 1.1135, -0.33)), -- the scope's shadow
		gloss("#8E88BC", 0.45, 0.085, V(-0.259, 0.966, 0), V(-0.1637, 1.7461, 0.1), V(-0.1637, 1.7461, -0.98)), -- scope, low
	}),
}) :: { [string]: { Strip } }

-- Paints `model`, a gun already at `scale`. Nil for a gun without strips, or one that isn't the model they fit.
function ViewmodelLook.paint(model: Model, id: string, scale: number): Paint?
	local strips = ViewmodelLook.STRIPS[id]
	local part = model.PrimaryPart
	if not strips or not part or not part:IsA("MeshPart") then
		return nil
	end
	local pivot = part.CFrame:ToObjectSpace(model:GetPivot())
	local beams: { Beam } = {}
	for i, strip in strips do
		local along = (strip.to - strip.from).Unit
		local across = (strip.across - along * strip.across:Dot(along)).Unit
		local function corner(at: Vector3): Attachment
			local a = Instance.new("Attachment")
			a.Name = "Paint"
			a.CFrame = pivot * CFrame.fromMatrix(at * scale, along, across) -- a Beam's width runs along Y
			a.Parent = part
			return a
		end
		local beam = Instance.new("Beam")
		beam.Name = "Paint"
		beam.Attachment0, beam.Attachment1 = corner(strip.from), corner(strip.to)
		beam.Width0, beam.Width1 = strip.width * scale, strip.width * scale
		beam.CurveSize0, beam.CurveSize1 = 0, 0
		beam.Segments = 1 -- straight, and Roblox drops the ones between anyway on something this short
		beam.FaceCamera = false
		beam.LightInfluence = 0
		beam.LightEmission = 0
		beam.Color = ColorSequence.new(strip.color)
		beam.Transparency = NumberSequence.new(strip.clear, if strip.kind == "gloss" then strip.clear else 1)
		beam.Parent = part
		beams[i] = beam
	end
	return { part = part, size = part.Size, beams = beams, on = true }
end

-- Every frame, with the gun's fade: the strips can't fade with a part, so they show only while it is all there.
function ViewmodelLook.update(paint: Paint, fade: number)
	local part = paint.part
	local on = fade <= 0.01 and part.Transparency <= 0 and part.Size == paint.size
	if on ~= paint.on then
		paint.on = on
		for _, beam in paint.beams do
			beam.Enabled = on
		end
	end
end

return ViewmodelLook
