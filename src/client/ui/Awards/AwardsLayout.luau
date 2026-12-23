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

-- A row: where it starts and how tall it is, both a share of the tray's height.
export type Rows = { trophy: { number }, number: { number }, word: { number }, name: { number }, award: { number } }

AwardsLayout.LIFT = 0.03 -- of a tray's height: how much higher the local player's stands

-- The award's name needs its own row; a small tray gives that room to the player's name. The trophy stands out over
-- the tray's top edge: only there is it big enough on a phone to see it move.
AwardsLayout.DETAILED = {
	trophy = { -0.08, 0.48 },
	number = { 0.04, 0.35 },
	word = { 0.4, 0.14 },
	name = { 0.55, 0.26 },
	award = { 0.81, 0.14 },
}
AwardsLayout.COMPACT = {
	trophy = { -0.08, 0.51 },
	number = { 0.04, 0.38 },
	word = { 0.43, 0.17 },
	name = { 0.6, 0.36 },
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
	belt: Rect,
	rail: Rect,
	tilt: { title: number, name: number, stats: { number } },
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
-- in two where the halves are most alike, or at a space or a capital near there: a label would shrink it instead of breaking it.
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
			local score = em - (if space then 1.5 elseif capital then 1 else 0)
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

-- The text size of a name on a tray with these rows.
function AwardsLayout.nameSize(tray: Rect, rows: Rows, name: string): number
	local _, em, lines = AwardsLayout.split(name)
	return AwardsLayout.textSize(em, lines, tray.Width - 2 * UiStyle.Outline.Ui, tray.Height * rows.name[2])
end

-- The winner's name on its sign and its text size: in two lines only where one would be too small to read.
function AwardsLayout.signName(sign: Rect, name: string): (string, number)
	local width = sign.Width - 4 * UiStyle.Outline.Ui
	local whole = AwardsLayout.textSize(AwardsLayout.em(name), 1, width, sign.Height)
	if whole >= UiStyle.MinText then
		return name, whole
	end
	local text, em, lines = AwardsLayout.split(name)
	return text, AwardsLayout.textSize(em, lines, width, sign.Height)
end

function AwardsLayout.face(sign: Rect): Rect
	return sign
end

function AwardsLayout.trayName(tray: Rect, rows: Rows, name: string): (string, number)
	return (AwardsLayout.split(name)), AwardsLayout.nameSize(tray, rows, name)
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
	local tray = math.max(106, 0.36 * h)
	local top = h - bar - tray - 3 * gap -- what the winner and the signs get
	local trayY = top + gap

	local detailed = tray >= DETAILED_FROM
	local bigHeight = math.max(tray, DETAILED_FROM + 4)
	local bigTop = trayY + tray - bigHeight
	-- A phone's big trays reach up over the row, so its signs end above their trophies and fill what is left.
	local above = AwardsLayout.LIFT - AwardsLayout.DETAILED.trophy[1]
	local signs = if detailed then top else bigTop - above * bigHeight - 1

	local winnerWidth = 1.2 * top
	local side = math.min((w - winnerWidth) / 2 - 2 * gap, 1.9 * top)
	local left, right = w / 2 - winnerWidth / 2 - gap - side, w / 2 + winnerWidth / 2 + gap
	local function sign(x: number, y: number, width: number, height: number): Rect
		return Rect.new(x, y * signs, x + width, (y + height) * signs)
	end
	local half = (side - gap) / 2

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
		title = if detailed then sign(left, 0.1, side, 0.42) else sign(left, 0.03, side, 0.46),
		name = if detailed then sign(left, 0.63, side, 0.3) else sign(left, 0.53, side, 0.47),
		stats = {
			sign(right, if detailed then 0.12 else 0.05, half, if detailed then 0.78 else 0.9),
			sign(right + half + gap, if detailed then 0.12 else 0.05, half, if detailed then 0.78 else 0.9),
		},
		trays = trays,
		belt = Rect.new(0, 0, 0, 0),
		rail = Rect.new(0, 0, 0, 0),
		tilt = { title = 0, name = 0, stats = { 0, 0 } },
		big = Rect.new((w - bigWidth) / 2, bigTop, (w + bigWidth) / 2, trayY + tray),
		rewards = Rect.new(gap, barY, w - 2 * gap - continueWidth, barY + bar),
		continue = Rect.new(w - gap - continueWidth, barY, w - gap, barY + bar),
		detailed = detailed,
		rows = if detailed then AwardsLayout.DETAILED else AwardsLayout.COMPACT,
	}
end

return AwardsLayout
