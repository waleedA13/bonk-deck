--!strict
-- The pack screen's uploaded art (#111), made for this game and owned by the group (third_party/LICENSES.md).
-- Sources and the scripts that cut them: tools/blender/packs. Meshes keep their own coordinates (studs, feet at
-- y = 0, x to the right and z towards someone facing the machine); `at` is where an imported mesh's middle goes.

local function part(mesh: string, at: Vector3, texture: string?): { mesh: string, at: Vector3, texture: string? }
	return table.freeze({ mesh = mesh, at = at, texture = texture })
end

local CABINET = "rbxassetid://128862158156104"
local DETAILS = "rbxassetid://135765457942278"
local PACK = "rbxassetid://115316945924727"

return table.freeze({
	Machine = table.freeze({
		Cabinet = part("rbxassetid://76695132284275", Vector3.new(0.03, 2.46, 0.04), CABINET),
		Sign = part("rbxassetid://121111561928464", Vector3.new(0.245, 5.11, 0.582), DETAILS),
		BulbsA = part("rbxassetid://136873764038003", Vector3.new(0.235, 5.095, 0.775), DETAILS),
		BulbsB = part("rbxassetid://79743421975773", Vector3.new(0.215, 5.115, 0.771), DETAILS),
		Rail = part("rbxassetid://120951745839072", Vector3.new(0.165, 3.777, 0.4), DETAILS),
		Shine = part("rbxassetid://120517384692936", Vector3.new(0.165, 3.395, 0.807), DETAILS),
		Straw = part("rbxassetid://131672434179903", Vector3.new(-1.341, 5.482, 0.382), DETAILS),
		Button = part("rbxassetid://74232197584291", Vector3.new(0.14, 2.115, 0.99), DETAILS),
		ButtonInk = part("rbxassetid://116154823123010", Vector3.new(0.14, 2.119, 0.992)), -- inside-out black shells: the drawn outline
		Ink = part("rbxassetid://125825961020629", Vector3.new(0.025, 3.089, 0.041)),
	}),
	Pack = part("rbxassetid://102238827688832", Vector3.zero, PACK),
	PackInk = part("rbxassetid://115209604884510", Vector3.zero),
	-- The pack after the rip, outline included; they line up with Pack before it.
	PackStrip = part("rbxassetid://121520472166402", Vector3.new(0, 1.65, 0), PACK),
	PackBody = part("rbxassetid://98884379807177", Vector3.new(-0.01, -0.211, 0), PACK),

	Backdrop = "rbxassetid://77597863171958",
	OddsPanel = "rbxassetid://84998784543782",
	OddsRow = "rbxassetid://98555804902994",
	Emblems = "rbxassetid://80485522252185", -- one per tier, then the PACKS icon
	Plates = "rbxassetid://124707360465607", -- gold up, gold down, navy up, navy down
	Stickers = "rbxassetid://122856299341114", -- the gold plate in each tier's colour, in the order of Emblems
	Arrow = "rbxassetid://108319546625233",
	CardBack = "rbxassetid://94115274657310",
	Burst = "rbxassetid://99046478392219",
	Bits = "rbxassetid://79314883085243", -- 9 food bits, then 3 stars
	-- White layers, tinted by rarity
	Glow = "rbxassetid://133859576720635",
	Rays = "rbxassetid://132686675758494",
	Streaks = "rbxassetid://78629822641109",
	Shine = "rbxassetid://127056095399345",
	ShineSize = Vector2.new(512, 128),
	TrayLight = "rbxassetid://114713762568093",
	Ring = "rbxassetid://76539467726038", -- 16 frames

	EmblemCell = Vector2.new(340, 340),
	PlateCell = Vector2.new(512, 180),
	BitCell = Vector2.new(256, 256),
	RingCell = Vector2.new(256, 256),
})
