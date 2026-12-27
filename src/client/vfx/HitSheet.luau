--!strict
-- One picture for the marks of a hit on you and the dodge blocks (#23): hit_sheet.png from tools/art/hud/hit_art.py.

export type Cell = { offset: Vector2, size: Vector2 }

local function cell(x: number, y: number, width: number, height: number): Cell
	return table.freeze({ offset = Vector2.new(x, y), size = Vector2.new(width, height) })
end

return table.freeze({
	IMAGE = "", -- not uploaded yet, so nothing here draws
	Hurt = cell(0, 0, 256, 128),
	Shield = cell(256, 0, 256, 128),
	Broken = cell(0, 128, 256, 128), -- the shield mark, cracked
	Pip = cell(256, 136, 128, 72), -- white on ink, to tint
	Shard = cell(416, 136, 64, 64), -- white on ink, to tint
})
