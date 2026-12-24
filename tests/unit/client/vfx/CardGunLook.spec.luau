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
	it("goes normal, card colour, white, then stays changed", function()
		for _, cardId in { "ExtraCrispy", "BiggerMag" } do
			expect(CardGunLook.at(cardId, 0, false).skin).toBe("normal")
			expect(CardGunLook.at(cardId, 0.17, false).skin).toBe("normal")
			expect(CardGunLook.at(cardId, 0.19, false).skin).toBe("tint")
			expect(CardGunLook.at(cardId, 0.21, false).skin).toBe("white")
			expect(CardGunLook.at(cardId, 0.26, false).skin).toBe("changed")
			expect(CardGunLook.at(cardId, 60, false).skin).toBe("changed")
		end
	end)

	it("keeps the white flash to 3 frames of 60", function()
		local white = 0
		for frame = 0, 59 do
			if CardGunLook.at("ExtraCrispy", (frame + 0.5) / 60, false).skin == "white" then
				white += 1
			end
		end
		expect(white).toBe(3)
	end)

	it("has the fattest outline on the white frames, thinner every frame after, gone at 0.5 s", function()
		expect(CardGunLook.at("BiggerMag", 0.19, false).outline).toBe(0)
		expect(CardGunLook.at("BiggerMag", 0.21, false).outline).toBe(1)
		for _, cardId in { "ExtraCrispy", "BiggerMag" } do
			local last = 1
			for frame = 15, 30 do
				local outline = CardGunLook.at(cardId, (frame + 0.01) / 60, false).outline
				expect(outline).toBeLessThan(last)
				last = outline
			end
			expect(CardGunLook.at(cardId, 0.51, false).outline).toBe(0)
		end
	end)

	it("only swaps the finish with Reduce Motion: no colour, no white, no outline", function()
		for frame = 0, 59 do
			local look = CardGunLook.at("ExtraCrispy", (frame + 0.5) / 60, true)
			expect(look.skin).toBe(if frame < 11 then "normal" else "changed")
			expect(look.outline).toBe(0)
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
		expect(look.outline).toBe(0)
	end)

	it(
		"lands each card's power on the gun just as the card's own move knocks it, with a colour for the flash",
		function()
			for cardId, at in CardGunLook.HITS do
				local knocks = false
				for _, key in ViewmodelCard.MOVES[cardId].gun do
					knocks = knocks or key.t == at
				end
				expect(knocks).toBe(true)
				expect(#CardGunLook.TINT[cardId]).toBe(6)
				expect(CardGunLook.at(cardId, CardGunLook.CONTACT, false).skin).toBe("tint")
			end
		end
	)
end)
