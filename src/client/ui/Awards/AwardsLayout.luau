--!strict
-- Where everything on the awards screen goes (#25, "Winning Hand"): the winner on one giant card in the middle, up to
-- six award cards fanned out on both sides of them, the title, name and two numbers above those, and the bar along the
-- bottom. Pure: px of the safe area in, px out, so the specs can check every screen size
-- with the longest names.
-- Spec: tests/unit/client/ui/Awards/AwardsLayout.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local AwardsLayout = {}

AwardsLayout.LINE = 1.21 -- FredokaOne's line height over its text size
AwardsLayout.CARD_HEIGHT = 512 -- px of a card in its own picture: its corners and borders grow with card height / this
local WORD_EM = 5.87 -- "knocked out", the longest word under a number
local ONE_LINE_EM = 6.5 -- a longer name takes two lines
local COMPACT_UNDER = 340 -- px of stage height: a phone, with the signs in one row over the cards
local AMOUNT = 48 -- px: the largest text of a number in the rewards
local MOST_AIR = 36 -- px a phone's cards may move away from the winner
local EASY, EASY_SHARE = 18, 0.075 -- a name stays on one line while it comes out this big: px, share of card height

-- A row: where it starts and how tall it is, both a share of the card's height. `field`: how far down the colour goes.
export type Rows = {
	trophy: { number },
	field: number,
	number: { number },
	word: { number },
	name: { number },
	award: { number },
}

-- The trophy stands out over the card's top edge; the number is in the dark bump under it. A small or narrow card
-- gives two lines to the player's name and to the award's.
local ROOMY: Rows = {
	trophy = { -0.09, 0.5 },
	field = 0.46,
	number = { 0.375, 0.155 },
	word = { 0.535, 0.075 },
	name = { 0.635, 0.16 },
	award = { 0.82, 0.08 },
}
local COMPACT: Rows = {
	trophy = { -0.1, 0.385 },
	field = 0.34,
	number = { 0.255, 0.165 },
	word = { 0.42, 0.115 },
	name = { 0.54, 0.225 },
	award = { 0.768, 0.215 },
}

-- `rect`: the card before it is turned by `tilt` degrees round its middle. `front`: the higher, the nearer to us.
export type Card = { rect: Rect, tilt: number, front: number }

export type Layout = {
	floor: number, -- where the bar along the bottom starts
	winner: Rect, -- their whole body, crown included
	big: Rect, -- the giant card behind them
	title: Rect,
	name: Rect,
	stats: { Rect },
	tilt: { big: number, title: number, name: number, stats: number }, -- degrees
	cards: { Card },
	rows: Rows,
}

-- `unit`: what the bar's words and pictures grow with, 1 on a phone.
export type Bar = { unit: number, goal: Rect, pack: Rect?, play: Rect }

-- How wide each letter is, in text sizes (measured from FredokaOne, rounded up, so text never comes out wider).
local LETTERS: { [string]: number } = {}
for em, letters in
	{
		[0.22] = "'|",
		[0.24] = ",.:;",
		[0.26] = "Iij ",
		[0.28] = "!",
		[0.34] = "l",
		[0.36] = "[]",
		[0.4] = "(){}",
		[0.42] = "1",
		[0.44] = '"-',
		[0.46] = "frt",
		[0.48] = "$=",
		[0.5] = "s`",
		[0.52] = "*?c",
		[0.54] = "+/5\\^k",
		[0.56] = "69J",
		[0.58] = "7ex",
		[0.6] = "48LSabdgopqz",
		[0.62] = "023hnuy",
		[0.64] = "<>EFKPRv",
		[0.66] = "BZ~",
		[0.68] = "C",
		[0.7] = "HY",
		[0.72] = "DGN",
		[0.74] = "TU",
		[0.76] = "#&X",
		[0.78] = "AO",
		[0.8] = "Vw",
		[0.84] = "%Q_",
		[0.86] = "m",
		[0.88] = "M",
		[0.92] = "@",
	}
do
	for letter in string.gmatch(letters, ".") do
		LETTERS[letter] = em
	end
end

-- How wide a text is on one line, in text sizes. W and every letter the font does not have count as a whole one.
function AwardsLayout.em(text: string): number
	local em = 0
	for _, code in utf8.codes(text) do
		em += LETTERS[utf8.char(code)] or 1
	end
	return em
end

-- Whether a name may be cut between these two letters without breaking a word or a number.
local function between(last: string, next: string): boolean
	if next == " " or last == "_" then
		return true
	end
	local capital = string.find(next, "%u") ~= nil and string.find(last, "%u") == nil
	return capital or (string.find(last, "%d") ~= nil) ~= (string.find(next, "%d") ~= nil) and next ~= "_"
end

-- A name ready to draw, how wide its widest line is (in text sizes) and how many lines it takes: a label would shrink
-- a long one instead of breaking it. It is cut between two words while both halves are at most `room` wide; otherwise
-- where the halves are most alike, or at a space or a capital near there. Halves narrower than the card's own word
-- all count the same.
function AwardsLayout.split(name: string, room: number?): (string, number, number)
	local whole = AwardsLayout.em(name)
	if whole <= ONE_LINE_EM then
		return name, whole, 1
	end
	local text, widest, best = name, whole, math.huge
	for at in utf8.codes(name) do
		if at > 1 then
			local space = string.sub(name, at, at) == " "
			local left, right = string.sub(name, 1, at - 1), string.sub(name, if space then at + 1 else at)
			local em = math.max(AwardsLayout.em(left), AwardsLayout.em(right))
			local capital = string.find(string.sub(name, at - 1, at), "^%l%u$") ~= nil
			local score = math.max(em, WORD_EM) + em / 100 - (if space then 1.5 elseif capital then 0.6 else 0)
			if em <= (room or 0) and between(string.sub(name, at - 1, at - 1), string.sub(name, at, at)) then
				score -= whole -- before any cut inside a word
			end
			if score < best then
				text, widest, best = `{left}\n{right}`, em, score
			end
		end
	end
	return text, widest, 2
end

-- The text size that fills a box without leaving it. It only drops under MinText for six long names on a screen
-- under 640 px wide, or six made of only the widest letters: small and whole beats running over the next card.
function AwardsLayout.textSize(em: number, lines: number, width: number, height: number): number
	return math.floor(math.min(width / em, height / (lines * AwardsLayout.LINE)))
end

-- A name and its text size in a box: in two lines only where one would come out smaller than `least`. `room`: how
-- wide a line may get, in text sizes, before a cut inside a word is better.
local function fitName(name: string, width: number, height: number, least: number, room: number): (string, number)
	local whole = AwardsLayout.textSize(AwardsLayout.em(name), 1, width, height)
	if whole >= least then
		return name, whole
	end
	local text, em, lines = AwardsLayout.split(name, room)
	return text, AwardsLayout.textSize(em, lines, width, height)
end

-- How far a card's text stays from its sides: clear of the coloured border.
function AwardsLayout.inset(card: Rect): number
	return 12 / AwardsLayout.CARD_HEIGHT * card.Height + 2
end

-- Text in one of a card's rows. Readable comes before roomy: too long for MinText, it may come nearer to the edge.
local function cardText(card: Rect, row: { number }, text: string, easy: number): (string, number)
	local height = row[2] * card.Height
	local room = (card.Width - 4) / UiStyle.MinText
	local shown, size = fitName(text, card.Width - 2 * AwardsLayout.inset(card), height, easy, room)
	if size < UiStyle.MinText then
		shown, size = fitName(text, card.Width - 4, height, easy, room)
		size = math.min(size, UiStyle.MinText)
	end
	return shown, size
end

-- A player's name on their card. A short one stops growing before it shouts louder than the number.
function AwardsLayout.cardName(card: Rect, rows: Rows, name: string): (string, number)
	local text, size = cardText(card, rows.name, name, math.max(EASY, EASY_SHARE * card.Height))
	return text, math.min(size, math.floor(card.Width / 6))
end

-- The award's name on a card, or the word under its number.
function AwardsLayout.cardTitle(card: Rect, rows: Rows, title: string): (string, number)
	local text, size = cardText(card, rows.award, title, UiStyle.MinText)
	if size < UiStyle.MinText and not string.find(text, "\n") then -- too short for `split`, too long for this card
		local two = string.gsub(title, " ", "\n", 1)
		local em = 0
		for _, line in string.split(two, "\n") do
			em = math.max(em, AwardsLayout.em(line))
		end
		local height = rows.award[2] * card.Height
		local bigger = AwardsLayout.textSize(em, 2, card.Width - 2 * AwardsLayout.inset(card), height)
		if bigger > size then
			return two, bigger
		end
	end
	return text, size
end

function AwardsLayout.cardWord(card: Rect, rows: Rows, word: string): number
	local _, size = cardText(card, rows.word, word, 0)
	return size
end

-- The winner's name on its plate: in two lines where one would leave most of a big plate empty.
function AwardsLayout.plateName(plate: Rect, name: string): (string, number)
	local least = math.max(UiStyle.MinText, 0.35 * plate.Height)
	local width = plate.Width - 0.2 * plate.Height
	return fitName(name, width, plate.Height, least, width / UiStyle.MinText)
end

-- The square a card's trophy fills.
function AwardsLayout.trophy(card: Rect, rows: Rows): Rect
	local size = math.min(rows.trophy[2] * card.Height, card.Width)
	local x, y = card.Min.X + (card.Width - size) / 2, card.Min.Y + rows.trophy[1] * card.Height
	return Rect.new(x, y, x + size, y + size)
end

-- Which award lies where, left to right: the player's own (`mine`) next to the winner, the others in their order.
function AwardsLayout.order(count: number, mine: number?): { number }
	local order = {}
	for award = 1, count do
		if award ~= mine then
			table.insert(order, award)
		end
	end
	if mine then
		table.insert(order, math.ceil(count / 2), mine)
	end
	return order
end

local function around(x: number, y: number, width: number, height: number): Rect
	return Rect.new(x - width / 2, y - height / 2, x + width / 2, y + height / 2)
end

-- The least a card may be wide for its name, cut to lines of at most `room` text sizes where that can be.
local function least(name: string, room: number): number
	local _, em = AwardsLayout.split(name, room)
	return math.max(em, WORD_EM) * UiStyle.MinText + 4.5
end

-- The award cards on both sides of the winner, and their rows. `head`: px over them that the signs keep.
local function fan(
	safe: Vector2,
	stage: number,
	gap: number,
	head: number,
	names: { string },
	mine: number?
): ({ Card }, Rows)
	local compact = stage < COMPACT_UNDER
	local tilts = if compact then { 1, 2.5, 4 } else { 1.5, 4, 8 }
	local lead = if compact then 1 else 1.15 -- how much bigger the player's own is
	local most = if compact then (stage - head - gap) / 1.1 else 0.55 * stage / lead
	local widest = (if compact then 0.72 else 0.6) * most -- of a card
	local column = (if compact then 0.33 else 0.4) * stage -- what the winner keeps between the two sides
	local left = math.ceil(#names / 2)
	local sides: { { number } } = { {}, {} }
	for slot = left, 1, -1 do
		table.insert(sides[1], slot)
	end
	for slot = left + 1, #names do
		table.insert(sides[2], slot)
	end
	local function size(slot: number): number
		return if slot == mine then lead else 1
	end

	-- Every card gets what its name needs, then its share of what is left. Too much for a side: the names that save
	-- most are cut inside a word, and after that all of it shrinks.
	local widths: { number }, total, narrowest = {}, 0, math.huge
	for _, slots in sides do
		local room = (safe.X - column) / 2 - gap
		if not compact then
			room -= most / 2 * math.sin(math.rad(tilts[3])) -- the outer card leans out
		end
		local need, sizes = 0, 0
		for _, slot in slots do
			-- a big screen has room for a good break without wider cards
			widths[slot] = least(names[slot], if compact then (widest - 4.5) / UiStyle.MinText else 0)
			need += widths[slot]
			sizes += size(slot)
		end
		while need > room do
			local saved, at = 0, 0
			for _, slot in slots do
				local less = widths[slot] - least(names[slot], 0)
				if less > saved then
					saved, at = less, slot
				end
			end
			if at == 0 then
				break
			end
			widths[at] -= saved
			need -= saved
		end
		for _, slot in slots do
			local width = widths[slot] * math.min(1, room / need) + math.max(0, room - need) * size(slot) / sizes
			widths[slot] = math.min(width, widest * size(slot))
			total += widths[slot]
			narrowest = math.min(narrowest, widths[slot] / size(slot))
		end
	end
	local height = if compact or #names == 0 then most else math.clamp(1.95 * total / #names, math.min(228, most), most) -- narrow cards are not left tall and empty

	local cards: { Card } = {}
	local free = if compact then MOST_AIR else 0 -- what both sides leave empty at the screen's edges
	for side, slots in sides do
		local out = if side == 1 then -1 else 1
		local x = safe.X / 2 + out * column / 2
		for turn, slot in slots do
			local width, tall = widths[slot], height * size(slot)
			if turn > 1 then -- a card leans over the next one by no more than its border
				x += out * math.max(0, height / 2 * math.sin(math.rad(tilts[turn] - tilts[turn - 1])) - 0.04 * height)
			end
			local y: number
			if compact then
				y = stage - gap - height / 2 + ({ 0, -0.008, 0.012 })[turn] * height - (if slot == mine then 2 else 0)
			else
				y = (if slot == mine then 0.645 else 0.63 + ({ 0, -0.012, 0.045 })[turn]) * stage
					+ 0.3 * (most - height)
			end
			cards[slot] = {
				rect = around(x + out * width / 2, y, width, tall),
				tilt = out * tilts[turn],
				front = if slot == mine then 5 else 5 - turn,
			}
			x += out * width
		end
		free = math.min(free, (if side == 1 then x else safe.X - x) - gap)
	end
	for slot, card in cards do -- few awards: that room goes round the winner instead
		local by = if slot <= left then -free else free
		card.rect = Rect.new(card.rect.Min + Vector2.new(by, 0), card.rect.Max + Vector2.new(by, 0))
	end
	return cards, if height >= 226 and narrowest >= 0.52 * height then ROOMY else COMPACT
end

export type Bonus = {
	brain: Rect,
	cells: Rect,
	words: Rect,
	badge: Rect, -- of the streak's own number
	width: number, -- of the line: the words and the badge
	size: number, -- the words' text size
}

-- The Brain Cells with the line under them that says how many came from streaks (#315), from the left end of a place
-- `height` high and up to `room` wide. `cells`: the longest number it counts to.
function AwardsLayout.bonus(height: number, room: number, cells: string, words: string): Bonus
	local em = AwardsLayout.em(words)
	local size = math.max(UiStyle.MinText, math.floor(math.min(0.32 * height, 0.65 * AMOUNT, room / (em + 2.05))))
	local tall = math.min(1.65 * size, 0.62 * height)
	local top = height - (tall + size) / 2 -- where the words start
	local badge = (em + 0.15) * size
	local width = badge + 1.9 * size
	local row = math.min(top, AMOUNT / 0.85, width / (1.07 + 0.85 * AwardsLayout.em(cells)))
	local big = math.max(UiStyle.MinText, math.floor(0.85 * row))
	local function middle(left: number, y: number, wide: number, high: number): Rect
		return Rect.new(left, y - high / 2, left + wide, y + high / 2)
	end
	return {
		brain = middle(0, top / 2, 0.95 * row, 0.95 * row),
		cells = middle(1.07 * row, top / 2, AwardsLayout.em(cells) * big, big),
		words = middle(0, height - tall / 2, em * size, size),
		badge = middle(badge, height - tall / 2, 1.9 * size, tall),
		width = width,
		size = size,
	}
end

-- `safe`: the safe area's size. `names`: what stands on each card, left to right. `mine`: which is the player's own.
function AwardsLayout.fit(safe: Vector2, names: { string }, mine: number?): Layout
	local w, h = safe.X, safe.Y
	local gap = math.max(4, 0.013 * h)
	local bar = math.max(52, 0.11 * h)
	local stage = h - bar
	local compact = stage < COMPACT_UNDER
	local head = math.max(46, 0.2 * stage) -- a phone's row of signs
	local cards, rows = fan(safe, stage, gap, head, names, mine)

	local wide = math.min(w / 2 - 0.33 * stage, 1.15 * stage) -- the signs' room on each side of the winner
	local left, right = w / 2 - 0.33 * stage - wide, w / 2 + 0.33 * stage
	local bigHeight = (if compact then 1.04 else 0.94) * stage
	local plate = math.max(0.09 * stage, 36) -- two lines of MinText
	return {
		floor = stage,
		winner = Rect.new(w / 2 - 0.36 * stage, 0, w / 2 + 0.36 * stage, stage),
		big = around(w / 2, (if compact then 0.48 else 0.5) * stage, 0.6 * bigHeight, bigHeight),
		title = if compact
			then around(left + 0.29 * wide, head / 2 + 1, 0.52 * wide, head - 8)
			else around(left + 0.55 * wide, 0.157 * stage, 0.76 * wide, 0.16 * stage),
		name = if compact
			then around(left + 0.78 * wide, head / 2 + 1, 0.42 * wide, 38)
			else around(left + 0.77 * wide, 0.243 * stage + plate / 2, 0.42 * wide, plate),
		stats = if compact
			then {
				around(right + 0.25 * wide, head / 2 - 1, 0.47 * wide, 34),
				around(right + 0.74 * wide, head / 2 + 2, 0.47 * wide, 34),
			}
			else {
				around(right + 0.22 * wide, 0.19 * stage, 0.45 * wide, 0.095 * stage),
				around(right + 0.68 * wide, 0.22 * stage, 0.45 * wide, 0.095 * stage),
			},
		tilt = if compact
			then { big = 6, title = -5, name = -3, stats = 2 }
			else { big = 6, title = -7, name = -5, stats = 6 },
		cards = cards,
		rows = rows,
	}
end

-- The three parts of the bar along the bottom, from left to right: the next goal, a waiting pack, PLAY AGAIN. `floor`:
-- where the bar starts (fit). PLAY AGAIN stands still when a pack comes or goes; the goal takes its room.
function AwardsLayout.bar(safe: Vector2, floor: number, hasPack: boolean): Bar
	local w, h = safe.X, safe.Y - floor
	local unit = math.min(h / 52, 1.9) -- a phone's bar is 52 px high; a big monitor's words stop growing
	local gap, edge = 8 * unit, 4
	local top, bottom = floor + 2, safe.Y - 2
	local right = w - edge
	local playLeft = right - math.min(200 * unit, 0.285 * w)
	local packRight = playLeft - gap
	local packLeft = packRight - math.min(136 * unit, 0.195 * w)
	return {
		unit = unit,
		goal = Rect.new(edge, top, if hasPack then packLeft - gap else packRight, bottom),
		pack = if hasPack then Rect.new(packLeft, top, packRight, bottom) else nil,
		play = Rect.new(playLeft, top, right, bottom),
	}
end

return AwardsLayout
