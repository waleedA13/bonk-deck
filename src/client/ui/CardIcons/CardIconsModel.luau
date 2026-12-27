--!strict
-- The card icons over each player and the Leader marker (#17). Every rule has a spec, CardIcons only draws. It
-- touches no instances, except that leaderArrow reads the camera it is given.
-- Enemy icons match the owned-card fan (style sheet): the compact UiKit card, one icon per card with a copy count.
-- Spec: tests/unit/client/ui/CardIcons/CardIconsModel.spec.luau

local HudModel = require(script.Parent.Parent.HudModel)
local StormMath = require(script.Parent.Parent.Parent.vfx.StormMath)

local CardIconsModel = {}

local CLEAR = Vector2.new(28, 28) -- px round the Leader arrow's middle: its disc, rim and a small gap
local TOUCH = Vector2.new(27, 27) -- a little less, so rounding never finds it still touching what it just cleared
local HOLD = 16 -- px of way the arrow gives up before it changes to the other end of what it slid off

CardIconsModel.MAX_ICONS = 5 -- past this, the last slot becomes a "+n" chip
CardIconsModel.ICON = Vector2.new(30, 42) -- px, fixed so icons read the same at any distance (phone check)
CardIconsModel.GAP = 3 -- px between icons
CardIconsModel.FADE = 0.75 -- how far the round timer fades while icons are behind it
CardIconsModel.MAX_DISTANCE = 120 -- studs; past this the billboard hides (clutter and cost)
CardIconsModel.ARROW_MARGIN = 40 -- px from the edge of the Leader arrow's layer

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

-- The icons to draw, in pick order, and how many more cards hide behind the "+n" chip.
function CardIconsModel.icons(build: Build): ({ Icon }, number)
	local all = build.order
	local shown = if #all > CardIconsModel.MAX_ICONS then CardIconsModel.MAX_ICONS - 1 else #all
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

function CardIconsModel.countText(count: number): string?
	return if count > 1 then `x{count}` else nil
end

-- The billboard's width in px for `icons` icons plus the overflow chip when `overflow` > 0.
function CardIconsModel.width(icons: number, overflow: number): number
	local slots = icons + (if overflow > 0 then 1 else 0)
	return if slots == 0 then 0 else slots * CardIconsModel.ICON.X + (slots - 1) * CardIconsModel.GAP
end

-- The Leader's id from a LeaderChanged payload; nil for nobody or a payload that isn't one.
function CardIconsModel.leader(payload: any): number?
	if type(payload) ~= "table" or type(payload.leader) ~= "number" then
		return nil
	end
	return payload.leader
end

-- Who the edge arrow points at: the Leader, unless that is you (`me`) or the player you are watching, whose eyes you
-- look through (their head is always off your screen).
function CardIconsModel.arrowTo(leader: number?, me: number, watched: number?): number?
	return if leader ~= me and leader ~= watched then leader else nil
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

-- Where the Leader arrow goes in its layer (`corner`: the layer's AbsolutePosition), its rotation in degrees (0 =
-- pointing right, 90 = down) and whether `target` is really on screen, not just clear of the margin. The arrow turns
-- around the point the camera looks at: the middle of the whole screen, not of the layer, which starts under the top bar.
function CardIconsModel.leaderArrow(
	camera: Camera,
	target: Vector3,
	corner: Vector2,
	size: Vector2
): (Vector2, number, boolean)
	local offset = Vector3.new(corner.X, corner.Y, 0)
	-- screen space, under the top bar like the GUI
	local point, onScreen = camera:WorldToScreenPoint(target)
	local ahead = camera:WorldToScreenPoint(camera.CFrame.Position + camera.CFrame.LookVector) - offset
	local look = Vector2.new(ahead.X, ahead.Y)
	local at, angle = StormMath.edgeArrow(point - offset, size, CardIconsModel.ARROW_MARGIN, look)
	return at, angle, onScreen
end

-- From `at` on the margin line round the layer (`low` to `high`), clockwise (`turn` 1) or the other way (-1), to the
-- first place clear of every box, and how far that is. nil: there is none.
local function slide(at: Vector2, low: Vector2, high: Vector2, boxes: { Rect }, turn: number): (Vector2?, number)
	local far = 0
	for _ = 1, 4 * (#boxes + 1) do -- each step ends at a box's end or a corner
		local hit: Rect? = nil
		for _, box in boxes do
			if CardIconsModel.overlaps(box, at - TOUCH, 2 * TOUCH) then
				hit = box
				break
			end
		end
		if hit == nil then
			return at, far
		end
		local first, last = hit.position - CLEAR, hit.position + hit.size + CLEAR
		local ahead = turn > 0
		local to: Vector2
		if at.Y <= low.Y and (if ahead then at.X < high.X else at.X > low.X) then -- along the top
			to = Vector2.new(if ahead then math.min(last.X, high.X) else math.max(first.X, low.X), at.Y)
		elseif at.X >= high.X and (if ahead then at.Y < high.Y else at.Y > low.Y) then -- the right
			to = Vector2.new(at.X, if ahead then math.min(last.Y, high.Y) else math.max(first.Y, low.Y))
		elseif at.Y >= high.Y and (if ahead then at.X > low.X else at.X < high.X) then -- the bottom
			to = Vector2.new(if ahead then math.max(first.X, low.X) else math.min(last.X, high.X), at.Y)
		else -- the left
			to = Vector2.new(at.X, if ahead then math.max(first.Y, low.Y) else math.min(last.Y, high.Y))
		end
		far += (to - at).Magnitude
		at = to
	end
	return nil, math.huge
end

-- `n` itself, or the edge line it is a rounding error away from.
local function snap(n: number, low: number, high: number): number
	return if math.abs(n - low) < 0.01 then low elseif math.abs(n - high) < 0.01 then high else n
end

-- Where the Leader arrow goes so that none of the `boxes` covers its disc: `at` (from leaderArrow) if it is clear of
-- them all, or else the nearest clear place along the edge of its `layer`. `last` is where it was drawn before: between
-- two ends as near as each other it stays at the one it is at.
function CardIconsModel.clearOf(at: Vector2, layer: Vector2, boxes: { Rect }, last: Vector2?): Vector2
	local low = Vector2.new(CardIconsModel.ARROW_MARGIN, CardIconsModel.ARROW_MARGIN)
	local high = layer - low
	at = Vector2.new(snap(at.X, low.X, high.X), snap(at.Y, low.Y, high.Y))
	local ahead, there = slide(at, low, high, boxes, 1)
	local back, thither = slide(at, low, high, boxes, -1)
	if ahead == nil or back == nil then
		return at
	end
	if last and (last - ahead).Magnitude < 1 then
		there -= HOLD
	elseif last and (last - back).Magnitude < 1 then
		thither -= HOLD
	end
	return if there <= thither then ahead else back
end

-- A transparency faded by `amount` (0 to 1) of FADE toward invisible.
function CardIconsModel.faded(original: number, amount: number): number
	return original + (1 - original) * CardIconsModel.FADE * amount
end

return table.freeze(CardIconsModel)
