--!strict
-- Where everything on the awards screen goes (#25, "Order Up"): the winner in the hatch between two sets of signs,
-- up to six award trays on the belt below, and the rewards strip with CONTINUE along the bottom. Pure: px of the
-- safe area in, px out, so the specs can check every screen size with the longest names.
-- Spec: tests/unit/client/ui/Awards/AwardsLayout.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LunchSet = require(script.Parent.Parent.LunchSet)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local AwardsLayout = {}

AwardsLayout.LINE = 1.21 -- FredokaOne's line height over its text size
local WORD_EM = 5.9 -- "knocked out", the longest word under a number
local ONE_LINE_EM = 6.5 -- a longer name takes two lines
local TRAY_PAD = 6 -- px a tray is wider than its name
local DETAILED_FROM = 130 -- px of tray height that has room for the award's name too
-- A tray's name stays on one line while it comes out at least this big: in px, and in a share of the tray's height.
local EASY, EASY_SHARE = 18, 0.1

-- A row: where it starts and how tall it is, both a share of the tray's height.
export type Rows = { trophy: { number }, number: { number }, word: { number }, name: { number }, award: { number } }

AwardsLayout.LIFT = 0.03 -- of a tray's height: how much higher the local player's stands

-- The award's name needs its own row; a small tray gives that room to the player's name. The trophy stands out over
-- the tray's top edge: only there is it big enough on a phone to see it move.
AwardsLayout.DETAILED = {
	trophy = { -0.08, 0.48 },
	number = { 0.03, 0.35 },
	word = { 0.385, 0.14 },
	name = { 0.53, 0.265 }, -- two lines of MinText on a phone's big tray
	award = { 0.795, 0.135 }, -- over the tray's lower lip
}
AwardsLayout.COMPACT = {
	trophy = { -0.08, 0.5 },
	number = { 0.03, 0.37 },
	word = { 0.405, 0.16 },
	name = { 0.57, 0.335 },
	award = { 0, 0 },
}

export type Layout = {
	unit: number, -- px a stage unit
	centre: Vector2, -- the stage's middle
	winner: Rect,
	title: Rect,
	name: Rect,
	stats: { Rect },
	trays: { Rect },
	belt: Rect, -- its top, behind the trays
	rail: Rect, -- its rollers and striped edge
	tilt: { title: number, name: number, stats: { number } }, -- degrees
	big: Rect, -- the middle tray of a group, before the row (when not `detailed`)
	rewards: Rect,
	continue: Rect,
	detailed: boolean, -- the row's trays have room for the award's name
	rows: Rows,
}

-- The most a letter takes, in text sizes (measured from FredokaOne). Rounded up, so text never comes out wider.
local function letterEm(letter: string): number
	if #letter > 1 or letter == "W" then
		return 1
	elseif string.find(letter, "[MmQ_]") then
		return 0.87
	elseif string.find(letter, "[%uw]") then
		return 0.8
	elseif string.find(letter, "[ijl .!]") then
		return 0.33
	end
	return 0.64
end

-- How wide a text is on one line, in text sizes.
function AwardsLayout.em(text: string): number
	local em = 0
	for _, code in utf8.codes(text) do
		em += letterEm(utf8.char(code))
	end
	return em
end

-- A name ready to draw, how wide its widest line is (in text sizes) and how many lines it takes. A long one is cut
-- in two where the halves are most alike, or at a space or a capital near there: a label would shrink it instead of
-- breaking it. Halves narrower than the tray's own word all count the same.
function AwardsLayout.split(name: string): (string, number, number)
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
			local score = math.max(em, WORD_EM) + em / 100 - (if space then 1.5 elseif capital then 1 else 0)
			if score < best then
				text, widest, best = `{left}\n{right}`, em, score
			end
		end
	end
	return text, widest, 2
end

-- The text size that fills a box without leaving it. It only drops under MinText for six long names on a screen
-- under 640 px wide, or six made of only the widest letters: small and whole beats running over the next tray.
function AwardsLayout.textSize(em: number, lines: number, width: number, height: number): number
	return math.floor(math.min(width / em, height / (lines * AwardsLayout.LINE)))
end

-- A name and its text size in a box: in two lines only where one would come out smaller than `least`.
local function fitName(name: string, width: number, height: number, least: number): (string, number)
	local whole = AwardsLayout.textSize(AwardsLayout.em(name), 1, width, height)
	if whole >= least then
		return name, whole
	end
	local text, em, lines = AwardsLayout.split(name)
	return text, AwardsLayout.textSize(em, lines, width, height)
end

-- How far a tray's name box and its text stand from the tray's sides. The box stays inside the painted border, its own
-- outline too; a small tray only spares the border's dark line.
function AwardsLayout.sides(tray: Rect, rows: Rows): (number, number)
	local box = (if rows.award[2] > 0 then 0.036 else 0.023) * tray.Height + 3
	return box, box + 0.03 * tray.Height
end

-- A name on a tray with these rows. A short one stops growing before it shouts louder than the number.
function AwardsLayout.trayName(tray: Rect, rows: Rows, name: string): (string, number)
	local height, easy = tray.Height * rows.name[2], math.max(EASY, EASY_SHARE * tray.Height)
	local _, side = AwardsLayout.sides(tray, rows)
	local text, size = fitName(name, tray.Width - 2 * side, height, easy)
	if size < UiStyle.MinText then -- readable comes before roomy
		text, size = fitName(name, tray.Width - 2 * UiStyle.Outline.Ui, height, easy)
		size = math.min(size, UiStyle.MinText)
	end
	return text, math.min(size, math.floor(tray.Width / 6))
end

-- What a sign has for its words: between its two painted screws and above its lower lip.
function AwardsLayout.face(sign: Rect): Rect
	local h = sign.Height
	return Rect.new(sign.Min.X + 0.36 * h, sign.Min.Y + 0.04 * h, sign.Max.X - 0.36 * h, sign.Min.Y + 0.87 * h)
end

-- The winner's name on its sign.
function AwardsLayout.signName(sign: Rect, name: string): (string, number)
	local face = AwardsLayout.face(sign)
	return fitName(name, face.Width, face.Height, UiStyle.MinText)
end

-- The square a tray's trophy fills: in the left half where that is wide enough, else against the left edge. On a
-- narrow, tall tray (4:3) it is smaller, so the number keeps its room.
function AwardsLayout.trophy(tray: Rect, rows: Rows): Rect
	local size = math.min(rows.trophy[2] * tray.Height, 0.6 * tray.Width)
	local x = tray.Min.X + math.max(0, 0.27 * tray.Width - size / 2)
	local y = tray.Min.Y + rows.trophy[1] * tray.Height
	return Rect.new(x, y, x + size, y + size)
end

-- Where a phone's group of big trays stands, side by side in the middle.
function AwardsLayout.group(layout: Layout, count: number): { Rect }
	local big = layout.big
	local trays = {}
	for i = 1, count do
		local x = (i - (count + 1) / 2) * 1.06 * big.Width
		trays[i] = Rect.new(big.Min.X + x, big.Min.Y, big.Max.X + x, big.Max.Y)
	end
	return trays
end

-- `safe`: the safe area's size. `names`: what stands on each tray, in order.
function AwardsLayout.fit(safe: Vector2, names: { string }): Layout
	local w, h = safe.X, safe.Y
	local gap = math.max(4, 0.013 * h)
	local bar = math.max(48, 0.12 * h)
	local rail = math.max(10, 0.035 * h) -- the striped half of the belt's edge, under the trays
	local tray = math.max(106, 0.33 * h)
	local top = h - bar - tray - rail - 3 * gap -- what the winner and the signs get
	local trayY = top + gap

	local detailed = tray >= DETAILED_FROM
	local bigHeight = math.max(tray, 128)
	local bigTop = trayY + tray + (if detailed then 0 else 0.4 * rail) - bigHeight
	-- A phone's big trays reach up over the row, so its signs end above their trophies and fill what is left.
	local above = AwardsLayout.LIFT - AwardsLayout.DETAILED.trophy[1]
	local signs = if detailed then top else bigTop - above * bigHeight - 3 -- 3 px: a tilted corner

	local winnerWidth = 1.2 * top
	local side = math.min((w - winnerWidth) / 2 - 2 * gap, 1.9 * top)
	local left, right = w / 2 - winnerWidth / 2 - gap - side, w / 2 + winnerWidth / 2 + gap
	local nameHeight = if detailed then 0.24 * signs else math.max(0.45 * signs, 42) -- 42: two lines of MinText
	local function sign(x: number, y: number, height: number): Rect
		return Rect.new(x, y, x + side, y + height)
	end

	-- Every tray gets what its name needs, then an equal share of what is left. Too much for the belt: all shrink.
	local need, total = {}, 0
	for i, name in names do
		local _, em = AwardsLayout.split(name)
		need[i] = math.max(em, WORD_EM) * UiStyle.MinText + TRAY_PAD
		total += need[i]
	end
	local room = w - 2 * gap - (#names - 1) * gap
	local extra, shrink = math.max(0, room - total) / math.max(#names, 1), math.min(1, room / math.max(total, 1))
	local widths, row = {}, (#names - 1) * gap
	for i in names do
		local least = need[i] * shrink
		widths[i] = math.max(least, math.min(least + extra, 1.1 * tray))
		row += widths[i]
	end
	local trays: { Rect } = {}
	local x = (w - row) / 2
	for i, width in widths do
		trays[i] = Rect.new(x, trayY, x + width, trayY + tray)
		x += width + gap
	end

	local bigWidth = 1.05 * bigHeight
	local barY = h - gap - bar
	local continueWidth = math.max(150, 0.2 * w)
	local unit = top / (LunchSet.COUNTER_BACK - LunchSet.HATCH_TOP) -- the winner stands on the counter's far edge
	return {
		unit = unit,
		centre = Vector2.new(w / 2, top - LunchSet.COUNTER_BACK * unit),
		winner = Rect.new((w - winnerWidth) / 2, 0, (w + winnerWidth) / 2, top),
		title = if detailed then sign(left, 0.05 * signs, 0.4 * signs) else sign(left, 0, signs - nameHeight - 1),
		name = sign(left, if detailed then 0.5 * signs else signs - nameHeight, nameHeight),
		stats = if detailed
			then { sign(right, 0.1 * signs, 0.3 * signs), sign(right, 0.47 * signs, 0.3 * signs) }
			else { sign(right, 0.03 * signs, 0.43 * signs), sign(right, 0.54 * signs, 0.43 * signs) },
		tilt = if detailed
			then { title = -6, name = -4, stats = { 3, -2 } }
			else { title = -3, name = -2, stats = { 1.5, -1 } },
		trays = trays,
		belt = Rect.new(0, trayY - gap / 2, w, trayY + tray - rail),
		rail = Rect.new(0, trayY + tray - rail, w, trayY + tray + rail),
		big = Rect.new((w - bigWidth) / 2, bigTop, (w + bigWidth) / 2, bigTop + bigHeight),
		rewards = Rect.new(gap, barY, w - 2 * gap - continueWidth, barY + bar),
		continue = Rect.new(w - gap - continueWidth, barY, w - gap, barY + bar),
		detailed = detailed,
		rows = if detailed then AwardsLayout.DETAILED else AwardsLayout.COMPACT,
	}
end

return AwardsLayout
