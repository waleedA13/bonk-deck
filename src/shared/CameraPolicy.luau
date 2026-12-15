--!strict
-- First person only (#60, owner decision 2026-12-14): in a real match nobody can switch to third person or zoom
-- out, because a third-person camera lets a player look over cover without showing themselves. Third person is a
-- testing switch (Config.Camera.ThirdPersonForTesting) that only works in Studio and BONK DECK Test; BONK DECK Live
-- ignores it. Pure, so the rules have specs; the server applies the result (ServerScriptService.Server.CameraLock).
-- Spec: tests/unit/shared/CameraPolicy.spec.luau

local Config = require(script.Parent.Config)

local CameraPolicy = {}

CameraPolicy.FIRST_PERSON_ZOOM = 0.5 -- studs: the engine's smallest zoom, which is first person
CameraPolicy.TESTING_MAX_ZOOM = 128 -- studs: the engine's default, for third-person testing

export type Settings = {
	mode: Enum.CameraMode,
	minZoom: number,
	maxZoom: number,
}

-- Whether this server may give players third person. `universeId` is game.GameId (0 for a place opened from a
-- file). Live is always locked; anywhere else needs the flag, and then only Studio or the Test experience.
function CameraPolicy.thirdPersonAllowed(flag: boolean, universeId: number, isStudio: boolean): boolean
	if universeId == Config.Experiences.LiveUniverseId or not flag then
		return false
	end
	return isStudio or universeId == Config.Experiences.TestUniverseId
end

function CameraPolicy.settings(thirdPersonAllowed: boolean): Settings
	if thirdPersonAllowed then
		return {
			mode = Enum.CameraMode.Classic,
			minZoom = CameraPolicy.FIRST_PERSON_ZOOM,
			maxZoom = CameraPolicy.TESTING_MAX_ZOOM,
		}
	end
	return {
		mode = Enum.CameraMode.LockFirstPerson,
		minZoom = CameraPolicy.FIRST_PERSON_ZOOM,
		maxZoom = CameraPolicy.FIRST_PERSON_ZOOM, -- equal min and max: no zoom at all
	}
end

return CameraPolicy
