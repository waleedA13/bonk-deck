--!strict
-- Rocket Noodles (#14, plan card 11): Based Upgrade. Since instant hits (#310) it is +45% damage to players more than 70
-- studs away; the id, name, picture and rarity are the ones players already own.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(): Cards.Card
	local found = Cards.get("RocketNoodles")
	assert(found, "RocketNoodles is missing from the catalog")
	return found
end

describe("Rocket Noodles", function()
	it("is in the catalog with waleedA13's values (#310), under its old id, name, picture and rarity", function()
		expect(card()).toEqual({
			id = "RocketNoodles",
			name = "Rocket Noodles",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://97962165118761",
			effects = { { kind = "farDamage", bonus = 0.45, beyond = 70 } },
		})
	end)

	it("starts its line with the number, and shows half of it on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+45% damage to players more than 70 studs away")
		expect(CardText.effectLine(card(), 3)).toBe("+22.5% damage to players more than 70 studs away")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("lets the Sniper knock out a full health player with 2 body hits past 70 studs, not 3", function()
		local far = CardBuild.farDamageMultiplier(CardBuild.new({ card() }), 71)
		local hit = WeaponConfig.damageAt(WeaponConfig.Weapons.NoodleSniper, 71) * far
		expect(hit * 2 >= 100).toBe(true)
		expect(hit < 100).toBe(true)
	end)

	it("never makes one gun hit harder far away than close up, with one copy at the top level", function()
		local build = CardBuild.new({ card() }, { RocketNoodles = 5 })
		for _, id in { "StarterPistol", "ChickenBlaster" } do
			local weapon = WeaponConfig.Weapons[id]
			for studs = 71, weapon.maxRange do
				local far = WeaponConfig.damageAt(weapon, studs) * CardBuild.farDamageMultiplier(build, studs)
				expect(`{id} {studs} {far <= weapon.Damage}`).toBe(`{id} {studs} true`)
			end
		end
	end)
end)

return nil
