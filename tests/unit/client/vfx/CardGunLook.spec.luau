--!strict
-- What the gun looks like while a card lands on it (#138), from the approved pose sheets.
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
		for frame = 0, 59 do
			local look = CardGunLook.at((frame + 0.5) / 60, false)
			expect(look.skin).toBe(if frame < 13 then "normal" else "changed")
		end
	end)

	it("lights only the gun's rim as the card hits: full for 2 frames of 60, then out over 0.2 s", function()
		local full = 0
		for frame = 0, 59 do
			local rim = CardGunLook.at((frame + 0.5) / 60, false).rim
			full += if rim == 1 then 1 else 0
			if frame < 11 or frame > 23 then
				expect(rim).toBe(0)
			else
				expect(rim).toBeGreaterThan(0)
			end
		end
		expect(full).toBe(2)
	end)

	it("squashes the gun back as the card hits, springs past and settles", function()
		expect(CardGunLook.squash(CardGunLook.CONTACT - 0.01, false)).toBe(0)
		local least, most = 0, 0
		for frame = 0, 60 do
			local k = CardGunLook.squash(frame / 60, false)
			least, most = math.min(least, k), math.max(most, k)
			expect(CardGunLook.squash(frame / 60, true)).toBe(0) -- Reduce Motion
		end
		expect(least).toBeLessThan(-0.15)
		expect(CardGunLook.squash(CardGunLook.CONTACT + 0.06, false)).toBeLessThan(-0.15) -- long enough for a 30 fps phone
		expect(least).toBeGreaterThan(-0.25)
		expect(most).toBeGreaterThan(0.03)
		expect(CardGunLook.squash(CardGunLook.DONE, false)).toBe(0)
	end)

	it("only swaps the finish with Reduce Motion: no rim", function()
		for frame = 0, 59 do
			local look = CardGunLook.at((frame + 0.5) / 60, true)
			expect(look.skin).toBe(if frame < 11 then "normal" else "changed")
			expect(look.rim).toBe(0)
		end
	end)

	it("bursts the flame out big, then settles it small; Reduce Motion has the small one at once", function()
		local most = 0
		for frame = 13, 90 do
			most = math.max(most, CardGunLook.flare(frame / 60, false))
			expect(CardGunLook.flare(frame / 60, true)).toBe(1)
		end
		expect(most).toBeGreaterThan(1.6)
		expect(most).toBeLessThan(1.8)
		expect(CardGunLook.flare(CardGunLook.REVEAL, false)).toBeLessThan(0.75) -- it grows out of the gun
		expect(CardGunLook.flare(CardGunLook.CONTACT + 0.8, false)).toBe(1)
	end)

	it("shoots the tongues up one after the other, and breaks no tip off before they are up", function()
		local at = CardGunLook.REVEAL + 0.07
		local first, last = CardGunLook.rises(at, 1, false), CardGunLook.rises(at, 3, false)
		expect(first).toBeGreaterThan(last + 0.1)
		for index = 1, 3 do
			expect(CardGunLook.rises(CardGunLook.REVEAL, index, false)).toBeLessThan(0.4)
			expect(CardGunLook.rises(CardGunLook.REVEAL + 0.2, index, false)).toBe(1)
			expect(CardGunLook.rises(CardGunLook.REVEAL, index, true)).toBe(1) -- Reduce Motion
		end
		local seen = { false, false }
		for frame = 0, 90 do
			for index = 1, 2 do
				local flown = CardGunLook.tip(frame / 60, index)
				if flown then
					expect(frame / 60).toBeGreaterThan(CardGunLook.REVEAL + 0.12)
					if not seen[index] then
						expect(flown).toBeLessThan(0.1) -- it leaves its tongue, not thin air
					end
					seen[index] = true
				end
			end
		end
		expect(seen[1] and seen[2]).toBe(true)
	end)

	it("keeps your own flame out of the crosshair's box and beside it no higher than an enemy's head", function()
		local own = CardGunLook.OWN_FLAME
		-- Where each gun rests in view (Viewmodel.REST) and its muzzle from the grip, in the gun's own studs
		local guns: { [string]: { x: number, y: number, z: number, up: number, out: number } } = {
			StarterPistol = { x = 0.7, y = -0.76, z = -1.5, up = 0.75, out = 1.8 },
			ChickenBlaster = { x = 0.74, y = -0.8, z = -1.6, up = 1.22, out = 2.16 },
			NoodleSniper = { x = 0.72, y = -0.76, z = -1.6, up = 0.65, out = 4.15 },
		}
		local gunStud = 0.34 -- next to the rest poses
		local yaw, pitch = math.rad(13), math.rad(7) -- of the resting gun
		for _, at in guns do
			-- The flame's root in view, then its left edge and the tall tongue's tip as shares of half the screen's height
			local out, up = at.out - CardGunLook.flameBack(at.out), at.up + own.up
			local along = out * math.cos(pitch) - up * math.sin(pitch)
			local x = at.x - gunStud * along * math.sin(yaw)
			local y = at.y + gunStud * (up * math.cos(pitch) + out * math.sin(pitch))
			local far = -at.z + gunStud * along * math.cos(yaw)
			for frame = 13, 120 do
				local elapsed = frame / 60
				local size = own.size * CardGunLook.flare(elapsed, false) * gunStud
				local left = (x - 0.53 * size) / far / 0.7 -- the model reaches 0.53 studs left of its root
				expect(left).toBeGreaterThan(0.16 * 21 / 9)
				-- Its tall tongue leaning all the way back as you strafe
				local swept = (x - 2 * math.sin(math.rad(16)) * size) / far / 0.7
				for _, aspect in { 16 / 9, 2.17, 21 / 9 } do
					expect(swept).toBeGreaterThan(0.16 * aspect)
				end
				if elapsed > 1.2 then
					local height = CardGunLook.tongue(elapsed, 1, false)
					local tip = (y + 2 * height * size) / far / 0.7 -- the tall tongue is 2 studs in the model
					expect(tip).toBeLessThan(0.08)
				end
			end
		end
		expect(own.size).toBeGreaterThan(0.35) -- still a fire you can see
	end)

	it("has a colour only for cards that go into the gun or onto you", function()
		for cardId, tint in CardGunLook.TINT do
			expect(ViewmodelCard.slams(cardId) or ViewmodelCard.ON_BODY[cardId]).toBe(true)
			expect(#tint).toBe(6)
		end
	end)
end)
