--!strict
-- Movement cards on a character (#66): walk speed and jump height from the card build, and the jump cap on the
-- ground jump (stacked Moon Shoes copies stop adding height at AirJumpRules.Config.MaxJumpRise).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AirJumpRules = require(ReplicatedStorage.Shared.Movement.AirJumpRules)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CharacterMovement = require(ServerScriptService.Server.Movement.CharacterMovement)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function moonShoes(copies: number): CardBuild.Build
	local card = Cards.get("MoonShoes")
	assert(card, "MoonShoes is missing from the catalog")
	local picks: { Cards.Card } = {}
	for _ = 1, copies do
		table.insert(picks, card)
	end
	return CardBuild.new(picks)
end

describe("CharacterMovement.walkSpeed", function()
	local arc, zoomies = Cards.get("UnderdogArc") :: Cards.Card, Cards.get("Zoomies") :: Cards.Card

	it("adds Underdog Arc's bonus for the wins behind (#205), on top of the other movement cards", function()
		expect(CharacterMovement.walkSpeed(CardBuild.new({ arc }))).toBe(16)
		expect(CharacterMovement.walkSpeed(CardBuild.new({ arc }), 1)).toBeCloseTo(16 * 1.15, 6)
		expect(CharacterMovement.walkSpeed(CardBuild.new({ arc, zoomies }), 2)).toBeCloseTo(16 * 1.2 * 1.3, 6)
		expect(CharacterMovement.walkSpeed(CardBuild.new({ zoomies }), 2)).toBeCloseTo(16 * 1.2, 6)
	end)
end)

describe("CharacterMovement.jumpHeight", function()
	it("is Roblox's default with no cards", function()
		expect(CharacterMovement.jumpHeight(moonShoes(0))).toBeCloseTo(7.2, 6)
	end)

	it("stacks Moon Shoes while the jump stays under the cap", function()
		expect(CharacterMovement.jumpHeight(moonShoes(1))).toBeCloseTo(7.2 * 1.4, 6)
		expect(CharacterMovement.jumpHeight(moonShoes(3))).toBeCloseTo(7.2 * 1.4 * 1.4 * 1.2, 6)
	end)

	it("caps the ground jump at MaxJumpRise, so 4 or 5 Moon Shoes can't clear the outer walls", function()
		expect(AirJumpRules.Config.MaxJumpRise).toBe(18)
		expect(CharacterMovement.jumpHeight(moonShoes(4))).toBe(18)
		expect(CharacterMovement.jumpHeight(moonShoes(5))).toBe(18)
	end)
end)

return nil
