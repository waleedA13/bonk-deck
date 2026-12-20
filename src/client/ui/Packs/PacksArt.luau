--!strict
-- The pack screen's uploaded art (#111), made for this game and owned by the group (third_party/LICENSES.md).
-- Sources and the scripts that cut them: tools/blender/packs. Meshes keep their own coordinates (studs, feet at
-- y = 0, x to the right and z towards someone facing the machine); `at` is where an imported mesh's middle goes.

local function part(mesh: string, at: Vector3, texture: string?): { mesh: string, at: Vector3, texture: string? }
	return table.freeze({ mesh = mesh, at = at, texture = texture })
end

local CABINET, DETAILS, PACK = "", "", "" -- textures

return table.freeze({
	Machine = table.freeze({
		Cabinet = part("", Vector3.new(0.03, 2.46, 0.04), CABINET),
		Sign = part("", Vector3.new(0.245, 5.11, 0.582), DETAILS),
		BulbsA = part("", Vector3.new(0.235, 5.095, 0.775), DETAILS),
		BulbsB = part("", Vector3.new(0.215, 5.115, 0.771), DETAILS),
		Rail = part("", Vector3.new(0.165, 3.777, 0.4), DETAILS),
		Shine = part("", Vector3.new(0.165, 3.395, 0.807), DETAILS),
		Straw = part("", Vector3.new(-1.341, 5.482, 0.382), DETAILS),
		Button = part("", Vector3.new(0.14, 2.115, 0.99), DETAILS),
		ButtonInk = part("", Vector3.new(0.14, 2.119, 0.992)), -- inside-out black shells: the drawn outline
		Ink = part("", Vector3.new(0.025, 3.089, 0.041)),
	}),
	Pack = part("", Vector3.zero, PACK),
	PackInk = part("", Vector3.zero),

	Backdrop = "",
	OddsPanel = "",
	OddsRow = "",
	Emblems = "", -- one per tier, then the PACKS icon
	Plates = "", -- gold up, gold down, navy up, navy down
	CardBack = "",
	TornPaper = "",
	Burst = "",
	Bits = "", -- 9 food bits, then 3 stars
	-- White layers, tinted by rarity
	Glow = "",
	Rays = "",
	Streaks = "",
	Shine = "",
	TrayLight = "",
	Ring = "", -- 16 frames

	EmblemCell = Vector2.new(340, 340),
	PlateCell = Vector2.new(512, 180),
	BitCell = Vector2.new(256, 256),
	RingCell = Vector2.new(256, 256),
})
