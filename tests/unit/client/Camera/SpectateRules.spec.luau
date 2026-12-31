--!strict
-- Spectator camera rules (#19): when it runs, who can be watched, next and previous, and the eye view.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SpectateRules = require(StarterPlayer.StarterPlayerScripts.Client.Camera.SpectateRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ME = 1001

describe("SpectateRules.tag", function()
	it("says when you play if you joined while a round runs, in a free seat or one a bot gives up (#28)", function()
		expect(SpectateRules.tag(false, false, false).text).toBe("YOU PLAY NEXT ROUND!")
		expect(SpectateRules.tag(nil, false, false).text).toBe("YOU PLAY NEXT ROUND!") -- the attribute is not there yet
		expect(SpectateRules.tag(true, false, true).text).toBe("YOU PLAY NEXT ROUND!")
	end)

	it("promises nothing while no bot can make room", function()
		expect(SpectateRules.tag(true, false, false).text).toBe("WAITING TO JOIN")
	end)

	it("counts on a bot's seat only while there are more bots than rounds that can have made one a winner", function()
		expect(SpectateRules.seatComes(5, 1, 1)).toBe(true)
		expect(SpectateRules.seatComes(5, 4, 1)).toBe(true)
		expect(SpectateRules.seatComes(5, 5, 1)).toBe(false) -- each may have won one: they keep their seats
		expect(SpectateRules.seatComes(5, 4, 2)).toBe(false) -- one seat, two waiting
		expect(SpectateRules.seatComes(0, 1, 1)).toBe(false) -- six players
	end)

	it("says SPECTATING once you have played", function()
		expect(SpectateRules.tag(false, true, true).text).toBe("SPECTATING")
	end)

	it("is wide enough for its words", function()
		for _, tag in
			{
				SpectateRules.tag(false, false, false),
				SpectateRules.tag(true, false, false),
				SpectateRules.tag(false, true, false),
			}
		do
			local words = TextService:GetTextSize(tag.text, 15, Enum.Font.FredokaOne, Vector2.new(1e4, 1e4)).X
			local air = tag.width - words
			expect(`{tag.text}: {words} px in {tag.width}, {air >= 8 and air <= 40}`).toBe(
				`{tag.text}: {words} px in {tag.width}, true`
			)
		end
	end)
end)

describe("SpectateRules.active", function()
	it(
		"doesn't start with nobody to watch (with Spectate's half-second wait, checked in Studio, the round winner never spectates)",
		function()
			expect(SpectateRules.active("Round", false, false, false)).toBe(false)
			expect(SpectateRules.active("Round", false, true, false)).toBe(true) -- already watching: hold the view
		end
	)

	it("runs in a round once you are out of it", function()
		expect(SpectateRules.active("Round", false, false, true)).toBe(true)
		expect(SpectateRules.active("Round", true, false, true)).toBe(false)
		expect(SpectateRules.active("Round", true, true, true)).toBe(false) -- your new character: camera handed back
	end)

	it("keeps watching through the draft only if it was already watching", function()
		expect(SpectateRules.active("Draft", false, true, true)).toBe(true)
		expect(SpectateRules.active("Draft", false, false, true)).toBe(false)
	end)

	-- #135: a player who hasn't pressed PLAY, or went back to the main menu, sits in the menu: the menu owns the camera
	it("never runs for a player out of the match (in the main menu)", function()
		expect(SpectateRules.active("Round", false, false, true, false)).toBe(false)
		expect(SpectateRules.active("Round", false, true, true, false)).toBe(false)
		expect(SpectateRules.active("Draft", false, true, true, false)).toBe(false)
		-- in the match (or waiting for a seat), knocked out or joined late: watches as before
		expect(SpectateRules.active("Round", false, false, true, true)).toBe(true)
	end)

	it("stops at match end and in the intermission", function()
		expect(SpectateRules.active("MatchEnd", false, true, true)).toBe(false)
		expect(SpectateRules.active("Intermission", false, true, true)).toBe(false)
		expect(SpectateRules.active(nil, false, true, true)).toBe(false)
	end)
end)

describe("SpectateRules.targets", function()
	it("lists everyone else still in the round, by id, never you", function()
		local list = SpectateRules.targets({
			{ id = 30, inRound = true },
			{ id = ME, inRound = true },
			{ id = 20, inRound = false },
			{ id = 10, inRound = true },
		}, ME)
		expect(list).toEqual({ 10, 30 })
	end)

	it("lists players before bots, so you watch a player first", function()
		local list = SpectateRules.targets({
			{ id = -1001, inRound = true },
			{ id = 30, inRound = true },
			{ id = -1002, inRound = true },
			{ id = 10, inRound = true },
		}, ME)
		expect(list).toEqual({ 10, 30, -1002, -1001 })
	end)

	it("is empty when nobody else is standing", function()
		expect(#SpectateRules.targets({ { id = ME, inRound = false } }, ME)).toBe(0)
	end)
end)

describe("SpectateRules.cycle and keep", function()
	local options = { 10, 20, 30 }

	it("steps next and previous and wraps at both ends", function()
		expect(SpectateRules.cycle(options, 10, 1)).toBe(20)
		expect(SpectateRules.cycle(options, 30, 1)).toBe(10)
		expect(SpectateRules.cycle(options, 10, -1)).toBe(30)
	end)

	it("starts at the first option when the current one is gone", function()
		expect(SpectateRules.cycle(options, 99, 1)).toBe(10)
		expect(SpectateRules.cycle({}, 10, 1)).toBe(nil)
	end)

	it("keeps the watched player while they stand and moves on when they are out or leave", function()
		expect(SpectateRules.keep(options, 20)).toBe(20)
		expect(SpectateRules.keep({ 10, 30 }, 20)).toBe(10)
		expect(SpectateRules.keep({}, 20)).toBe(nil)
	end)
end)

describe("SpectateRules.eye", function()
	it("sits at the head and looks the way the body faces, level", function()
		local cf = SpectateRules.eye(Vector3.new(0, 5, 0), Vector3.new(1, -0.5, 0))
		expect(cf.Position).toEqual(Vector3.new(0, 5, 0))
		expect(cf.LookVector:FuzzyEq(Vector3.new(1, 0, 0), 1e-4)).toBe(true)
	end)

	it("falls back to a level view when the body points straight up or down (a ragdoll)", function()
		local cf = SpectateRules.eye(Vector3.new(0, 5, 0), Vector3.new(0, 1, 0))
		expect(math.abs(cf.LookVector.Y) < 1e-4).toBe(true)
	end)
end)

describe("SpectateRules.smoothing", function()
	it("is 0 with no time passed and approaches 1, never past it", function()
		expect(SpectateRules.smoothing(0, 12)).toBe(0)
		local a = SpectateRules.smoothing(1 / 60, 12)
		expect(a > 0 and a < 1).toBe(true)
		expect(SpectateRules.smoothing(10, 12) <= 1).toBe(true)
	end)
end)

describe("SpectateRules.layout", function()
	local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
	local CardIconsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardIconsModel)

	-- Where the round timer's faces row ends, from the top of the safe area.
	local function pillBottom(safe: Vector2): number
		return (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y) * HudModel.scale(safe)
	end

	it("keeps the watched player's cards below the round timer on short phones", function()
		for height = 230, 400, 2 do
			local safe = Vector2.new(670, height)
			local l = SpectateRules.layout(safe)
			local cardsTop = height
				- l.barOffset
				- l.barHeight
				- SpectateRules.CARD_GAP
				- CardIconsModel.ICON.Y * l.cardScale
			if l.cardScale > 0 then
				expect(cardsTop >= pillBottom(safe)).toBe(true)
			end
		end
	end)

	it("hides the cards rather than drawing them too small to read", function()
		for height = 230, 400, 2 do
			local scale = SpectateRules.layout(Vector2.new(670, height)).cardScale
			expect(scale == 0 or scale >= SpectateRules.MIN_CARD_SCALE).toBe(true)
		end
	end)

	it("draws the cards at the HUD's own scale when there is room", function()
		local safe = Vector2.new(1280, 720)
		expect(SpectateRules.layout(safe).cardScale).toBe(HudModel.scale(safe))
		expect(SpectateRules.layout(Vector2.new(670, 268)).cardScale).toBe(HudModel.MIN_SCALE) -- the Galaxy A06
	end)

	it(
		"ends the bar left of the watched one's hands on a phone, on the screen, and centres it on a bigger one",
		function()
			-- The Galaxy A06, an iPhone 7, a long phone: each has the narrowest bar
			local width = SpectateRules.BAR_WIDTH.min
			for _, safe in
				{ Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(667, 317), Vector2.new(734, 335) }
			do
				local right = SpectateRules.layout(safe).barShift + width / 2 -- from the middle
				expect(right <= safe.Y * SpectateRules.HANDS_LEFT + 0.01).toBe(true)
				expect(right - width >= -safe.X / 2).toBe(true)
			end
			-- No room for both (seen in Studio on a 568 x 320 screen with a notch): at the left edge, not over it
			expect(SpectateRules.layout(Vector2.new(472, 240)).barShift).toBe((width - 472) / 2)
			expect(SpectateRules.layout(Vector2.new(1280, 720)).barShift).toBe(0)
			expect(SpectateRules.layout(Vector2.new(1024, 700)).barShift).toBe(0)
		end
	)

	it("sits the bar just above the HUD's HP and ammo", function()
		local safe = Vector2.new(1280, 720)
		local vitals = (HudModel.Sizes.Margin + HudModel.Sizes.Vitals.Y) * HudModel.scale(safe)
		expect(SpectateRules.layout(safe).barOffset).toBe(math.ceil(vitals) + 6)
	end)
end)
