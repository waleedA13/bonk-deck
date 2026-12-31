--!strict
-- Playing a card in first person (#138): the off hand pulls the card out of the pocket below the screen, shows its
-- face, slams it onto the gun, slaps it on yourself or throws it, then goes back to the gun. Fire is never locked
-- (nothing here touches input), the card stays out of the crosshair box at every field of view, and each card moves
-- differently.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)
local ViewmodelArms = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelArms)
local ViewmodelMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelMath)
local Viewmodel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.Viewmodel)
local CardPlayLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardPlayLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SLAM = ViewmodelCard.SLAM
-- Thrown at the floor or the Leader, so they never go into the gun
local THROWN = { "BananaDrop", "ButterFingers", "MelonHead", "SauceTrail" }
-- For your own body: slapped on below the screen, then the arm comes up with it
local ON_BODY = { "BubbleWrapArmor", "FingerGuns", "HotSpring", "PaperPlateArmor", "ThiccSkin" }
local ONTO = ViewmodelCard.ONTO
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

-- When a card's hand is done: one for yourself goes all the way back to the gun, any other lets go at `release`.
local function ends(cardId: string): number
	return if ViewmodelCard.ON_BODY[cardId] then T.done else T.release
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

	it("shows the card long enough to read, and has it in the gun three quarters of a second after the key", function()
		expect(T.up).toBeLessThan(0.2)
		expect(T.activate + SLAM.hit - CardPlayLook.BREAK - T.up).toBeGreaterThan(0.45) -- Zoey, Lucas
		expect(T.activate + SLAM.hit).toBeCloseTo(0.75, 2)
		expect(T.done).toBeLessThan(1.25)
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

	it("overshoots the hold on the way up, then settles", function()
		local top = -math.huge
		for _, t in steps(T.pocket, T.up, 40) do
			ViewmodelCard.pull(t, false, p)
			top = math.max(top, p.y)
		end
		expect(top).toBeGreaterThan(0.01)
		ViewmodelCard.pull(T.up, false, p)
		expect(p.y).toBeCloseTo(0, 3)
	end)

	it("keeps the shown card alive: one small drift out and back, and none with reduced motion", function()
		local most = 0
		for _, t in steps(T.up, T.activate, 20) do
			ViewmodelCard.pull(t, false, p)
			most = math.max(most, math.abs(p.yaw))
			expect(math.abs(p.x)).toBeLessThan(0.03)
			expect(math.abs(p.y)).toBeLessThan(0.05)
			expect(math.max(math.abs(p.pitch), math.abs(p.yaw), math.abs(p.roll))).toBeLessThan(20) -- still readable: 6 % narrower at most
			ViewmodelCard.pull(t, true, p)
			expect(p.y).toBeCloseTo(0, 4)
			expect(p.yaw).toBeCloseTo(0, 4)
		end
		expect(most).toBeGreaterThan(5)
		for _, t in { T.up, T.activate - 1e-6, T.activate } do
			ViewmodelCard.pull(t, false, p)
			expect(p.y).toBeCloseTo(0, 3)
			expect(p.roll).toBeCloseTo(8, 3)
		end
	end)

	it("has no overshoot with reduced motion", function()
		for _, t in steps(0, T.done, 80) do
			ViewmodelCard.pull(t, true, p)
			expect(p.y).toBeLessThan(1e-6)
		end
		for _, t in steps(T.pocket, T.up, 80) do -- nor a twist past the hold, nor a step nearer
			ViewmodelCard.pull(t, true, p)
			expect(math.max(p.x, p.z)).toBeLessThan(1e-6)
			expect(math.min(p.pitch, p.yaw)).toBeGreaterThan(-1e-6)
			expect(p.roll).toBeGreaterThan(8 - 1e-6)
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
	it("throws four cards, each its own way, puts two on yourself, and slams every other one", function()
		local seen: { [string]: string } = {}
		for _, id in THROWN do
			expect(table.find(CARD_IDS, id)).toBeTruthy()
			local key = ViewmodelCard.signature(ViewmodelCard.move(id))
			expect(seen[key]).toBeNil()
			seen[key] = id
		end
		for _, id in CARD_IDS do
			expect(ViewmodelCard.ON_BODY[id] == true).toBe(table.find(ON_BODY, id) ~= nil)
			expect(ViewmodelCard.slams(id)).toBe(table.find(THROWN, id) == nil and table.find(ON_BODY, id) == nil)
		end
		expect(ViewmodelCard.slams("ANewCard")).toBe(true)
		expect(ViewmodelCard.slams(nil)).toBe(false)
	end)

	it("starts every move at rest inside the activation window, and ends every gun move at rest", function()
		for _, id in CARD_IDS do
			local move = ViewmodelCard.move(id)
			for _, keys in { move.hand, move.gun } do
				expect(keys[1].t).toBe(0)
				local first = ViewmodelMath.sample(keys, 0, ViewmodelMath.newPose())
				if keys == move.hand and table.find(THROWN, id) == nil then
					first.roll -= 8 -- its keys are the whole pose, from the hold on
				end
				atRest(first)
				expect(keys[#keys].t).toBeLessThan(ends(id) - T.activate + 1e-6)
			end
			atRest(ViewmodelMath.sample(move.gun, move.gun[#move.gun].t, ViewmodelMath.newPose()))
		end
	end)

	it("slams a card back first, then onto the gun, whose kick starts as it lands", function()
		local p, g = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			if not ViewmodelCard.slams(id) then
				continue
			end
			expect(ViewmodelCard.handAt(id, T.activate + SLAM.wind, false, p)).toBe(1)
			expect(p.x).toBeLessThan(-0.05) -- away from the gun
			expect(p.z).toBeGreaterThan(0.1) -- and towards you
			local last = 1
			for _, at in steps(SLAM.wind, SLAM.hit, 10) do
				local w = ViewmodelCard.handAt(id, T.activate + at, false, p)
				expect(w).toBeLessThan(last + 1e-6)
				last = w
			end
			expect(last).toBeCloseTo(0, 5)
			expect(ViewmodelCard.handAt(id, T.activate + SLAM.hit + 0.1, false, p)).toBe(0) -- stays on the gun
			local most = 0
			for _, at in steps(0, SLAM.hit, 20) do
				ViewmodelCard.gunAt(id, T.activate + at, g)
				expect(math.abs(g.roll)).toBeLessThan(5)
			end
			for _, at in steps(SLAM.hit, SLAM.hit + 0.05, 10) do
				ViewmodelCard.gunAt(id, T.activate + at, g)
				most = math.max(most, math.abs(g.roll))
			end
			expect(most).toBeGreaterThan(10)
			ViewmodelCard.gunAt(id, T.activate + SLAM.hit + 0.08, g) -- held long enough for a 30 fps phone
			expect(math.abs(g.roll)).toBeGreaterThan(0.8 * most)
		end
	end)

	it("slaps a card for yourself on below the screen, shows the arm, and never moves the gun", function()
		local p, g = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in ON_BODY do
			expect(ViewmodelCard.handAt(id, T.activate + ONTO.slap, false, p)).toBe(1)
			expect(ViewmodelCard.HOLD.y + p.y).toBeLessThan(-1.5) -- the card's own height is on top of it
			for _, at in steps(ONTO.shown, ONTO.leaves, 10) do
				expect(ViewmodelCard.handAt(id, T.activate + at, false, p)).toBeCloseTo(1, 5)
				expect(ViewmodelCard.HOLD.y + p.y).toBeGreaterThan(-0.3)
			end
			local last = 1
			for _, at in steps(ONTO.leaves, ONTO.back, 10) do
				local w = ViewmodelCard.handAt(id, T.activate + at, false, p)
				expect(w).toBeLessThan(last + 1e-6)
				last = w
			end
			expect(last).toBeCloseTo(0, 5)
			expect(ONTO.back).toBeLessThan(T.done - T.activate) -- the play ends with the hand back on the gun
			expect(ViewmodelCard.handAt(id, T.done - 1e-3, false, p)).toBeCloseTo(0, 5)
			for _, at in steps(0, T.done - T.activate, 60) do
				atRest(ViewmodelCard.gunAt(id, T.activate + at, g))
			end
		end
		expect(ONTO.leaves - ONTO.shown).toBeGreaterThan(0.1) -- three frames of a slow phone at least
	end)

	it("lets go of a thrown Curse while the hand still swings forward, two tenths in at the most", function()
		local p = ViewmodelMath.newPose()
		for _, id in { "ButterFingers", "SauceTrail", "MelonHead" } do
			local at = ViewmodelCard.LETS_GO[id]
			expect(at).toBeLessThanOrEqual(0.2)
			ViewmodelCard.handAt(id, T.activate + at, false, p)
			local far = p.z
			expect(far).toBeLessThan(-0.15) -- in front of the hold
			ViewmodelCard.handAt(id, T.activate + at - 0.03, false, p)
			expect(p.z).toBeGreaterThan(far + 0.05)
		end
		expect(ViewmodelCard.LETS_GO.BananaDrop).toBeNil() -- it still breaks in the hand
	end)

	it("drops the hand out of view from wherever the card's move ended", function()
		local p = ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			if table.find(THROWN, id) == nil then
				continue -- its hand is on the gun by then
			end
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

	it("keeps hand and gun still with no card's move, which a cut play carries on with", function()
		atRest(ViewmodelMath.sample(ViewmodelCard.move(nil).hand, 0.2, ViewmodelMath.newPose()))
		atRest(ViewmodelMath.sample(ViewmodelCard.move(nil).gun, 0.2, ViewmodelMath.newPose()))
	end)
end)

-- When CardFx breaks the card: it is gone from the hand by then.
local function gone(id: string): number
	if ViewmodelCard.ON_BODY[id] then
		return T.activate + ONTO.slap - CardPlayLook.BREAK
	end
	return T.activate
		+ (if ViewmodelCard.slams(id) then SLAM.hit - CardPlayLook.BREAK else ViewmodelCard.LETS_GO[id] or 0)
end
-- The narrowest field of view on the squarest screen, a tablet (CardFx draws the card at 0.8 on touch; the shift it adds
-- there is its own to keep clear), and wide ones. The hand only: the gun's sway comes on top (FOLLOW).
local SCREENS = {
	{ fov = 60, aspect = 4 / 3, size = 1 },
	{ fov = 70, aspect = 4 / 3, size = 0.8 },
	{ fov = 70, aspect = 16 / 9, size = 1 },
	{ fov = 110, aspect = 21 / 9, size = 1 },
}

local ARM_SCALE = Viewmodel.ARMS_SIZE * Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE
local GUNS = { "StarterPistol", "ChickenBlaster", "NoodleSniper" }
-- The left hand on `gun`, in the camera's axes, as the card's own gun move leaves it (stock R15 hand, no sway)
local function onGun(gun: string, moved: ViewmodelMath.Pose): CFrame
	local grip = ViewmodelArms.POSES[gun].Left.grip * CFrame.Angles(math.rad(90), 0, 0)
	return CFrame.new((Viewmodel.REST[gun] + Vector3.new(moved.x, moved.y, moved.z)) * Viewmodel.VIEW_SCALE)
		* CFrame.Angles(math.rad(moved.pitch), math.rad(moved.yaw), math.rad(moved.roll))
		* Viewmodel.REST_ROTATION
		* (grip.Rotation + grip.Position * Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE)
end
local STILL = ViewmodelMath.newPose()

-- Degrees between two orientations
local function turned(a: CFrame, b: CFrame): number
	local same = 0
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		same += a:VectorToWorldSpace(axis):Dot(b:VectorToWorldSpace(axis))
	end
	return math.deg(math.acos(math.clamp((same - 1) / 2, -1, 1)))
end

type Screen = { fov: number, aspect: number, size: number }

-- The drawn hand in the camera's axes, for a composed pose `weight` off `gun`, which its own motion has `moved`.
local function drawnHand(
	pose: ViewmodelMath.Pose,
	weight: number,
	screen: Screen,
	gun: string,
	moved: ViewmodelMath.Pose
): CFrame
	local seen = table.clone(pose)
	if screen.size < 1 then -- a touch screen
		seen.x += ViewmodelCard.TOUCH.x
		seen.y += ViewmodelCard.TOUCH.y
	end
	local hand = ViewmodelCard.place(seen, screen.fov, screen.aspect, Viewmodel.VIEW_SCALE)
	return ViewmodelCard.blend(onGun(gun, moved), onGun(gun, STILL), hand, weight, ViewmodelArms.POSES[gun].Left.lean)
end

-- The drawn card, in the same axes.
local function drawn(
	pose: ViewmodelMath.Pose,
	weight: number,
	screen: Screen,
	gun: string,
	moved: ViewmodelMath.Pose
): CFrame
	return ViewmodelCard.cardOn(drawnHand(pose, weight, screen, gun, moved), ARM_SCALE)
		* CFrame.new(0, ViewmodelCard.CARD.Y * (screen.size - 1) / 2, 0)
end

-- The point of the drawn card inside the crosshair box, if any, for a composed pose `weight` off the gun.
local function inBox(pose: ViewmodelMath.Pose, weight: number, gun: string, moved: ViewmodelMath.Pose): string?
	for _, screen in SCREENS do
		local card, size = drawn(pose, weight, screen, gun, moved), ViewmodelCard.CARD * screen.size
		local tan = math.tan(math.rad(screen.fov) / 2)
		local function seen(i: number, j: number): (number, number, boolean)
			local p = card * Vector3.new((i / 10 - 0.5) * size.X, (j / 10 - 0.5) * size.Y, 0)
			return p.X / (-p.Z * tan * screen.aspect), p.Y / (-p.Z * tan), p.Z < 0
		end
		-- All four corners in front of the camera and past the same side of the box: so is every point between them.
		-- (Behind the camera x and y change sign, so such a card is checked point by point.)
		local left, right, under, over = true, true, true, true
		for corner = 0, 3 do
			local x, y, ahead = seen(corner % 2 * 10, corner // 2 * 10)
			left, right = left and ahead and x <= -BOX_X, right and ahead and x >= BOX_X
			under, over = under and ahead and y <= -BOX_Y, over and ahead and y >= BOX_Y
		end
		if left or right or under or over then
			continue
		end
		for i = 0, 10 do
			for j = 0, 10 do
				local x, y = seen(i, j)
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
		local p, moved = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			for _, t in steps(T.pocket, gone(id), 80) do
				local weight = ViewmodelCard.handAt(id, t, false, p)
				ViewmodelCard.gunAt(id, t, moved)
				for _, gun in GUNS do
					local hit = inBox(p, weight, gun, moved)
					if hit then
						error(`{id} at {t} with the {gun}: the card reaches the crosshair box, {hit}`)
					end
				end
			end
		end
	end)

	it("keeps at least half of a slammed card in sight until it breaks on the gun", function()
		local p = ViewmodelMath.newPose()
		for _, gun in GUNS do
			for _, screen in SCREENS do
				for _, t in steps(T.up, gone("ExtraCrispy"), 60) do
					local weight = ViewmodelCard.handAt("ExtraCrispy", t, false, p)
					local middle = drawn(p, weight, screen, gun, STILL).Position
					local y = middle.Y / (-middle.Z * math.tan(math.rad(screen.fov) / 2))
					if y < -1 then
						error(
							`{gun} at {t}: the middle of the card is below the screen, {y}, field of view {screen.fov}`
						)
					end
				end
			end
		end
	end)

	it("keeps a second card's face out of the box on its way back from the first card's move", function()
		local hand, gun, p = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, id in CARD_IDS do
			for _, t in steps(T.activate, ends(id) - 1e-3, 48) do
				ViewmodelMath.clear(hand)
				ViewmodelMath.clear(gun)
				local t2 = ViewmodelCard.replayFrom(t, id)
				ViewmodelCard.jump(id, t, "Zoomies", t2, false, 0, hand, gun)
				for _, age in steps(0, ViewmodelCard.CARRY, 48) do
					local left = ViewmodelCard.carry(age)
					if ViewmodelCard.socketUp(t2 + age, hand, left) then
						local weight = ViewmodelCard.handAt("Zoomies", t2 + age, false, p)
						local hit = inBox(ViewmodelMath.add(p, hand, left), weight, "ChickenBlaster", STILL)
						if hit then
							error(`{id} replaced at {t}, {age} s later: {hit}`)
						end
					end
				end
			end
		end
	end)

	it("shows a second card's face at once while the first is still being shown", function()
		local hand, gun = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, t in steps(T.up, T.activate - 1e-3, 12) do
			ViewmodelMath.clear(hand)
			ViewmodelMath.clear(gun)
			local t2 = ViewmodelCard.replayFrom(t, "ThiccSkin")
			ViewmodelCard.jump("ThiccSkin", t, "Zoomies", t2, false, 0, hand, gun)
			for _, age in steps(0, ViewmodelCard.CARRY, 12) do
				expect(ViewmodelCard.socketUp(t2 + age, hand, ViewmodelCard.carry(age))).toBe(true)
			end
		end
	end)

	it("leans the hand back only on its way: not at the hold, not on the gun", function()
		local from, to = onGun("StarterPistol", STILL), ViewmodelCard.place(STILL, 70, 16 / 9, Viewmodel.VIEW_SCALE)
		local function off(weight: number): number
			local plain = ViewmodelCard.blend(from, from, to, weight)
			local leant = ViewmodelCard.blend(from, from, to, weight, 30)
			expect((leant.Position - plain.Position).Magnitude).toBeLessThan(1e-4) -- it turns in its place
			return turned(plain, leant)
		end
		expect(off(0)).toBeLessThan(0.1)
		expect(off(1)).toBeLessThan(0.1)
		expect(off(0.5)).toBeCloseTo(30, 1)
		expect(off(0.85)).toBeGreaterThan(20) -- before the card's corner is level with the crosshair box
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

	it("turns round a hand that is swinging at the gun, and starts afresh from one that has landed", function()
		local a, b = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, at in steps(SLAM.wind + 1e-3, SLAM.hit - 1e-3, 10) do
			local t = T.activate + at
			local again, cut = ViewmodelCard.replayFrom(t, "Zoomies"), ViewmodelCard.cutTo(t, "Zoomies")
			local weight = ViewmodelCard.handAt("Zoomies", t, false, a)
			-- 0.05 apart at most: a hand hardly off the hold keeps the new card up instead (the next check)
			expect(math.abs(ViewmodelCard.handAt("BananaDrop", again, false, b) - weight)).toBeLessThan(0.0501)
			expect(ViewmodelCard.handAt(ViewmodelCard.cutId("Zoomies", t), cut, false, b)).toBeCloseTo(weight, 4)
		end
		expect(ViewmodelCard.replayFrom(T.activate + SLAM.hit + 0.05, "Zoomies")).toBe(0)
		expect(ViewmodelCard.replayFrom(T.activate + SLAM.wind / 2, "Zoomies")).toBe(T.up)
	end)

	it("keeps a second card played during the swing on the screen", function()
		local hand, gun, p = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, at in steps(SLAM.wind, SLAM.hit, 26) do
			ViewmodelMath.clear(hand)
			ViewmodelMath.clear(gun)
			local t = T.activate + at
			local t2 = ViewmodelCard.replayFrom(t, "Zoomies")
			ViewmodelCard.jump("Zoomies", t, "Zoomies", t2, false, 0, hand, gun)
			for _, age in steps(0, 0.3, 60) do
				local left = ViewmodelCard.carry(age)
				if ViewmodelCard.socketUp(t2 + age, hand, left) then
					local weight = ViewmodelCard.handAt("Zoomies", t2 + age, false, p)
					ViewmodelMath.add(p, hand, left)
					for _, screen in SCREENS do
						local card = drawn(p, weight, screen, "ChickenBlaster", STILL)
						for _, x in { -0.5, 0.5 } do
							local corner = card * Vector3.new(x * ViewmodelCard.CARD.X, ViewmodelCard.CARD.Y / 2, 0)
							local y = corner.Y / (-corner.Z * math.tan(math.rad(screen.fov) / 2))
							if y > 0.9 then
								error(`replaced {at} s into the slam, {age} s later: the card's top is at {y}`)
							end
						end
					end
				end
			end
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
	it("is up from the pocket until the release", function()
		expect(ViewmodelCard.socketUp(-0.01)).toBe(false)
		expect(ViewmodelCard.socketUp(T.pocket - 0.01)).toBe(false)
		expect(ViewmodelCard.socketUp(T.pocket)).toBe(true)
		expect(ViewmodelCard.socketUp(T.up)).toBe(true)
		expect(ViewmodelCard.socketUp(T.activate + 0.1)).toBe(true)
		expect(ViewmodelCard.socketUp(T.release + 0.01)).toBe(false)
	end)

	it("waits until the hand is back from the gun when a jump is still pulling it right", function()
		local carried = ViewmodelMath.newPose()
		carried.x = 0.8
		expect(ViewmodelCard.socketUp(T.up, carried, 1)).toBe(false)
		expect(ViewmodelCard.socketUp(T.up, carried, 0.01)).toBe(true)
		carried.x, carried.roll = -0.2, -30
		expect(ViewmodelCard.socketUp(T.up, carried, 1)).toBe(false) -- leaning right, its top is near the crosshair
		expect(ViewmodelCard.socketUp(T.up, carried, 0.4)).toBe(true)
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
		local move = ViewmodelCard.MOVES.BananaDrop
		local t = T.activate + 0.2
		local w = ViewmodelCard.handAt("BananaDrop", t, false, p)
		expect(w).toBe(ViewmodelCard.pull(t, false, a))
		ViewmodelMath.sample(move.hand, 0.2, g)
		local late = ViewmodelMath.sample(move.hand, 0.2 - 1 / 40, ViewmodelMath.newPose()) -- the wrist follows the arm
		g.pitch, g.yaw, g.roll = late.pitch, late.yaw, late.roll
		ViewmodelMath.add(a, g)
		for _, f in FIELDS do
			expect((p :: any)[f]).toBeCloseTo((a :: any)[f], 6)
		end
		ViewmodelCard.gunAt("BananaDrop", t, p)
		ViewmodelMath.sample(move.gun, 0.2, g)
		for _, f in FIELDS do
			expect((p :: any)[f]).toBeCloseTo((g :: any)[f], 6)
		end
		atRest(ViewmodelCard.gunAt("BananaDrop", T.activate - 0.1, p))
		atRest(ViewmodelCard.gunAt("BananaDrop", T.done + 0.1, p))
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
			for _, t in steps(T.activate, ends(id) - 1e-3, 8) do
				ViewmodelCard.handAt(id, t, false, h0)
				ViewmodelCard.gunAt(id, t, g0)
				local jumps: { { id: string, t: number } } = {
					{ id = ViewmodelCard.cutId(id, t) :: any, t = ViewmodelCard.cutTo(t, id) },
					{ id = "Zoomies", t = ViewmodelCard.replayFrom(t, id) },
				}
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
			local t2 = ViewmodelCard.replayFrom(t, id)
			ViewmodelCard.jump(id, t, "Zoomies", t2, false, 0, hand, gun)
			local age = 0.03
			local h0, g0 = after("Zoomies", t2, age, hand, gun)
			local cut = ViewmodelCard.cutTo(t2 + age, "Zoomies")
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
			local cut, cutId = ViewmodelCard.cutTo(t, id), ViewmodelCard.cutId(id, t)
			ViewmodelCard.jump(id, t, cutId, cut, false, 0, hand, gun)
			for _, age in steps(0, T.sunk - T.release, 12) do
				ViewmodelCard.handAt(cutId, cut + age, false, p)
				ViewmodelMath.add(p, hand, ViewmodelCard.carry(age))
				expect(math.abs(p.x)).toBeLessThan(0.06)
			end
		end
		expect(ViewmodelCard.cutId("BananaDrop", T.activate + 0.1)).toBe("BananaDrop") -- under way: it goes on from there
	end)
end)

-- A skin's left hand and forearm, measured in its file (Forge; six of the seven are the same within 0.02 studs)
local HAND_TALL, HAND_WRIST = 0.594, Vector3.new(0.012, 0.252, 0.083)
local ARM_WRIST, ARM_ELBOW = Vector3.new(-0.074, -0.26, -0.034), Vector3.new(0.028, 0.066, 0.05)
local SLEEVE_TALL, SLEEVE_WIDE = 0.62, 0.8 -- the bubble sleeve, bubbles included

describe("ViewmodelCard arm and readability gates", function()
	it("shows the whole sleeve on a phone, big enough to read, under the health bar and beside the strip", function()
		local p = ViewmodelMath.newPose()
		for _, screen in { { fov = 70, aspect = 2.17, size = 0.8 }, { fov = 70, aspect = 16 / 9, size = 0.8 } } do
			local tan = math.tan(math.rad(screen.fov) / 2)
			for _, at in steps(ONTO.shown, ONTO.leaves, 6) do
				local weight = ViewmodelCard.handAt("BubbleWrapArmor", T.activate + at, false, p)
				local hand = drawnHand(p, weight, screen, "StarterPistol", STILL)
				local lower = hand
					* CFrame.new(HAND_WRIST * ARM_SCALE)
					* ViewmodelCard.WRIST
					* CFrame.new(ARM_WRIST * ARM_SCALE):Inverse()
				local along = lower:VectorToWorldSpace((ARM_WRIST - ARM_ELBOW).Unit) * SLEEVE_TALL / 2 * ARM_SCALE
				local function y(spot: Vector3): number
					return spot.Y / (-spot.Z * tan)
				end
				local fist = math.max(
					y(hand * Vector3.new(0, HAND_TALL / 2 * ARM_SCALE, 0)),
					y(hand * Vector3.new(0, -HAND_TALL / 2 * ARM_SCALE, 0))
				)
				expect(fist).toBeLessThan(0.12) -- the health bar's lower edge on the Galaxy A06
				local middle, wide = lower.Position, SLEEVE_WIDE / 2 * ARM_SCALE
				expect(y(middle + along) - y(middle - along)).toBeGreaterThan(0.36) -- 18% of the screen's height
				expect(y(middle - along)).toBeGreaterThan(-1)
				expect((middle.X + wide) / (-middle.Z * tan * screen.aspect)).toBeLessThan(-0.16)
			end
		end
	end)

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

	it("never flips the drawn hand in the swing onto the gun, whichever way a dodge rolls the gun", function()
		local p, moved = ViewmodelMath.newPose(), ViewmodelMath.newPose()
		for _, play in { { id = "Zoomies", till = SLAM.hit }, { id = "ThiccSkin", till = ONTO.back } } do
			for _, turnedBy in { 1, -1, 2, -2, 3, -3 } do
				local gun, side = GUNS[math.abs(turnedBy)], math.sign(turnedBy)
				moved.roll = side * ViewmodelMath.tuning(gun).limit.roll
				local last: CFrame? = nil
				for i = 0, math.ceil(play.till * 240) do
					local at = i / 240
					local weight = ViewmodelCard.handAt(play.id, T.activate + at, false, p)
					local hand = drawnHand(p, weight, SCREENS[3], gun, moved)
					if last then
						local turn = turned(last, hand)
						if turn > 25 then
							error(
								`{play.id}, {gun} rolled {moved.roll}: the hand turns {turn} degrees in one step, {at} s in`
							)
						end
					end
					last = hand
				end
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
