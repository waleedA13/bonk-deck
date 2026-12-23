--!strict
-- Card play and active effects' rules (#138): who holds which card, which effects a hit or a
-- jump sets off.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardFxModel)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardFxModel.onPlayed", function()
	it("records the card for that player and says to play the burst", function()
		local s = CardFxModel.new()
		expect(CardFxModel.onPlayed(s, { playerId = 7, cardId = "Zoomies" })).toBe(true)
		expect(CardFxModel.holds(s, 7, "Zoomies")).toBe(true)
		expect(CardFxModel.holds(s, 8, "Zoomies")).toBe(false)
	end)

	it("ignores a bad payload or an unknown card", function()
		local s = CardFxModel.new()
		for _, bad in { nil :: any, 5, {}, { playerId = "x", cardId = "Zoomies" }, { playerId = 7, cardId = "Nope" } } do
			expect(CardFxModel.onPlayed(s, bad)).toBe(false)
		end
		expect(CardFxModel.holds(s, 7, "Nope")).toBe(false)
	end)

	it("plays a Curse's burst but does not make the picker its holder", function()
		local s = CardFxModel.new()
		expect(CardFxModel.onPlayed(s, { playerId = 7, cardId = "SauceTrail" })).toBe(true)
		expect(CardFxModel.holds(s, 7, "SauceTrail")).toBe(false)
	end)
end)

describe("CardFxModel.clear and remove", function()
	it("forgets everyone at match end and one player on leave", function()
		local s = CardFxModel.new()
		CardFxModel.onPlayed(s, { playerId = 7, cardId = "Zoomies" })
		CardFxModel.onPlayed(s, { playerId = 8, cardId = "MoonShoes" })
		CardFxModel.remove(s, 7)
		expect(CardFxModel.holds(s, 7, "Zoomies")).toBe(false)
		expect(CardFxModel.holds(s, 8, "MoonShoes")).toBe(true)
		CardFxModel.clear(s)
		expect(CardFxModel.holds(s, 8, "MoonShoes")).toBe(false)
	end)
end)

-- A client that saw a draft open live at t = 0; it closes into the round at t = 10.
local function openDraft(): CardFxModel.Waiting
	local w = CardFxModel.newWaiting("Round")
	CardFxModel.phase(w, "Draft", 0)
	return w
end

describe("CardFxModel.due", function()
	it("holds a pick for the body that spawns after the draft closes, then gives it once", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		expect(CardFxModel.due(w, 7, 1, 2)).toEqual({}) -- still picking
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 1, 10)).toEqual({}) -- the body from the round before
		expect(CardFxModel.due(w, 7, nil, 10.2)).toEqual({}) -- no body yet
		expect(CardFxModel.due(w, 8, 10.5, 11)).toEqual({}) -- somebody else
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({ "Zoomies" })
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({})
	end)

	it("keeps both cards of a last place, in the order they were picked", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.hold(w, 7, "MoonShoes", 2)
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({ "Zoomies", "MoonShoes" })
	end)

	it("plays an auto-pick heard just after the close, even once an earlier card has played", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 10.5, 10.6)).toEqual({ "Zoomies" })
		CardFxModel.hold(w, 7, "MoonShoes", 10.7)
		CardFxModel.hold(w, 8, "ThiccSkin", 10.7)
		expect(CardFxModel.due(w, 7, 10.5, 10.7)).toEqual({ "MoonShoes" })
		expect(CardFxModel.due(w, 8, 10.4, 10.7)).toEqual({ "ThiccSkin" })
	end)

	it("never plays the cards a joining player is sent", function()
		local w = CardFxModel.newWaiting("Draft") -- open already: not seen opening
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({})
	end)

	it("forgets picks when the match ends in the draft, when a new draft opens and when the player leaves", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.phase(w, "MatchEnd", 5)
		CardFxModel.phase(w, "Draft", 100)
		CardFxModel.hold(w, 7, "MoonShoes", 101)
		CardFxModel.hold(w, 8, "ThiccSkin", 101)
		w.picks[8] = nil
		CardFxModel.phase(w, "Round", 112)
		expect(CardFxModel.due(w, 7, 112.5, 113)).toEqual({ "MoonShoes" })
		expect(CardFxModel.due(w, 8, 112.5, 113)).toEqual({})
	end)
end)

describe("CardFxModel.tint", function()
	it("tints by rarity and never uses a reserved colour", function()
		local reserved = { Color3.fromHex("FFDC5A"), Color3.fromHex("FF5532"), Color3.fromHex("8BE33B") }
		for _, rarity in { "Mid", "Based", "Goated", "AuraFarmer", "Brainrot" } do
			local c = CardFxModel.tint(rarity)
			for _, r in reserved do
				expect(c == r).toBe(false)
			end
		end
		expect(CardFxModel.tint("Based")).toEqual(Color3.fromHex("3B8CFF"))
	end)
end)

describe("CardFxModel.onHit", function()
	it("lists the attacker's and the victim's card effects for a hit", function()
		local s = CardFxModel.new()
		CardFxModel.onPlayed(s, { playerId = 7, cardId = "VampireFangs" })
		CardFxModel.onPlayed(s, { playerId = 7, cardId = "ExtraCrispy" })
		CardFxModel.onPlayed(s, { playerId = 8, cardId = "ThiccSkin" })
		local fx = CardFxModel.onHit(s, { attacker = 7, victim = 8 })
		expect(fx.fangs).toBe(true)
		expect(fx.crispy).toBe(true)
		expect(fx.thicc).toBe(true)
		local none = CardFxModel.onHit(s, { attacker = 8, victim = 7 })
		expect(none.fangs).toBe(false)
		expect(none.crispy).toBe(false)
		expect(none.thicc).toBe(false)
	end)
end)

describe("CardFxModel.sounds", function()
	it("names the held card's sound for its moment, and none for anyone else or another moment", function()
		local s = CardFxModel.new()
		for _, cardId in { "MoonShoes", "TripleJump", "VampireFangs", "ExtraCrispy", "ThiccSkin", "BiggerMag" } do
			CardFxModel.onPlayed(s, { playerId = 7, cardId = cardId })
		end
		expect(CardFxModel.sounds(s, 7, "jump")).toEqual({ "MoonShoesJump" })
		expect(CardFxModel.sounds(s, 7, "land")).toEqual({ "MoonShoesLand" })
		expect(CardFxModel.sounds(s, 7, "airJump")).toEqual({ "TripleJumpAir" })
		expect(CardFxModel.sounds(s, 7, "hurt")).toEqual({ "ThiccSkinHurt" })
		expect(CardFxModel.sounds(s, 7, "reload")).toEqual({ "BiggerMagReload" })
		local hit = CardFxModel.sounds(s, 7, "hit")
		table.sort(hit)
		expect(hit).toEqual({ "ExtraCrispyHit", "VampireFangsHeal" })
		expect(CardFxModel.sounds(s, 8, "jump")).toEqual({})
		CardFxModel.clear(s)
		expect(CardFxModel.sounds(s, 7, "jump")).toEqual({})
	end)

	it("only names sounds the manifest has", function()
		for _, byCard in CardFxModel.SOUNDS do
			for _, name in byCard do
				expect(SoundManifest.Sounds[name]).never.toBeNil()
			end
		end
	end)
end)

describe("CardFxModel.zooming", function()
	it("is on near full run speed on the ground, with a gap so it does not flicker", function()
		expect(CardFxModel.zooming(false, 19, 19.2, true)).toBe(true)
		expect(CardFxModel.zooming(false, 12, 19.2, true)).toBe(false)
		expect(CardFxModel.zooming(true, 15, 19.2, true)).toBe(true) -- still above the off line
		expect(CardFxModel.zooming(true, 5, 19.2, true)).toBe(false)
		expect(CardFxModel.zooming(true, 19, 19.2, false)).toBe(false) -- in the air
		expect(CardFxModel.zooming(false, 0 / 0, 19.2, true)).toBe(false)
	end)
end)

describe("CardFxModel.ACTIVE", function()
	it("covers every launch card that has no visuals of its own yet", function()
		for _, id in
			{
				"Zoomies",
				"MoonShoes",
				"TripleJump",
				"VampireFangs",
				"ExtraCrispy",
				"RocketNoodles",
				"SpamClicker",
				"BiggerMag",
				"ThiccSkin",
			}
		do
			expect(CardFxModel.ACTIVE[id]).toBe(true)
		end
		for _, id in { "ButterFingers", "SauceTrail", "BubbleWrapArmor", "MewingStreak", "BananaDrop", "FastHands" } do
			expect(CardFxModel.ACTIVE[id]).toBe(nil)
		end
	end)
end)

describe("CardFxModel.ease", function()
	it("runs 0 to 1 for every easing the timing file uses, and overshoots only for back_out", function()
		for _, kind in { "linear", "quad_in", "quad_out", "sine_in_out", "back_out" } do
			expect(CardFxModel.ease(kind, 0)).toBeCloseTo(0, 5)
			expect(CardFxModel.ease(kind, 1)).toBeCloseTo(1, 5)
			expect(CardFxModel.ease(kind, 7)).toBeCloseTo(1, 5) -- clamped
		end
		expect(CardFxModel.ease("quad_in", 0.5)).toBeCloseTo(0.25, 5)
		expect(CardFxModel.ease("quad_out", 0.5)).toBeCloseTo(0.75, 5)
		expect(CardFxModel.ease("sine_in_out", 0.5)).toBeCloseTo(0.5, 5)
		expect(CardFxModel.ease("back_out", 0.8) > 1).toBe(true)
	end)
end)

describe("CardFxModel.sprite", function()
	local layer = {
		f0 = 2,
		f1 = 6,
		s0 = { 0.1, 0.2 },
		s1 = { 0.3, 0.4 },
		r0 = 0,
		r1 = 40,
		o0 = 1,
		o1 = 0,
		p0 = { 0, 0 },
		p1 = { 0.4, -0.2 },
		ease = "linear",
	}

	it("is hidden before its first frame and after its last, which are both drawn", function()
		expect(CardFxModel.sprite(layer, 1.9)).toBe(nil)
		expect(CardFxModel.sprite(layer, 2)).never.toBe(nil)
		expect(CardFxModel.sprite(layer, 6.9)).never.toBe(nil)
		expect(CardFxModel.sprite(layer, 7)).toBe(nil)
		expect(CardFxModel.sprite(layer, 0 / 0)).toBe(nil)
	end)

	it("moves size, offset, angle and opacity from the start values to the end values", function()
		local first = CardFxModel.sprite(layer, 2) :: CardFxModel.Sprite
		expect(first.w).toBeCloseTo(0.1, 5)
		expect(first.alpha).toBe(1)
		local mid = CardFxModel.sprite(layer, 4) :: CardFxModel.Sprite
		expect(mid.w).toBeCloseTo(0.2, 5)
		expect(mid.h).toBeCloseTo(0.3, 5)
		expect(mid.x).toBeCloseTo(0.2, 5)
		expect(mid.y).toBeCloseTo(-0.1, 5)
		expect(mid.angle).toBeCloseTo(20, 5)
		expect(mid.alpha).toBeCloseTo(0.5, 5)
		local last = CardFxModel.sprite(layer, 6.5) :: CardFxModel.Sprite
		expect(last.w).toBeCloseTo(0.3, 5)
		expect(last.alpha).toBe(0)
	end)

	it("shows a one-frame layer at its start values, and hops a thrown one over its line", function()
		local flash = table.clone(layer)
		flash.f1 = 2
		local s = CardFxModel.sprite(flash, 2.5) :: CardFxModel.Sprite
		expect(s.w).toBeCloseTo(0.1, 5)
		local thrown = table.clone(layer) :: any
		thrown.arc = 0.3
		local top = CardFxModel.sprite(thrown, 4) :: CardFxModel.Sprite
		expect(top.y).toBeCloseTo(-0.1 - 0.3, 5)
	end)
end)

describe("CardFxModel.cell", function()
	it("holds each flipbook cell for its ticks, then the last one", function()
		local ticks = { 1, 2, 3, 5 }
		expect(CardFxModel.cell(ticks, 0)).toBe(0)
		expect(CardFxModel.cell(ticks, 1)).toBe(1)
		expect(CardFxModel.cell(ticks, 2.9)).toBe(1)
		expect(CardFxModel.cell(ticks, 3)).toBe(2)
		expect(CardFxModel.cell(ticks, 6)).toBe(3)
		expect(CardFxModel.cell(ticks, 99)).toBe(3)
	end)
end)

describe("CardFxModel.line", function()
	it("rides a straight path from one anchor to the other, facing along it", function()
		local layer = { line = "travel", progress = { 0, 1 }, bend = { 0, 0 } }
		local x, y, angle, length = CardFxModel.line(layer, 0.25, 0, 0, 400, 0, 100)
		expect(x).toBeCloseTo(100, 4)
		expect(y).toBeCloseTo(0, 4)
		expect(angle).toBeCloseTo(0, 4)
		expect(length).toBe(nil)
		local _, _, down = CardFxModel.line(layer, 0.5, 0, 0, 0, 300, 100)
		expect(down).toBeCloseTo(90, 4)
	end)

	it("bends the path by its control point", function()
		local layer = { line = "travel", progress = { 0.5, 0.5 }, bend = { 0, 0.2 } }
		local x, y = CardFxModel.line(layer, 0, 0, 0, 400, 0, 100)
		expect(x).toBeCloseTo(200, 4)
		expect(y).toBeCloseTo(10, 4) -- half of the control point's 20 px
	end)

	it("lies a stretch along the part of the path its span covers, up to its longest", function()
		local layer = { line = "stretch", span = { 0, 0.2, 0.1, 1 }, bend = { 0, 0 } } :: any
		local x, _, angle, length = CardFxModel.line(layer, 0, 0, 0, 500, 0, 100)
		expect(x).toBeCloseTo(50, 4)
		expect(angle).toBeCloseTo(0, 4)
		expect(length).toBeCloseTo(100, 4)
		local _, _, _, full = CardFxModel.line(layer, 1, 0, 0, 500, 0, 100)
		expect(full).toBeCloseTo(450, 4)
		layer.maxLength = 0.49
		local _, _, _, capped = CardFxModel.line(layer, 1, 0, 0, 500, 0, 100)
		expect(capped).toBeCloseTo(49, 4)
	end)
end)

describe("CardFxModel.heldCard", function()
	it("rises from below the screen, is held beside the aim, then burns away", function()
		expect(CardFxModel.heldCard(-1)).toBe(nil)
		local first = CardFxModel.heldCard(0) :: CardFxModel.HeldCard
		expect(first.y > 0.6).toBe(true) -- its top edge is below the screen's
		expect(first.angle).toBe(-22)
		local held = CardFxModel.heldCard(20) :: CardFxModel.HeldCard
		expect(held.x < -0.3).toBe(true) -- well left of the aim
		expect(held.y).toBeCloseTo(-0.03, 5)
		expect(held.angle).toBe(-14)
		expect(held.fade).toBe(0)
		local burning = CardFxModel.heldCard(40) :: CardFxModel.HeldCard
		expect(burning.fade).toBe(1)
		expect(CardFxModel.heldCard(CardFxModel.CARD_FRAMES)).toBe(nil)
	end)
end)

describe("CardFxModel.motion", function()
	it("calls a takeoff from the ground a jump", function()
		local m = CardFxModel.newMotion()
		expect(CardFxModel.motion(m, 0, true, 1 / 60)).toBe(nil)
		expect(CardFxModel.motion(m, 40, false, 1 / 60)).toBe("jump")
	end)

	it("calls a sudden rise while airborne an air jump", function()
		local m = CardFxModel.newMotion()
		CardFxModel.motion(m, 0, true, 1 / 60)
		CardFxModel.motion(m, 40, false, 1 / 60)
		for _ = 1, 30 do
			CardFxModel.motion(m, -10, false, 1 / 60)
		end
		expect(CardFxModel.motion(m, 35, false, 1 / 60)).toBe("airJump")
	end)

	it("calls touching down after a real fall a landing, but not a step off a kerb", function()
		local m = CardFxModel.newMotion()
		CardFxModel.motion(m, 0, true, 1 / 60)
		CardFxModel.motion(m, -5, false, 1 / 60)
		expect(CardFxModel.motion(m, -5, true, 1 / 60)).toBe(nil)
		CardFxModel.motion(m, 40, false, 1 / 60)
		for _ = 1, 40 do
			CardFxModel.motion(m, -30, false, 1 / 60)
		end
		expect(CardFxModel.motion(m, 0, true, 1 / 60)).toBe("land")
	end)

	it("ignores gravity and bad numbers", function()
		local m = CardFxModel.newMotion()
		CardFxModel.motion(m, 0, false, 1 / 60)
		expect(CardFxModel.motion(m, -1, false, 1 / 60)).toBe(nil)
		expect(CardFxModel.motion(m, 0 / 0, false, 1 / 60)).toBe(nil)
	end)
end)
