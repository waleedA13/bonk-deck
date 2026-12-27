--!strict
-- What nine cards leave on the gun and the body (#138), from the approved sheets and clips.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardWearLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardWearLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function state(more: { [string]: any }?): any
	local s: { [string]: any } = { t = 5, did = 99, run = 0, clock = 10, own = false, calm = false, phone = false }
	local changes: { [string]: any } = more or {}
	for key, value in changes do
		s[key] = value
	end
	return s
end

local function one(cardId: string, name: string, more: { [string]: any }?): any
	for _, piece in CardWearLook.pieces(cardId, state(more)) do
		if piece.name == name then
			return piece
		end
	end
	return nil
end

-- These two keep a place and a size of their own on each gun: they never shrink to a charm
local ARMOR = { BubbleWrapArmor = true, PaperPlateArmor = true }

local function howMany(cardId: string, name: string, more: { [string]: any }?): number
	local found = 0
	for _, piece in CardWearLook.pieces(cardId, state(more)) do
		found += if piece.name == name then 1 else 0
	end
	return found
end

-- How far the toy jaws stand open, in degrees
local function open(more: { [string]: any }?): number
	return one("VampireFangs", "FangTop", more).pitch - one("VampireFangs", "FangLow", more).pitch
end

describe("CardWearLook", function()
	it("shows nothing before the gun is changed, and sits on the gun for you and on the body for others", function()
		for cardId in CardWearLook.CARDS do
			expect(#CardWearLook.pieces(cardId, state({ t = -0.01 }))).toBe(0)
			for _, own in { true, false } do
				local pieces = CardWearLook.pieces(cardId, state({ own = own }))
				expect(#pieces).toBeGreaterThan(0)
				for _, piece in pieces do
					expect(piece.at == "gun").toBe(own)
				end
			end
		end
	end)

	it("Vampire Fangs: they pop out shut, gape, bite once and stay a little open", function()
		expect(open({ t = 0.01 })).toBeLessThan(5)
		expect(open({ t = 0.07 })).toBeGreaterThan(38)
		expect(open({ t = 0.15 })).toBeLessThan(3)
		expect(open({ t = 0.25 })).toBeGreaterThan(18)
		expect(open({ t = 0.45 })).toBeCloseTo(14)
		expect(one("VampireFangs", "FangTop", { t = 0.07 }).sx).toBeGreaterThan(
			one("VampireFangs", "FangTop", { t = 0.45 }).sx
		)
	end)

	it("Vampire Fangs: every hit is one bite: open, shut at 0.06 s, back at 0.18 s", function()
		expect(open({ did = 0 })).toBeGreaterThan(25)
		expect(open({ did = 0.06 })).toBeLessThan(1)
		expect(open({ did = 0.09 })).toBeLessThan(1)
		expect(open({ did = 0.18 })).toBeCloseTo(14)
	end)

	it("every card pops out bigger than it stays, and is settled 0.45 s after the gun changed", function()
		for cardId in CardWearLook.CARDS do
			if ARMOR[cardId] then
				continue
			end
			for _, own in { true, false } do
				local function size(t: number): number
					return CardWearLook.pieces(cardId, state({ t = t, own = own }))[1].sx
				end
				expect(size(0.07)).toBeGreaterThan(size(0.45))
				expect(size(0.45)).toBeCloseTo(size(0.9))
			end
		end
	end)

	it(
		"Moon Shoes: a jump squashes the boots flat and wide, then they spring out long, and are still by 0.4 s",
		function()
			for _, own in { true, false } do
				local function boot(did: number): any
					return one("MoonShoes", "MoonBoot", { did = did, own = own })
				end
				local rest = boot(99)
				expect(boot(0.08).sy / rest.sy).toBeLessThan(0.6)
				expect(boot(0.08).sx / rest.sx).toBeGreaterThan(1.1)
				expect(boot(0.15).sy / rest.sy).toBeGreaterThan(1.15)
				expect(boot(0.4).sy).toBeCloseTo(rest.sy)
			end
		end
	)

	it("Triple Jump: a jump in the air is one hard flap down, both wings alike", function()
		for _, own in { true, false } do
			local function wing(name: string, did: number): any
				return one("TripleJump", name, { did = did, own = own })
			end
			expect(wing("WingR", 0.03).roll).toBeGreaterThan(40)
			expect(wing("WingR", 0.09).roll).toBeLessThan(-40)
			for frame = 0, 30 do
				local right, left = wing("WingR", frame / 60), wing("WingL", frame / 60)
				expect(left.roll).toBeCloseTo(-right.roll)
				expect(left.yaw).toBeCloseTo(-right.yaw)
			end
			expect(wing("WingR", 0.45).roll).toBeCloseTo(wing("WingR", 99).roll)
		end
	end)

	it(
		"Rocket Noodles: on a shot three strands shoot out of your gun, longest at 0.06 s, and are gone by 0.15 s",
		function()
			local function strands(did: number, own: boolean): { count: number, long: number }
				local count, long = 0, 0
				for _, piece in CardWearLook.pieces("RocketNoodles", state({ did = did, own = own })) do
					if piece.name == "NoodleStrand" then
						count += 1
						long = math.max(long, piece.sz)
					end
				end
				return { count = count, long = long }
			end
			local full = strands(0.06, true)
			expect(full.count).toBe(3)
			expect(full.long).toBeGreaterThan(strands(0.02, true).long)
			expect(full.long).toBeGreaterThan(strands(0.12, true).long)
			expect(strands(0.15, true).count).toBe(0)
			expect(strands(0.06, false).count).toBe(0) -- the cup on the leg only hops
			expect(one("RocketNoodles", "NoodleCup", { did = 0.05 }).sy).never.toBe(
				one("RocketNoodles", "NoodleCup").sy
			)
		end
	)

	it("Spam Clicker: every shot presses the finger into the button, both back up by 0.2 s", function()
		for _, own in { true, false } do
			local function pressed(did: number): (number, number)
				local more = { did = did, own = own }
				return one("SpamClicker", "ClickArm", more).roll, one("SpamClicker", "ClickDome", more).sy
			end
			local restArm, restDome = pressed(99)
			local arm, button = pressed(0.04)
			expect(arm - restArm).toBeGreaterThan(28)
			expect(button / restDome).toBeLessThan(0.8)
			local laterArm, laterDome = pressed(0.2)
			expect(laterArm).toBeCloseTo(restArm)
			expect(laterDome).toBeCloseTo(restDome)
		end
	end)

	it("Zoomies: standing you have short fins; running they stretch into smears that grow with the speed", function()
		for _, own in { true, false } do
			expect(one("Zoomies", "SpeedSmear", { own = own })).toBeNil()
			expect(one("Zoomies", "SpeedFin", { own = own })).never.toBeNil()
			expect(one("Zoomies", "SpeedFin", { own = own, run = 1 })).toBeNil()
			local slow = one("Zoomies", "SpeedSmear", { own = own, run = 0.4 }).sz
			expect(one("Zoomies", "SpeedSmear", { own = own, run = 1 }).sz).toBeGreaterThan(slow)
			expect(one("Zoomies", "SpeedSmear", { own = own, run = 1, calm = true })).toBeNil()
		end
	end)

	it("Thicc Skin: a hit squashes the padding from every side you can see, and it wobbles still by 0.45 s", function()
		for _, own in { true, false } do
			local name = if own then "PuffBall" else "PuffChest"
			local function tall(did: number): number
				return one("ThiccSkin", name, { did = did, own = own }).sy
			end
			local function across(did: number): number
				return one("ThiccSkin", name, { did = did, own = own }).sx
			end
			expect(tall(0.07) / tall(99)).toBeLessThan(0.8)
			expect(across(0.07) / across(99)).toBeGreaterThan(1.12)
			expect(tall(0.15) / tall(99)).toBeGreaterThan(1.1)
			expect(tall(0.24) / tall(99)).toBeLessThan(0.97)
			expect(tall(0.45)).toBeCloseTo(tall(99))
		end
	end)

	it("shows its trick once as it appears: a flap down, a press, long fins", function()
		for _, own in { true, false } do
			local function now(cardId: string, name: string, t: number): any
				return one(cardId, name, { t = t, own = own })
			end
			expect(now("TripleJump", "WingR", 0.09).roll).toBeGreaterThan(40)
			expect(now("TripleJump", "WingR", 0.18).roll).toBeLessThan(-40)
			expect(now("SpamClicker", "ClickArm", 0.2).roll).toBeGreaterThan(28)
			local fin = now("Zoomies", "SpeedFin", 0.2)
			expect(fin.sz / fin.sx).toBeGreaterThan(1.3)
		end
	end)

	it("on phones: two thicker noodle strands instead of three, bigger fangs, and no small strokes", function()
		local function named(cardId: string, name: string, phone: boolean): { any }
			local found = {}
			for _, piece in CardWearLook.pieces(cardId, state({ did = 0.06, own = true, phone = phone })) do
				if piece.name == name then
					table.insert(found, piece)
				end
			end
			return found
		end
		local few, many = named("RocketNoodles", "NoodleStrand", true), named("RocketNoodles", "NoodleStrand", false)
		expect(#few).toBe(2)
		expect(few[1].sx).toBeGreaterThan(many[1].sx)
		expect(named("VampireFangs", "FangTop", true)[1].sx).toBeGreaterThan(
			named("VampireFangs", "FangTop", false)[1].sx
		)
		expect(#named("SpamClicker", "Tick", false)).toBe(3)
		expect(#named("SpamClicker", "Tick", true)).toBe(0)
	end)

	it("Reduce Motion: every card stands still, and its own moment is small", function()
		for cardId in CardWearLook.CARDS do
			for _, own in { true, false } do
				local first = CardWearLook.pieces(cardId, state({ own = own, calm = true, clock = 1, t = 0 }))
				local later = CardWearLook.pieces(cardId, state({ own = own, calm = true, clock = 1.37, t = 9 }))
				expect(#first).toBe(#later)
				for i, piece in first do
					for _, key in { "x", "y", "z", "pitch", "yaw", "roll", "sx", "sy", "sz" } do
						expect((piece :: any)[key]).toBe((later[i] :: any)[key])
					end
				end
			end
		end
		local rest = open({ calm = true })
		for frame = 0, 12 do
			expect(math.abs(open({ calm = true, did = frame / 60 }) - rest)).toBeLessThanOrEqual(8)
		end
	end)

	it("keeps the two newest cards on your own gun, and every card on other players", function()
		local held = {
			VampireFangs = { from = 1, did = 0, run = 0, own = true },
			MoonShoes = { from = 2, did = 0, run = 0, own = true },
			Zoomies = { from = 3, did = 0, run = 0, own = true },
		}
		expect(CardWearLook.shows(held, "VampireFangs", 2.9)).toBe(true) -- the third has not landed yet
		expect(CardWearLook.shows(held, "VampireFangs", 3)).toBe(false)
		expect(CardWearLook.shows(held, "MoonShoes", 3)).toBe(true)
		expect(CardWearLook.shows(held, "Zoomies", 3)).toBe(true)
		held.VampireFangs.own = false
		expect(CardWearLook.shows(held, "VampireFangs", 3)).toBe(true)
	end)

	it(
		"on your own gun a card lands big for a second, then settles small; on other players it keeps its size",
		function()
			for cardId in CardWearLook.CARDS do
				if ARMOR[cardId] then
					continue
				end
				local function size(t: number, own: boolean): number
					return CardWearLook.pieces(cardId, state({ t = t, own = own }))[1].sx
				end
				expect(size(1, true)).toBeCloseTo(size(0.5, true))
				expect(size(1.4, true)).toBeLessThan(size(1, true) * 0.7)
				expect(size(60, true)).toBeCloseTo(size(1.4, true))
				expect(size(60, false)).toBeCloseTo(size(0.5, false))
				expect(CardWearLook.pieces(cardId, state({ t = 0, own = true, calm = true }))[1].sx).toBeCloseTo(
					size(60, true)
				)
			end
		end
	)

	it("a card that just landed leaves an enemy beside the crosshair in sight", function()
		for gun, body in CardWearLook.GUNS do
			for _, wing in CardWearLook.pieces("TripleJump", state({ t = 0.9, own = true, gun = gun })) do
				expect(wing.y).toBeLessThan(body.top) -- on the gun's sides, not over it
			end
			local cup = CardWearLook.pieces("RocketNoodles", state({ t = 0.9, own = true, gun = gun }))[1]
			expect(cup.sx).toBeLessThanOrEqual(1)
			expect(cup.z).toBeGreaterThan(0.3) -- towards you, off the barrel's end
		end
	end)

	it("settled cards sit on each gun's own top and sides, no two in one place", function()
		for gun, body in CardWearLook.GUNS do
			local spots: { [string]: any } = {}
			for cardId in CardWearLook.CARDS do
				if ARMOR[cardId] then
					continue
				end
				local piece = CardWearLook.pieces(cardId, state({ own = true, gun = gun }))[1]
				expect(piece.y).toBeLessThanOrEqual(body.stand)
				expect(piece.y).toBeGreaterThan(body.top - 0.8)
				expect(math.abs(piece.x)).toBeLessThan(body.side + 0.3)
				for _, other in spots do
					local far = (piece.x - other.x) ^ 2 + (piece.y - other.y) ^ 2 + (piece.z - other.z) ^ 2
					expect(far).toBeGreaterThan(0.3 ^ 2)
				end
				spots[cardId] = piece
			end
		end
	end)

	it("Bubble Wrap Armor: unrolls on the gun, its bubbles swell two by two, then it settles with six up", function()
		local function up(t: number): number
			return howMany("BubbleWrapArmor", "BubbleDome", { t = t, own = true })
		end
		expect(one("BubbleWrapArmor", "BubbleSheet", { t = 0, own = true }).sz).toBeLessThan(0.1)
		expect(up(0.04)).toBe(0)
		expect(up(0.08)).toBe(2)
		expect(up(0.12)).toBe(4)
		expect(up(0.2)).toBe(6)
		expect(one("BubbleWrapArmor", "BubbleSheet", { t = 0.5, own = true }).sy).toBeCloseTo(1.35)
		expect(one("BubbleWrapArmor", "BubbleSheet", { t = 1, own = true }).sy).toBeCloseTo(1)
	end)

	it("Bubble Wrap Armor: a hit pops its own bubbles, flat by 0.15 s, and the others stay", function()
		for _, own in { true, false } do
			local each = if own then 1 else 2 -- the vest has them front and back
			local function up(did: number, left: number, calm: boolean?): number
				return howMany(
					"BubbleWrapArmor",
					"BubbleDome",
					{ did = did, left = left, by = 2, own = own, calm = calm }
				)
			end
			expect(up(0.03, 4)).toBe(6 * each) -- the two of this hit swell first
			expect(up(0.16, 4)).toBe(4 * each)
			expect(up(0.03, 2)).toBe(4 * each) -- older ones are gone
			expect(up(99, 0)).toBe(0)
			expect(up(0.03, 4, true)).toBe(4 * each) -- Reduce Motion: gone at once
		end
	end)

	it("Bubble Wrap Armor: counts its bubbles from the shield the server sends, and fills up again", function()
		local look: any = { from = 0, did = -math.huge, run = 0, own = true }
		CardWearLook.shield(look, 0, 1) -- played between rounds: no shield yet, so nothing has popped
		expect(look.left).toBe(6)
		CardWearLook.shield(look, 30, 2)
		expect(look.left).toBe(6)
		expect(look.did).toBe(-math.huge)
		CardWearLook.shield(look, 15, 3)
		expect(look.left).toBe(3)
		expect(look.by).toBe(3)
		expect(look.did).toBe(3)
		CardWearLook.shield(look, 1, 4)
		expect(look.left).toBe(1) -- a scratch of shield is still a bubble
		CardWearLook.shield(look, 1, 5)
		expect(look.did).toBe(4)
		CardWearLook.shield(look, 0, 6)
		expect(look.left).toBe(0)
		CardWearLook.shield(look, 30, 7) -- the next round
		expect(look.left).toBe(6)
		expect(look.did).toBe(6)
	end)

	it("Paper Plate Armor: slap, slap, slap, tape, and a shot rattles the plates one after the other", function()
		local function up(t: number): number
			return howMany("PaperPlateArmor", "PaperPlate", { t = t, own = true })
		end
		expect(up(0.05)).toBe(1)
		expect(up(0.16)).toBe(2)
		expect(up(0.28)).toBe(3)
		expect(howMany("PaperPlateArmor", "PlateTape", { t = 0.4, own = true })).toBe(0)
		expect(howMany("PaperPlateArmor", "PlateTape", { t = 0.5, own = true })).toBe(1)
		local function plate(i: number, did: number): any
			return CardWearLook.pieces("PaperPlateArmor", state({ did = did, own = true }))[i]
		end
		expect(math.abs(plate(1, 0.02).pitch - plate(1, 99).pitch)).toBeGreaterThan(8)
		expect(math.abs(plate(3, 0.02).pitch - plate(3, 99).pitch)).toBeLessThan(1)
		expect(math.abs(plate(3, 0.05).pitch - plate(3, 99).pitch)).toBeGreaterThan(8)
		expect(plate(2, 0.2).pitch).toBeCloseTo(plate(2, 99).pitch)
	end)

	it("the two armors go over Thicc Skin's padding on a body, not under it", function()
		local PADDING = 1.94 -- how far it stands out, in half chests, measured on its model
		for _, cardId in { "BubbleWrapArmor", "PaperPlateArmor" } do
			local bare = CardWearLook.pieces(cardId, state({ own = false }))
			local over = CardWearLook.pieces(cardId, state({ own = false, padded = true }))
			for i, piece in over do
				if piece.name == "BubbleVest" then
					expect(piece.sz).toBeGreaterThanOrEqual(1.6 * bare[i].sz)
					expect(piece.sx).toBeGreaterThanOrEqual(1.3 * bare[i].sx)
				elseif piece.name == "BubbleDome" then
					-- Its tip is 0.16 studs out from its middle on a half chest of 0.48
					expect(math.abs(piece.az) + 0.16 / 0.48).toBeGreaterThan(PADDING + 0.1)
				else
					expect(-piece.az).toBeGreaterThanOrEqual(PADDING)
				end
			end
			expect(#over).toBe(#bare)
		end
	end)

	it("the two armors keep to their own sides of every gun", function()
		for gun in CardWearLook.GUNS do
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ own = true, gun = gun })) do
				expect(piece.x).toBeLessThan(-0.05)
			end
			for _, piece in CardWearLook.pieces("PaperPlateArmor", state({ own = true, gun = gun })) do
				expect(piece.x).toBeGreaterThan(0.3)
			end
		end
	end)

	it("gives every piece its own id and a sound size at every moment", function()
		for cardId in CardWearLook.CARDS do
			for _, own in { true, false } do
				for frame = 0, 60 do
					local more = { own = own, t = frame / 60, did = frame / 60, run = frame / 60, clock = frame / 7 }
					local seen: { [string]: boolean } = {}
					for _, piece in CardWearLook.pieces(cardId, state(more)) do
						expect(seen[piece.id]).toBeNil()
						seen[piece.id] = true
						for _, size in { piece.sx, piece.sy, piece.sz } do
							expect(size > 0 and size < 5).toBe(true)
						end
					end
				end
			end
		end
	end)
end)
