--!strict
-- The Noodle Sniper's scope over time (#312): the zoom, the darkening, the bonk between shots, reloads and what ends it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ScopeTiming = require(StarterPlayer.StarterPlayerScripts.Client.Weapons.ScopeTiming)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SNIPER = WeaponConfig.Weapons.NoodleSniper
local WAIT = 1 / SNIPER.FireRate -- 1.25 s
local WAIT_ONE_CARD = WAIT / 1.3 -- Finger Guns: 0.96 s
local WAIT_TWO_CARDS = WAIT / (1.3 * 1.25) -- and Spam Clicker: 0.77 s
local RELOAD = SNIPER.ReloadTime -- 2.2 s
local FAST_RELOAD = RELOAD / 2 -- Fast Hands: 1.1 s
local START = 1.8e9 -- about what GetServerTimeNow says, so rounding is as coarse as in the game
local SLACK = 1e-5
local FRAME_RATES = { 20, 30, 60, 144, 240 }

type Game = {
	scope: ScopeTiming.Scope,
	now: number,
	fps: number,
	reloadEndsAt: number,
	reloadSeconds: number,
	calm: boolean,
}

local function newGame(fps: number?): Game
	return {
		scope = ScopeTiming.new(),
		now = START,
		fps = fps or 60,
		reloadEndsAt = 0,
		reloadSeconds = RELOAD,
		calm = false,
	}
end

-- Draws frames for `seconds`, and shows each one to `watch` with its time since the start of this run.
local function run(g: Game, seconds: number, watch: ((number) -> ())?)
	local from = g.now
	for frame = 1, math.round(seconds * g.fps) do
		g.now = from + frame / g.fps
		ScopeTiming.step(g.scope, g.now, 1 / g.fps, g.reloadEndsAt, g.reloadSeconds, g.calm)
		if watch then
			watch(frame / g.fps)
		end
	end
end

local function scopedGame(fps: number?): Game
	local g = newGame(fps)
	ScopeTiming.press(g.scope)
	run(g, 1)
	return g
end

local function aim(scope: ScopeTiming.Scope, down: boolean)
	if down then
		ScopeTiming.press(scope)
	else
		ScopeTiming.release(scope)
	end
end

local function reload(g: Game, seconds: number)
	g.reloadEndsAt = g.now + seconds
	g.reloadSeconds = seconds
end

local function expectNormalView(scope: ScopeTiming.Scope)
	expect(scope.amount).toBe(0)
	expect(scope.zoom).toBe(0)
	expect(scope.dark).toBe(0)
	expect(scope.lid).toBe(0)
	expect(scope.blink).toBe(0)
	expect(scope.bonk).toBeNil()
	expect(ScopeTiming.fieldOfView(scope, 70, 35)).toBe(70)
end

describe("ScopeTiming zoom", function()
	it("starts at the normal view", function()
		expectNormalView(ScopeTiming.new())
	end)

	it("moves on the first frame of the press and lands on the scope's view after 0.12 s", function()
		local g = newGame()
		ScopeTiming.press(g.scope)
		run(g, 1 / 60)
		expect(ScopeTiming.fieldOfView(g.scope, 70, 35)).toBeLessThan(65)
		expect(g.scope.zoom).toBeLessThan(1)
		run(g, 0.05)
		expect(g.scope.amount).toBeLessThan(1)
		run(g, 0.12 - 0.05)
		expect(g.scope.amount).toBe(1)
		expect(ScopeTiming.fieldOfView(g.scope, 70, 35)).toBe(35)
		expect(ScopeTiming.fieldOfView(g.scope, 110, 35)).toBe(35)
	end)

	it("lets go in 0.12 s", function()
		local g = scopedGame()
		expect(g.scope.zoom).toBe(1)
		ScopeTiming.release(g.scope)
		run(g, 0.05)
		expect(g.scope.amount).toBeGreaterThan(0.4)
		run(g, 0.12 - 0.05 + 1 / 60)
		expect(g.scope.amount).toBe(0)
		expect(ScopeTiming.fieldOfView(g.scope, 70, 35)).toBe(70)
	end)

	it("turns round from wherever it is, never faster than it starts, and is there after 0.12 s", function()
		for _, fps in FRAME_RATES do
			local start = newGame(fps)
			ScopeTiming.press(start.scope)
			run(start, 1 / fps)
			local most = start.scope.zoom + SLACK -- the first frame of a press from rest
			for held = 1, math.ceil(0.12 * fps) do
				for _, from in { newGame(fps), scopedGame(fps) } do
					local scope = from.scope
					local last = scope.zoom
					local function watch()
						expect(math.abs(scope.zoom - last)).toBeLessThanOrEqual(most)
						last = scope.zoom
					end
					local wasUp = last == 1
					aim(scope, not wasUp)
					run(from, held / fps, watch)
					aim(scope, wasUp)
					run(from, math.ceil(0.12 * fps) / fps, watch)
					expect(scope.zoom).toBe(if wasUp then 1 else 0)
					expect(scope.amount).toBe(if wasUp then 1 else 0)
				end
			end
		end
	end)

	it("is never past either end, also after a hitch", function()
		local g = newGame(2)
		ScopeTiming.press(g.scope)
		run(g, 0.5)
		expect(g.scope.zoom).toBe(1)
		expect(g.scope.amount).toBe(1)
		ScopeTiming.release(g.scope)
		run(g, 0.5)
		expect(g.scope.zoom).toBe(0)
		expect(g.scope.amount).toBe(0)
	end)
end)

describe("ScopeTiming darkening", function()
	it("starts 0.1 s after the ring has closed and takes 0.25 s to 45%", function()
		local g = newGame(144)
		ScopeTiming.press(g.scope)
		run(g, 0.12 + 0.1)
		expect(g.scope.dark).toBe(0)
		run(g, 0.125)
		expect(g.scope.dark).toBeGreaterThan(0.45 * 0.4)
		expect(g.scope.dark).toBeLessThan(0.45 * 0.6)
		run(g, 0.125 + 2 / 144)
		expect(g.scope.dark).toBeCloseTo(0.45, 6)
		run(g, 1)
		expect(g.scope.dark).toBeCloseTo(0.45, 6)
	end)

	it("never shows on quick taps", function()
		local g = newGame()
		for _ = 1, 4 do
			ScopeTiming.press(g.scope)
			run(g, 0.2, function()
				expect(g.scope.dark).toBe(0)
			end)
			ScopeTiming.release(g.scope)
			run(g, 0.1, function()
				expect(g.scope.dark).toBe(0)
			end)
		end
	end)

	it("is gone when the view is back to normal", function()
		local g = scopedGame()
		expect(g.scope.dark).toBeGreaterThan(0.3)
		ScopeTiming.release(g.scope)
		run(g, 0.12 + 1 / 60)
		expect(g.scope.dark).toBe(0)
	end)
end)

describe("ScopeTiming after a shot, aim held", function()
	it("drops out, bonks and is back 0.15 s before the next shot, with and without a fire rate card", function()
		for _, wait in { WAIT, WAIT_ONE_CARD, 0.8 } do
			for _, fps in FRAME_RATES do
				local g = scopedGame(fps)
				ScopeTiming.shot(g.scope, g.now, wait)
				local lowest, bonked, lastBonk = 1, 0, 0
				run(g, wait + 0.5, function(t)
					lowest = math.min(lowest, g.scope.zoom)
					local bonk = g.scope.bonk
					if bonk then
						expect(bonk).toBeGreaterThanOrEqual(lastBonk)
						expect(bonk).toBeLessThanOrEqual(1)
						bonked += 1
						lastBonk = bonk
					end
					if t >= wait - 0.15 - SLACK then
						expect(g.scope.amount).toBe(1)
						expect(g.scope.zoom).toBe(1)
						expect(g.scope.bonk).toBeNil()
					end
				end)
				expect(lowest).toBe(0)
				expect(bonked / fps).toBeGreaterThan(0.3)
				expect(lastBonk).toBeGreaterThan(0.8)
			end
		end
	end)

	it("bonks only while the view is all the way out", function()
		local g = scopedGame(144)
		ScopeTiming.shot(g.scope, g.now, WAIT)
		local seen = 0
		run(g, WAIT, function()
			if g.scope.bonk and g.scope.bonk > 0 then
				seen += 1
				expect(g.scope.amount).toBeLessThan(0.1)
			end
		end)
		expect(seen).toBeGreaterThan(0)
	end)

	it("stays zoomed in under 0.8 s, and only the lid blinks", function()
		expect(WAIT_TWO_CARDS).toBeLessThan(0.8)
		local g = scopedGame()
		ScopeTiming.shot(g.scope, g.now, WAIT_TWO_CARDS)
		local widest = 0
		run(g, WAIT_TWO_CARDS, function(t)
			widest = math.max(widest, g.scope.blink)
			expect(g.scope.zoom).toBe(1)
			expect(g.scope.amount).toBe(1)
			expect(g.scope.bonk).toBeNil()
			expect(g.scope.blink).toBeLessThanOrEqual(1)
			if t >= 0.25 then
				expect(g.scope.blink).toBeCloseTo(0, 6)
			elseif t < 0.22 then
				expect(g.scope.blink).toBeGreaterThan(0)
			end
		end)
		expect(widest).toBeGreaterThan(0.8)
	end)

	it("does nothing for a shot from the hip, and a press after it zooms in at once", function()
		local g = newGame()
		ScopeTiming.shot(g.scope, g.now, WAIT)
		run(g, 0.3, function()
			expectNormalView(g.scope)
		end)
		ScopeTiming.press(g.scope)
		run(g, 0.15)
		expect(g.scope.amount).toBe(1)
	end)

	it("stays out when aim is let go during the bonk, and the bonk plays on", function()
		local g = scopedGame()
		ScopeTiming.shot(g.scope, g.now, WAIT)
		run(g, 0.4)
		ScopeTiming.release(g.scope)
		run(g, 0.2)
		expect(g.scope.bonk).toBeGreaterThan(0.4)
		run(g, WAIT)
		expectNormalView(g.scope)
	end)

	it("zooms in at once when aim is pressed again during the bonk", function()
		local g = scopedGame()
		ScopeTiming.shot(g.scope, g.now, WAIT)
		run(g, 0.4)
		ScopeTiming.release(g.scope)
		ScopeTiming.press(g.scope)
		run(g, 0.15)
		expect(g.scope.amount).toBe(1)
		run(g, 0.1, function()
			expect(g.scope.amount).toBe(1)
			expect(g.scope.bonk).toBeNil() -- no fist over the closed ring
		end)
		ScopeTiming.release(g.scope)
		run(g, 0.1, function()
			expect(g.scope.bonk).toBeNil() -- and it doesn't come back half way
		end)
	end)

	it("decides between the bonk and the blink at 0.8 s", function()
		local short, long = scopedGame(), scopedGame()
		ScopeTiming.shot(short.scope, short.now, 0.79)
		ScopeTiming.shot(long.scope, long.now, 0.8)
		run(short, 0.2)
		run(long, 0.2)
		expect(short.scope.amount).toBe(1)
		expect(long.scope.amount).toBe(0)
	end)

	it("drops out for a shot in the frame the reload is called off", function()
		local g = scopedGame()
		reload(g, RELOAD)
		run(g, RELOAD - 0.05)
		g.reloadEndsAt = 0 -- the server says it is over a little before our own clock does
		ScopeTiming.shot(g.scope, g.now, WAIT)
		run(g, 0.3)
		expect(g.scope.amount).toBe(0)
		expect(g.scope.bonk).toBeGreaterThan(0)
	end)

	it("comes back for a shot with a short wait in the frame a reload is called off", function()
		local g = scopedGame()
		reload(g, RELOAD)
		run(g, 0.5)
		g.reloadEndsAt = 0
		ScopeTiming.shot(g.scope, g.now, 0.5)
		run(g, 0.15)
		expect(g.scope.amount).toBe(1)
	end)

	it("is back in time for every shot of a magazine fired as fast as it goes", function()
		local g = scopedGame()
		for _ = 1, SNIPER.MagSize - 1 do
			ScopeTiming.shot(g.scope, g.now, WAIT)
			run(g, WAIT)
			expect(g.scope.zoom).toBe(1)
		end
	end)
end)

describe("ScopeTiming reload, aim held", function()
	it("zooms out for a normal reload and is back 0.15 s before the next shot", function()
		for _, seconds in { RELOAD, RELOAD * 2, RELOAD * 1.15 } do
			for _, fps in FRAME_RATES do
				local g = scopedGame(fps)
				reload(g, seconds)
				local out = 0
				run(g, seconds + 0.5, function(t)
					out += if g.scope.amount == 0 then 1 / fps else 0
					expect(g.scope.lid).toBe(0)
					if t >= seconds - 0.15 - SLACK then
						expect(g.scope.amount).toBe(1)
						expect(g.scope.zoom).toBe(1)
					end
				end)
				expect(out).toBeGreaterThan(seconds - 0.6)
			end
		end
	end)

	it("shows the reload and no bonk after the last noodle", function()
		local g = scopedGame()
		ScopeTiming.shot(g.scope, g.now, WAIT)
		reload(g, RELOAD)
		run(g, RELOAD - 0.3, function(t)
			expect(g.scope.bonk).toBeNil()
			if t > 0.15 then
				expect(g.scope.amount).toBe(0)
			end
		end)
	end)

	it("stays zoomed in with Fast Hands, the lid down and the line filling", function()
		local g = scopedGame()
		ScopeTiming.shot(g.scope, g.now, WAIT)
		reload(g, FAST_RELOAD)
		local last = 0
		run(g, FAST_RELOAD - 0.05, function(t)
			expect(g.scope.zoom).toBe(1)
			expect(g.scope.amount).toBe(1)
			expect(g.scope.bonk).toBeNil()
			expect(g.scope.reload).toBeCloseTo(t / FAST_RELOAD, 1)
			expect(g.scope.reload).toBeGreaterThanOrEqual(last)
			last = g.scope.reload :: number
			if t > 0.2 then
				expect(g.scope.lid).toBe(1)
			end
		end)
		run(g, 0.2)
		expect(g.scope.reload).toBeNil()
		expect(g.scope.lid).toBe(0)
		expect(g.scope.zoom).toBe(1)
	end)

	it("zooms in at once when aim is pressed in the middle of a reload, and stays", function()
		local g = newGame()
		reload(g, RELOAD)
		run(g, 0.5)
		ScopeTiming.press(g.scope)
		run(g, 0.2)
		run(g, RELOAD - 0.8, function()
			expect(g.scope.amount).toBe(1)
			expect(g.scope.lid).toBe(1)
			expect(g.scope.reload).never.toBeNil()
		end)
	end)

	it("decides between staying in and zooming out at 1.65 s", function()
		local short, long = scopedGame(), scopedGame()
		reload(short, 1.6)
		reload(long, 1.7)
		run(short, 0.3)
		run(long, 0.3)
		expect(short.scope.amount).toBe(1)
		expect(long.scope.amount).toBe(0)
	end)

	it("stays zoomed in when a short reload turns out to be long", function()
		local g = scopedGame()
		reload(g, FAST_RELOAD)
		run(g, 0.2)
		g.reloadEndsAt += FAST_RELOAD -- Butter Fingers landed while the last shot was on its way
		run(g, FAST_RELOAD * 2 - 0.3, function()
			expect(g.scope.amount).toBe(1)
			expect(g.scope.lid).toBeGreaterThan(0)
		end)
	end)

	it("puts the lid down when aim is pressed again after the view went out for the reload", function()
		local g = scopedGame()
		reload(g, RELOAD)
		run(g, 0.5)
		expect(g.scope.lid).toBe(0)
		ScopeTiming.release(g.scope)
		ScopeTiming.press(g.scope)
		run(g, 0.3)
		expect(g.scope.amount).toBe(1)
		expect(g.scope.lid).toBe(1)
	end)

	it("shows how far the reload really is when the gun comes back in the middle of it", function()
		local g = scopedGame()
		reload(g, RELOAD)
		local endsAt = g.reloadEndsAt
		run(g, 0.3)
		ScopeTiming.swapped(g.scope)
		g.reloadEndsAt = g.now + 1.3 -- the other gun is reloading too
		g.reloadSeconds = 1.3
		run(g, 0.65)
		expect(g.scope.reload).toBeCloseTo(0.5, 2)
		ScopeTiming.swapped(g.scope)
		g.reloadEndsAt = endsAt
		g.reloadSeconds = RELOAD
		ScopeTiming.press(g.scope)
		run(g, 0.2)
		expect(g.scope.reload).toBeCloseTo((0.3 + 0.65 + 0.2) / RELOAD, 2)
	end)

	it("follows the server's end when it comes later, and the line never runs back", function()
		local g = scopedGame()
		reload(g, RELOAD)
		local last = 0
		local function watch()
			expect(g.scope.reload).toBeGreaterThanOrEqual(last)
			last = g.scope.reload :: number
		end
		run(g, 0.2, watch)
		g.reloadEndsAt += 0.4
		run(g, RELOAD - 0.2 - 0.05, watch)
		expect(g.scope.amount).toBe(0)
		run(g, 0.3, watch)
		expect(g.scope.amount).toBe(1)
	end)

	it("does not drop out again when the end moves after the view came back", function()
		local g = scopedGame()
		reload(g, RELOAD)
		run(g, RELOAD - 0.1)
		expect(g.scope.amount).toBe(1)
		g.reloadEndsAt += 0.6
		run(g, 1, function()
			expect(g.scope.amount).toBe(1)
		end)
	end)

	it("comes back when the server never started the reload", function()
		local g = scopedGame()
		reload(g, RELOAD)
		run(g, 0.5)
		g.reloadEndsAt = 0
		run(g, 0.15)
		expect(g.scope.amount).toBe(1)
		expect(g.scope.reload).toBeNil()
	end)

	it("goes from the bonk into a reload started by hand without coming up in between", function()
		local g = scopedGame()
		ScopeTiming.shot(g.scope, g.now, WAIT)
		run(g, 0.3)
		reload(g, RELOAD)
		run(g, RELOAD - 0.3, function()
			expect(g.scope.amount).toBe(0)
			expect(g.scope.bonk).toBeNil()
		end)
		run(g, 0.3)
		expect(g.scope.amount).toBe(1)
	end)
end)

describe("ScopeTiming ends", function()
	-- Every state the scope can be in when something ends it.
	local function states(): { [string]: Game }
		local closing = newGame()
		ScopeTiming.press(closing.scope)
		run(closing, 0.05)
		local bonking = scopedGame()
		ScopeTiming.shot(bonking.scope, bonking.now, WAIT)
		run(bonking, 0.5)
		local blinking = scopedGame()
		ScopeTiming.shot(blinking.scope, blinking.now, WAIT_TWO_CARDS)
		run(blinking, 0.05)
		local reloading = scopedGame()
		reload(reloading, RELOAD)
		run(reloading, 0.5)
		local fast = scopedGame()
		reload(fast, FAST_RELOAD)
		run(fast, 0.5)
		return {
			closing = closing,
			up = scopedGame(),
			bonking = bonking,
			blinking = blinking,
			reloading = reloading,
			fast = fast,
		}
	end

	it("at once on a knockout or a round start, and needs a new press", function()
		for _, g in states() do
			ScopeTiming.stop(g.scope)
			expectNormalView(g.scope)
			expect(g.scope.reload).toBeNil()
			g.reloadEndsAt = 0
			run(g, 3, function()
				expectNormalView(g.scope)
			end)
			ScopeTiming.press(g.scope)
			run(g, 0.15)
			expect(g.scope.amount).toBe(1)
		end
	end)

	it("in 0.12 s on a swap, and needs a new press", function()
		for _, g in states() do
			ScopeTiming.swapped(g.scope)
			expect(g.scope.bonk).toBeNil()
			expect(g.scope.reload).toBeNil()
			g.reloadEndsAt = 0
			run(g, 0.12 + 1 / 60)
			expectNormalView(g.scope)
			run(g, 3, function()
				expectNormalView(g.scope)
			end)
			ScopeTiming.press(g.scope)
			run(g, 0.15)
			expect(g.scope.amount).toBe(1)
		end
	end)
end)

describe("ScopeTiming with Reduced Motion", function()
	it("zooms in and out in one frame", function()
		local g = newGame()
		g.calm = true
		ScopeTiming.press(g.scope)
		run(g, 1 / 60)
		expect(g.scope.zoom).toBe(1)
		expect(g.scope.amount).toBe(1)
		ScopeTiming.release(g.scope)
		run(g, 1 / 60)
		expect(g.scope.zoom).toBe(0)
		expect(g.scope.amount).toBe(0)
	end)

	it("keeps the scope up between shots, without a bonk or a blink", function()
		for _, wait in { WAIT, WAIT_TWO_CARDS } do
			local g = scopedGame()
			g.calm = true
			ScopeTiming.shot(g.scope, g.now, wait)
			run(g, wait, function()
				expect(g.scope.zoom).toBe(1)
				expect(g.scope.bonk).toBeNil()
				expect(g.scope.blink).toBe(0)
			end)
		end
	end)

	it("has no bonk when aim is let go in the frame of the shot either", function()
		local g = scopedGame()
		g.calm = true
		ScopeTiming.shot(g.scope, g.now, WAIT)
		ScopeTiming.release(g.scope)
		run(g, WAIT, function()
			expect(g.scope.bonk).toBeNil()
		end)
	end)

	it("brings the scope up when it is turned on in the middle of a reload", function()
		local g = scopedGame()
		reload(g, RELOAD)
		run(g, 0.5)
		expect(g.scope.amount).toBe(0)
		g.calm = true
		run(g, 1 / 60)
		expect(g.scope.amount).toBe(1)
		expect(g.scope.zoom).toBe(1)
	end)

	it("keeps the scope up in a reload, and the line still fills", function()
		local g = scopedGame()
		g.calm = true
		reload(g, RELOAD)
		run(g, RELOAD - 0.1, function(t)
			expect(g.scope.zoom).toBe(1)
			expect(g.scope.lid).toBe(0)
			expect(g.scope.reload).toBeCloseTo(t / RELOAD, 1)
		end)
	end)
end)
