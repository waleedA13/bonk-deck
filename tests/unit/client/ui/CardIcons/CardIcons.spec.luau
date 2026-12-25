--!strict
-- What the Leader arrow keeps clear of (#266): the kill feed too, which starts right beside the round timer on a phone
-- (#18). The pieces are stand-ins with the real names, where KillFeedModel and Hud.luau put them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local ui = StarterPlayer.StarterPlayerScripts.Client.ui
local CardIcons = require(ui.CardIcons.CardIcons)
local CardIconsModel = require(ui.CardIcons.CardIconsModel)
local HudModel = require(ui.HudModel)
local KillFeedModel = require(ui.KillFeed.KillFeedModel)

local ARROW = Vector2.new(52, 52)

local function frame(name: string, position: Vector2, size: Vector2, parent: Instance): Frame
	local piece = Instance.new("Frame")
	piece.Name = name
	piece.Position = UDim2.fromOffset(position.X, position.Y)
	piece.Size = UDim2.fromOffset(size.X, size.Y)
	piece.Parent = parent
	return piece
end

describe("CardIcons.hudBoxes", function()
	for _, s in
		{
			{ name = "a Galaxy A06", size = Vector2.new(705, 280) },
			{ name = "the smallest phone, 568 x 320", size = Vector2.new(568, 262) },
		}
	do
		it(`keeps the arrow off the kill feed with the Leader straight behind you, on {s.name}`, function()
			local playerGui = Instance.new("Folder")
			local hud = Instance.new("ScreenGui")
			hud.Name = "Hud"
			hud.Parent = playerGui
			local root = frame("Root", Vector2.zero, s.size, hud)
			local pill = HudModel.Sizes.Pill * HudModel.scale(s.size)
			frame("RoundPill", Vector2.new((s.size.X - pill.X) / 2, 6), pill, root)

			local feed = Instance.new("ScreenGui")
			feed.Name = "KillFeed"
			feed.Parent = playerGui
			local layout = KillFeedModel.layout(s.size)
			local size = Vector2.new(
				KillFeedModel.lineWidth(layout.nameWidth),
				layout.lines * (KillFeedModel.LINE_HEIGHT + KillFeedModel.LINE_GAP)
			)
			local at = Vector2.new(s.size.X - KillFeedModel.RIGHT - size.X, layout.top)
			local lines = frame("Lines", at, size, feed)

			local behind = Vector2.new(s.size.X / 2 + 1, CardIconsModel.ARROW_MARGIN) -- over the round timer
			local function overFeed(): boolean
				local arrow =
					CardIconsModel.clearOf(behind, s.size, CardIcons.hudBoxes(playerGui, root.AbsolutePosition))
				return CardIconsModel.overlaps({ position = at, size = size }, arrow - ARROW / 2, ARROW)
			end
			local empty = overFeed()
			frame("Line1", Vector2.zero, Vector2.new(size.X, KillFeedModel.LINE_HEIGHT), lines)
			local showing = overFeed()
			playerGui:Destroy()

			expect(empty).toBe(true) -- no line: the arrow takes the short way, as before
			expect(showing).toBe(false)
		end)
	end
end)
