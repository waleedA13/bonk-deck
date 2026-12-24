--!strict
-- What the gun looks like while a card lands on it (#138), from Astra's approved pose sheets.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardGunLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardGunLook)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardGunLook", function()
	it("goes straight from the plain gun to the changed one, never one flat colour", function()
		for cardId in CardGunLook.TINT do
			for frame = 0, 59 do
				local look = CardGunLook.at(cardId, (frame + 0.5) / 60, false)
				expect(look.skin).toBe(if frame < 13 then "normal" else "changed")
			end
		end
	end)

	it("lights only the gun's rim as the card hits: full for 2 frames of 60, gone within 0.15 s", function()
		for cardId in CardGunLook.TINT do
			local full = 0
			for frame = 0, 59 do
				local rim = CardGunLook.at(cardId, (frame + 0.5) / 60, false).rim
				full += if rim == 1 then 1 else 0
				if frame < 11 or frame > 20 then
					expect(rim).toBe(0)
				end
			end
			expect(full).toBe(2)
		end
	end)

	it("squashes the gun back as the card hits, springs past and settles", function()
		expect(CardGunLook.squash(CardGunLook.CONTACT - 0.01, false)).toBe(0)
		local least, most = 0, 0
		for frame = 0, 60 do
			local k = CardGunLook.squash(frame / 60, false)
			least, most = math.min(least, k), math.max(most, k)
			expect(CardGunLook.squash(frame / 60, true)).toBe(0) -- Reduce Motion
		end
		expect(least).toBeLessThan(-0.1)
		expect(least).toBeGreaterThan(-0.25)
		expect(most).toBeGreaterThan(0.03)
		expect(CardGunLook.squash(CardGunLook.DONE, false)).toBe(0)
	end)

	it("only swaps the finish with Reduce Motion: no rim", function()
		for frame = 0, 59 do
			local look = CardGunLook.at("ExtraCrispy", (frame + 0.5) / 60, true)
			expect(look.skin).toBe(if frame < 11 then "normal" else "changed")
			expect(look.rim).toBe(0)
		end
	end)

	it("bursts the flame out too big, but not with Reduce Motion", function()
		expect(CardGunLook.flare(CardGunLook.CONTACT + 0.1, false)).toBeGreaterThan(1.3)
		for frame = 15, 60 do
			expect(CardGunLook.flare(frame / 60, true)).toBe(1)
		end
	end)

	it("keeps your own flame's tips at the crosshair's height, so an enemy beside it stays in sight", function()
		local own = CardGunLook.OWN_FLAME
		-- Where each gun rests in view (Viewmodel.REST) and its muzzle from the grip, in the gun's own studs
		local guns: { [string]: { y: number, z: number, up: number, out: number } } = {
			StarterPistol = { y = -0.76, z = -1.5, up = 0.75, out = 1.8 },
			ChickenBlaster = { y = -0.8, z = -1.6, up = 1.22, out = 2.16 },
			NoodleSniper = { y = -0.76, z = -1.6, up = 0.65, out = 4.15 },
		}
		for _, at in guns do
			local tallest = 0
			for frame = 0, 60 do
				local height = CardGunLook.tongue(frame / 60, 1, false)
				tallest = math.max(tallest, height)
			end
			local gunStud = 0.34 -- next to the rest poses
			local tip = at.y + gunStud * (at.up - own.down + 1.95 * tallest * own.size) -- the tall tongue's model height
			local far = -at.z + gunStud * (at.out - own.back)
			expect(tip / far / 0.7).toBeLessThan(0.05) -- of half the screen's height, at 70 degrees
		end
		expect(own.size).toBeGreaterThan(0.6) -- still a fire you can see
	end)

	it("leaves every other card's gun alone", function()
		local look = CardGunLook.at("BananaDrop", 0.21, false)
		expect(look.skin).toBe("normal")
		expect(look.rim).toBe(0)
	end)

	it("has a colour for every card that is slammed onto the gun, and for no other", function()
		for _, cardId in { "Zoomies", "MoonShoes", "TripleJump", "VampireFangs", "ExtraCrispy", "ThiccSkin" } do
			expect(ViewmodelCard.slams(cardId)).toBe(true)
			expect(#CardGunLook.TINT[cardId]).toBe(6)
		end
		for cardId in CardGunLook.TINT do
			expect(ViewmodelCard.slams(cardId)).toBe(true)
			expect(CardGunLook.at(cardId, CardGunLook.CONTACT, false).rim).toBe(1)
		end
	end)
end)
