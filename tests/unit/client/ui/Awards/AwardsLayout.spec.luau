--!strict
-- The awards screen's layout (#25, "Winning Hand"): what goes where, in px of the safe area. Pure.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local ui = StarterPlayer.StarterPlayerScripts.Client.ui
local AwardsLayout = require(ui.Awards.AwardsLayout)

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
	Vector2.new(900, 400), -- the least height with the title over the name
	Vector2.new(1024, 710), -- a 4:3 tablet
	Vector2.new(1366, 710),
	Vector2.new(1920, 1022),
	Vector2.new(2560, 1022), -- an ultrawide monitor
}
local LONG = {
	"NoodleKingTheGreat20",
	"BeanBeanBeanBean2020",
	"xXDragonSlayer2012Xx",
	"CaptainMoonwalker_99",
	"ProfessorPancakes123",
	"QueenOfTheCafeteria7",
}

local PIXEL = 0.01 -- a Rect keeps 32-bit numbers, so equal edges come out a hair apart

local function first(list: { string }, count: number): { string }
	return table.move(list, 1, count, 1, {})
end

local function inside(rect: Rect, safe: Vector2): boolean
	return rect.Min.X >= 0 and rect.Min.Y >= 0 and rect.Max.X <= safe.X and rect.Max.Y <= safe.Y
end

local function overlap(a: Rect, b: Rect): boolean
	return a.Min.X < b.Max.X and b.Min.X < a.Max.X and a.Min.Y < b.Max.Y and b.Min.Y < a.Max.Y
end

local function middle(rect: Rect): Vector2
	return (rect.Min + rect.Max) / 2
end

local function turn(v: Vector2, degrees: number): Vector2
	local a = math.rad(degrees)
	return Vector2.new(v.X * math.cos(a) - v.Y * math.sin(a), v.X * math.sin(a) + v.Y * math.cos(a))
end

-- Where the ends of a text `width` px wide stand on the screen, in the row `row` of a tilted card.
local function ends(card: AwardsLayout.Card, row: { number }, width: number): { Vector2 }
	local points = {}
	for _, y in { row[1], row[1] + row[2] } do
		for _, x in { -width / 2, width / 2 } do
			table.insert(points, middle(card.rect) + turn(Vector2.new(x, (y - 0.5) * card.rect.Height), card.tilt))
		end
	end
	return points
end

local function widest(text: string): number
	local em = 0
	for _, line in string.split(text, "\n") do
		em = math.max(em, AwardsLayout.em(line))
	end
	return em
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

	it("cuts before a capital rather than inside a word where the card is wide enough anyway", function()
		local text = AwardsLayout.split("BeanBean2020")
		expect(text).toBe("Bean\nBean2020")
	end)

	it("cuts at a capital, a number or an underscore while the lines have room, and only then inside a word", function()
		for _, name in
			{
				{ "BeanBeanBeanBean2020", "BeanBeanBean\nBean2020" },
				{ "CaptainMoonwalker_99", "Captain\nMoonwalker_99" },
				{ "moonwalker20202020", "moonwalker\n20202020" },
				{ "long_moonwalker", "long_\nmoonwalker" },
			}
		do
			expect((AwardsLayout.split(name[1], 8))).toBe(name[2])
		end
		local text, em = AwardsLayout.split("CaptainMoonwalker_99", 7)
		expect(em).toBeLessThanOrEqual(7)
		expect(#string.split(text, "\n")).toBe(2)
	end)

	it("never cuts through a letter that takes more than one byte", function()
		local text = AwardsLayout.split("ééééééééééééééé")
		for _, part in string.split(text, "\n") do
			expect(utf8.len(part) ~= nil).toBe(true)
		end
	end)
end)

describe("AwardsLayout.order", function()
	it("puts the player's own award next to the winner, in front, and keeps the others in their order", function()
		for count = 1, 6 do
			for mine = 1, count do
				local order = AwardsLayout.order(count, mine)
				expect(#order).toBe(count)
				expect(order[math.ceil(count / 2)]).toBe(mine)
				local before = 0
				for _, award in order do
					if award ~= mine then
						expect(award).toBeGreaterThan(before)
						before = award
					end
				end
			end
			expect(AwardsLayout.order(count, nil)[count]).toBe(count)
		end
		expect(AwardsLayout.order(0, nil)).toEqual({})
	end)
end)

describe("AwardsLayout.fit", function()
	it("makes the winner the star: their whole body, at least four fifths of the height, on the giant card", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG, nil)
			expect(l.winner.Height).toBeGreaterThanOrEqual(0.8 * safe.Y)
			expect(inside(l.winner, safe)).toBe(true)
			expect(middle(l.winner).X).toBeCloseTo(safe.X / 2, 3)
			expect(l.winner.Max.Y).toBeLessThanOrEqual(l.floor + PIXEL)
			expect(l.big.Height).toBeGreaterThan(0.9 * l.winner.Height)
			expect(math.abs(middle(l.big).X - safe.X / 2)).toBeLessThan(1)
		end
	end)

	it("fans the awards out round the winner, as many on each side, further out more tilted", function()
		for _, safe in SCREENS do
			for count = 0, 6 do
				local l = AwardsLayout.fit(safe, first(LONG, count), nil)
				expect(#l.cards).toBe(count)
				for i, card in l.cards do
					local left = i <= math.ceil(count / 2)
					expect(middle(card.rect).X < safe.X / 2).toBe(left)
					expect(card.tilt < 0).toBe(left)
					local after = l.cards[i + 1]
					if after then
						expect(after.tilt).toBeGreaterThan(card.tilt)
						expect(middle(after.rect).X).toBeGreaterThan(middle(card.rect).X)
					end
				end
			end
		end
	end)

	it("gives the winner air on a phone with few awards, the same on both sides, and none on a big screen", function()
		-- From the middle of the screen to the nearest card on the left and on the right.
		local function air(safe: Vector2, names: { string }): (number, number)
			local cards = AwardsLayout.fit(safe, names, nil).cards
			local left = math.ceil(#names / 2)
			return safe.X / 2 - cards[left].rect.Max.X, cards[left + 1].rect.Min.X - safe.X / 2
		end
		local a06, pc = SCREENS[3], Vector2.new(1366, 710)
		local stage = AwardsLayout.fit(a06, {}, nil).floor
		local close = (air(a06, LONG)) -- six long names fill the screen: they stay where they were
		expect(close).toBeCloseTo(0.165 * stage, 1)
		expect((air(a06, first(LONG, 2)))).toBeCloseTo(close + 36, 1)
		expect((air(pc, first(LONG, 2)))).toBeCloseTo((air(pc, LONG)), 1)
		for _, safe in SCREENS do
			for count = 2, 6 do
				local left, right = air(safe, first(LONG, count))
				expect(left).toBeCloseTo(right, 1)
				for _, card in AwardsLayout.fit(safe, first(LONG, count), nil).cards do
					expect(card.rect.Min.X).toBeGreaterThanOrEqual(4 - PIXEL)
					expect(card.rect.Max.X).toBeLessThanOrEqual(safe.X - 4 + PIXEL)
				end
			end
		end
	end)

	it("keeps every card on the screen and off the rewards", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG, 3)
			for _, card in l.cards do
				for _, corner in ends(card, { 0, 1 }, card.rect.Width) do
					expect(corner.X).toBeGreaterThanOrEqual(-8) -- a small screen may cut a rounded corner
					expect(corner.X).toBeLessThanOrEqual(safe.X + 8)
					expect(corner.Y).toBeGreaterThan(0)
					expect(corner.Y).toBeLessThanOrEqual(l.floor + 3)
				end
			end
		end
	end)

	it("shows six whole 20-letter names at a readable size on every screen, no word under the next card", function()
		for _, safe in SCREENS do
			for _, mine in { 0, 3 } do
				local names = table.clone(LONG)
				if mine > 0 then
					names[mine] = "YOU"
				end
				local l = AwardsLayout.fit(safe, names, if mine > 0 then mine else nil)
				for i, card in l.cards do
					local text, size = AwardsLayout.cardName(card.rect, l.rows, names[i])
					expect((string.gsub(text, "\n", ""))).toBe(names[i])
					expect(size).toBeGreaterThanOrEqual(UiStyle.MinText)
					local height = card.rect.Height * l.rows.name[2] + PIXEL
					expect(#string.split(text, "\n") * size * AwardsLayout.LINE).toBeLessThanOrEqual(height)
					expect(widest(text) * size).toBeLessThanOrEqual(card.rect.Width - 4 + PIXEL)
					-- "knocked out" is the longest word, at its smallest
					local word = AwardsLayout.em("knocked out") * UiStyle.MinText
					expect(word).toBeLessThanOrEqual(card.rect.Width - 4)
					local points = ends(card, l.rows.name, widest(text) * size)
					table.move(ends(card, l.rows.word, word), 1, 4, 5, points)
					local front = l.cards[if i <= 3 then i + 1 else i - 1] -- nearer to the winner is nearer to us
					for _, point in points do
						expect(point.X).toBeGreaterThanOrEqual(0)
						expect(point.X).toBeLessThanOrEqual(safe.X)
						if (i <= 3) == (front.tilt < 0) then
							local p = turn(point - middle(front.rect), -front.tilt)
							local under = math.abs(p.X) < front.rect.Width / 2 - 1
								and math.abs(p.Y) < front.rect.Height / 2
							expect(under).toBe(false)
						end
					end
				end
			end
		end
	end)

	it("breaks no word of six 20-letter names on the Galaxy A06", function()
		local l = AwardsLayout.fit(SCREENS[3], LONG, nil)
		local shown = {}
		for i, card in l.cards do
			shown[i] = AwardsLayout.cardName(card.rect, l.rows, LONG[i])
		end
		expect(shown).toEqual({
			"NoodleKing\nTheGreat20",
			"BeanBeanBean\nBean2020",
			"xXDragon\nSlayer2012Xx",
			"Captain\nMoonwalker_99",
			"Professor\nPancakes123",
			"QueenOfThe\nCafeteria7",
		})
	end)

	it("keeps six of the widest possible names on their cards", function()
		local names = table.create(6, string.rep("W", 20))
		for _, safe in { Vector2.new(568, 265), table.unpack(SCREENS) } do
			local l = AwardsLayout.fit(safe, names, nil)
			for _, card in l.cards do
				local text, size = AwardsLayout.cardName(card.rect, l.rows, names[1])
				expect(widest(text) * size).toBeLessThanOrEqual(card.rect.Width)
				expect(card.rect.Min.X).toBeGreaterThanOrEqual(0)
				expect(card.rect.Max.X).toBeLessThanOrEqual(safe.X)
			end
		end
	end)

	it("gives every trophy a size that reads, standing out over its card and clear of the number", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG, nil)
			for _, card in l.cards do
				local trophy = AwardsLayout.trophy(card.rect, l.rows)
				expect(trophy.Height).toBeGreaterThanOrEqual(52)
				expect(trophy.Width).toBeCloseTo(trophy.Height, 2)
				expect(trophy.Min.Y).toBeLessThan(card.rect.Min.Y)
				expect(trophy.Min.X).toBeGreaterThanOrEqual(card.rect.Min.X - PIXEL)
				-- its foot may stand on the number's bump, the digits are lower
				local digits = card.rect.Min.Y + (l.rows.number[1] + 0.2 * l.rows.number[2]) * card.rect.Height
				expect(trophy.Min.Y + 0.9 * trophy.Height).toBeLessThanOrEqual(digits + PIXEL)
			end
		end
	end)

	it("has room for every award's title under the name, in two lines at most", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG, nil)
			for _, card in l.cards do
				for _, title in { "Most Bonked", "Storm Snack", "Spray and Pray", "Bonk Machine", "Slippery" } do
					local text, size = AwardsLayout.cardTitle(card.rect, l.rows, title)
					expect(size).toBeGreaterThanOrEqual(UiStyle.MinText)
					expect(#string.split(text, "\n")).toBeLessThanOrEqual(2)
					expect(widest(text) * size).toBeLessThanOrEqual(card.rect.Width - 4 + PIXEL)
					expect(#string.split(text, "\n") * size * AwardsLayout.LINE).toBeLessThanOrEqual(
						l.rows.award[2] * card.rect.Height + PIXEL
					)
				end
			end
		end
	end)

	it("keeps the big trophies on a PC, however long the names are", function()
		local l = AwardsLayout.fit(Vector2.new(1366, 710), { LONG[1], LONG[2], "YOU", LONG[4], LONG[5], LONG[6] }, 3)
		for _, card in l.cards do
			expect(AwardsLayout.trophy(card.rect, l.rows).Width).toBeGreaterThan(140)
		end
	end)

	it("keeps the player's own card in front and, where there is room, bigger", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG, 3)
			for i, card in l.cards do
				if i ~= 3 then
					expect(l.cards[3].front).toBeGreaterThan(card.front)
					expect(l.cards[3].rect.Height).toBeGreaterThanOrEqual(card.rect.Height - PIXEL)
				end
			end
			expect(l.cards[2].front).toBeGreaterThan(l.cards[1].front)
			expect(l.cards[4].front).toBeGreaterThan(l.cards[5].front)
		end
		local pc = AwardsLayout.fit(Vector2.new(1366, 710), LONG, 3)
		expect(pc.cards[3].rect.Height).toBeGreaterThan(1.1 * pc.cards[2].rect.Height)
	end)

	it("keeps the title, the name and the two numbers on the screen, apart, and off the trophies", function()
		for _, safe in SCREENS do
			local l = AwardsLayout.fit(safe, LONG, 3)
			local signs = {
				{ l.title, l.tilt.title },
				{ l.name, l.tilt.name },
				{ l.stats[1], l.tilt.stats },
				{ l.stats[2], l.tilt.stats },
			} :: { { any } }
			for i, sign in signs do
				expect(inside(sign[1], safe)).toBe(true)
				for j = i + 1, #signs do
					expect(overlap(sign[1], signs[j][1])).toBe(false)
				end
				for _, card in l.cards do
					local trophy = AwardsLayout.trophy(card.rect, l.rows)
					local low = sign[1].Max.Y
						+ math.abs(math.sin(math.rad(sign[2]))) * math.min(sign[1].Width / 2, trophy.Width / 2)
					if trophy.Min.X < sign[1].Max.X and sign[1].Min.X < trophy.Max.X then
						expect(low).toBeLessThanOrEqual(trophy.Min.Y + 0.2 * trophy.Height) -- the cell's clear top
					end
				end
			end
		end
	end)

	it("keeps the winner's name readable on its plate, wide letters too", function()
		for _, safe in SCREENS do
			local plate = AwardsLayout.fit(safe, LONG, nil).name
			for _, name in { "Bean", LONG[1], LONG[6], string.rep("한", 20) } do
				local text, size = AwardsLayout.plateName(plate, name)
				expect((string.gsub(text, "\n", ""))).toBe(name)
				expect(size).toBeGreaterThanOrEqual(if #name > 20 then 8 else UiStyle.MinText)
				expect(#string.split(text, "\n") * size * AwardsLayout.LINE).toBeLessThanOrEqual(plate.Height)
				expect(widest(text) * size).toBeLessThanOrEqual(plate.Width)
			end
		end
		-- on a PC it fills its plate
		local plate = AwardsLayout.fit(Vector2.new(1366, 710), LONG, nil).name
		local _, size = AwardsLayout.plateName(plate, LONG[1])
		expect(size).toBeGreaterThanOrEqual(20)
	end)

	it("gives a longer name a wider card where room is short", function()
		local l = AwardsLayout.fit(SCREENS[2], { "YOU", LONG[1], "Bean", LONG[2], LONG[6], "Bean" }, nil)
		expect(l.cards[2].rect.Width).toBeGreaterThan(l.cards[1].rect.Width)
		expect(l.cards[5].rect.Width).toBeGreaterThan(l.cards[6].rect.Width)
	end)

	it("puts the streak bonus under the Brain Cells, readable, no piece over another", function()
		for _, height in { 32, 50, 52, 78, 112 } do
			for _, room in { 126, 400 } do
				local fit = AwardsLayout.bonus(height, room, "+60", "Streak bonus")
				expect(fit.width).toBeLessThanOrEqual(room)
				expect(fit.size).toBeGreaterThanOrEqual(UiStyle.MinText)
				expect(fit.words.Width).toBeGreaterThanOrEqual(AwardsLayout.em("Streak bonus") * fit.size - PIXEL)
				expect(fit.words.Min.Y).toBeGreaterThanOrEqual(fit.cells.Max.Y - PIXEL)
				local pieces = { fit.brain, fit.cells, fit.words, fit.badge }
				for i, piece in pieces do
					expect(inside(piece, Vector2.new(fit.width + PIXEL, height + PIXEL))).toBe(true)
					for j = i + 1, #pieces do
						local both = pieces[j]
						local apart = piece.Max.X <= both.Min.X + PIXEL
							or both.Max.X <= piece.Min.X + PIXEL
							or piece.Max.Y <= both.Min.Y + PIXEL
							or both.Max.Y <= piece.Min.Y + PIXEL
						expect(`{height} {i} {j} {apart}`).toBe(`{height} {i} {j} true`)
					end
				end
			end
		end
	end)

	it("keeps every button of the bar big enough for a thumb, on the bar and clear of the rest", function()
		local screens = table.clone(SCREENS)
		table.insert(screens, Vector2.new(568, 262)) -- the smallest phone
		for _, safe in screens do
			local floor = AwardsLayout.fit(safe, LONG, nil).floor
			for _, waits in { true, false } do
				local bar = AwardsLayout.bar(safe, floor, waits)
				local buttons = { bar.play }
				if waits then
					table.insert(buttons, bar.pack :: Rect)
					expect(overlap(buttons[1], buttons[2])).toBe(false)
				else
					expect(bar.pack).toBeNil()
				end
				for _, button in buttons do
					expect(math.min(button.Width, button.Height)).toBeGreaterThanOrEqual(UiStyle.MinTouch)
					expect(button.Min.Y).toBeGreaterThanOrEqual(floor)
					expect(inside(button, safe)).toBe(true)
					expect(overlap(button, bar.goal)).toBe(false)
				end
				expect(bar.goal.Min.Y).toBeGreaterThanOrEqual(floor)
				expect(inside(bar.goal, safe)).toBe(true)
				expect(bar.goal.Width).toBeGreaterThanOrEqual(260) -- what "+70 XP", "+35" and "130 XP to go" need
			end
		end
	end)

	it("makes PLAY AGAIN the bigger of the two buttons, and gives the goal the pack's room when none waits", function()
		for _, safe in SCREENS do
			local floor = AwardsLayout.fit(safe, LONG, nil).floor
			local full, free = AwardsLayout.bar(safe, floor, true), AwardsLayout.bar(safe, floor, false)
			local pack = assert(full.pack, "a pack waits")
			expect(full.play.Width).toBeGreaterThan(1.3 * pack.Width)
			expect(free.goal.Width).toBeGreaterThanOrEqual(full.goal.Width + pack.Width)
			expect(free.play.Min).toEqual(full.play.Min) -- it stands still when a pack comes or goes
			expect(free.play.Max).toEqual(full.play.Max)
		end
	end)
end)
