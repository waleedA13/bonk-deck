--!strict
-- What eight cards leave on the gun and the body (#138), from the approved sheets and clips.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardWearLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardWearLook)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)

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
	it(
		"shows nothing before the gun is changed, and sits on the gun or your arms for you and on the body for others",
		function()
			for cardId in CardWearLook.CARDS do
				expect(#CardWearLook.pieces(cardId, state({ t = -0.01 }))).toBe(0)
				for _, own in { true, false } do
					local pieces = CardWearLook.pieces(cardId, state({ own = own }))
					expect(#pieces).toBeGreaterThan(0)
					for _, piece in pieces do
						expect(piece.at == "gun").toBe(own and not CardWearLook.ON_BODY[cardId])
					end
				end
			end
		end
	)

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
			if CardWearLook.ON_BODY[cardId] then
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
		"Rocket Noodles: on a far hit three strands shoot out of your gun, longest at 0.06 s, and are gone by 0.15 s",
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
			local name = if own then "PadSleeve" else "PuffChest"
			local function pad(did: number): any
				return one("ThiccSkin", name, { did = did, own = own })
			end
			-- Chest and arms alike: flat towards the middle, out at the sides
			expect(pad(0.07).sy / pad(99).sy).toBeLessThan(0.8)
			expect(pad(0.07).sx / pad(99).sx).toBeGreaterThan(if own then 1.05 else 1.12) -- yours has the ammo beside it
			expect(pad(0.15).sy / pad(99).sy).toBeGreaterThan(1.1)
			expect(pad(0.24).sy / pad(99).sy).toBeLessThan(0.97)
			expect(pad(0.45).sy).toBeCloseTo(pad(99).sy)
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

	it("keeps the two newest cards on your own gun, and every card on your body and on other players", function()
		local held: any = {
			VampireFangs = { from = 1, did = 0, run = 0, own = true },
			MoonShoes = { from = 2, did = 0, run = 0, own = true },
			Zoomies = { from = 3, did = 0, run = 0, own = true },
		}
		expect(CardWearLook.shows(held, "VampireFangs", 2.9)).toBe(true) -- the third has not landed yet
		expect(CardWearLook.shows(held, "VampireFangs", 3)).toBe(false)
		expect(CardWearLook.shows(held, "MoonShoes", 3)).toBe(true)
		expect(CardWearLook.shows(held, "Zoomies", 3)).toBe(true)
		-- What is on your arms takes no room on the gun, and never makes way for it
		held.BubbleWrapArmor = { from = 0, did = 0, run = 0, own = true }
		held.ThiccSkin = { from = 4, did = 0, run = 0, own = true }
		expect(CardWearLook.shows(held, "BubbleWrapArmor", 5)).toBe(true)
		expect(CardWearLook.shows(held, "MoonShoes", 5)).toBe(true)
		held.VampireFangs.own = false
		expect(CardWearLook.shows(held, "VampireFangs", 3)).toBe(true)
	end)

	it(
		"on your own gun a card lands big for a second, then settles small; on other players it keeps its size",
		function()
			for cardId in CardWearLook.CARDS do
				if CardWearLook.ON_BODY[cardId] then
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
				if CardWearLook.ON_BODY[cardId] then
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

	it("the cards for your body are on both forearms in your own view, and never on the gun", function()
		for cardId in CardWearLook.ON_BODY do
			local arms: { [string]: number } = {}
			for _, piece in CardWearLook.pieces(cardId, state({ own = true })) do
				arms[piece.at] = (arms[piece.at] or 0) + 1
				expect(piece.fit).toBe(true) -- as big as the arm it is on
			end
			expect(arms.gun).toBeNil()
			expect(arms.LeftForearm).toBeGreaterThan(0)
			expect(arms.LeftForearm).toBe(arms.RightForearm)
		end
	end)

	it(
		"Bubble Wrap Armor: six bubbles on each of your arms; others see the vest's six, front and back, and both sleeves",
		function()
			expect(howMany("BubbleWrapArmor", "WrapSleeve", { own = true })).toBe(2)
			expect(howMany("BubbleWrapArmor", "WrapDome", { own = true })).toBe(12)
			expect(howMany("BubbleWrapArmor", "BubbleVest")).toBe(1)
			expect(howMany("BubbleWrapArmor", "WrapStud")).toBe(12)
			local front = 0
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({})) do
				if piece.name == "WrapStud" then
					front += if piece.az < 0 then 1 else 0
					expect(piece.az * piece.yaw).toBeGreaterThan(0) -- its round side is its -X, so it faces out on both sides
				end
			end
			expect(front).toBe(6)
			expect(howMany("BubbleWrapArmor", "WrapSleeveFull")).toBe(2)
		end
	)

	it("Bubble Wrap Armor: a hit pops its own bubbles to flat scraps, and the others stay round", function()
		local function flat(did: number, left: number, calm: boolean?): number
			local look = { own = true, did = did, left = left, by = 2, calm = calm }
			local found = howMany("BubbleWrapArmor", "WrapSpent", look)
			expect(howMany("BubbleWrapArmor", "WrapDome", look) + found).toBe(12)
			return found
		end
		expect(flat(99, 6)).toBe(0)
		expect(flat(0.03, 4)).toBe(0) -- the two of this hit swell first
		expect(flat(0.16, 4)).toBe(4) -- two on each arm
		expect(flat(0.03, 2)).toBe(4) -- older ones stay flat
		expect(flat(99, 0)).toBe(12)
		expect(flat(0.03, 4, true)).toBe(4) -- Reduce Motion: flat at once
	end)

	it("Bubble Wrap Armor: others see the vest's bubbles go flat too, and the sleeves lose air with them", function()
		local function flat(left: number, did: number, by: number): number
			local found = 0
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ left = left, by = by, did = did })) do
				found += if piece.name == "WrapSpent" then 1 else 0
			end
			return found
		end
		local function sleeve(left: number): any
			return one("BubbleWrapArmor", "WrapSleeveFull", { left = left, by = 1 })
		end
		expect(flat(6, 99, 1)).toBe(0)
		expect(flat(4, 99, 1)).toBe(4) -- the same two on the back
		expect(flat(0, 99, 1)).toBe(12)
		for _, did in { 0.02, 0.09, 0.12 } do -- the two that popped before stay flat through the next hit
			expect(flat(2, did, 2)).toBe(if did < 0.05 then 4 else 8)
		end
		local list = CardWearLook.pieces("BubbleWrapArmor", state({ left = 4, by = 1 }))
		for i, piece in list do -- the back's bubble is its front one's twin
			if piece.az < 0 then
				local twin = list[i + 1]
				expect(twin.az).toBeCloseTo(-piece.az)
				for _, same in { "ax", "ay", "sx" } do
					expect((twin :: any)[same]).toBe((piece :: any)[same])
				end
				expect(twin.name).toBe(piece.name)
			end
		end
		expect(sleeve(3).sx).toBeLessThan(sleeve(6).sx)
		expect(sleeve(0).sx / sleeve(6).sx).toBeGreaterThan(0.9) -- thinner, and the arm would come through
		expect(sleeve(0).color).toBe(CardWearLook.POPPED)
		expect(sleeve(1).color).toBeNil()
	end)

	it("Bubble Wrap Armor goes over Thicc Skin's padding on the same body, not under it", function()
		-- How far the padding stands out: on the chest in half chests, measured on its model
		local PADDING = 1.94
		local bare, over = one("BubbleWrapArmor", "BubbleVest"), one("BubbleWrapArmor", "BubbleVest", { padded = 5 })
		expect(over.sz).toBeGreaterThanOrEqual(1.6 * bare.sz)
		expect(over.sx).toBeGreaterThanOrEqual(1.3 * bare.sx)
		local dome = one("BubbleWrapArmor", "WrapStud", { padded = 5 })
		expect(math.abs(dome.az)).toBeGreaterThan(PADDING - 0.1) -- its base is in the vest, its top 0.3 further out
		for frame = 0, 30 do -- a hit pushes the padding out: measured on both models, it stays in from 1.63 times on
			local chest = one("ThiccSkin", "PuffChest", { wrapped = 5, did = frame / 60 })
			expect(over.sz / chest.sz).toBeGreaterThan(1.7)
		end
		local side = one("BubbleWrapArmor", "WrapStud").ax -- the outer bubbles move out with the wider vest
		expect(dome.ax / side).toBeCloseTo(over.sx / bare.sx)
		expect(one("BubbleWrapArmor", "WrapSleeveFull", { padded = 5 }).sx).toBeCloseTo(1) -- theirs is on the upper arm
	end)

	it("both on your own arm: a pink cuff at the wrist, the bubbles below it, and the arm no wider", function()
		local HALF = 0.31 -- the arm's length the models were made for
		local alone, wrap = one("BubbleWrapArmor", "WrapSleeve", { own = true }), nil
		wrap = one("BubbleWrapArmor", "WrapSleeve", { own = true, padded = 5 })
		expect(wrap.sx).toBe(alone.sx)
		expect(wrap.ay * HALF - wrap.sy * 0.334).toBeCloseTo(-0.334, 1) -- still from the elbow on
		expect(howMany("ThiccSkin", "PadSleeve", { own = true, wrapped = 5 })).toBe(0)
		expect(howMany("ThiccSkin", "PadCuff", { own = true, wrapped = 5 })).toBe(2)
		expect(howMany("ThiccSkin", "PadCuff", { own = true })).toBe(0)
		expect(howMany("ThiccSkin", "PadCuff", { wrapped = 5 })).toBe(0) -- others see the padding on the chest
		for frame = 0, 30 do -- also while a hit dents the cuff
			local cuff = one("ThiccSkin", "PadCuff", { own = true, wrapped = 5, did = frame / 60 })
			local low, top = cuff.ay * HALF - cuff.sy * 0.085, wrap.ay * HALF + wrap.sy * 0.305
			expect(top - low).toBeGreaterThan(0) -- no bare arm between them
			expect(cuff.ay * HALF + cuff.sy * 0.085).toBeLessThan(0.34) -- clear of the hand
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ own = true, padded = 5 })) do
				if piece.name == "WrapDome" and frame == 0 then
					expect(piece.ay * HALF + piece.sy * 0.0975).toBeLessThan(low + 0.005) -- the bubbles stay off the pink
				end
			end
		end
	end)

	it("your arm is never bare as the second armor lands on it, and nothing jumps", function()
		local function wrap(padded: number, calm: boolean?): number
			local sleeve = one("BubbleWrapArmor", "WrapSleeve", { own = true, padded = padded, calm = calm })
			return sleeve.sy / sleeve.sx
		end
		-- The padding lands on the wrap: a cuff from the start, and the wrap makes room for it
		expect(howMany("ThiccSkin", "PadCuff", { own = true, wrapped = 5, t = 0 })).toBe(2)
		expect(wrap(0)).toBeCloseTo(1)
		for frame = 1, 20 do
			expect(wrap((frame - 1) / 60) - wrap(frame / 60)).toBeLessThan(0.07)
		end
		expect(wrap(0.1)).toBeCloseTo(0.74)
		expect(wrap(0, true)).toBeCloseTo(0.74) -- Reduce Motion: at once
		-- The wrap lands on the padding, which stays whole until the wrap is thicker than the arm
		expect(howMany("ThiccSkin", "PadSleeve", { own = true, wrapped = 0.08 })).toBe(2)
		expect(howMany("ThiccSkin", "PadSleeve", { own = true, wrapped = 0.1 })).toBe(0)
		expect(howMany("ThiccSkin", "PadCuff", { own = true, wrapped = 0, calm = true })).toBe(2)
		expect(one("BubbleWrapArmor", "WrapSleeve", { own = true, padded = 5, t = 0.09 }).sx).toBeGreaterThan(1)
	end)

	it("a popped bubble swells, turns into a flat scrap that is too wide at first, and lies on its armor", function()
		local HALF_DEEP, SURFACE = 0.48, 0.56 -- the chest the vest was made for, and the vest's face
		local swollen = { left = 5, by = 1, did = 0.033 }
		expect(one("BubbleWrapArmor", "WrapStud", swollen).sx / 1.5).toBeCloseTo(1.18)
		for _, own in { true, false } do
			local size = if own then 1 else 1.5
			for _, step in { { 0.05, 1.35 }, { 0.09, 0.9 }, { 0.15, 1 } } do
				local scrap = one("BubbleWrapArmor", "WrapSpent", { own = own, left = 5, by = 1, did = step[1] })
				expect(scrap.sx).toBeCloseTo(size) -- its height
				expect(scrap.sz).toBeCloseTo(size * step[2])
				expect(scrap.sy / scrap.sz).toBeCloseTo(if own then 1 else 1.75 / 1.5)
			end
		end
		for _, padded in { false :: any, 5 } do
			local vest = one("BubbleWrapArmor", "BubbleVest", { padded = padded })
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ left = 0, padded = padded })) do
				if piece.name == "WrapSpent" then
					local over = math.abs(piece.az) * HALF_DEEP - 0.006 - SURFACE * vest.sz -- its lower edge
					expect(over).toBeGreaterThan(0) -- in the vest nobody sees it
					expect(over).toBeLessThan(0.02)
				end
			end
		end
	end)

	it("shows all six bubbles full for a moment before the hand goes back to the gun", function()
		for frame = 0, 6 do
			local t = ViewmodelCard.ONTO.leaves - ViewmodelCard.ONTO.grows - frame / 60
			local size = one("BubbleWrapArmor", "WrapSleeve", { own = true, t = t }).sx
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ own = true, t = t })) do
				if piece.name == "WrapDome" then
					expect(math.abs(piece.sx / size - 1)).toBeLessThan(0.03)
				end
			end
		end
	end)

	it("turns your bubbles outwards, further on the arm under the gun, which would hide one", function()
		local function turned(arm: string, t: number, calm: boolean?): number
			local sum = 0
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ own = true, t = t, calm = calm })) do
				sum += if piece.name == "WrapDome" and piece.at == arm then (piece.yaw - 90) / 6 else 0
			end
			return sum
		end
		local shown = ViewmodelCard.ONTO.leaves - ViewmodelCard.ONTO.grows -- while the arm is up
		local back = ViewmodelCard.ONTO.back - ViewmodelCard.ONTO.grows -- on the gun again
		expect(turned("LeftForearm", shown)).toBeCloseTo(-8)
		expect(turned("LeftForearm", back)).toBeCloseTo(-18)
		expect(turned("LeftForearm", 0, true)).toBeCloseTo(-18) -- Reduce Motion: never turns
		expect(turned("RightForearm", shown)).toBeCloseTo(8)
		expect(turned("RightForearm", back)).toBeCloseTo(8)
		for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ own = true, left = 3 })) do
			if piece.name ~= "WrapSleeve" then -- each lies where it faces
				expect(math.deg(math.atan2(piece.ax, piece.az))).toBeCloseTo(piece.yaw - 90)
			end
		end
		-- Thicc Skin played later brings the arm up again
		local again = one("BubbleWrapArmor", "WrapDome", { own = true, padded = shown })
		expect(again.yaw).toBeCloseTo(90 - 25 - 8)
	end)

	it(
		"your sleeves never swell far, as they land or on a hit: on a small phone the ammo is 11 px beside them",
		function()
			local sleeves: { [string]: string } = { BubbleWrapArmor = "WrapSleeve", ThiccSkin = "PadSleeve" }
			for cardId, name in sleeves do
				local rest = one(cardId, name, { own = true }).sx
				for frame = 0, 30 do
					expect(one(cardId, name, { own = true, t = frame / 60 }).sx / rest).toBeLessThanOrEqual(1.08)
					expect(one(cardId, name, { own = true, did = frame / 60 }).sx / rest).toBeLessThanOrEqual(1.08)
				end
			end
		end
	)

	it("Bubble Wrap Armor: the bubbles sit close together and never into each other, also with the cuff", function()
		local WIDE, TALL, ARM = 0.29, 0.195, Vector3.new(0.3, 0.31, 0.3) -- the model's, and the arm's it was made for
		for _, padded in { false :: any, 5 } do
			local domes: { any } = {}
			for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ own = true, padded = padded })) do
				if piece.name == "WrapDome" and piece.at == "LeftForearm" then
					table.insert(domes, piece)
				end
			end
			local left, right, below = domes[1], domes[2], domes[3]
			local apart = Vector3.new(right.ax - left.ax, 0, right.az - left.az).Magnitude
			local across = apart * ARM.X - left.sz * WIDE * math.cos(math.rad((right.yaw - left.yaw) / 2))
			expect(across).toBeGreaterThan(0)
			expect(across).toBeLessThan(0.06)
			local down = (left.ay - below.ay) * ARM.Y - left.sy * TALL
			expect(down).toBeGreaterThanOrEqual(0)
			expect(down).toBeLessThan(0.02)
		end
		-- On the vest: three beside each other, a third of the chest's width apart
		local dome = one("BubbleWrapArmor", "WrapStud")
		expect(dome.sz * WIDE).toBeLessThan(0.66 * 0.68)
	end)

	it("each of the two costs at most 1,900 triangles, on your own arms and on another player", function()
		local cost = {
			WrapSleeve = 408,
			WrapDome = 88,
			WrapSpent = 30,
			WrapStud = 50,
			WrapSleeveFull = 300,
			BubbleVest = 688,
			PadSleeve = 724,
			PadCuff = 322,
			PuffArm = 480,
			PuffChest = 872,
		}
		for cardId in CardWearLook.ON_BODY do
			for _, own in { true, false } do
				local total = 0
				for _, piece in CardWearLook.pieces(cardId, state({ own = own })) do
					total += (cost :: any)[piece.name]
				end
				expect(total).toBeLessThanOrEqual(1900)
			end
		end
	end)

	it("Bubble Wrap Armor: counts its bubbles from the shield the server sends, and fills up again", function()
		local look: any = { from = 0, did = -math.huge, run = 0, own = true }
		expect(CardWearLook.shield(look, 0, 1)).toBe(false) -- played between rounds: no shield yet, so nothing has popped
		expect(look.left).toBe(6)
		CardWearLook.shield(look, 30, 2)
		expect(look.left).toBe(6)
		expect(look.did).toBe(-math.huge)
		expect(CardWearLook.shield(look, 15, 3)).toBe(true) -- which is when you hear one pop
		expect(look.left).toBe(3)
		expect(look.by).toBe(3)
		expect(look.did).toBe(3)
		CardWearLook.shield(look, 1, 4)
		expect(look.left).toBe(1) -- a scratch of shield is still a bubble
		expect(CardWearLook.shield(look, 1, 5)).toBe(false)
		expect(look.did).toBe(4)
		CardWearLook.shield(look, 0, 6)
		expect(look.left).toBe(0)
		expect(CardWearLook.shield(look, 30, 7)).toBe(false) -- the next round
		expect(look.left).toBe(6)
		expect(look.did).toBe(6)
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

	it(
		"Butter Fingers: both hands stuck in butter, one after the first slow reload, and that one to the end",
		function()
			for _, own in { true, false } do
				expect(howMany("ButterFingers", "Butter", { own = own })).toBe(2)
				expect(howMany("ButterFingers", "Butter", { own = own, left = 2 })).toBe(2)
				for left = 0, 1 do -- 0: the last slow reload still runs
					expect(howMany("ButterFingers", "Butter", { own = own, left = left })).toBe(1)
					expect(one("ButterFingers", "Butter", { own = own, left = left }).at).toBe("LeftHand") -- the sniper hides your right hand
				end
			end
			expect(one("ButterFingers", "Dab", { own = true })).toBeNil() -- nothing falls through your own view
			local high, low = one("ButterFingers", "Dab", { clock = 0 }), one("ButterFingers", "Dab", { clock = 0.3 })
			expect(low.y).toBeLessThan(high.y)
			expect(low.sx).toBeLessThan(high.sx)
			-- the cut end is the model's front, a hand's fingers are at its bottom: bare butter where others look,
			-- and at the wrist, which faces you, on your own hands
			expect(one("ButterFingers", "Butter").pitch).toBe(-90)
			expect(one("ButterFingers", "Butter", { own = true }).pitch).toBe(90)
		end
	)

	it("Butter Fingers slaps on: squashed flat first, one hand just after the other, and it drips only then", function()
		for _, own in { true, false } do
			local function hands(t: number, calm: boolean?): { any }
				local found = {}
				for _, piece in CardWearLook.pieces("ButterFingers", state({ own = own, t = t, calm = calm })) do
					if piece.name == "Butter" then
						table.insert(found, piece)
					end
				end
				return found
			end
			local slap, rest = hands(0.05), hands(1)
			expect(slap[1].sx).toBeGreaterThan(rest[1].sx * 1.05)
			expect(slap[1].sz).toBeLessThan(rest[1].sz * 0.85)
			expect(slap[1].sx).toBeLessThan(rest[1].sx * 1.15) -- never much bigger than the hand it stays on
			expect(slap[2].sz).toBeLessThan(slap[1].sz - 0.01)
			expect(math.abs(slap[1].pitch - rest[1].pitch)).toBeGreaterThan(5)
			expect(hands(0, true)).toEqual(rest)
		end
		expect(one("ButterFingers", "Dab", { t = 0.05 })).toBeNil()
		expect(howMany("ButterFingers", "Dab", { t = 0.15 })).toBe(4)
	end)

	it("Sauce Trail lands wide and flat, then its long run goes before the short one", function()
		local function piece(id: string, t: number): any
			for _, found in CardWearLook.pieces("SauceTrail", state({ t = t })) do
				if found.id == id then
					return found
				end
			end
			return nil
		end
		local lands, rest = piece("splat1", 0.033), piece("splat1", 1)
		expect(lands.sx / rest.sx).toBeGreaterThan(1.12)
		expect(lands.sz / rest.sz).toBeLessThan(0.85)
		expect(piece("run11", 0.1).sy / piece("run11", 1).sy).toBeGreaterThan(
			piece("run12", 0.1).sy / piece("run12", 1).sy
		)
		expect(piece("run12", 0.27).sy).toBeCloseTo(piece("run12", 1).sy, 5)
		expect(piece("run11", 0.27).sy).toBeLessThan(piece("run11", 1).sy)
	end)

	it("Sauce Trail runs down their front and back, longer and longer, then hangs still", function()
		for _, phone in { true, false } do
			local function runs(t: number, calm: boolean?): { any }
				local found = {}
				for _, piece in CardWearLook.pieces("SauceTrail", state({ t = t, phone = phone, calm = calm })) do
					if string.sub(piece.id, 1, 3) == "run" then
						table.insert(found, piece)
					end
				end
				return found
			end
			local early, late = runs(0.1), runs(1)
			local sides = 0
			for i, run in late do
				expect(run.sy).toBeGreaterThan(early[i].sy)
				expect(run.sy / run.sx).toBeGreaterThan(1.2)
				expect(run.y).toBeLessThan(0)
				sides += math.sign(run.az)
			end
			expect(sides).toBe(0) -- you follow their back
			expect(#late).toBe(if phone then 2 else 4)
			expect(runs(0, true)[1].sy).toBeCloseTo(late[1].sy, 5)
		end
	end)

	it("Sauce Trail: splats on the chest and the back, on top of any armor there, and on your own forearms", function()
		local function deep(more: { [string]: any }?): number
			local front, back = 0, 0
			for _, piece in CardWearLook.pieces("SauceTrail", state(more)) do
				-- never on a shoulder, where it cuts through a hood; "Torso" is their own chest and back, cape and all
				expect(piece.at).toBe(if more then "Chest" else "Torso")
				if piece.name == "Splat" then
					front, back = math.min(front, piece.az), math.max(back, piece.az)
				end
			end
			expect(front).toBeCloseTo(-back)
			return back
		end
		expect(deep()).toBeGreaterThan(1)
		expect(deep({ wrapped = 9 })).toBeGreaterThan(1.185) -- the vest's bubbles
		expect(deep({ padded = 9 })).toBeGreaterThan(deep())
		expect(deep({ wrapped = 9, padded = 9 })).toBeGreaterThan(1.185 * 1.65)
		local arms: { [string]: number } = {}
		for _, piece in CardWearLook.pieces("SauceTrail", state({ own = true })) do
			arms[piece.at] = (arms[piece.at] or 0) + 1
			expect(piece.az).toBeGreaterThan(1) -- the side that faces you
			expect(piece.fit).toBe(true)
		end
		expect(arms).toEqual({ LeftForearm = 1, RightForearm = 1 })
	end)

	it("the Curses' looks: within the budget, still with Reduce Motion, and no room taken on your gun", function()
		local cost: { [string]: number } = { Butter = 448, Dab = 120, Splat = 432 } -- CardPieces.glb
		for cardId in CardWearLook.CURSES do
			for _, own in { true, false } do
				local total, thin = 0, 0
				for _, piece in CardWearLook.pieces(cardId, state({ own = own })) do
					total += cost[piece.name]
				end
				for _, piece in CardWearLook.pieces(cardId, state({ own = own, phone = true })) do
					thin += cost[piece.name]
				end
				expect(total).toBeLessThanOrEqual(1900)
				expect(thin).toBeLessThanOrEqual(math.min(total, 1200))
				local first = CardWearLook.pieces(cardId, state({ own = own, calm = true, clock = 1, t = 0 }))
				expect(CardWearLook.pieces(cardId, state({ own = own, calm = true, clock = 1.4, t = 9 }))).toEqual(
					first
				)
			end
		end
		local held: any = {
			MoonShoes = { from = 1, did = 0, run = 0, own = true },
			Zoomies = { from = 2, did = 0, run = 0, own = true },
			ButterFingers = { from = 3, did = 0, run = 0, own = true },
			SauceTrail = { from = 4, did = 0, run = 0, own = true },
		}
		for cardId in held do
			expect(CardWearLook.shows(held, cardId, 5)).toBe(true)
		end
	end)
end)
