--!strict
-- Ammo and reload, counted only on the server (#4). The last round starts the reload by itself, and a player can start
-- one earlier, with shots left (#351, `reload`). Either way nothing fires until it ends, and the magazine fills only
-- then. Callers pass the time and the weapon's current stats, so card effects on magazine size and reload time (#5)
-- apply without changes here.
-- Spec: tests/unit/server/Combat/Magazine.spec.luau

local Magazine = {}

export type Magazine = { ammo: number, reloadEndsAt: number? }

function Magazine.new(magSize: number): Magazine
	return { ammo = magSize, reloadEndsAt = nil }
end

-- A player's magazines, one per weapon id, so swapping weapons never refills one. Cleared on respawn.
export type Store = { [string]: Magazine }

-- The magazine for `weaponId` in `store`, a full new one the first time that weapon is used.
function Magazine.pick(store: Store, weaponId: string, magSize: number): Magazine
	local mag = store[weaponId]
	if not mag then
		mag = Magazine.new(magSize)
		store[weaponId] = mag
	end
	return mag
end

-- Finishes a reload whose time is up.
function Magazine.refresh(mag: Magazine, now: number, magSize: number)
	local endsAt = mag.reloadEndsAt
	if endsAt and now >= endsAt then
		mag.ammo = magSize
		mag.reloadEndsAt = nil
	end
end

-- Starts a reload the player asked for (#351). Returns why not when one runs already or no shot is missing.
function Magazine.reload(mag: Magazine, now: number, magSize: number, reloadSeconds: number): ("Full" | "Reloading")?
	Magazine.refresh(mag, now, magSize)
	if mag.reloadEndsAt then
		return "Reloading"
	end
	if mag.ammo >= magSize then
		return "Full"
	end
	mag.reloadEndsAt = now + reloadSeconds
	return nil
end

-- Spends one round. Returns false and "Reloading" while a reload runs (an empty magazine that somehow isn't
-- reloading starts one). The round that empties the magazine starts the reload.
function Magazine.tryUse(mag: Magazine, now: number, magSize: number, reloadSeconds: number): (boolean, "Reloading"?)
	Magazine.refresh(mag, now, magSize)
	if mag.reloadEndsAt then
		return false, "Reloading"
	end
	if mag.ammo <= 0 then
		mag.reloadEndsAt = now + reloadSeconds
		return false, "Reloading"
	end
	mag.ammo -= 1
	if mag.ammo <= 0 then
		mag.reloadEndsAt = now + reloadSeconds
	end
	return true, nil
end

return Magazine
