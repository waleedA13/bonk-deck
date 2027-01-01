--!strict
-- Hit feedback tuning (#23): one strength tier per weapon, and who sees what. Pure.
-- Numbers from the vault note "Hit-Stop and Screen Shake Tuning by Numbers" (LihFolk): stop = 0.03 + 0.045 x
-- strength, light hits get no shake, 66 ms is two frames on a 30 fps phone, and a rolling budget (140 ms of stop in
-- any 0.6 s) keeps the 4-shots-a-second Chicken Blaster from feeling sticky.
-- In first person the shooter's own view never freezes: the stop holds the VICTIM's pose (HitStop), the shooter
-- gets the hitmarker pop, and only the player who got hit feels a shake.
-- Headshots (#115, `headshot = true` from #114's server): the shooter's marker turns orange-red, the shooter and onlookers
-- see hot sparks shoot up off the head (HeadshotFx), the shooter sees a bigger, yellow damage number, the victim gets a small sparks
-- badge on their own screen (never more shake), and everyone who hears the hit hears the headshot sting on top of the
-- weapon's sound.
-- Spec: tests/unit/client/vfx/HitFeel.spec.luau

local HitFeel = {}

HitFeel.MAX_STOP = 0.12 -- s, never longer than this whatever the tier
HitFeel.STOP_WINDOW = 0.6 -- s
HitFeel.STOP_BUDGET = 0.14 -- s of stop allowed inside one window
HitFeel.FLASH_GAP = 0.34 -- s between two white flashes: never more than three in any second (photosensitive players)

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
	-- Starter pistol (#178): the smallest hit, under the Chicken Blaster in every number.
	Pop = { name = "Pop", stop = 0.03, marker = 1.15, burst = 0.6, ring = false, shake = 0, sound = "PopperHit" },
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
	StarterPistol = "Pop",
	ChickenBlaster = "Light",
	NoodleSniper = "Heavy",
} :: { [string]: string })

-- The sound a gun's shot makes: yours, and everyone else's from where they stand (sfx/OtherGuns).
HitFeel.FIRE_SOUND = table.freeze({
	ChickenBlaster = "ChickenFire",
	NoodleSniper = "NoodleFire",
	StarterPistol = "PistolFire",
} :: { [string]: string })

-- The gun a shot came from: the one the caller names, else the `Weapon` attribute the server sets on you, else the
-- starter pistol (#177).
function HitFeel.shotWeapon(weaponId: string?, player: Instance?): string
	local held = player and player:GetAttribute("Weapon")
	return weaponId or (if typeof(held) == "string" then held else "StarterPistol")
end

HitFeel.HEADSHOT_STING = "BonkHeadshot" -- SoundManifest name (#181), played over the tier's hit sound

HitFeel.MY_VOLUME = 1
HitFeel.OTHER_VOLUME = 0.55 -- everyone else's hits sit under your own (lihfolk-sfx mix: onlookers about 0.5 to 0.7)
HitFeel.HURT_SOUND = "BonkedYou" -- SoundManifest name (#181), over the hit sound of a hit you take

function HitFeel.tier(weaponId: string?, boosted: boolean?): Tier
	if boosted then
		return Tiers.Finisher
	end
	return Tiers[HitFeel.WEAPON_TIER[weaponId or ""] or "Light"]
end

-- The X's colour. A headshot wins over the 2x finisher's gold.
function HitFeel.markerLook(finisher: boolean, headshot: boolean): "Gold" | "Headshot" | "Body"
	if headshot then
		return "Headshot"
	end
	return if finisher then "Gold" else "Body"
end

export type Budget = { stops: { { at: number, length: number } }, flashAt: number? }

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

-- Whether the victim may flash white at `now`; records it when it may.
function HitFeel.allowFlash(budget: Budget, now: number): boolean
	local last = budget.flashAt
	if last and now - last < HitFeel.FLASH_GAP then
		return false
	end
	budget.flashAt = now
	return true
end

export type Plan = {
	tier: Tier,
	marker: boolean, -- the local player landed it: pop the hitmarker
	hurt: boolean, -- the local player took it
	stop: number, -- s to hold the victim's pose, 0 for none
	flash: boolean, -- the victim goes white for a moment: hits you land, never under Reduced Motion
	shake: number, -- trauma for the local camera, 0 for none
	volume: number,
	headshot: boolean, -- the server judged it a headshot (#115)
	sparks: boolean, -- off the victim's head: a headshot you landed or watched, never one you took
	badge: boolean, -- the small sparks picture on your own screen: a headshot you took
	number: string?, -- the damage text beside the victim's head: your own hits, when the server sent the damage (#311)
	sting: string?, -- SoundManifest name played over the hit sound on a headshot
}

-- The damage number's text: rounded to a whole number, at least 1; nil for anything but a positive finite number.
function HitFeel.damageText(value: any): string?
	if typeof(value) ~= "number" or value ~= value or value <= 0 or value == math.huge then
		return nil
	end
	return tostring(math.max(1, math.floor(value + 0.5)))
end

function HitFeel.plan(payload: any, localUserId: number, budget: Budget, now: number, reducedMotion: boolean): Plan
	local tier = HitFeel.tier(payload.weaponId, payload.boosted)
	local mine = payload.attacker == localUserId
	local hurt = payload.victim == localUserId
	local headshot = payload.headshot == true
	local stop = 0
	-- only hits you land freeze the victim or flash it white, so only they spend the budget
	if mine and not hurt and not reducedMotion and tier.stop > 0 and HitFeel.allowStop(budget, now, tier.stop) then
		stop = math.min(tier.stop, HitFeel.MAX_STOP)
	end
	return {
		tier = tier,
		marker = mine,
		hurt = hurt,
		stop = stop,
		flash = mine and not hurt and not reducedMotion and HitFeel.allowFlash(budget, now),
		shake = if hurt and not reducedMotion then tier.shake else 0,
		volume = if mine then HitFeel.MY_VOLUME else HitFeel.OTHER_VOLUME,
		headshot = headshot,
		sparks = headshot and not hurt,
		badge = headshot and hurt,
		number = if mine and not hurt then HitFeel.damageText(payload.damage) else nil,
		sting = if headshot then HitFeel.HEADSHOT_STING else nil,
	}
end

-- Whether a hit makes a sound: when its burst is `shown` or it is about you, and only in the match (`inMatch`): the
-- menu lies over one that goes on.
function HitFeel.heard(plan: Plan, shown: boolean, inMatch: boolean): boolean
	return inMatch and (shown or plan.marker or plan.hurt)
end

return HitFeel
