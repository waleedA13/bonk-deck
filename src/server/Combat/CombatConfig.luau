--!strict
-- Netcode tolerances for server hit validation (#4). These are not weapon balance (that is src/shared/Weapons/):
-- they say how much the server forgives latency and jitter. Every value is a STARTING VALUE picked from the vault's
-- rules of thumb (Projectiles and Ballistics, Detecting Combat Exploits), not measured on our game yet. Tune them
-- from the reject counts CombatService logs, and re-check after any change to character size or weapon speed.
-- Server only: clients never need these numbers.
-- Spec: tests/unit/server/Combat/ShotRules.spec.luau

return table.freeze({
	-- Request limit: Fire requests per player per second before any check runs. Well above the fastest legal
	-- fire rate (cards can raise it), so it only drops floods.
	MaxRequestsPerSecond = 20,

	-- Fire rate: how early a shot may arrive compared to the weapon's pace, for shots bunched by the network.
	-- The sustained rate is still capped at the weapon's pace.
	FireRateGraceSeconds = 0.08,

	-- Shot ids: a bounded integer that increases per player. Gaps happen when the client fires during a hitch
	-- and some shots are dropped, so allow a jump of up to this many.
	MaxShotId = 2 ^ 31 - 1,
	MaxShotIdGap = 1000,

	-- Positions: anything outside this many studs from the origin on any axis is not a real place in the map.
	MaxCoordinate = 10000,

	-- Origin: how far the claimed muzzle may be from where the server had the shooter's root part around the
	-- time of the shot (muzzle offset of about 3 studs plus movement during jitter).
	MaxOriginOffset = 6,
	-- Height above the root part the server casts from to check the muzzle isn't through a wall.
	ChestHeight = 1.5,

	-- Time: the client's `firedAt` may be at most half its round-trip ping plus this slack in the past.
	FiredAtSlackSeconds = 0.05,
	-- How far behind the server a client draws other players (Roblox doesn't document it; tune from logs).
	InterpDelaySeconds = 0.1,
	-- Cap on any rewind (firedAt backdating and target lookup), so an inflated ping can't reach far back.
	MaxRewindSeconds = 0.4,

	-- Position history kept per combatant for the rewind.
	HistoryHz = 30,
	HistorySeconds = 1,

	-- Target hitbox: a vertical capsule around the root part. The axis runs from root + AxisBottom to
	-- root + AxisTop; Radius is added all round (about the shared R15 hitbox, 5 studs tall).
	HitboxRadius = 1.25,
	HitboxAxisBottom = -1.75,
	HitboxAxisTop = 1.75,

	-- Projectile simulation: targets are checked in steps of at most this long, so a fast catch-up segment
	-- (a backdated shot) still meets targets where they were at that moment.
	SubstepSeconds = 1 / 60,
	-- Live projectiles per player before new shots are dropped (bounds server work; the fire rate keeps
	-- honest players far below it).
	MaxLiveShotsPerPlayer = 16,
})
