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
-- Character cards (#105) and pack cards (#205, #106) play the shared move until they get their own.
-- Every other card needs its own. Take a card off this list when its move is added to MOVES.
local WAITS_FOR_MOVE: { [string]: boolean } = {
	FingerGuns = true,
	HotSpring = true,
	PaperPlateArmor = true,
	SnackBreak = true,
	MainCharacterEnergy = true,
	UnderdogArc = true,
	GravityIsOptional = true,
	MelonHead = true,
}
local OWN_MOVE_IDS = {} :: { string }
for _, id in CARD_IDS do
	if not WAITS_FOR_MOVE[id] then
		table.insert(OWN_MOVE_IDS, id)
	end
end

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

-- Seconds into the move when CardFx's power hits the gun or the card.
local HITS: { [string]: { number } } = {
	Zoomies = { 0.16 },
	MoonShoes = { 0.45 },
	TripleJump = { 0.05, 0.19, 0.33 },
	VampireFangs = { 0.28 },
	ExtraCrispy = { 0.3 },
	ThiccSkin = { 0.3 },
	RocketNoodles = { 0.28 },
	SpamClicker = { 0.035, 0.15, 0.27, 0.36 }, -- CardFx's first click is at 0.03
	BiggerMag = { 0.28 },
}

describe("ViewmodelCard per-card moves", function()
	it("has its own hand move and gun motion for every card (each card looks different)", function()
		local seen: { [string]: string } = {}
		for _, id in OWN_MOVE_IDS do
			local move = ViewmodelCard.MOVES[id]
			expect(move).toBeTruthy()
			local key = ViewmodelCard.signature(move)
			expect(seen[key]).toBeNil()
			seen[key] = id
		end
	end)

	it("starts every move at rest inside the activation window, and ends every gun move at rest", function()
		for _, id in CARD_IDS do
			local move = ViewmodelCard.move(id)
			for _, keys in { move.hand, move.gun } do
				expect(keys[1].t).toBe(0)
				atRest(ViewmodelMath.sample(keys, 0, ViewmodelMath.newPose()))
				expect(keys[#keys].t).toBeLessThan(T.release - T.activate + 1e-6)
			end
			atRest(ViewmodelMath.sample(move.gun, move.gun[#move.gun].t, ViewmodelMath.newPose()))
		end
	end)

	it("kicks the gun when CardFx's power lands (its beats use these times)", function()
		for id, hits: { number } in HITS do
			for _, at in hits do
				local found = false
				for _, key in ViewmodelCard.MOVES[id].gun do
					local turn = math.max(math.abs(key.pitch or 0), math.abs(key.roll or 0))
					found = found or (math.abs(key.t - at) < 1e-6 and turn > 1)
				end
				if not found then
					error(`{id}: no gun hit at {at}`)
				end
			end
		end
	end)

	it("drops the hand out of view from wherever the card's move ended", function()
		local p = ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			ViewmodelCard.handAt(id, T.sunk, false, p)
			expect(ViewmodelCard.HOLD.y + p.y).toBeLessThan(-1.15)
			ViewmodelCard.handAt(id, T.release - 1e-4, false, p)
			local before = p.y
			ViewmodelCard.handAt(id, T.release, false, p)
			expect(p.y).toBeCloseTo(before, 2)
		end
	end)

	it("keeps each gun motion inside the phone-safe box, so at rest the clamp never flattens it", function()
		for _, id in CARD_IDS do
			for _, weapon in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
				local m = ViewmodelMath.tuning(weapon).limit
				for _, k in ViewmodelCard.move(id).gun do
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

	it("plays the shared move for a card that waits for its own (#105)", function()
		for id in WAITS_FOR_MOVE do
			expect(table.find(CARD_IDS, id)).toBeTruthy()
			expect(ViewmodelCard.MOVES[id]).toBeNil()
			expect(ViewmodelCard.move(id)).toBe(ViewmodelCard.MOVES.Default)
		end
	end)

	it("gives an unknown card the shared move instead of erroring", function()
		expect(ViewmodelCard.move("NotACard")).toBe(ViewmodelCard.MOVES.Default)
		expect(ViewmodelCard.move(nil)).toBe(ViewmodelCard.MOVES.Default)
	end)
end)

-- When the card's face leaves the hand in CardFx (seconds into the move): it burns away from the top edge down over
-- `seconds`, or splits. A card not listed keeps its whole face until the hand lets go.
type Leaves = { at: number, seconds: number, splits: boolean? }
local WHOLE: Leaves = { at = T.release - T.activate, seconds = 1 }
local FACE_LEAVES: { [string]: Leaves } = {
	Zoomies = { at = 0.05, seconds = 0.42, splits = true },
	MoonShoes = { at = 0.28, seconds = 0.26 },
	TripleJump = { at = 0.36, seconds = 0.18 },
	VampireFangs = { at = 0.17, seconds = 0.2 },
	ExtraCrispy = { at = 0, seconds = 0.34 },
	ThiccSkin = { at = 0.06, seconds = 0.26 },
	RocketNoodles = { at = 0, seconds = 0.14 },
	SpamClicker = { at = 0.33, seconds = 0.2 },
	BiggerMag = { at = 0, seconds = 0.16 },
}
-- The narrowest field of view on the squarest screen, a tablet (CardFx draws the card at 0.8 on touch; the shift it adds
-- there is its own to keep clear), and wide ones. The hand only: the gun's sway comes on top (FOLLOW).
local SCREENS = {
	{ fov = 60, aspect = 4 / 3, size = 1 },
	{ fov = 70, aspect = 4 / 3, size = 0.8 },
	{ fov = 70, aspect = 16 / 9, size = 1 },
	{ fov = 110, aspect = 21 / 9, size = 1 },
}

-- The point of the drawn card inside the crosshair box, if any, for a composed pose. `gone` of the face has burnt away
-- from the top.
local function inBox(pose: ViewmodelMath.Pose, gone: number): string?
	local armScale = Viewmodel.ARMS_SIZE * Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE
	for _, screen in SCREENS do
		local _, card = ViewmodelCard.place(pose, screen.fov, screen.aspect, Viewmodel.VIEW_SCALE, armScale)
		local tan = math.tan(math.rad(screen.fov) / 2)
		local size = ViewmodelCard.CARD * screen.size
		for i = 0, 10 do
			for j = 0, 10 do
				local p = card * Vector3.new((i / 10 - 0.5) * size.X, (j / 10 * (1 - gone) - 0.5) * size.Y, 0)
				local x, y = p.X / (-p.Z * tan * screen.aspect), p.Y / (-p.Z * tan)
				if math.abs(x) < BOX_X and math.abs(y) < BOX_Y then
					return `({x}, {y}) at field of view {screen.fov}, aspect {screen.aspect}`
				end
			end
		end
	end
	return nil
end

describe("ViewmodelCard crosshair (TTV)", function()
	it("keeps the whole drawn card out of the crosshair box while its face shows, for every card", function()
		local p = ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			local leaves = FACE_LEAVES[id] or WHOLE
			local last = math.min(T.release - 1e-3, T.activate + leaves.at + leaves.seconds)
			for _, t in steps(T.pocket + 3 / 24, last, 80) do
				ViewmodelCard.handAt(id, t, false, p)
				local gone = math.clamp((t - T.activate - leaves.at) / leaves.seconds, 0, 1)
				local hit = inBox(p, if leaves.splits then 0 else gone)
				if hit then
					error(`{id} at {t}: the card reaches the crosshair box, {hit}`)
				end
			end
		end
	end)

	it("keeps a second card's face out of the box on its way back from the first card's move", function()
		local hand, gun, p = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			for _, t in steps(T.activate, T.release - 1e-3, 12) do
				ViewmodelMath.clear(hand)
				ViewmodelMath.clear(gun)
				local t2 = ViewmodelCard.replayFrom(t)
				ViewmodelCard.jump(id, t, "Zoomies", t2, false, 0, hand, gun)
				for _, age in steps(0, ViewmodelCard.CARRY, 12) do
					local left = ViewmodelCard.carry(age)
					if ViewmodelCard.socketUp(t2 + age, hand.x * left) then
						ViewmodelCard.handAt("Zoomies", t2 + age, false, p)
						local hit = inBox(ViewmodelMath.add(p, hand, left), 0)
						if hit then
							error(`{id} replaced at {t}, {age} s later: {hit}`)
						end
					end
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

	it("waits until the hand is back from the gun when a jump is still pulling it right", function()
		expect(ViewmodelCard.socketUp(T.up, 0.8)).toBe(false)
		expect(ViewmodelCard.socketUp(T.up, 0.01)).toBe(true)
		expect(ViewmodelCard.socketUp(T.up, -0.2)).toBe(true)
	end)
end)

describe("ViewmodelCard.isCut", function()
	it("cuts a play for the scope and for a swap, but not for the swap a weapon card itself causes (#177)", function()
		expect(ViewmodelCard.isCut("Zoomies", "NoodleSniper", true, false)).toBe(true)
		expect(ViewmodelCard.isCut("Zoomies", "NoodleSniper", false, true)).toBe(true)
		expect(ViewmodelCard.isCut("Zoomies", "NoodleSniper", false, false)).toBe(false)
		expect(ViewmodelCard.isCut("NoodleSniper", "NoodleSniper", true, false)).toBe(false)
		expect(ViewmodelCard.isCut("NoodleSniper", "ChickenBlaster", true, false)).toBe(true)
		expect(ViewmodelCard.isCut("NoodleSniper", "NoodleSniper", true, true)).toBe(true)
	end)
end)

describe("ViewmodelCard.handAt and gunAt", function()
	it("is the pull plus the card's own hand move, its turn a frame behind, and the card's gun move", function()
		local p, a, g = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
		local move = ViewmodelCard.MOVES.BiggerMag
		local t = T.activate + 0.2
		local w = ViewmodelCard.handAt("BiggerMag", t, false, p)
		expect(w).toBe(ViewmodelCard.pull(t, false, a))
		ViewmodelMath.sample(move.hand, 0.2, g)
		local late = ViewmodelMath.sample(move.hand, 0.2 - 1 / 40, ViewmodelMath.newPose()) -- the wrist follows the arm
		g.pitch, g.yaw, g.roll = late.pitch, late.yaw, late.roll
		ViewmodelMath.add(a, g)
		for _, f in FIELDS do
			expect((p :: any)[f]).toBeCloseTo((a :: any)[f], 6)
		end
		ViewmodelCard.gunAt("BiggerMag", t, p)
		ViewmodelMath.sample(move.gun, 0.2, g)
		for _, f in FIELDS do
			expect((p :: any)[f]).toBeCloseTo((g :: any)[f], 6)
		end
		atRest(ViewmodelCard.gunAt("BiggerMag", T.activate - 0.1, p))
		atRest(ViewmodelCard.gunAt("BiggerMag", T.done + 0.1, p))
	end)
end)

describe("ViewmodelCard.jump", function()
	it("fades the carried difference out over CARRY seconds", function()
		expect(ViewmodelCard.carry(0)).toBe(1)
		expect(ViewmodelCard.carry(ViewmodelCard.CARRY)).toBe(0)
		expect(ViewmodelCard.carry(math.huge)).toBe(0)
		local last = 1
		for _, a in steps(0, ViewmodelCard.CARRY, 10) do
			expect(ViewmodelCard.carry(a)).toBeLessThan(last + 1e-6)
			last = ViewmodelCard.carry(a)
		end
	end)

	-- The hand and gun a frame after a jump from (fromId, t) to (toId, t2), with the carried difference added back.
	local function after(toId: string, t2: number, age: number, hand: ViewmodelMath.Pose, gun: ViewmodelMath.Pose)
		local h, g = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		ViewmodelCard.handAt(toId, t2 + age, false, h)
		ViewmodelCard.gunAt(toId, t2 + age, g)
		ViewmodelMath.add(h, hand, ViewmodelCard.carry(age))
		ViewmodelMath.add(g, gun, ViewmodelCard.carry(age))
		return h, g
	end

	it("keeps the hand and gun in place when a swap, the scope or a second card lands mid-move", function()
		local hand, gun = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		local h0, g0 = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			for _, t in steps(T.activate, T.release - 1e-3, 8) do
				ViewmodelCard.handAt(id, t, false, h0)
				ViewmodelCard.gunAt(id, t, g0)
				local jumps: { { id: string, t: number } } =
					{ { id = id, t = ViewmodelCard.cutTo(t) }, { id = "Zoomies", t = ViewmodelCard.replayFrom(t) } }
				for _, jump in jumps do
					local toId, t2 = jump.id, jump.t
					ViewmodelMath.clear(hand)
					ViewmodelMath.clear(gun)
					ViewmodelCard.jump(id, t, toId, t2, false, 0, hand, gun)
					local h1, g1 = after(toId, t2, 0, hand, gun)
					for _, f in FIELDS do
						expect((h1 :: any)[f]).toBeCloseTo((h0 :: any)[f], 5)
						expect((g1 :: any)[f]).toBeCloseTo((g0 :: any)[f], 5)
					end
				end
			end
		end
	end)

	it("keeps the hand and gun in place when a second jump lands before the first has faded (card spam)", function()
		local hand, gun = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			ViewmodelMath.clear(hand)
			ViewmodelMath.clear(gun)
			local t = T.activate + 0.3
			local t2 = ViewmodelCard.replayFrom(t)
			ViewmodelCard.jump(id, t, "Zoomies", t2, false, 0, hand, gun)
			local age = 0.03
			local h0, g0 = after("Zoomies", t2, age, hand, gun)
			local cut = ViewmodelCard.cutTo(t2 + age)
			local cutId = ViewmodelCard.cutId("Zoomies", t2 + age)
			ViewmodelCard.jump("Zoomies", t2 + age, cutId, cut, false, ViewmodelCard.carry(age), hand, gun)
			local h1, g1 = after(cutId :: any, cut, 0, hand, gun)
			for _, f in FIELDS do
				expect((h1 :: any)[f]).toBeCloseTo((h0 :: any)[f], 5)
				expect((g1 :: any)[f]).toBeCloseTo((g0 :: any)[f], 5)
			end
		end
	end)

	it("drops the hand straight down when a card is cut before its own move, not to where that move ends", function()
		local hand, gun, p = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			ViewmodelMath.clear(hand)
			ViewmodelMath.clear(gun)
			local t = T.up + 0.2
			local cut, cutId = ViewmodelCard.cutTo(t), ViewmodelCard.cutId(id, t)
			ViewmodelCard.jump(id, t, cutId, cut, false, 0, hand, gun)
			for _, age in steps(0, T.sunk - T.release, 12) do
				ViewmodelCard.handAt(cutId, cut + age, false, p)
				ViewmodelMath.add(p, hand, ViewmodelCard.carry(age))
				expect(math.abs(p.x)).toBeLessThan(0.06)
			end
		end
		expect(ViewmodelCard.cutId("BiggerMag", T.activate + 0.1)).toBe("BiggerMag") -- under way: it goes on from there
	end)
end)

describe("ViewmodelCard arm and readability gates", function()
	it("never turns the card pose more than 25 degrees a frame at 30 fps (the arm would flip)", function()
		local a, b = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			local t = 0
			while t < T.done do
				-- Scaled by how far the hand is off the gun: on the gun, the card pose doesn't turn it.
				local wa = ViewmodelCard.handAt(id, t, false, a)
				local wb = ViewmodelCard.handAt(id, t + 1 / 30, false, b)
				for _, f in { "pitch", "yaw", "roll" } do
					local turn = math.abs((b :: any)[f] * wb - (a :: any)[f] * wa)
					if turn > 25 then
						error(`{id} at {t}: {f} turns {turn} degrees in a frame`)
					end
				end
				t += 1 / 120
			end
		end
	end)

	it("moves the hand far enough to read on a phone for every card (Vee)", function()
		local p = ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			local keys = ViewmodelCard.move(id).hand
			local most = 0
			for _, t in steps(0, keys[#keys].t, 120) do
				ViewmodelMath.sample(keys, t, p)
				local turn = math.max(math.abs(p.pitch), math.abs(p.yaw), math.abs(p.roll))
				most = math.max(most, math.sqrt(p.x * p.x + p.y * p.y) / 0.12, math.abs(p.z) / 0.2, turn / 25)
			end
			if most < 1 then
				error(`{id}: its hand move peaks at {most} of the readable size`)
			end
		end
	end)
end)
