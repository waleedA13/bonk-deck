--!strict
-- How much of a reload the gun on screen plays: all of it while it has the off hand, only the gun's own move at half
-- size once a card or a swap took the hand, and nothing jumps when it is called off.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ReloadPlay = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ReloadPlay)
local ViewmodelMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelMath)
local ViewmodelReload = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelReload)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }
local FRAME = 1 / 60
local GUN, OTHER = "ChickenBlaster", "NoodleSniper"

-- A gun on screen: `frame` is one frame `dt` long, with the reload at `alpha`. A card or a swap back are `change`s.
local function newView(id: string)
	local play = ReloadPlay.new()
	local view =
		{ play = play, id = id, seconds = ViewmodelReload.of(id).base, free = true, again = false, changed = false }
	function view.frame(alpha: number?, dt: number?): ViewmodelMath.Pose
		ReloadPlay.step(play, {
			id = view.id,
			dt = dt or FRAME,
			alpha = alpha,
			seconds = view.seconds,
			free = view.free,
			again = view.again,
			changed = view.changed,
		})
		return ReloadPlay.pose(play, false, 70, ViewmodelMath.newPose())
	end
	return view
end

local function apart(a: ViewmodelMath.Pose, b: ViewmodelMath.Pose, share: number?): number
	local sum = 0
	for _, f in FIELDS do
		sum += math.abs((a :: any)[f] - (b :: any)[f] * (share or 1))
	end
	return sum
end

local function keysAt(id: string, t: number): ViewmodelMath.Pose
	return ViewmodelReload.gun(ViewmodelReload.of(id), t, false, ViewmodelMath.newPose())
end

describe("ReloadPlay", function()
	it("does nothing while the gun isn't reloading", function()
		local view = newView(GUN)
		expect(apart(view.frame(nil), ViewmodelMath.newPose())).toBe(0)
		expect(view.play.hand).toBe(0)
		expect(view.play.gun).toBe(0)
	end)

	it("plays a reload whole from its first frame, with its own keys", function()
		local view = newView(GUN)
		for _, alpha in { 0, 0.2, 0.5, 0.9 } do
			local p = view.frame(alpha)
			expect(view.play.t).toBeCloseTo(alpha, 6)
			expect(view.play.hand).toBe(1)
			expect(apart(p, keysAt(GUN, alpha))).toBeLessThan(1e-9)
		end
	end)

	it("lets go of the hand for a card, keeps the gun's move at half size, and never takes the hand back", function()
		local view = newView(GUN)
		view.frame(0.3)
		view.free = false
		local last, p = view.frame(0.31), nil
		for i = 1, 6 do
			p = view.frame(0.31 + i * 0.01)
			expect(math.abs(p.yaw - last.yaw)).toBeLessThan(12) -- it eases to half, it doesn't snap there
			last = p
		end
		expect(view.play.hand).toBe(0)
		expect(apart(last, keysAt(GUN, view.play.t), 0.5)).toBeLessThan(1e-9)
		view.free = true -- the card is played, the reload runs on
		view.frame(0.6)
		expect(view.play.hand).toBe(0)
		expect(view.play.gun).toBeCloseTo(0.5, 6)
	end)

	it("plays only the gun's move when a card already has the hand as the reload starts", function()
		local view = newView(GUN)
		view.free = false
		view.frame(0)
		view.free = true
		for i = 1, 10 do
			view.frame(i * 0.05)
		end
		expect(view.play.hand).toBe(0)
		expect(view.play.gun).toBeCloseTo(0.5, 6)
	end)

	it("stands still where it was while its gun is put away, and lets go of the hand", function()
		local view = newView(GUN)
		view.frame(0.4)
		local t = view.play.t
		view.frame(nil)
		expect(view.play.t).toBe(t)
		expect(view.play.hand).toBeGreaterThan(0.5)
		for _ = 1, 5 do
			view.frame(nil)
		end
		expect(view.play.hand).toBe(0)
		expect(view.play.gun).toBe(0)
	end)

	it("picks a reload up again at half size when its gun is drawn in the middle of it", function()
		local view = newView(GUN)
		view.frame(0.3)
		view.frame(nil)
		view.id = OTHER
		view.frame(nil)
		view.id, view.again = GUN, true
		view.frame(0.6)
		for i = 1, 8 do
			view.frame(0.6 + i * 0.01)
		end
		expect(view.play.hand).toBe(0)
		expect(view.play.gun).toBeCloseTo(0.5, 6)
		-- The next one is a new reload
		view.again = false
		view.frame(nil)
		view.frame(0)
		expect(view.play.hand).toBe(1)
	end)

	it("starts over for a new reload, also straight after the last one", function()
		local view = newView(GUN)
		view.free = false
		view.frame(0.95)
		view.free = true
		view.frame(0.02)
		expect(view.play.hand).toBe(1)
		expect(view.play.gun).toBe(1)
	end)

	it("eases home when the server calls the reload off, instead of snapping", function()
		local view = newView(GUN)
		local last = view.frame(0.3)
		for _ = 1, 6 do
			local p = view.frame(nil)
			expect(math.abs(p.yaw - last.yaw)).toBeLessThan(15)
			last = p
		end
		expect(apart(last, ViewmodelMath.newPose())).toBeLessThan(1e-9)
	end)

	it("hops once when the reload ends by itself, and not when it is called off", function()
		local view = newView("StarterPistol")
		view.frame(0.99)
		local ready = ViewmodelReload.of("StarterPistol").ready
		expect(apart(view.frame(nil), ViewmodelMath.newPose())).toBeLessThan(1e-9) -- starts from rest
		local top = 0
		for _ = 1, 12 do
			top = math.max(top, view.frame(nil).y)
		end
		expect(top).toBeGreaterThan(0.03)
		expect(top).toBeLessThanOrEqual((ready[2].y :: number) + 1e-9)
		expect(apart(view.frame(nil), ViewmodelMath.newPose())).toBeLessThan(1e-9)

		view.frame(0.5)
		for _ = 1, 12 do
			top = view.frame(nil).y
		end
		expect(math.abs(top)).toBeLessThan(1e-9)
	end)

	it("forgets everything when another gun comes up or the gun was hidden", function()
		local view = newView(GUN)
		view.frame(0.5)
		view.id = OTHER
		expect(apart(view.frame(nil), ViewmodelMath.newPose())).toBeLessThan(1e-9)
		expect(view.play.hand).toBe(0)
		view.frame(0.4)
		ReloadPlay.rest(view.play)
		expect(apart(view.frame(nil), ViewmodelMath.newPose())).toBeLessThan(1e-9)
	end)

	it("sits lower in a wide view, by as much of the reload as shows", function()
		local view = newView(GUN)
		view.frame(0.5)
		local out = ViewmodelMath.newPose()
		local at70 = ReloadPlay.pose(view.play, false, 70, out).y
		local at110 = ReloadPlay.pose(view.play, false, 110, out).y
		expect(at70 - at110).toBeCloseTo(ViewmodelReload.low(GUN, 0.5, 110), 6)
		expect(at70 - at110).toBeGreaterThan(0.1)
	end)

	it("leaves the toss out of a reload that starts while a card has changed the gun", function()
		local view = newView("StarterPistol")
		view.frame(0)
		expect(view.play.reload.toss ~= nil).toBe(true)
		view.changed = true -- after the two versions have parted: this reload goes on as it began
		view.frame(0.5)
		expect(view.play.reload.toss ~= nil).toBe(true)
		view.frame(nil)
		view.frame(0)
		expect(view.play.reload.toss).toBeNil()
		view.changed = false
		view.frame(0.4)
		expect(view.play.reload.toss).toBeNil()
		view.frame(0)
		expect(view.play.reload.toss ~= nil).toBe(true)
	end)

	it("leaves the toss out also when the look comes back on a few frames into the reload", function()
		-- A card's look goes back on the gun a frame after a swap brings it up, and R works during the swap
		local view = newView("StarterPistol")
		local before = view.frame(0.02)
		expect(view.play.reload.toss ~= nil).toBe(true)
		view.changed = true
		local after = view.frame(0.02)
		expect(view.play.reload.toss).toBeNil()
		expect(apart(before, after)).toBeLessThan(1e-9)
	end)

	it("remembers when the hand let go, and how far the reload was", function()
		local view = newView("StarterPistol")
		view.frame(0.55)
		expect(view.play.letGo).toBeNil()
		expect(view.play.at).toBe(0.55)
		view.free = false
		view.frame(0.57)
		view.frame(0.59)
		expect(view.play.letGo).toBeCloseTo(0.55, 6)
		view.frame(nil)
		expect(view.play.at).toBe(0.59) -- what flies stands still with the gun
		expect(view.play.seconds).toBe(view.seconds)
		view.free = true
		view.frame(0)
		expect(view.play.letGo).toBeNil()
	end)
end)
