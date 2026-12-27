--!strict
-- How a drawn shot looks at each moment (#311), look A "stretch". Pure: ShotVisuals draws it.
-- Spec: tests/unit/client/vfx/ShotLook.spec.luau

local ShotLook = {}

ShotLook.FLIGHT = 1
ShotLook.FADE = 1
ShotLook.MOST = 0

export type Hit = "Player" | "Wall" | "None"
export type Look = { model: string, size: Vector3, color: Color3, stretch: number, share: number, streak: number }
export type Pose = { long: number, wide: number, size: number, move: Vector3, turn: number }

local NONE: Look = { model = "", size = Vector3.one, color = Color3.new(), stretch = 1, share = 0, streak = 0 }

function ShotLook.of(_weaponId: string?): Look
	return NONE
end

function ShotLook.fat(_look: Look, _natural: number, _perStud: number, _viewY: number, _own: boolean): number
	return 0
end

function ShotLook.food(_look: Look, _t: number, _hit: Hit, _still: boolean): Pose?
	return { long = 1, wide = 1, size = 1, move = Vector3.one, turn = 0 }
end

function ShotLook.streak(_t: number): number
	return 0.5
end

return ShotLook
