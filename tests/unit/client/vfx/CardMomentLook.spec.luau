--!strict
-- The play moments of the six cards whose lasting look lives elsewhere (#138).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardMomentLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardMomentLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function shown(cardId: string, t: number, more: { [string]: any }?): { any }
	local s: { [string]: any } =
		{ value = 1, was = 0, t = t, clock = 10, own = false, calm = false, phone = false, shot = false, aspect = 1.78 }
	local changes: { [string]: any } = more or {}
	for key, value in changes do
		s[key] = value
	end
	return CardMomentLook.pieces(cardId, t, s :: any) or {}
end

local function named(pieces: { any }, name: string): { any }
	local found = {}
	for _, piece in pieces do
		if string.sub(piece.name, 1, #name) == name then
			table.insert(found, piece)
		end
	end
	return found
end

local function everyFrame(check: (cardId: string, t: number, own: boolean) -> ())
	for cardId, long in CardMomentLook.LONG do
		for frame = 0, math.floor(long * 60) - 1 do
			check(cardId, frame / 60, true)
			check(cardId, frame / 60, false)
		end
	end
end

describe("CardMomentLook", function()
	it("shows something in both views at once, and is over within 0.75 s", function()
		for cardId, long in CardMomentLook.LONG do
			expect(long).toBeLessThan(0.75)
			for _, own in { true, false } do
				expect(#shown(cardId, 0.05, { own = own })).toBeGreaterThan(0)
				expect(CardMomentLook.pieces(cardId, long, { own = own } :: any)).toBeNil()
			end
		end
	end)

	it("never gives a piece a broken size, and gives every piece its own id", function()
		everyFrame(function(cardId, t, own)
			local ids: { [string]: boolean } = {}
			for _, piece in shown(cardId, t, { own = own }) do
				expect(ids[piece.id]).toBeNil()
				ids[piece.id] = true
				expect(math.min(piece.sx, piece.sy, piece.sz)).toBeGreaterThan(0)
			end
		end)
	end)

	it("keeps the middle of your own screen free", function()
		everyFrame(function(cardId, t)
			for _, piece in shown(cardId, t, { own = true }) do
				expect(piece.at).toBe("screen")
				local x, y = (piece.x - 0.5) * 1.78, piece.y - 0.5
				expect(math.sqrt(x * x + y * y)).toBeGreaterThan(0.09 + 0.3 * piece.sx)
			end
		end)
	end)

	it("Reduce Motion: no flash or ring, and nothing moves", function()
		everyFrame(function(cardId, t, own)
			local first = shown(cardId, 0, { own = own, calm = true })
			local now = shown(cardId, t, { own = own, calm = true })
			expect(#first).toBeGreaterThan(0)
			expect(#now).toBe(#first)
			for i, piece in now do
				expect(piece.x).toBe(first[i].x)
				expect(piece.y).toBe(first[i].y)
				expect(piece.roll).toBe(first[i].roll)
			end
			for _, name in { "Pop", "Glint", "Ring" } do
				expect(#named(now, name)).toBe(0)
			end
		end)
	end)

	it("Banana Drop: the banana is thrown up, peels, and the peel lies flat on the floor", function()
		expect(#named(shown("BananaDrop", 0.1), "Banana")).toBe(1)
		expect(#named(shown("BananaDrop", 0.35), "Banana")).toBe(0)
		local peel = named(shown("BananaDrop", 0.62), "Peel")[1]
		expect(peel.y).toBeCloseTo(0.03, 1)
		expect(peel.roll).toBe(0)
	end)

	it("Bubble Wrap Armor: bubbles on every side of the player, fewer on phones", function()
		local all = named(shown("BubbleWrapArmor", 0.4), "Bubble")
		expect(#all).toBe(14)
		expect(#named(shown("BubbleWrapArmor", 0.4, { phone = true }), "Bubble")).toBe(8)
		local corners = { 0, 0, 0, 0 }
		for _, bubble in all do
			corners[(if bubble.x > 0 then 1 else 3) + (if bubble.z > 0 then 1 else 0)] += 1
		end
		for _, count in corners do
			expect(count).toBeGreaterThan(1)
		end
	end)

	it("Butter Fingers: the butter is squeezed, then slips away forward", function()
		local squeezed = named(shown("ButterFingers", 0.17), "Butter")[1]
		expect(squeezed.sx).toBeGreaterThan(squeezed.sz)
		local gone = named(shown("ButterFingers", 0.5), "Butter")[1]
		expect(gone.z).toBeLessThan(squeezed.z - 5)
	end)

	it("Sauce Trail: a tipped bottle leaves a row of splats ahead", function()
		expect(#named(shown("SauceTrail", 0.15), "Splat")).toBe(0)
		local splats = named(shown("SauceTrail", 0.63), "Splat")
		expect(#splats).toBe(5)
		for i = 2, #splats do
			expect(splats[i].z).toBeLessThan(splats[i - 1].z)
		end
	end)

	it("Fast Hands: a wheel of gloves that claps together at the end", function()
		expect(#named(shown("FastHands", 0.3), "Glove")).toBe(4)
		expect(#named(shown("FastHands", 0.3, { phone = true }), "Glove")).toBe(2)
		expect(#named(shown("FastHands", 0.5), "Pop")).toBe(1)
	end)

	it("Mewing Streak: the jaw's halves snap together at 0.09 s with a glint", function()
		local apart = named(shown("MewingStreak", 0), "Chin")
		local shut = named(shown("MewingStreak", 0.09), "Chin")
		expect(apart[2].x - apart[1].x).toBeGreaterThan(2)
		expect(shut[2].x - shut[1].x).toBeCloseTo(0, 2)
		expect(#named(shown("MewingStreak", 0.05), "Glint")).toBe(0)
		expect(#named(shown("MewingStreak", 0.12), "Glint")).toBe(1)
	end)
end)
