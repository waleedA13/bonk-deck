--!strict
-- The awards screen's layout (#25, "Order Up"): what goes where, in px of the safe area. Pure.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local ui = StarterPlayer.StarterPlayerScripts.Client.ui
local AwardsLayout = require(ui.Awards.AwardsLayout)
local LunchSet = require(ui.LunchSet)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Safe areas under the top bar. The first is the small phone from the brief (764 x 375, notch on the left).
local SCREENS = {
	Vector2.new(669, 317),
	Vector2.new(640, 302),
	Vector2.new(705, 280), -- Galaxy A06, measured in Studio
	Vector2.new(844, 340),
	Vector2.new(1024, 550),
	Vector2.new(1024, 710), -- a 4:3 tablet: narrow, tall trays
	Vector2.new(1366, 710),
	Vector2.new(1920, 1022),
}
local LONG = {
	"NoodleKingTheGreat20",
	"BeanBeanBeanBean2020",
	"xXDragonSlayer2012Xx",
	"CaptainMoonwalker_99",
	"ProfessorPancakes123",
	"QueenOfTheCafeteria7",
}

local function first(list: { string }, count: number): { string }
	return table.move(list, 1, count, 1, {})
end

local function inside(rect: Rect, safe: Vector2): boolean
	return rect.Min.X >= 0 and rect.Min.Y >= 0 and rect.Max.X <= safe.X and rect.Max.Y <= safe.Y
end

local function overlap(a: Rect, b: Rect): boolean
	return a.Min.X < b.Max.X and b.Min.X < a.Max.X and a.Min.Y < b.Max.Y and b.Min.Y < a.Max.Y
end

-- Whether `rect` lies below a tilted sign's lower edge, all along their common width.
local function under(sign: Rect, degrees: number, rect: Rect): boolean
	local middle, slope = (sign.Min.X + sign.Max.X) / 2, math.tan(math.rad(degrees))
	for _, x in { math.max(sign.Min.X, rect.Min.X), math.min(sign.Max.X, rect.Max.X) } do
		if rect.Min.X < sign.Max.X and sign.Min.X < rect.Max.X and sign.Max.Y + (x - middle) * slope > rect.Min.Y then
			return false
		end
	end
	return true
end

describe("AwardsLayout.split", function()
	it("cuts a long name into two lines of about the same width, and loses no letter", function()
		for _, name in LONG do
			local text, em = AwardsLayout.split(name)
			expect((string.gsub(text, "\n", ""))).toBe(name)
			expect(#string.split(text, "\n")).toBe(2)
			expect(em).toBeLessThan(AwardsLayout.em(name) * 0.6)
		end
	end)

	it("leaves a short name on one line", function()
		local text = AwardsLayout.split("Bean")
		expect(text).toBe("Bean")
	end)

	it("cuts at a space when there is one near the middle", function()
		local text = AwardsLayout.split("Captain Moonwalker")
		expect(text).toBe("Captain\nMoonwalker")
	end)

	it("cuts before a capital rather than inside a word, when that is close to the middle", function()
		local text = AwardsLayout.split("ProfessorPancakes123")
		expect(text).toBe("Professor\nPancakes123")
	end)

	it("cuts before a capital rather than inside a word where the tray is wide enough anyway", function()
		local text = AwardsLayout.split("BeanBean2020")
		expect(text).toBe("Bean\nBean2020")
	end)

	it("never cuts through a letter that takes more than one byte", function()
		local text = AwardsLayout.split("ééééééééééééééé")
		for _, part in string.split(text, "\n") do
			expect(utf8.len(part) ~= nil).toBe(true)
		end
	end)
end)

describe("AwardsLayout.signName", function()
	it("keeps the winner's name readable on every screen, wide letters too, and between its screws", function()
		for _, safe in SCREENS do
			local sign = AwardsLayout.fit(safe, LONG).name
			local face = AwardsLayout.face(sign)
			expect(face.Min.X - sign.Min.X).toBeGreaterThanOrEqual(0.33 * sign.Height) -- a screw, as painted
			expect(sign.Max.X - face.Max.X).toBeGreaterThanOrEqual(0.33 * sign.Height)
			expect(sign.Max.Y - face.Max.Y).toBeGreaterThanOrEqual(0.125 * sign.Height) -- its lower lip
			for _, name in { "Bean", LONG[1], string.rep("한", 20) } do
				local text, size = AwardsLayout.signName(sign, name)
				local lines = string.split(text, "\n")
				expect((string.gsub(text, "\n", ""))).toBe(name)
				expect(size).toBeGreaterThanOrEqual(UiStyle.MinText)
				expect(#lines * size * AwardsLayout.LINE).toBeLessThanOrEqual(face.Height)
				for _, line in lines do
					expect(AwardsLayout.em(line) * size).toBeLessThanOrEqual(face.Width)
				end
			end
		end
	end)
end)

describe("AwardsLayout.trayName", function()
	it("keeps a name on one line where that is easy to read, and else takes two", function()
		local tray = Rect.new(0, 0, 226, 215)
		local text, size = AwardsLayout.trayName(tray, AwardsLayout.DETAILED, "BeanBean2020")
		expect(text).toBe("BeanBean2020")
		expect(size).toBeGreaterThanOrEqual(18)
		expect((AwardsLayout.trayName(tray, AwardsLayout.DETAILED, LONG[1]))).toBe("NoodleKing\nTheGreat20")
		-- A big screen's tray: two large lines rather than a small one in a tall box.
		local big = Rect.new(0, 0, 303, 337)
		text, size = AwardsLayout.trayName(big, AwardsLayout.DETAILED, LONG[1])
		expect(text).toBe("NoodleKing\nTheGreat20")
		expect(size).toBeGreaterThanOrEqual(30)
	end)
end)

describe("AwardsLayout.fit", function()
	it("runs the belt under every tray, its edge below them and clear of the rewards", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			expect(l.belt.Min.Y).toBeGreaterThanOrEqual(l.winner.Max.Y)
			expect(l.belt.Max.Y).toBe(l.rail.Min.Y)
			expect(l.rail.Max.Y).toBeLessThanOrEqual(l.rewards.Min.Y)
			for _, tray in l.trays do
				expect(tray.Min.Y).toBeGreaterThan(l.belt.Min.Y)
				expect(l.rail.Max.Y - tray.Max.Y).toBeGreaterThanOrEqual(0.45 * l.rail.Height) -- the striped half
			end
		end
	end)

	it("keeps the two tilted number signs apart", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			local slope = math.tan(math.rad(l.tilt.stats[1])) - math.tan(math.rad(l.tilt.stats[2]))
			expect(l.stats[2].Min.Y - l.stats[1].Max.Y).toBeGreaterThan(l.stats[1].Width / 2 * math.abs(slope) + 1)
		end
	end)

	it("keeps everything on the screen, for one to six awards", function()
		for _, safe in SCREENS do
			for count = 0, 6 do
				local l = AwardsLayout.fit(safe, first(LONG, count))
				expect(#l.trays).toBe(count)
				for _, rect in { l.winner, l.title, l.name, l.rewards, l.continue, l.stats[1], l.stats[2] } do
					expect(inside(rect, safe)).toBe(true)
				end
				for _, rect in l.trays do
					expect(inside(rect, safe)).toBe(true)
				end
			end
		end
	end)

	it("lets nothing cover a tray, the winner or CONTINUE", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			local apart = { l.winner, l.title, l.name, l.rewards, l.continue, l.stats[1], l.stats[2] }
			for _, tray in l.trays do
				table.insert(apart, tray)
			end
			for i = 1, #apart do
				for j = i + 1, #apart do
					expect(overlap(apart[i], apart[j])).toBe(false)
				end
			end
		end
	end)

	it("keeps a phone's group of big trays, trophies and all, on the screen and off every sign", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			for count = 1, if l.detailed then 0 else 3 do
				local big = AwardsLayout.group(l, count)
				expect(#big).toBe(count)
				for i, tray in big do
					local lift = AwardsLayout.LIFT * tray.Height
					local raised = Rect.new(tray.Min.X, tray.Min.Y - lift, tray.Max.X, tray.Max.Y - lift)
					local trophy = AwardsLayout.trophy(raised, AwardsLayout.DETAILED)
					expect(inside(tray, safe)).toBe(true)
					if i < count then
						expect(overlap(tray, big[i + 1])).toBe(false)
					end
					local signs = {
						{ l.title, l.tilt.title },
						{ l.name, l.tilt.name },
						{ l.stats[1], l.tilt.stats[1] },
						{ l.stats[2], l.tilt.stats[2] },
					} :: { { any } }
					for _, sign in signs do
						expect(under(sign[1], sign[2], raised)).toBe(true)
						expect(under(sign[1], sign[2], trophy)).toBe(true)
					end
				end
			end
		end
	end)

	it("shows six whole 20-letter names at a readable size on every screen", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			for i, name in LONG do
				local text, size = AwardsLayout.trayName(l.trays[i], l.rows, name)
				local lines = string.split(text, "\n")
				expect((string.gsub(text, "\n", ""))).toBe(name)
				expect(size).toBeGreaterThanOrEqual(UiStyle.MinText)
				for _, line in lines do
					expect(AwardsLayout.em(line) * size).toBeLessThanOrEqual(l.trays[i].Width - 2 * UiStyle.Outline.Ui)
				end
				local height = l.trays[i].Height * l.rows.name[2] + 0.001 -- 18 px in two lines can fit to the last digit
				expect(#lines * size * AwardsLayout.LINE).toBeLessThanOrEqual(height)
				if not l.detailed then -- a phone shows it big first
					local _, bigSize = AwardsLayout.trayName(l.big, AwardsLayout.DETAILED, name)
					expect(bigSize).toBeGreaterThanOrEqual(UiStyle.MinText)
				end
			end
		end
	end)

	it("keeps six of the widest possible names on the belt and on their trays", function()
		local widest = table.create(6, string.rep("W", 20))
		for _, safe in { Vector2.new(568, 265), table.unpack(SCREENS) } do
			local l = AwardsLayout.fit(safe, widest)
			for _, tray in l.trays do
				local text, size = AwardsLayout.trayName(tray, l.rows, widest[1])
				expect(inside(tray, safe)).toBe(true)
				expect(AwardsLayout.em(string.split(text, "\n")[1]) * size).toBeLessThanOrEqual(tray.Width)
			end
		end
	end)

	it("stands every trophy out over its tray, clear of the signs, its number and the next tray", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			for i, tray in l.trays do
				local lift = AwardsLayout.LIFT * tray.Height -- the local player's tray stands higher
				local raised = Rect.new(tray.Min.X, tray.Min.Y - lift, tray.Max.X, tray.Max.Y - lift)
				local trophy = AwardsLayout.trophy(raised, l.rows)
				expect(trophy.Min.Y).toBeLessThan(raised.Min.Y)
				expect(trophy.Height).toBeGreaterThanOrEqual(52)
				expect(trophy.Min.X).toBeGreaterThanOrEqual(tray.Min.X)
				expect(tray.Max.X - trophy.Max.X).toBeGreaterThanOrEqual(0.3 * tray.Width) -- the number's room
				for _, sign in { l.title, l.name, l.stats[1], l.stats[2], l.trays[i + 1] } do
					expect(overlap(trophy, sign)).toBe(false)
				end
			end
		end
	end)

	it("gives a longer name a wider tray", function()
		local l = AwardsLayout.fit(SCREENS[1], { "YOU", LONG[1], "Bean", LONG[2], LONG[3], LONG[4] })
		expect(l.trays[2].Width).toBeGreaterThan(l.trays[1].Width)
		expect(l.trays[4].Width).toBeGreaterThan(l.trays[3].Width)
	end)

	it("keeps CONTINUE big enough for a thumb", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			expect(l.continue.Height).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			expect(l.continue.Width).toBeGreaterThanOrEqual(UiStyle.MinTouch)
		end
	end)

	it("shows the awards big first only where the row has no room for their names", function()
		expect(AwardsLayout.fit(SCREENS[1], LONG).detailed).toBe(false)
		expect(AwardsLayout.fit(SCREENS[3], LONG).detailed).toBe(false)
		expect(AwardsLayout.fit(SCREENS[7], LONG).detailed).toBe(true)
	end)

	it("stands the winner on the counter's far edge", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG)
			expect(l.centre.Y + LunchSet.COUNTER_BACK * l.unit).toBeCloseTo(l.winner.Max.Y, 1)
		end
	end)
end)
