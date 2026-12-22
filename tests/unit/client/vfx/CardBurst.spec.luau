--!strict
-- Card powers as particles (#138): which cards have one, and that six players of them fit the phone budget.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBurst = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardBurst)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)
local VfxBudget = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxBudget)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardBurst", function()
	it("is not ready for a card with no recipe, or while a picture is not uploaded", function()
		expect(CardBurst.ready("NoSuchCard")).toBe(false)
		local id = CardBurst.Images.fb_ec_burn
		CardBurst.Images.fb_ec_burn = ""
		expect(CardBurst.ready("ExtraCrispy")).toBe(false)
		CardBurst.Images.fb_ec_burn = id
	end)

	it(
		"gives every card a beat order, layers and pictures that exist, and a face gone before the hand lets go",
		function()
			local handLetsGo = ViewmodelCard.TIMES.release - ViewmodelCard.TIMES.activate
			local count = 0
			for _, recipe in CardBurst.Recipes do
				count += 1
				local last = -math.huge
				for _, beat in recipe.beats do
					expect(recipe.layers[beat.emit]).never.toBe(nil)
					expect(beat.t >= last).toBe(true)
					last = beat.t
				end
				for _, mark in recipe.mark do
					expect(recipe.layers[mark.emit]).never.toBe(nil)
				end
				for _, layer in recipe.layers do
					expect(
						CardBurst.Images[layer.image] ~= nil or string.match(layer.image, "^rbxassetid://%d+$") ~= nil
					).toBe(true)
				end
				expect(recipe.face.at + recipe.face.seconds <= handLetsGo).toBe(true)
			end
			expect(count).toBe(9)
		end
	)

	it("keeps six players' card powers plus the combat effects under the phone's live-particle cap", function()
		local combat = 164 -- CombatFx's worst case at touch quality (VfxBudget's header)
		for cardId in CardBurst.Recipes do
			local live = CardBurst.live(cardId, VfxBudget.TOUCH_QUALITY)
			expect(live > 0).toBe(true)
			expect(live * 6 + combat <= VfxBudget.TOUCH_MAX_LIVE).toBe(true)
		end
	end)
end)
