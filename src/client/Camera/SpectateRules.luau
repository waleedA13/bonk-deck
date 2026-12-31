--!strict
-- Pure rules for the spectator camera (#19): when it runs, who can be watched, next and previous, and the view
-- through the watched player's eyes. `cycle` and `keep` are ported from ragdoll-meme-party's SpectateRules (our
-- own code). Only pure modules and the style sheet, no game state, so it has specs. Spec: tests/unit/client/Camera/SpectateRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CardIconsModel = require(script.Parent.Parent.ui.CardIcons.CardIconsModel)
local HudModel = require(script.Parent.Parent.ui.HudModel)

local SpectateRules = {}

SpectateRules.BAR_SHARE = 0.1 -- the bar's height as a share of the safe area's height
SpectateRules.BAR_MAX = 64 -- px, the bar's tallest
SpectateRules.BAR_WIDTH = { share = 0.36, min = 280, max = 380 } -- min: room for a name between the arrows
SpectateRules.HANDS_LEFT = 0.12 -- of the height, from the middle: where the watched one's hands begin beside the bar
SpectateRules.CARD_GAP = 28 -- px from the bar's top to the card row's bottom, clear of the SPECTATING tag
SpectateRules.MIN_CARD_SCALE = 0.6 -- card icons smaller than this can't be read: hide the row instead

export type Layout = { barOffset: number, barHeight: number, barShift: number, cardScale: number }

-- Where the bar goes for a safe area this size: just above the HUD's HP and ammo (which shrink by HudModel.scale),
-- with the watched player's card row at the HUD's scale, or smaller when needed so it never reaches the round
-- timer's faces row. Short phones in landscape are about 240 to 270 px tall; on the shortest the row hides (0).
-- `barShift`: px from the middle. A phone's bar would cover the watched one's hands and gun (#265): it ends left of them,
-- or at the screen's left edge.
function SpectateRules.layout(safe: Vector2): Layout
	local scale = HudModel.scale(safe)
	local sizes = HudModel.Sizes
	local barOffset = math.ceil((sizes.Margin + sizes.Vitals.Y) * scale) + 6
	local barHeight = math.clamp(safe.Y * SpectateRules.BAR_SHARE, UiStyle.MinTouch + 6, SpectateRules.BAR_MAX)
	local pillBottom = (sizes.Margin + sizes.Pill.Y) * scale
	local room = safe.Y - barOffset - barHeight - SpectateRules.CARD_GAP - pillBottom
	local cardScale = math.min(scale, room / CardIconsModel.ICON.Y)
	if cardScale < SpectateRules.MIN_CARD_SCALE then
		cardScale = 0
	end
	local width = SpectateRules.BAR_WIDTH
	local barWidth = math.clamp(safe.X * width.share, width.min, width.max)
	local barShift = if safe.Y < HudModel.PHONE_HEIGHT
		then math.clamp(safe.Y * SpectateRules.HANDS_LEFT - barWidth / 2, math.min((barWidth - safe.X) / 2, 0), 0)
		else 0
	return { barOffset = barOffset, barHeight = barHeight, barShift = barShift, cardScale = cardScale }
end

-- Runs in a round once you are out of it (knocked out, or joined late), stays on the last view through the draft
-- (the draft screen covers it and nobody is in a round then), and hands the camera back when your next round
-- starts (InRound true again), at match end and in the intermission. Never starts with nobody to watch: at a
-- round's end InRound clears for everyone, the winner too, before the next phase arrives. Never runs while you are
-- out of the match (`inMatch` false, #135: you sit in the main menu, which owns the camera).
function SpectateRules.active(
	phase: any,
	inRound: boolean,
	wasActive: boolean,
	hasTargets: boolean,
	inMatch: boolean?
): boolean
	if inMatch == false then
		return false
	end
	if phase == "Round" then
		return not inRound and (wasActive or hasTargets)
	end
	return phase == "Draft" and wasActive
end

-- The tag on the bar and its width in px. In a full match a player who pressed PLAY waits for a seat (the server's
-- `MatchQueued`, #135) and would otherwise look like someone who is only watching.
function SpectateRules.tag(queued: unknown): { text: string, width: number }
	return if queued == true then { text = "WAITING TO JOIN", width = 150 } else { text = "SPECTATING", width = 104 }
end

export type Entry = { id: number, inRound: boolean }

-- Everyone else still standing in this round, in a stable order: players by id, then bots (negative ids, #22).
function SpectateRules.targets(entries: { Entry }, localId: number): { number }
	local list = {}
	for _, entry in entries do
		if entry.inRound and entry.id ~= localId then
			table.insert(list, entry.id)
		end
	end
	table.sort(list, function(a, b)
		if (a < 0) ~= (b < 0) then
			return b < 0
		end
		return a < b
	end)
	return list
end

-- The option `step` places after `current` (1 next, -1 previous), wrapping at both ends. Starts at the first
-- option when `current` isn't in the list.
function SpectateRules.cycle<T>(options: { T }, current: T?, step: number): T?
	local index = if current ~= nil then table.find(options, current) else nil
	if index == nil then
		return options[1]
	end
	return options[(index - 1 + step) % #options + 1]
end

-- Keeps `current` while it's still an option (still standing), otherwise moves to the first one.
function SpectateRules.keep<T>(options: { T }, current: T?): T?
	if current ~= nil and table.find(options, current) then
		return current
	end
	return options[1]
end

-- The watched player's eyes: at their head, looking level the way their body faces. Only the body's turn
-- replicates (the engine sends no look pitch for another player), so the view is level. A body facing straight
-- up or down (a ragdoll) keeps a level view along -Z rather than a broken one.
function SpectateRules.eye(headPosition: Vector3, facing: Vector3): CFrame
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	return CFrame.lookAt(headPosition, headPosition + flat.Unit)
end

-- How far to move toward the goal this frame (frame-rate independent): 0 with no time, never past 1.
function SpectateRules.smoothing(dt: number, rate: number): number
	return math.clamp(1 - math.exp(-rate * dt), 0, 1)
end

return SpectateRules
