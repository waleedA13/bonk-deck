--!strict
-- The card icons over each player and the Leader marker (#17). Every rule has a spec, CardIcons only draws. It
-- touches no instances, except that leaderArrow reads the camera it is given.
-- Enemy icons match the owned-card fan (style sheet): the compact UiKit card, one icon per card with a copy count.
-- Spec: tests/unit/client/ui/CardIcons/CardIconsModel.spec.luau

local StormMath = require(script.Parent.Parent.Parent.vfx.StormMath)

local CardIconsModel = {}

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

-- A transparency faded by `amount` (0 to 1) of FADE toward invisible.
function CardIconsModel.faded(original: number, amount: number): number
	return original + (1 - original) * CardIconsModel.FADE * amount
end

return table.freeze(CardIconsModel)
