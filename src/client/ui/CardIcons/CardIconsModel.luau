--!strict
-- The card icons over each player and the Leader marker (#17). Every rule has a spec, CardIcons only draws. It
-- touches no instances.
-- Enemy icons match the owned-card fan (style sheet): the compact UiKit card, one icon per card with a copy count.
-- Spec: tests/unit/client/ui/CardIcons/CardIconsModel.spec.luau

local HudModel = require(script.Parent.Parent.HudModel)

local CardIconsModel = {}

CardIconsModel.MAX_ICONS = 5 -- past this, the last slot becomes a "+n" chip
CardIconsModel.ICON = Vector2.new(30, 42) -- px, fixed so icons read the same at any distance (phone check)
CardIconsModel.GAP = 3 -- px between icons
CardIconsModel.MARK = 40 -- px, a mark after the icons: the Curse on them, or that no more land (#109). 28 got lost beside the cards
CardIconsModel.FADE = 0.75 -- how far the round timer fades while icons are behind it
CardIconsModel.MARK_FADE = 0.92 -- and while a Curse's mark is: the timer is drawn over it, and made it pale
CardIconsModel.TOUCH = 8 -- px: crown, skulls and faces are round, so a smaller overlap is mostly empty corners (of a tag, a thin strip)
CardIconsModel.MAX_DISTANCE = 120 -- studs; past this the billboard hides (clutter and cost)
CardIconsModel.HEAD_OFFSET = Vector3.new(0, 2.6, 0) -- studs over the head; the curse card hangs from here too

CardIconsModel.HEIGHT = CardIconsModel.ICON.Y + 6 -- px, a billboard with icons only; the 6 is room for their "x2"

-- The Leader's marker over their icons, px (look A, 2026-12-25): the crown on the name's ink tag, then the win dots.
CardIconsModel.CROWN = Vector2.new(64, 44)
CardIconsModel.TUCK = 8 -- of the crown's foot, behind the tag
CardIconsModel.TAG = 24
CardIconsModel.DOT = 11

export type Icon = { cardId: string, count: number }
export type Build = { order: { string }, counts: { [string]: number } }

function CardIconsModel.newBuild(): Build
	return { order = {}, counts = {} }
end

-- Add a picked card; false (and nothing added) for a Curse, which lands on the Leader, not the picker.
function CardIconsModel.add(build: Build, cardId: string, cardType: string?): boolean
	if cardType == "Curse" then
		return false
	end
	if build.counts[cardId] == nil then
		table.insert(build.order, cardId)
	end
	build.counts[cardId] = (build.counts[cardId] or 0) + 1
	return true
end

-- Whether every build ends on a RoundState. Drafted cards last the match. With hands on (#109) played cards last their
-- round, and a running round clears nothing: a joiner may get its cards before its RoundState.
function CardIconsModel.clears(hands: boolean, phase: string?, lastRound: number?, round: number): boolean
	if hands then
		return phase ~= nil and phase ~= "Round"
	end
	return HudModel.clearsHand(lastRound, round)
end

-- The icons to draw, in pick order, and how many more cards hide behind the "+n" chip. `marks` (a Curse's) take cards'
-- room, so a row never gets wider and in a crowd you still see whose it is.
function CardIconsModel.icons(build: Build, marks: number?): ({ Icon }, number)
	local all = build.order
	local room = CardIconsModel.MAX_ICONS * (CardIconsModel.ICON.X + CardIconsModel.GAP)
		- (marks or 0) * (CardIconsModel.MARK + CardIconsModel.GAP)
	local slots = math.floor(room / (CardIconsModel.ICON.X + CardIconsModel.GAP))
	local shown = if #all > slots then slots - 1 else #all
	local icons: { Icon } = {}
	local hidden = 0
	for i, id in all do
		if i <= shown then
			table.insert(icons, { cardId = id, count = build.counts[id] })
		else
			hidden += build.counts[id]
		end
	end
	return icons, hidden
end

-- The cards to draw over a player's head: none while you play, because rows of them covered a fight (#421). What a card
-- does on a body or gun still shows, and so do a Curse's marks.
function CardIconsModel.overHead(build: Build?, spectating: boolean): Build?
	return if spectating then build else nil
end

function CardIconsModel.countText(count: number): string?
	return if count > 1 then `x{count}` else nil
end

-- The billboard's width in px for `icons` icons plus the overflow chip when `overflow` > 0, and the `marks` after them.
function CardIconsModel.width(icons: number, overflow: number, marks: number?): number
	local slots, after = icons + (if overflow > 0 then 1 else 0), marks or 0
	local gaps = math.max(slots + after - 1, 0)
	return slots * CardIconsModel.ICON.X + after * CardIconsModel.MARK + gaps * CardIconsModel.GAP
end

-- The Leader's id from a LeaderChanged payload; nil for nobody or a payload that isn't one.
function CardIconsModel.leader(payload: any): number?
	if type(payload) ~= "table" or type(payload.leader) ~= "number" then
		return nil
	end
	return payload.leader
end

-- The name of a fighter's billboard in PlayerGui; CurseFx hangs its card next to it.
function CardIconsModel.guiName(userId: number): string
	return `Icons{userId}`
end

export type Marker = { name: number, dots: number, height: number, lift: number }

-- Where the marker's parts start, px from the billboard's top, and the whole height with the icons. A part that isn't
-- there takes no room: `cards` is false with no card or mark to show, `dots` for a bot, whose wins nobody sends. `lift` is
-- the SizeOffset that keeps the billboard's foot where everyone's is, so it grows up only.
function CardIconsModel.marker(cards: boolean, dots: boolean): Marker
	local name = CardIconsModel.CROWN.Y - CardIconsModel.TUCK
	local below = name + CardIconsModel.TAG
	local height = (if dots then below + 1 + CardIconsModel.DOT else below)
		+ (if cards then CardIconsModel.HEIGHT else 0)
	return { name = name, dots = below + 1, height = height, lift = 0.5 - CardIconsModel.HEIGHT / 2 / height }
end

function CardIconsModel.winPips(wins: number, needed: number): number
	return math.clamp(math.floor(wins), 0, needed)
end

export type Rect = { position: Vector2, size: Vector2 }

-- Whether an icon row (screen position and size, px) overlaps `rect`; touching edges and empty rows don't count.
function CardIconsModel.overlaps(rect: Rect, position: Vector2, size: Vector2): boolean
	if size.X <= 0 or size.Y <= 0 then
		return false
	end
	local a, b = rect.position, rect.position + rect.size
	local c, d = position, position + size
	return c.X < b.X and d.X > a.X and c.Y < b.Y and d.Y > a.Y
end

-- Whether any of a billboard's `parts`, from its top left corner at `at` on the screen, is behind one of the timer's.
function CardIconsModel.behind(timer: { Rect }, parts: { Rect }, at: Vector2): boolean
	for _, part in parts do
		local from = at + part.position
		for _, piece in timer do
			local over = (from + part.size):Min(piece.position + piece.size) - from:Max(piece.position)
			if math.min(over.X, over.Y) > CardIconsModel.TOUCH then
				return true
			end
		end
	end
	return false
end

-- How far the round timer fades over a row with `marks` marks.
function CardIconsModel.fade(marks: number): number
	return if marks > 0 then CardIconsModel.MARK_FADE else CardIconsModel.FADE
end

-- A transparency faded by `amount` (0 to 1) toward invisible.
function CardIconsModel.faded(original: number, amount: number): number
	return original + (1 - original) * amount
end

return table.freeze(CardIconsModel)
