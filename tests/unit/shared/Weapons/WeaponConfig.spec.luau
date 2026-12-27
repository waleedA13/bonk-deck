--!strict
-- Weapon config (#4): one frozen entry per weapon, every stat a positive finite number.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NUMBER_FIELDS = {
	"Damage",
	"FireRate",
	"MagSize",
	"ReloadTime",
	"projectileRadius",
	"maxRange",
	"lastShotMultiplier",
}

describe("WeaponConfig", function()
	it("starts everyone on the starter pistol (#177); the Blaster and the Sniper come from weapon cards", function()
		expect(WeaponConfig.DefaultWeaponId).toBe("StarterPistol")
		expect(WeaponConfig.Weapons.StarterPistol).toBeDefined()
		expect(WeaponConfig.Weapons.ChickenBlaster.displayName).toBe("Rubber Chicken Blaster")
	end)

	it("gives the starter pistol the issue's placeholder numbers (#177)", function()
		local pistol = WeaponConfig.Weapons.StarterPistol
		expect(pistol.placeholder).toBe(true)
		expect(pistol.Damage).toBe(15)
		expect(pistol.FireRate).toBe(3)
		expect(pistol.MagSize).toBe(8)
		expect(pistol.ReloadTime).toBe(1.3)
		expect(pistol.maxRange).toBe(130)
		expect(pistol.headshotMultiplier).toBe(1.5)
		expect(pistol.lastShotMultiplier).toBe(1)
		expect(pistol.scopeFieldOfView).toBe(nil)
	end)

	it(
		"makes the pistol the smallest hit and the shortest reach in the kit, so each card weapon is a step up",
		function()
			local pistol = WeaponConfig.Weapons.StarterPistol
			for _, id in { "ChickenBlaster", "NoodleSniper" } do
				local other = WeaponConfig.Weapons[id]
				expect(`{id} hits harder={other.Damage > pistol.Damage}`).toBe(`{id} hits harder=true`)
				expect(`{id} reaches further={other.maxRange > pistol.maxRange}`).toBe(`{id} reaches further=true`)
			end
			-- The Blaster also out-shoots it per second; the Sniper trades that for range and the 2x last noodle.
			local blaster = WeaponConfig.Weapons.ChickenBlaster
			expect(blaster.Damage * blaster.FireRate > pistol.Damage * pistol.FireRate).toBe(true)
		end
	)

	it("marks only the pistol semi-automatic, the flag the client's fire input reads", function()
		expect(WeaponConfig.Weapons.StarterPistol.semiAuto).toBe(true)
		expect(WeaponConfig.Weapons.ChickenBlaster.semiAuto).toBe(nil)
		expect(WeaponConfig.Weapons.NoodleSniper.semiAuto).toBe(nil)
	end)

	it("gives every weapon positive, finite stats and a whole-number magazine", function()
		for id, stats in WeaponConfig.Weapons do
			for _, field in NUMBER_FIELDS do
				local value = (stats :: any)[field]
				local ok = typeof(value) == "number" and value == value and value > 0 and value < math.huge
				expect(`{id}.{field} ok={ok}`).toBe(`{id}.{field} ok=true`)
			end
			expect(stats.MagSize).toBe(math.floor(stats.MagSize))
		end
	end)

	it("names its card stats exactly as the card engine does, so the modifier stack resolves them by name", function()
		local known = {}
		for _, name in CardTypes.Stats do
			known[name] = true
		end
		expect(#WeaponConfig.CardStats > 0).toBe(true)
		for _, name in WeaponConfig.CardStats do
			expect(`{name} is a card stat={known[name] == true}`).toBe(`{name} is a card stat=true`)
			for id, stats in WeaponConfig.Weapons do
				expect(`{id}.{name} type={typeof((stats :: any)[name])}`).toBe(`{id}.{name} type=number`)
			end
		end
		for _, name in { "Damage", "FireRate", "MagSize", "ReloadTime" } do
			expect(table.find(WeaponConfig.CardStats, name) ~= nil).toBe(true)
		end
	end)

	it("keeps FireRate in shots per second, as cards count it", function()
		expect(WeaponConfig.Weapons.ChickenBlaster.FireRate).toBe(4)
	end)

	it("marks numbers the plan doesn't give as placeholders for the balance pass (#26)", function()
		expect(WeaponConfig.Weapons.ChickenBlaster.placeholder).toBe(true)
		expect(WeaponConfig.Weapons.NoodleSniper.placeholder).toBe(true)
		expect(WeaponConfig.Weapons.StarterPistol.placeholder).toBe(true)
	end)

	it("has the Pool Noodle Sniper (#12): slow to fire, hard-hitting noodles, longer range than the Blaster", function()
		local sniper = WeaponConfig.Weapons.NoodleSniper
		local blaster = WeaponConfig.Weapons.ChickenBlaster
		expect(sniper.displayName).toBe("Pool Noodle Sniper")
		expect(sniper.Damage > blaster.Damage).toBe(true)
		expect(sniper.FireRate < blaster.FireRate).toBe(true)
		expect(sniper.maxRange > blaster.maxRange).toBe(true)
		expect(sniper.MagSize >= 2).toBe(true) -- the last noodle must be a different shot from the first
	end)

	it(
		"makes the last noodle in the Sniper's magazine do 2x (plan), and the Blaster's last shot nothing extra",
		function()
			expect(WeaponConfig.Weapons.NoodleSniper.lastShotMultiplier).toBe(2)
			expect(WeaponConfig.Weapons.ChickenBlaster.lastShotMultiplier).toBe(1)
		end
	)

	it("gives the Sniper a scope zoom (a narrower camera field of view, client only) and the Blaster none", function()
		local fov = WeaponConfig.Weapons.NoodleSniper.scopeFieldOfView
		expect(typeof(fov)).toBe("number")
		expect((fov :: number) > 10 and (fov :: number) < 70).toBe(true)
		expect(WeaponConfig.Weapons.ChickenBlaster.scopeFieldOfView).toBe(nil)
	end)

	it("lists every weapon once, the pistol first: the Practice Range's keys 1 to 3 (#177)", function()
		expect(WeaponConfig.Order).toEqual({ "StarterPistol", "ChickenBlaster", "NoodleSniper" })
		local count = 0
		for id in WeaponConfig.Weapons do
			count += 1
			expect(`{id} listed={table.find(WeaponConfig.Order, id) ~= nil}`).toBe(`{id} listed=true`)
		end
		expect(count).toBe(#WeaponConfig.Order)
		expect(WeaponConfig.SwapSeconds > 0).toBe(true)
	end)

	it("has no pre-match pick list any more (#177): the card weapons come only from cards", function()
		expect((WeaponConfig :: any).PickOrder).toBe(nil)
	end)

	it("is frozen all the way down, so no code changes weapon stats at runtime", function()
		expect(table.isfrozen(WeaponConfig :: any)).toBe(true)
		expect(table.isfrozen(WeaponConfig.Weapons :: any)).toBe(true)
		for id, stats in WeaponConfig.Weapons do
			expect(`{id} frozen={table.isfrozen(stats :: any)}`).toBe(`{id} frozen=true`)
		end
	end)
end)

-- The table waleedA13 approved in #310.
describe("WeaponConfig.damageAt (#310)", function()
	local function at(weaponId: string, studs: number): number
		return WeaponConfig.damageAt(WeaponConfig.Weapons[weaponId], studs)
	end

	it("does full damage up to the gun's first distance, falls evenly, and stays at 40% from its second", function()
		for _, row in
			{
				{ "StarterPistol", 0, 15 },
				{ "StarterPistol", 35, 15 },
				{ "StarterPistol", 57.5, 10.5 }, -- halfway: 70%
				{ "StarterPistol", 80, 6 },
				{ "StarterPistol", 130, 6 },
				{ "ChickenBlaster", 0, 20 },
				{ "ChickenBlaster", 40, 20 },
				{ "ChickenBlaster", 65, 14 },
				{ "ChickenBlaster", 90, 8 },
				{ "ChickenBlaster", 160, 8 },
				{ "NoodleSniper", 0, 35 },
				{ "NoodleSniper", 90, 35 },
				{ "NoodleSniper", 220, 35 },
			} :: { { any } }
		do
			expect(at(row[1], row[2])).toBeCloseTo(row[3], 6)
		end
	end)

	it("never does more damage from further away", function()
		for id, weapon in WeaponConfig.Weapons do
			for studs = 1, weapon.maxRange do
				expect(`{id} {studs} {at(id, studs) <= at(id, studs - 1)}`).toBe(`{id} {studs} true`)
			end
		end
	end)

	it("uses the damage it is given, so a card's change counts at every distance", function()
		local chicken = WeaponConfig.Weapons.ChickenBlaster
		expect(WeaponConfig.damageAt({ Damage = 40, falloff = chicken.falloff }, 90)).toBeCloseTo(16, 6)
		expect(WeaponConfig.damageAt({ Damage = 40 }, 90)).toBe(40)
	end)

	it("knocks out a full health player in the table's times, every shot on the body", function()
		local function seconds(weaponId: string, studs: number): number
			local weapon = WeaponConfig.Weapons[weaponId]
			local health, time, ammo = 100, 0, weapon.MagSize
			while true do
				ammo -= 1
				local boost = if ammo == 0 then weapon.lastShotMultiplier else 1
				health -= at(weaponId, studs) * boost
				if health <= 1e-6 then
					return time
				end
				time += if ammo == 0 then weapon.ReloadTime else 1 / weapon.FireRate
				ammo = if ammo == 0 then weapon.MagSize else ammo
			end
		end
		for _, row in
			{
				{ 30, 2.0, 1.0, 2.5 },
				{ 60, 4.0, 1.5, 2.5 },
				{ 85, 7.3, 2.5, 2.5 },
				{ 90, 7.3, 4.35, 2.5 },
			}
		do
			for i, weaponId in WeaponConfig.Order do
				local off = math.abs(seconds(weaponId, row[1]) - row[i + 1])
				expect(`{weaponId} at {row[1]}: {off < 0.05}`).toBe(`{weaponId} at {row[1]}: true`)
			end
		end
	end)
end)

return nil
