# Weapons

Weapon config, one entry per weapon. Added by #4 with the Rubber Chicken Blaster. See HANDOFF §5.

The stats cards change use the card engine's names (`CardTypes.StatName`): `Damage`, `FireRate` (shots per second), `MagSize`, `ReloadTime` (seconds) and `ProjectileSpeed` (studs per second), listed in `WeaponConfig.CardStats`. The rest (`projectileRadius`, `maxRange`) are camelCase because no card touches them. The server reads stats only through `src/server/Combat/WeaponStats.luau`, the one place #12 wraps with `CardBuild.stat`.

`ProjectileMath.luau` is the hit maths for a shot's straight line. Shots land the moment they are fired (#309), so nothing reads `ProjectileSpeed` for a hit any more; #310 takes it out. All Chicken Blaster numbers are placeholders until the balance pass (#26).
