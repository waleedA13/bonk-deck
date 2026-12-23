--!strict
-- Hit feedback tuning (#23): one strength tier per weapon, and who sees what. Pure.
-- Numbers from the vault note "Hit-Stop and Screen Shake Tuning by Numbers" (LihFolk): stop = 0.03 + 0.045 x
-- strength, light hits get no shake, 66 ms is two frames on a 30 fps phone, and a rolling budget (140 ms of stop in
-- any 0.6 s) keeps the 4-shots-a-second Chicken Blaster from feeling sticky.
-- In first person the shooter's own view never freezes: the stop holds the VICTIM's pose (HitStop), the shooter
-- gets the hitmarker pop, and only the player who got hit feels a shake.
-- Spec: tests/unit/client/vfx/HitFeel.spec.luau

local HitFeel = {}

HitFeel.MAX_STOP = 0.12 -- s, never longer than this whatever the tier
HitFeel.STOP_WINDOW = 0.6 -- s
HitFeel.STOP_BUDGET = 0.14 -- s of stop allowed inside one window

export type Tier = {
	name: string,
	stop: number, -- s the victim's pose holds
	marker: number, -- hitmarker pop scale (1 = rest size)
	burst: number, -- hit burst size and count factor
	ring: boolean, -- the anime shock ring
	shake: number, -- trauma added to the hit player's camera (felt shake = trauma squared)
	sound: string, -- SoundManifest name
}

local Tiers: { [string]: Tier } = {
	-- Chicken Blaster: strength 0.3 to 0.45, seasoning only.
	Light = { name = "Light", stop = 0.04, marker = 1.3, burst = 1, ring = false, shake = 0, sound = "ChickenHit" },
	-- Noodle Sniper: strength 0.8 to 1.
	Heavy = { name = "Heavy", stop = 0.075, marker = 1.6, burst = 1.5, ring = true, shake = 0.3, sound = "NoodleHit" },
	-- The 2x last noodle: strength 1.3.
	Finisher = {
		name = "Finisher",
		stop = 0.09,
		marker = 1.9,
		burst = 1.8,
		ring = true,
		shake = 0.42,
		sound = "NoodleHit",
	},
}
for _, t in Tiers do
	table.freeze(t)
end
HitFeel.Tiers = table.freeze(Tiers)

HitFeel.WEAPON_TIER = table.freeze({
	ChickenBlaster = "Light",
	NoodleSniper = "Heavy",
} :: { [string]: string })

-- The sound your own shot makes. The starter pistol's PistolFire waits for its client feel (#178).
HitFeel.FIRE_SOUND = table.freeze({
	ChickenBlaster = "ChickenFire",
	NoodleSniper = "NoodleFire",
} :: { [string]: string })

HitFeel.MY_VOLUME = 1
HitFeel.OTHER_VOLUME = 0.55 -- other players' hits sit under your own (lihfolk-sfx mix: onlookers about 0.5 to 0.7)

function HitFeel.tier(weaponId: string?, boosted: boolean?): Tier
	if boosted then
		return Tiers.Finisher
	end
	return Tiers[HitFeel.WEAPON_TIER[weaponId or ""] or "Light"]
end

export type Budget = { stops: { { at: number, length: number } } }

function HitFeel.newBudget(): Budget
	return { stops = {} }
end

-- Whether a stop of `length` fits in the rolling window ending at `now`; records it when it does.
function HitFeel.allowStop(budget: Budget, now: number, length: number): boolean
	local used = 0
	local kept = {}
	for _, s in budget.stops do
		if now - s.at < HitFeel.STOP_WINDOW then
			used += s.length
			table.insert(kept, s)
		end
	end
	budget.stops = kept
	if used + length > HitFeel.STOP_BUDGET + 1e-9 then
		return false
	end
	table.insert(budget.stops, { at = now, length = length })
	return true
end

export type Plan = {
	tier: Tier,
	marker: boolean, -- the local player landed it: pop the hitmarker
	hurt: boolean, -- the local player took it
	stop: number, -- s to hold the victim's pose, 0 for none
	shake: number, -- trauma for the local camera, 0 for none
	volume: number,
}

function HitFeel.plan(payload: any, localUserId: number, budget: Budget, now: number, reducedMotion: boolean): Plan
	local tier = HitFeel.tier(payload.weaponId, payload.boosted)
	local mine = payload.attacker == localUserId
	local hurt = payload.victim == localUserId
	local stop = 0
	-- only hits you land freeze the victim, so only they spend the budget
	if mine and not hurt and not reducedMotion and tier.stop > 0 and HitFeel.allowStop(budget, now, tier.stop) then
		stop = math.min(tier.stop, HitFeel.MAX_STOP)
	end
	return {
		tier = tier,
		marker = mine,
		hurt = hurt,
		stop = stop,
		shake = if hurt and not reducedMotion then tier.shake else 0,
		volume = if mine or hurt then HitFeel.MY_VOLUME else HitFeel.OTHER_VOLUME,
	}
end

return HitFeel
