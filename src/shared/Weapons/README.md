# Weapons

Weapon config, one entry per weapon. Added by #4 with the Rubber Chicken Blaster. See HANDOFF §5.

The stats cards change use the card engine's names (`CardTypes.StatName`): `Damage`, `FireRate` (shots per second), `MagSize` and `ReloadTime` (seconds), listed in `WeaponConfig.CardStats`. The rest (`projectileRadius`, `maxRange`, `falloff`) are camelCase because no card touches them. The server reads stats only through `src/server/Combat/WeaponStats.luau`, the one place #12 wraps with `CardBuild.stat`.

`ProjectileMath.luau` is the hit maths for a shot's straight line. Shots land the moment they are fired (#309).

`falloff` (#310) makes a gun weaker far away: full damage up to `full` studs, then evenly down to `share` of it at `far` studs. `WeaponConfig.damageAt` is the one function that works it out, for the server (`WeaponStats.damageAt`) and the duel model (`CardPower`). All Chicken Blaster numbers are placeholders until the balance pass (#26).
