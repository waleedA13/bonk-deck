--!strict
-- Playing a card in first person (#138): the off hand pulls the card out of the pocket below the screen, shows its
-- face still, does that card's own move while the gun does its own, then goes back to the gun. Fire is never locked
-- (nothing here touches input), the card stays out of the crosshair box at every field of view, and each card moves
-- differently.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)
local ViewmodelMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelMath)
local Viewmodel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.Viewmodel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }
local T = ViewmodelCard.TIMES
local CARD_IDS = {} :: { string }
for _, module in ReplicatedStorage.Shared.Cards.Definitions:GetChildren() do
	table.insert(CARD_IDS, module.Name)
end
table.sort(CARD_IDS)

-- The crosshair box Astra's guide keeps clear: the centre 16% of the width and 20% of the height (NDC -1..1).
local BOX_X, BOX_Y = 0.16, 0.2

local function atRest(p: ViewmodelMath.Pose)
	for _, f in FIELDS do
		expect(math.abs((p :: any)[f])).toBeLessThan(1e-6)
	end
end

local function steps(from: number, to: number, n: number): { number }
	local out = {}
	for i = 0, n do
		table.insert(out, from + (to - from) * i / n)
	end
	return out
end

describe("ViewmodelCard timeline", function()
	it("reaches the pocket, rises, holds the face, does the card's move, then lets go, in that order", function()
		expect(T.release < T.sunk and T.sunk < T.done).toBe(true)
		expect(T.pocket).toBeGreaterThan(0)
		expect(T.up).toBeGreaterThan(T.pocket)
		expect(T.activate).toBeGreaterThan(T.up)
		expect(T.release).toBeGreaterThan(T.activate)
		expect(T.done).toBeGreaterThan(T.release)
	end)

	it("shows the card face still for about half a second before the card's own move (Zoey, Lucas)", function()
		expect(T.activate - T.up).toBeGreaterThan(0.45)
		expect(T.activate - T.up).toBeLessThan(0.6)
	end)

	it("rises from the pocket in Astra's four frames (24 fps)", function()
		expect(T.up - T.pocket).toBeCloseTo(4 / 24, 2)
	end)
end)

describe("ViewmodelCard.pull", function()
	local p = ViewmodelMath.newPose()

	it("leaves the hand on the gun before the play and after it ends", function()
		expect(ViewmodelCard.pull(-0.1, false, p)).toBe(0)
		expect(ViewmodelCard.pull(T.done, false, p)).toBe(0)
		expect(ViewmodelCard.pull(T.done + 1, false, p)).toBe(0)
	end)

	it("takes the hand off the gun into the pocket below the screen's bottom edge", function()
		expect(ViewmodelCard.pull(T.pocket, false, p)).toBe(1)
		expect(ViewmodelCard.HOLD.y + p.y).toBeLessThan(-1.15)
	end)

	it("overshoots the hold on the way up, then settles (Astra frame 4 at 108%)", function()
		local top = -math.huge
		for _, t in steps(T.pocket, T.up, 40) do
			ViewmodelCard.pull(t, false, p)
			top = math.max(top, p.y)
		end
		expect(top).toBeGreaterThan(0.01)
		ViewmodelCard.pull(T.up, false, p)
		expect(p.y).toBeCloseTo(0, 3)
	end)

	it("holds the face completely still until the card's move starts", function()
		ViewmodelCard.pull(T.up, false, p)
		local first = table.clone(p)
		for _, t in steps(T.up, T.activate, 10) do
			ViewmodelCard.pull(t, false, p)
			for _, f in FIELDS do
				expect((p :: any)[f]).toBeCloseTo((first :: any)[f], 4)
			end
		end
	end)

	it("has no overshoot with reduced motion", function()
		for _, t in steps(0, T.done, 80) do
			ViewmodelCard.pull(t, true, p)
			expect(p.y).toBeLessThan(1e-6)
		end
	end)

	it("drops the empty hand below the bottom edge after the release, then slides it back onto the gun", function()
		expect(ViewmodelCard.pull(T.sunk, false, p)).toBe(1)
		expect(ViewmodelCard.HOLD.y + p.y).toBeLessThan(-1.15)
		local last = 1
		for _, t in steps(T.sunk, T.done, 10) do
			local w = ViewmodelCard.pull(t, false, p)
			expect(w).toBeLessThan(last + 1e-6)
			last = w
		end
		expect(ViewmodelCard.pull(T.done - 1e-3, false, p)).toBeLessThan(0.01)
	end)
end)

-- The hand's height below the hold (NDC, scaled by how far it is off the gun) and how far off the gun it is at `t`,
-- to check that jumping in time doesn't jump the hand.
local function where(t: number): (number, number)
	local p = ViewmodelMath.newPose()
	local w = ViewmodelCard.pull(t, true, p)
	return p.y * w, w
end

describe("ViewmodelCard per-card moves", function()
	it("has its own hand move and gun motion for every card (each card looks different)", function()
		local seen: { [string]: string } = {}
		for _, id in CARD_IDS do
			local move = ViewmodelCard.MOVES[id]
			expect(move).toBeTruthy()
			local key = ViewmodelCard.signature(move)
			expect(seen[key]).toBeNil()
			seen[key] = id
		end
	end)

	it("starts and ends every move at rest, inside the activation window", function()
		for _, id in CARD_IDS do
			local move = ViewmodelCard.MOVES[id]
			for _, keys in { move.hand, move.gun } do
				expect(keys[1].t).toBe(0)
				atRest(ViewmodelMath.sample(keys, 0, ViewmodelMath.newPose()))
				local last = keys[#keys].t
				expect(last).toBeLessThan(T.release - T.activate + 1e-6)
				atRest(ViewmodelMath.sample(keys, last, ViewmodelMath.newPose()))
			end
		end
	end)

	it("keeps each gun motion inside the phone-safe box, so at rest the clamp never flattens it", function()
		for _, id in CARD_IDS do
			for _, weapon in { "ChickenBlaster", "NoodleSniper" } do
				local m = ViewmodelMath.tuning(weapon).limit
				for _, k in ViewmodelCard.MOVES[id].gun do
					expect(math.abs(k.x or 0)).toBeLessThan(m.x + 1e-6)
					expect(k.y or 0).toBeLessThan(m.up + 1e-6)
					expect(k.z or 0).toBeLessThan(m.back + 1e-6)
					expect(k.pitch or 0).toBeLessThan(m.pitch + 1e-6)
					expect(math.abs(k.yaw or 0)).toBeLessThan(m.yaw + 1e-6)
					expect(math.abs(k.roll or 0)).toBeLessThan(m.roll + 1e-6)
				end
			end
		end
	end)

	it("gives an unknown card the shared move instead of erroring", function()
		expect(ViewmodelCard.move("NotACard")).toBe(ViewmodelCard.MOVES.Default)
		expect(ViewmodelCard.move(nil)).toBe(ViewmodelCard.MOVES.Default)
	end)
end)

describe("ViewmodelCard crosshair (TTV)", function()
	it("keeps the whole card out of the crosshair box for the whole play, for every card", function()
		-- The card sits up the fingers from the hand (CARD_ON_HAND), turned with the hand's roll. On screen that lift is
		-- largest at the narrowest field of view (60). The card's half size is a hand-sized card's (CardFx draws it).
		local scale = Viewmodel.ARMS_SIZE * Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE
		local depth = ViewmodelCard.HOLD.depth * Viewmodel.VIEW_SCALE
		local lift = math.abs(ViewmodelCard.CARD_ON_HAND.Y) * scale / (depth * math.tan(math.rad(30)))
		local HALF_X, HALF_Y = 0.07, 0.1
		local p = ViewmodelMath.newPose()
		local g = ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			local move = ViewmodelCard.MOVES[id]
			for _, t in steps(T.up, T.release, 120) do
				ViewmodelCard.pull(t, false, p)
				ViewmodelMath.sample(move.hand, t - T.activate, g)
				local on = t >= T.activate
				local roll = math.rad(p.roll + (if on then g.roll else 0))
				local x = ViewmodelCard.HOLD.x + p.x + (if on then g.x else 0) - lift * math.sin(roll)
				local y = ViewmodelCard.HOLD.y + p.y + (if on then g.y else 0) + lift * math.cos(roll)
				local clear = math.abs(x) >= BOX_X + HALF_X or math.abs(y) >= BOX_Y + HALF_Y
				if not clear then
					error(`{id} at {t}: card at ({x}, {y}) reaches the crosshair box`)
				end
			end
		end
	end)

	it("places a screen point at the same spot whatever the field of view or screen shape", function()
		for _, fov in { 60, 70, 110 } do
			for _, aspect in { 4 / 3, 16 / 9, 21 / 9 } do
				local v = ViewmodelCard.toCamera(-0.4, -0.3, 2, fov, aspect)
				expect(v.Z).toBeCloseTo(-2)
				local tanY = math.tan(math.rad(fov) / 2)
				expect(v.X / (-v.Z * tanY * aspect)).toBeCloseTo(-0.4)
				expect(v.Y / (-v.Z * tanY)).toBeCloseTo(-0.3)
			end
		end
	end)
end)

describe("ViewmodelCard.replayFrom", function()
	it("starts a new play from the top when none is running", function()
		expect(ViewmodelCard.replayFrom(nil)).toBe(0)
	end)

	it("keeps going while the hand is still on its way to the pocket", function()
		expect(ViewmodelCard.replayFrom(T.pocket / 2)).toBe(T.pocket / 2)
	end)

	it("keeps rising while the hand is on its way up", function()
		expect(ViewmodelCard.replayFrom(T.pocket + 0.05)).toBeCloseTo(T.pocket + 0.05, 5)
	end)

	it("shows the new card's face at once when a card is already up, without dropping the hand again", function()
		expect(ViewmodelCard.replayFrom(T.up + 0.1)).toBe(T.up)
		expect(ViewmodelCard.replayFrom(T.activate + 0.1)).toBe(T.up)
	end)

	it("rises again from about where the hand is when it is on its way back to the gun", function()
		for _, t in steps(T.release + 1e-3, T.done - 1e-3, 12) do
			local again = ViewmodelCard.replayFrom(t)
			expect(again).toBeLessThan(T.up)
			local y0, w0 = where(t)
			local y1, w1 = where(again)
			expect(math.abs(y0 - y1)).toBeLessThan(0.15)
			expect(math.abs(w0 - w1)).toBeLessThan(0.05)
		end
	end)

	it("starts over once the last play has ended", function()
		expect(ViewmodelCard.replayFrom(T.done + 0.5)).toBe(0)
	end)
end)

describe("ViewmodelCard.cutTo", function()
	it("sends the hand back down from about where it is when a swap or the scope cuts the play short", function()
		for _, t in steps(0, T.up, 12) do
			local cut = ViewmodelCard.cutTo(t)
			expect(cut).toBeGreaterThan(T.release - 1e-6)
			expect(cut).toBeLessThan(T.done + 1e-6)
			local y0, w0 = where(t)
			local y1, w1 = where(cut)
			expect(math.abs(y0 - y1)).toBeLessThan(0.15)
			expect(math.abs(w0 - w1)).toBeLessThan(0.05)
		end
	end)

	it("drops a held card straight away, with no card in the hand", function()
		for _, t in { T.up, T.activate, T.activate + 0.3 } do
			local cut = ViewmodelCard.cutTo(t)
			expect(cut).toBe(T.release)
			expect(ViewmodelCard.socketUp(cut + 1e-3)).toBe(false)
		end
	end)

	it("leaves a hand already on its way back, or a finished play, alone", function()
		expect(ViewmodelCard.cutTo(T.release + 0.05)).toBe(T.release + 0.05)
		expect(ViewmodelCard.cutTo(T.done + 1)).toBe(T.done + 1)
	end)
end)

describe("ViewmodelCard.socketUp", function()
	it("is up from the card face's first full frame until the release", function()
		expect(ViewmodelCard.socketUp(-0.01)).toBe(false)
		expect(ViewmodelCard.socketUp(T.pocket)).toBe(false)
		expect(ViewmodelCard.socketUp(T.up)).toBe(true)
		expect(ViewmodelCard.socketUp(T.activate + 0.1)).toBe(true)
		expect(ViewmodelCard.socketUp(T.release + 0.01)).toBe(false)
	end)
end)
