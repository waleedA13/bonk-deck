--!strict
-- Types shared by server and client: the payload of every remote in Remotes.luau. Keep edits small: both the
-- programmer and feel use this file, and changes are posted in Discord before merging (HANDOFF §2).
--
-- STUBS (#2): these are the event names and the smallest payloads feel needs to mock events on day 1. #4 (combat),
-- #13 (rounds and storm) and #16 (draft and Leader) firm them up; change them there, not by guessing here.
-- Payloads name players by id, not by Player or character, because a client may not have that model streamed in
-- (an Instance it can't see arrives as nil).

-- A player's UserId. Bots (a later issue) need ids that never clash with a UserId; that issue decides how.
export type CombatantId = number

-- A key in the weapon config (src/shared/Weapons/), for example the Rubber Chicken Blaster's id.
export type WeaponId = string

-- A key in the card config (src/shared/Cards/).
export type CardId = string

-- Fire, client to server: "I fired a projectile." The server records each shot (id, origin, direction, time) and
-- validates it (fire rate, ammo, origin against its own buffered position) before it counts. Then the server
-- simulates the projectile itself (#4): no client ever says what a shot hit.
-- Every field comes from the client and is untrusted, `shotId` and `firedAt` included.
export type FirePayload = {
	-- The client's counter for its own shots (1, 2, 3...), echoed in ShotFired and HitLanded. Untrusted: it must
	-- be a bounded integer that increases per player; repeats are dropped.
	shotId: number,
	-- The client's muzzle. A sanity check only: it must be within a few studs of where the server has the shooter's
	-- chest, and the server fires the shot from its own muzzle (ShotFired carries that one).
	origin: Vector3,
	direction: Vector3, -- unit vector
	-- workspace:GetServerTimeNow() on the client when it fired. Untrusted: a client can backdate it to widen its
	-- own rewind window, so the server clamps it to its receive time minus a small window sized from ping.
	firedAt: number,
}

-- ShotFired, server to all clients: a shot the server accepted, so every client can draw the projectile. The path
-- is closed form (shared/Weapons/ProjectileMath): position at time t is positionAt(origin, direction * speed,
-- gravity, t - startedAt), with gravity from the weapon config. Clients fast-forward to their current time.
export type ShotFiredPayload = {
	shotId: number,
	attacker: CombatantId,
	weaponId: WeaponId,
	origin: Vector3, -- the server's muzzle for this shot
	direction: Vector3, -- unit vector
	speed: number, -- studs per second, after card modifiers
	startedAt: number, -- server time the shot left the muzzle (the clamped firedAt)
}

-- HitLanded, server to all clients: a shot the server simulated hit someone. Clients play hit feedback.
export type HitLandedPayload = {
	shotId: number,
	attacker: CombatantId,
	victim: CombatantId,
	weaponId: WeaponId,
	position: Vector3, -- where the hit landed, for effects
}

-- Knockout, server to all clients: a player is out of the round (the issue fixes these three fields).
export type KnockoutPayload = {
	victim: CombatantId,
	attacker: CombatantId?, -- nil when nobody did it (storm, kill floor)
	weaponId: WeaponId?, -- nil when no weapon did it
}

-- The round loop's phases (#13).
export type RoundPhase = "Intermission" | "Round" | "Draft" | "MatchEnd"

-- RoundState, server to all clients: the phase changed. Clients count down to `endsAt` themselves.
export type RoundStatePayload = {
	phase: RoundPhase,
	round: number, -- 1 for the first round of the match
	endsAt: number, -- workspace:GetServerTimeNow() when this phase ends
}

-- StormUpdate, server to all clients: the storm's safe circle (the issue fixes these two fields). #7 draws the wall.
export type StormUpdatePayload = {
	centre: Vector3,
	radius: number, -- studs
}

-- LeaderChanged, server to all clients: who the Leader is now (#17 shows the marker). nil: no Leader yet.
export type LeaderChangedPayload = {
	leader: CombatantId?,
}

-- DraftOffers, server to ONE client only: that player's private offers for this draft.
export type DraftOffersPayload = {
	offers: { CardId },
	picks: number, -- how many of the offers this player may pick
	endsAt: number, -- workspace:GetServerTimeNow() when the draft closes (unpicked slots are auto-picked)
}

-- PickCard, client to server: "I pick this card." The server checks the draft is open, the card is one of this
-- player's own offers and they have picks left. Anything else is dropped.
export type PickCardPayload = {
	cardId: CardId,
}

-- CardPicked, server to all clients: a player took a card (enemy cards are visible to everyone). #16 decides
-- when it fires: on each pick, or only when the draft closes so nobody can counter-pick during the 12 s.
export type CardPickedPayload = {
	playerId: CombatantId,
	cardId: CardId,
}

return nil
