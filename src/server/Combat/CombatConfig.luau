--!strict
-- Netcode tolerances for server hit validation (#4). These are not weapon balance (that is src/shared/Weapons/):
-- they say how much the server forgives latency and jitter. Every value is a STARTING VALUE picked from the vault's
-- rules of thumb (Projectiles and Ballistics, Detecting Combat Exploits), not measured on our game yet, except
-- MaxOriginOffset (#214). Tune them from the reject counts CombatService logs, and re-check after any change to
-- character size or weapon speed.
-- Server only: clients never need these numbers.
-- Spec: tests/unit/server/Combat/ShotRules.spec.luau

return table.freeze({
	-- Request limit: Fire requests per player per second before any check runs. Well above the fastest legal
	-- fire rate (cards can raise it), so it only drops floods.
	MaxRequestsPerSecond = 20,
	-- Weapon picks (#12) per player per second: a person presses 1 or 2 a few times a second at most.
	MaxPicksPerSecond = 4,
	-- Reload presses (#351) per player per second: the client sends one, then waits for the answer.
	MaxReloadsPerSecond = 4,
	-- InputDevice reports (#309) per player per second: the client sends at most one (DeviceReport.QuietSeconds), and a
	-- hitch can bunch a few.
	MaxDevicesPerSecond = 4,

	-- Fire rate: how early a shot may arrive compared to the weapon's pace, for shots bunched by the network.
	-- The sustained rate is still capped at the weapon's pace.
	FireRateGraceSeconds = 0.08,

	-- Shot ids: a bounded integer that increases per player. Gaps happen when the client fires during a hitch
	-- and some shots are dropped, so allow a jump of up to this many.
	MaxShotId = 2 ^ 31 - 1,
	MaxShotIdGap = 1000,

	-- Positions: anything outside this many studs from the origin on any axis is not a real place in the map.
	MaxCoordinate = 10000,

	-- Muzzle: the server fires every shot from its own muzzle, ChestHeight above the shooter's root on the server
	-- plus MuzzleForward along the aim (pulled back if that would be inside a wall). ChestHeight is also where the
	-- first-person camera sits (#60): the default camera follows the root plus 1.5 studs for an R15 character with
	-- automatic scaling (PlayerModule BaseCamera, R15_HEAD_OFFSET), so the shot leaves from the player's eye line.
	-- The client's claimed muzzle is only a sanity check: it must be within MaxOriginOffset of where the server had
	-- the chest around the shot. No shot starts there, so a wide bound gains a cheater nothing. It has to be wide
	-- (#214): a player moves their own character and the server's copy trails it, still 0.17 to 0.25 s behind when
	-- the shot arrives (measured in Studio with 0.3 s of replication lag). Honest muzzles were up to 7 studs away
	-- running, 10 running and jumping, and 16 in a dash; a dash in a Moon Shoes jump works out at about 22.
	-- A chest inside geometry (a character pushed into a wall, which Automatic mode allows) drops the shot.
	ChestHeight = 1.5,
	MuzzleForward = 2,
	MaxOriginOffset = 25,
	-- #221: the server aims at the client's aimed point only when it is at least this many studs from its own chest of
	-- the shooter. Closer than that the direction to it is meaningless, so the client's own direction is used.
	MinAimDistance = 1,
	-- #309: how much closer to the aimed point a shot from the shooter's own muzzle has to get before a shot that hit cover
	-- is counted as fired leaving it (ShotRules.leftCover). Only for the log.
	LeavingCoverGap = 2,

	-- #314: hits in a row end this long after the last hit.
	HitStreakSeconds = 4,

	-- Time: the client's `firedAt` may be at most half its round-trip ping plus this slack in the past.
	FiredAtSlackSeconds = 0.05,
	-- How far behind the server a client draws other players (Roblox doesn't document it; tune from logs).
	InterpDelaySeconds = 0.1,
	-- Cap on the TOTAL rewind (the firedAt backdate plus the target lookup, ShotRules.targetRewind), so an
	-- inflated ping or a lag switch can't reach further back than this.
	MaxRewindSeconds = 0.4,

	-- Position history kept per combatant for the rewind.
	HistoryHz = 30,
	HistorySeconds = 1,

	-- Healing cards (#105, HealClock). A body is standing still while every sample is within StillRadius studs of the
	-- spot it stands on, up and down included. Measured in Studio (2026-12-22) on a default R15 body the server owns:
	-- idle, turning and landed bodies drift 0.00, and one that stops walking coasts 0.1. 0.5 leaves room for a real
	-- player's body, which reaches the server over the network, and over Hot Spring's 1 s wait it means slower than
	-- 0.5 studs a second, which BotBody also draws as standing still.
	StillRadius = 0.5,
	-- How often healing cards give health: the same step as the Storm's (Config.Storm.TickSeconds).
	HealTickSeconds = 0.5,

	-- Target hitbox: a vertical capsule around the root part. Hit reach is HitboxRadius plus the projectile's
	-- radius (2 studs for the Chicken Blaster): generous on purpose for a casual feel, kept as a placeholder for
	-- the balance pass (#26) and the 150 ms fairness check. A shot hits where it first touches the capsule
	-- (ProjectileSim.trace). The axis runs from root + AxisBottom to root + AxisTop; Radius is added all round (about
	-- the shared R15 hitbox, 5 studs tall).
	HitboxRadius = 1.25,
	HitboxAxisBottom = -1.75,
	HitboxAxisTop = 1.75,

	-- Head zone (#114): a sphere above the root, judged in the same rewound pose as the capsule. Its height is each
	-- body's own (#307, ProjectileSim.Target.headOffset); its size is the same for every body, so no skin is a bigger
	-- target. HeadOffset is the default body's, used when a body has no measured height. A hit is
	-- a headshot when the projectile's CENTRE, followed on through the target, enters it before it enters the torso
	-- (TorsoRadius below) and with no wall in between. The projectile's radius doesn't count, or a fat chicken would
	-- turn chest shots into headshots. Only models with a Head part have one.
	-- Measured in Studio (2026-12-16): the default R15 body bots use has its Head centre 1.67 above the root and is
	-- 1.16 studs across. The seven skins' Head centres are 0.75 (Capy Bara-Ba) to 1.05 (Rook) above it (2026-12-25).
	-- Bots aim under the target's neck (BotAim.aimPoint). PLACEHOLDERS for #26.
	HeadOffset = 1.65,
	HeadRadius = 0.6,
	-- The lowest and highest a body's head zone may sit (#307), so it stays in the upper half of the body capsule: its
	-- bottom never under the root's centre, its top never over the capsule's (HitboxAxisTop + HitboxRadius).
	MinHeadOffset = 0.6,
	MaxHeadOffset = 2.4,
	-- Melon Head (#114, #106): the head zone grows by this much at most, up from the neck
	-- (its centre rises by HeadRadius * (scale - 1)), so it keeps sitting on the shoulders. The body capsule never
	-- grows, so body shots stay exactly as hard.
	MaxHeadScale = 2,
	-- The torso for the head-first test (#114): an upright cylinder of this radius from the capsule's bottom up to
	-- the neck (the head zone's bottom). A shot whose centre enters it before the head went through the chest. The
	-- R15 upper torso is 2 studs wide and 1 deep, so 0.75 sits between; with it a shot rising at up to about 38
	-- degrees straight at the head (a target jumping just above you) stays a headshot. PLACEHOLDER for #26.
	TorsoRadius = 0.75,

	-- The most a weapon's own multipliers can do to one hit together (#114): the last-shot boost times the
	-- headshot multiplier. PLACEHOLDER for #26: 2.5 keeps a card-free 2x last noodle to the head (2 x 1.5 = 3, 105
	-- damage) at 87.5. Damage cards (Extra Crispy x1.15) and Mewing Streak still go on top; MaxHitDamage stops those.
	MaxHitMultiplier = 2.5,
	-- The most one weapon shot can do (#205; owner, 2026-12-21, #113): headshot, last shot, every card and Mewing
	-- Streak included, before the victim's shield. Under the 100 HP everyone has at least, so no single shot takes out
	-- a player at full health. Food launchers and the Storm keep their own numbers.
	MaxHitDamage = 99,
})
