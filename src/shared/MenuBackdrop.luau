--!strict
-- The main menu's backdrop (#52), shared so the server can stream it (#135). When this map is in the world, the
-- menu camera stands at EYE, past the salad bar, and looks north at TARGET, the menu board over the serving counter.
-- A player in the menu has no character, so with StreamingEnabled nothing streams round them: the server points
-- their ReplicationFocus at `focusPoint` (MenuFocus). Spec: tests/unit/shared/MenuBackdrop.spec.luau

local MenuBackdrop = {}

MenuBackdrop.MAP_NAME = "CafeteriaClash"
MenuBackdrop.EYE = Vector3.new(0, 10, -8)
MenuBackdrop.TARGET = Vector3.new(0, 12.5, -55)

-- Where to stream round for a menu player: the middle of the backdrop view on the backdrop's map (the eye and the
-- board both fall inside the 64 stud minimum radius), else the map's own pivot.
function MenuBackdrop.focusPoint(mapName: string, pivot: Vector3): Vector3
	if mapName == MenuBackdrop.MAP_NAME then
		return (MenuBackdrop.EYE + MenuBackdrop.TARGET) / 2
	end
	return pivot
end

return table.freeze(MenuBackdrop)
