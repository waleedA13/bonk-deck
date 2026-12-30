--!strict
-- Everyone else's gun, heard from where they fired it (#28).
-- Spec: tests/unit/client/sfx/OtherGuns.spec.luau

local OtherGuns = {}

OtherGuns.VOICES = 4

export type Heard = { freeAt: number, distance: number }

function OtherGuns.pick(_voices: { Heard }, _distance: number, _now: number): number?
	return nil
end

function OtherGuns.start() end

function OtherGuns.play(_name: string, _position: Vector3) end

function OtherGuns.stop() end

return OtherGuns
