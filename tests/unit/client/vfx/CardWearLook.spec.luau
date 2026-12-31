--!strict
-- What eleven cards leave on the gun and the body (#138), from the approved sheets and clips.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)
local CardWearLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardWearLook)
local ViewmodelArms = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelArms)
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

	it("shows one card at a time: the last that landed, whatever it leaves", function()
		local held: any = {
			VampireFangs = { from = 1 },
			BubbleWrapArmor = { from = 2 },
			BananaDrop = { from = 3 }, -- leaves nothing, and still takes the last one's look off
			SauceTrail = { from = 4 },
		}
		expect(CardWearLook.newest(held, 0.9)).toBeNil() -- none has landed yet
		expect(CardWearLook.newest(held, 1.9)).toBe("VampireFangs")
		expect(CardWearLook.newest(held, 2)).toBe("BubbleWrapArmor")
		expect(CardWearLook.newest(held, 3)).toBe("BananaDrop")
		expect(CardWearLook.pieces("BananaDrop", state())).toEqual({})
		expect(CardWearLook.newest(held, 4)).toBe("SauceTrail")
		held.SauceTrail = nil -- a Curse is over
		expect(CardWearLook.newest(held, 5)).toBe("BananaDrop")
		held.VampireFangs.again = 6 -- another copy
		expect(CardWearLook.newest(held, 5.9)).toBe("BananaDrop")
		expect(CardWearLook.newest(held, 6)).toBe("VampireFangs")
		-- Cards a new player hears of all at once: still one
		expect(CardWearLook.newest({ Zoomies = { from = 1 }, MoonShoes = { from = 1 } } :: any, 1)).toBe("Zoomies")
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

	it("the two paddings are on both forearms in your own view, and no card for your body is on the gun", function()
		for cardId in CardWearLook.ON_BODY do
			expect(ViewmodelCard.ON_BODY[cardId]).toBe(true) -- and so is the way it is played
			for _, piece in CardWearLook.pieces(cardId, state({ own = true })) do
				expect(piece.at).never.toBe("gun")
			end
		end
		for _, cardId in { "BubbleWrapArmor", "ThiccSkin" } do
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
		local vest = one("BubbleWrapArmor", "BubbleVest")
		for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ left = 0 })) do
			if piece.name == "WrapSpent" then
				local over = math.abs(piece.az) * HALF_DEEP - 0.006 - SURFACE * vest.sz -- its lower edge
				expect(over).toBeGreaterThan(0) -- in the vest nobody sees it
				expect(over).toBeLessThan(0.02)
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

	it("Bubble Wrap Armor: the bubbles sit close together and never into each other", function()
		local WIDE, TALL, ARM = 0.29, 0.195, Vector3.new(0.3, 0.31, 0.3) -- the model's, and the arm's it was made for
		local domes: { any } = {}
		for _, piece in CardWearLook.pieces("BubbleWrapArmor", state({ own = true })) do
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
		-- On the vest: three beside each other, a third of the chest's width apart
		local dome = one("BubbleWrapArmor", "WrapStud")
		expect(dome.sz * WIDE).toBeLessThan(0.66 * 0.68)
	end)

	it("each card for the body costs at most 1,900 triangles at any moment, for you and on another player", function()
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
			PaperPlate = 192,
			PlateTaped = 400,
			PlateTape = 116,
			PlateScrap = 40,
			FoamGun = 848,
			FoamThumb = 160,
			FoamMitt = 544,
			FoamCuff = 128,
			FoamBang = 72,
			SpringTub = 392,
			SpringWater = 168,
			SpringTowel = 724,
			SpringHeart = 280,
			SpringSteam = 110,
			SpringDrop = 24,
			SpringWave = 192,
			Pop = 32,
		}
		local moments: { any } = {
			{ did = 99 },
			{ did = 0.045, left = 3, by = 1, bath = 1 },
			{ did = 0.045, left = 0, by = 4, bath = 1 },
			{ did = 0.3, left = 0, by = 2, bath = 0.5 },
		}
		for cardId in CardWearLook.ON_BODY do
			for _, own in { true, false } do
				for _, moment in moments do
					moment.own = own
					local total = 0
					for _, piece in CardWearLook.pieces(cardId, state(moment)) do
						total += (cost :: any)[piece.name]
					end
					expect(total).toBeLessThanOrEqual(1900)
				end
			end
		end
	end)

	it("Paper Plate Armor: four plates are the 40 extra health, and one goes for every ten lost", function()
		local look: any = { from = 0, did = -math.huge, run = 0, own = true }
		local function plates(health: number, now: number): { left: number, lost: boolean }
			local lost = CardWearLook.plates(look, health, now)
			return { left = look.left, lost = lost }
		end
		expect(plates(140, 1)).toEqual({ left = 4, lost = false })
		expect(look.did).toBe(-math.huge)
		expect(plates(131, 2)).toEqual({ left = 4, lost = false })
		expect(plates(130, 3)).toEqual({ left = 3, lost = true })
		expect(look.did).toBe(3)
		expect(plates(101, 4)).toEqual({ left = 1, lost = true })
		expect(look.by).toBe(2)
		expect(plates(60, 5)).toEqual({ left = 0, lost = true }) -- under your own 100 none is left
		expect(plates(125, 6)).toEqual({ left = 3, lost = false }) -- healed: they come back
		expect(look.by).toBe(-3)
		expect(look.did).toBe(6)
		-- Put on while you are hurt (70 and the card's 40) it is whole too: the plates are the next 40 you would lose
		look = { from = 0, did = -math.huge, run = 0, own = true }
		expect(plates(110, 7)).toEqual({ left = 4, lost = false })
		expect(plates(90, 8)).toEqual({ left = 2, lost = true })
		plates(140, 9) -- healed over that: again the top 40
		expect(plates(130, 10)).toEqual({ left = 3, lost = true })
	end)

	it(
		"Paper Plate Armor: a lost plate flies off spinning, its tape stays on your arm, and the others rattle",
		function()
			local function named(name: string, more: any): { any }
				local found = {}
				for _, piece in CardWearLook.pieces("PaperPlateArmor", state(more)) do
					if piece.name == name then
						table.insert(found, piece)
					end
				end
				return found
			end
			expect(#named("PlateTaped", { own = true })).toBe(4)
			expect(#named("PlateTaped", { own = true, left = 3, by = 1 })).toBe(3)
			expect(#named("PlateTape", { own = true, left = 3, by = 1 })).toBe(1)
			expect(#named("PlateTaped", { own = true, left = 0, by = 4 })).toBe(0)
			local rest = named("PlateTaped", { own = true })
			local early = named("PlateTaped", { own = true, left = 3, by = 1, did = 0.03 })
			local late = named("PlateTaped", { own = true, left = 3, by = 1, did = 0.3 })
			expect(#early).toBe(4) -- the one that goes is still in the air
			expect(math.abs(early[1].roll - rest[1].roll)).toBeGreaterThan(3)
			expect(late[1].roll).toBeCloseTo(rest[1].roll)
			local gone, going = late[4], early[4]
			expect(math.abs(gone.roll - going.roll)).toBeGreaterThan(180)
			-- It flies on your screen, whatever the arm does: the left arm's out to the left, big until it is nearly gone
			expect(gone.level).toBe(true)
			expect(gone.x).toBeLessThan(-0.3)
			expect(gone.sx).toBeLessThan(going.sx)
			local seen = named("PlateTaped", { own = true, left = 3, by = 1, did = 0.24 })[4]
			expect(seen.sx).toBeGreaterThanOrEqual(0.8 * rest[4].sx)
			-- On the guns held out by the barrel the left arm is by the crosshair: there the plate goes down, not up
			local up: { [string]: number } = {}
			for _, gun in { "StarterPistol", "ChickenBlaster" } do
				up[gun] = named("PlateTaped", { own = true, left = 3, by = 1, did = 0.15, gun = gun })[4].y
			end
			expect(up.StarterPistol).toBeGreaterThan(0.1)
			expect(up.ChickenBlaster).toBeLessThan(0)
			-- A white flash as it tears, a few frames long
			expect(#named("Pop", { own = true, left = 3, by = 1, did = 0.03 })).toBe(2) -- white on ink
			expect(#named("Pop", { own = true, left = 3, by = 1, did = 0.06 })).toBe(0)
			expect(#named("Pop", { own = true, left = 4, by = -1, did = 0.03 })).toBe(0)
			expect(#named("Pop", { own = true, left = 3, by = 1, did = 0.03, calm = true })).toBe(0)
			expect(#named("PlateScrap", { own = true, left = 3, by = 1, did = 0.1 })).toBeGreaterThan(0)
			expect(#named("PlateScrap", { own = true, left = 3, by = 1, did = 0.5 })).toBe(0)
			expect(#named("PlateScrap", { own = true, left = 4, by = -1, did = 0.1 })).toBe(0) -- healed, nothing breaks
			expect(#named("PlateTaped", { own = true, left = 3, by = 1, did = 0.03, calm = true })).toBe(3)
		end
	)

	it("Paper Plate Armor: others see plates front and back, fewer with every ten health", function()
		local before = math.huge
		for left = 4, 0, -1 do
			local count, front, back = 0, 0, 0
			for _, piece in CardWearLook.pieces("PaperPlateArmor", state({ left = left, by = 1 })) do
				if piece.name == "PaperPlate" then
					count += 1
					front += if piece.at == "Torso" and piece.az < 0 then 1 else 0
					back += if piece.at == "Torso" and piece.az > 0 then 1 else 0
				end
			end
			expect(count).toBeLessThan(before)
			before = count
			if left > 0 then
				expect(front).toBeGreaterThan(0)
				expect(back).toBe(1)
			end
		end
		expect(before).toBe(0)
	end)

	it("Paper Plate Armor: on others the big plates on the arms go first, the chest and back last", function()
		local function spots(left: number, more: any?): { [string]: any }
			local found = {}
			local moment = more or {}
			moment.left = left
			for _, piece in CardWearLook.pieces("PaperPlateArmor", state(moment)) do
				if piece.name == "PaperPlate" then
					found[piece.at] = piece
				end
			end
			return found
		end
		expect(spots(4).LeftForearm).never.toBeNil()
		expect(spots(3).LeftForearm).toBeNil()
		expect(spots(3).LeftShoulder).never.toBeNil()
		expect(spots(2).LeftShoulder).toBeNil()
		expect(spots(2).Torso).never.toBeNil()
		expect(spots(1).Torso).never.toBeNil()
		-- Seen from across the map: what flies off is bigger than it was
		local rest = spots(4).LeftForearm
		expect(spots(3, { by = 1, did = 0.12 }).LeftForearm.sx).toBeGreaterThan(1.3 * rest.sx)
		-- Off the shoulders they go up and out, not through the neck
		local shoulder, off = spots(4).LeftShoulder, spots(2, { by = 1, did = 0.15 }).LeftShoulder
		expect(off.x).toBeLessThan(shoulder.x - 0.3)
		expect(off.z).toBeLessThan(shoulder.z)
		-- The flash is one solid star in another: the white one is narrower, so it must be thicker to be seen
		local stars = {}
		for _, piece in CardWearLook.pieces("PaperPlateArmor", state({ left = 3, by = 1, did = 0.03 })) do
			if piece.name == "Pop" then
				stars[piece.color] = piece
			end
		end
		expect(stars.FFFFFF.sx).toBeLessThan(stars["1A1A2E"].sx)
		expect(stars.FFFFFF.sz).toBeGreaterThan(1.5 * stars["1A1A2E"].sz)
	end)

	it("Finger Guns: both hands are foam, and every shot snaps the thumb down and kicks the finger up", function()
		for _, own in { true, false } do
			local function part(name: string, did: number, calm: boolean?): any
				return one("FingerGuns", name, { own = own, did = did, calm = calm })
			end
			local function up(piece: any): Vector3 -- where its thumb side points, in the hand
				local turn = CFrame.fromEulerAnglesYXZ(math.rad(piece.pitch), math.rad(piece.yaw), math.rad(piece.roll))
				return turn.UpVector
			end
			local function apart(name: string, did: number, calm: boolean?): number
				return math.deg(math.acos(math.clamp(up(part(name, did, calm)):Dot(up(part(name, 99))), -1, 1)))
			end
			expect(part("FoamGun", 99).at).toBe("LeftHand")
			expect(part("FoamThumb", 99).at).toBe("LeftHand")
			expect(part("FoamMitt", 99).at).toBe("RightHand")
			expect(howMany("FingerGuns", "FoamCuff", { own = own })).toBe(2)
			local function gap(did: number): number -- between the thumb and the finger's hand
				return math.deg(math.acos(math.clamp(up(part("FoamThumb", did)):Dot(up(part("FoamGun", did))), -1, 1)))
			end
			for _, did in { 0, 0.035, 0.08 } do -- down at once and long enough to be seen at 30 frames a second
				expect(gap(did) - gap(99)).toBeGreaterThan(60)
			end
			expect(part("FoamGun", 99).sx).toBeLessThanOrEqual(if own then 0.85 else 1.15) -- your gun stays in sight
			-- Seen from behind, a thumb that lies along the finger still points up your screen: yours gets shorter as well
			local function long(did: number): number
				return part("FoamThumb", did).sy / part("FoamThumb", did).sx
			end
			expect(long(0.035)).toBeCloseTo(if own then 0.6 else 1, 2)
			expect(long(0.08)).toBeCloseTo(if own then 0.6 else 1, 2)
			expect(long(0.15)).toBeCloseTo(1, 2)
			expect(apart("FoamGun", 0.035)).toBeGreaterThan(8)
			expect(apart("FoamThumb", 0.15)).toBeLessThan(2) -- ready again
			local landing = one("FingerGuns", "FoamThumb", { own = own, t = 0.1, did = 99 })
			expect(landing.pitch).toBeCloseTo(part("FoamThumb", 99).pitch, 1) -- and up while the hand slips on
			expect(apart("FoamGun", 0.035, true)).toBeLessThan(0.5)
			-- thumb and hand turn about the same joint
			for _, key in { "ax", "ay", "az", "sx" } do
				expect(part("FoamThumb", 0.03)[key]).toBe(part("FoamGun", 0.03)[key])
			end
			expect(part("FoamBang", 0.03)).never.toBeNil()
			expect(part("FoamBang", 0.12)).toBeNil()
			expect(part("FoamBang", 0.03, true)).toBeNil()
		end
	end)

	it("Finger Guns: the thumb keeps up with the shots, however many fire rate cards you hold", function()
		-- s between two shots of the Chicken Blaster: this card alone, with one and with three Spam Clickers, three of each
		for _, beat in { 0.192, 0.154, 0.109, 0.073 } do
			local function part(name: string, did: number): any
				return one("FingerGuns", name, { own = true, did = did, beat = beat })
			end
			local function up(name: string, did: number): Vector3 -- where its thumb side points, in the hand
				local piece = part(name, did)
				local turn = CFrame.fromEulerAnglesYXZ(math.rad(piece.pitch), math.rad(piece.yaw), math.rad(piece.roll))
				return turn.UpVector
			end
			local function down(did: number): number -- degrees between the thumb and the finger's hand
				return math.deg(math.acos(math.clamp(up("FoamThumb", did):Dot(up("FoamGun", did)), -1, 1)))
			end
			expect(down(0.3 * beat) - down(99)).toBeGreaterThan(40)
			expect(down(0.7 * beat) - down(99)).toBeLessThan(2) -- up for a third of the time, or 30 fps never show it
			expect(part("FoamThumb", 0.7 * beat).sy).toBeCloseTo(part("FoamThumb", 99).sy, 2)
			expect(part("FoamBang", 0.3 * beat)).never.toBeNil()
			expect(part("FoamBang", 0.7 * beat)).toBeNil()
		end
	end)

	it("Finger Guns: on every gun your foam finger points ahead, whatever the hand on it does", function()
		for gun in CardWearLook.GUNS do
			local pose = ViewmodelArms.POSES[gun]
			local hand = pose.Left.grip * CFrame.Angles(math.rad(90), 0, 0) -- ViewmodelArms.grip
			local piece = one("FingerGuns", "FoamGun", { own = true, gun = gun })
			local turn = CFrame.fromEulerAnglesYXZ(math.rad(piece.pitch), math.rad(piece.yaw), math.rad(piece.roll))
			local finger = (hand * turn).LookVector
			expect(finger.Z).toBeLessThan(-0.93) -- the barrel's way
			expect((hand * turn).UpVector.Y).toBeGreaterThan(0.9) -- thumb up
		end
	end)

	it("Hot Spring: the tub comes up as you stand still, fills with the wait, and is gone once you run", function()
		local look: any = { from = 0, did = -math.huge, run = 0, own = true }
		local spot, clock = Vector3.new(5, 0, 5), 0
		local function stand(seconds: number, health: number): number
			for _ = 1, math.round(seconds * 60) do
				clock += 1 / 60
				CardWearLook.soak(look, spot, health, clock, 1 / 60)
			end
			return look.bath
		end
		stand(0.1, 50)
		expect(look.bath).toBe(0)
		expect(stand(0.4, 50)).toBeGreaterThan(0.3)
		expect(look.bath).toBeLessThan(0.6)
		expect(stand(0.55, 50)).toBeCloseTo(1) -- the card's own second
		for _ = 1, 12 do -- 0.2 s at a run
			clock += 1 / 60
			spot += Vector3.xAxis * 16 / 60
			CardWearLook.soak(look, spot, 50, clock, 1 / 60)
		end
		expect(look.bath).toBe(0)
		expect(stand(1.1, 50)).toBeCloseTo(1)
		expect(stand(1.5, 0)).toBe(0) -- knocked out: that body lies still until the next round
		for _, own in { true, false } do
			local function tub(bath: number): any
				return one("HotSpring", "SpringTub", { own = own, bath = bath })
			end
			local function water(bath: number): any
				return one("HotSpring", "SpringWater", { own = own, bath = bath })
			end
			expect(tub(0)).toBeNil()
			expect(water(0)).toBeNil()
			expect(tub(1).at).toBe("body") -- round the feet
			expect(water(1).y).toBeGreaterThan(water(0.4).y + 0.1)
			local function steam(bath: number): any -- on the edge of your own screen it is how far the wait is
				return one("HotSpring", "SpringSteam", { own = own, bath = bath })
			end
			expect(steam(0)).toBeNil()
			expect(steam(1) == nil).toBe(own) -- yours would hang over the health bar
			if not own then
				expect(steam(1).sy).toBeGreaterThan(steam(0.4).sy * 1.5)
			end
			expect(one("HotSpring", "SpringTowel", { own = own }).at).toBe("LeftForearm")
		end
	end)

	it("Hot Spring: in your own view the bath rises along the bottom of the screen with the wait", function()
		local function wave(bath: number, more: { [string]: any }?): any
			local moment: { [string]: any } = more or { own = true }
			moment.bath = bath
			return one("HotSpring", "SpringWave", moment)
		end
		expect(wave(0)).toBeNil()
		expect(wave(1, { own = false })).toBeNil()
		expect(wave(1).at).toBe("screen")
		expect(wave(0.01).y).toBeGreaterThan(0.99) -- it comes up from under the edge
		expect(wave(0.1).y).toBeLessThan(0.976) -- and at once far enough to be water: its ink alone looks like a fault
		expect(wave(0.5).y).toBeGreaterThan(wave(1).y + 0.01)
		expect(wave(1).y).toBeGreaterThan(0.9) -- and never far into the picture
		expect(wave(1).y).toBeLessThan(0.96)
		for _, clock in { 1, 2.3, 4.1 } do -- it sloshes, but its ends stay off the widest screen (21:9)
			local piece = wave(1, { own = true, clock = clock })
			expect(1.2 * piece.sx - math.abs(piece.x - 0.5) * 2.4).toBeGreaterThan(1.2)
		end
		expect(wave(1, { own = true, calm = true, clock = 1 }).x).toBe(0.5)
		expect(wave(1, { own = true, calm = true, clock = 1 }).y).toBeCloseTo(wave(1, { own = true, calm = true }).y)
	end)

	it("Hot Spring: on every gun the capybara on your towel looks at you", function()
		-- Where your eye is from the left forearm (its Y runs to the wrist, its Z is the side you see), as the guns are held
		local eyes: { [string]: Vector3 } = {
			StarterPistol = Vector3.new(0, -0.36, 0.93),
			ChickenBlaster = Vector3.new(0, -0.82, 0.57),
			NoodleSniper = Vector3.new(0, -0.73, 0.68),
		}
		for gun, eye in eyes do
			local piece = one("HotSpring", "SpringTowel", { own = true, gun = gun })
			local turn = CFrame.fromEulerAnglesYXZ(math.rad(piece.pitch), math.rad(piece.yaw), math.rad(piece.roll))
			expect((-turn.LookVector):Dot(eye.Unit)).toBeGreaterThan(0.9)
		end
	end)

	it("Hot Spring: a heart for the healing, at most one a second, and only in a full tub", function()
		local look: any = { from = 0, did = -math.huge, run = 0, own = true }
		local spot = Vector3.zero
		local beats, health, last = 0, 50, look.did
		for frame = 1, 60 * 5 do
			local now = frame / 60
			if now > 1 and frame % 30 == 0 then
				health += 2.5 -- as the server heals
			elseif frame == 20 then
				health += 10 -- a bite, while the tub still fills
			end
			CardWearLook.soak(look, spot, health, now, 1 / 60)
			if look.did ~= last then
				beats += 1
				last = look.did
			end
		end
		expect(beats).toBe(4)
		for _, own in { true, false } do
			local function heart(did: number, calm: boolean?): any
				return one("HotSpring", "SpringHeart", { own = own, bath = 1, did = did, calm = calm })
			end
			expect(heart(99)).toBeNil()
			expect(heart(0.08).sx).toBeGreaterThan(heart(0.5).sx * 1.25)
			expect(heart(0.5)).never.toBeNil()
			expect(heart(0.5, true).sx).toBe(heart(0.08, true).sx)
		end
	end)

	it(
		"Hot Spring: your own heart is never behind your cards, their key, the weapons or the stick, nor on the crosshair",
		function()
			local screens = {
				{ size = Vector2.new(568, 320), touch = true }, -- phones
				{ size = Vector2.new(705, 338), touch = true },
				{ size = Vector2.new(844, 390), touch = true },
				{ size = Vector2.new(1024, 768), touch = true }, -- tablets
				{ size = Vector2.new(1180, 820), touch = true },
				{ size = Vector2.new(1280, 800), touch = true },
				{ size = Vector2.new(1280, 720), touch = false },
				{ size = Vector2.new(1280, 800), touch = false },
				{ size = Vector2.new(1920, 1080), touch = false },
			}
			local bar = Vector2.new(0, 58) -- px of Roblox's top bar: the HUD's guis start below it, the heart's screen above
			local key = Vector2.new(45, 0) -- px right of the raised card where CardBar's use key ends
			for _, screen in screens do
				local size, gui = screen.size, screen.size - bar
				local scale = HudModel.scale(gui)
				local left, right, top, bottom = math.huge, 0, math.huge, 0
				for frame = 0, 60 do
					local more = {
						own = true,
						bath = 1,
						did = frame / 60,
						phone = screen.touch,
						small = CardBarModel.isPhone(gui),
					}
					local heart = one("HotSpring", "SpringHeart", more)
					if heart then
						expect(heart.at).toBe("screen")
						local half = heart.sx * size.Y / 2 -- its size is in screen heights
						left, right = math.min(left, heart.x * size.X - half), math.max(right, heart.x * size.X + half)
						top, bottom = math.min(top, heart.y * size.Y - half), math.max(bottom, heart.y * size.Y + half)
					end
				end
				local function covers(position: Vector2, box: Vector2): boolean -- both in the HUD's gui
					local from, to = position + bar, position + bar + box
					return left < to.X and right > from.X and top < to.Y and bottom > from.Y
				end
				expect(top / size.Y).toBeGreaterThan(0.55)
				expect(left / size.X).toBeGreaterThan(0.2) -- right of the stick
				if screen.touch then
					local low = gui.Y - HudModel.Sizes.Margin * scale
					local ammo =
						Vector2.new(WeaponBarModel.reloadLeft(gui.X, scale), low - WeaponBarModel.TOUCH_HEIGHT * scale)
					local slots = Vector2.new(WeaponBarModel.TOUCH_LEFT * gui.X, low - WeaponBarModel.RELOAD_UP * scale)
					expect(covers(ammo, WeaponBarModel.RELOAD * scale)).toBe(false)
					expect(covers(slots, gui - slots)).toBe(false)
				end
				for count = 1, CardBarModel.MAX_SHOWN + 1 do -- your character card comes on top
					for _, shape in { "Folded", "Open" } :: { any } do
						local card, places, lifted = CardBarModel.layout(count, count, gui, screen.touch, shape)
						local margin = Vector2.new(CardBarModel.MARGIN, 0)
						expect(
							covers(lifted.position + margin, lifted.size + (if screen.touch then Vector2.zero else key))
						).toBe(false)
						for _, place in places do
							expect(covers(place.position + margin, card)).toBe(false)
						end
					end
				end
			end
		end
	)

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
					local more: { [string]: any } =
						{ own = own, t = frame / 60, did = frame / 60, run = frame / 60, clock = frame / 7 }
					more.bath, more.left, more.by = frame / 60, frame % 5, 2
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

	it("Sauce Trail: splats on the chest and the back, and on your own forearms", function()
		local front, back = 0, 0
		for _, piece in CardWearLook.pieces("SauceTrail", state()) do
			-- never on a shoulder, where it cuts through a hood; "Torso" is their own chest and back, cape and all
			expect(piece.at).toBe("Torso")
			if piece.name == "Splat" then
				front, back = math.min(front, piece.az), math.max(back, piece.az)
			end
		end
		expect(front).toBeCloseTo(-back)
		expect(back).toBeGreaterThan(1)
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
	end)
end)
