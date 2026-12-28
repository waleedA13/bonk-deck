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
local CalloutRules = require(ui.Callouts.CalloutRules)
local HudModel = require(ui.HudModel)
local KillFeedModel = require(ui.KillFeed.KillFeedModel)

local ARROW = Vector2.new(52, 52)
local EDGE = CardIconsModel.ARROW_MARGIN

local function frame(name: string, position: Vector2, size: Vector2, parent: Instance): Frame
	local piece = Instance.new("Frame")
	piece.Name = name
	piece.Position = UDim2.fromOffset(position.X, position.Y)
	piece.Size = UDim2.fromOffset(size.X, size.Y)
	piece.Parent = parent
	return piece
end

-- A phone with the round timer and an empty feed. `place`: where the arrow goes from `from`.
local function phone(size: Vector2)
	local playerGui = Instance.new("Folder")
	local hud = Instance.new("ScreenGui")
	hud.Name = "Hud"
	hud.Parent = playerGui
	local root = frame("Root", Vector2.zero, size, hud)
	local pill = HudModel.Sizes.Pill * HudModel.scale(size)
	frame("RoundPill", Vector2.new((size.X - pill.X) / 2, 6), pill, root)

	local feed = Instance.new("ScreenGui")
	feed.Name = "KillFeed"
	feed.Parent = playerGui
	local layout = KillFeedModel.layout(size)
	local width = KillFeedModel.lineWidth(layout.nameWidth)
	local at = Vector2.new(size.X - KillFeedModel.RIGHT - width, layout.top)
	local room = layout.lines * (KillFeedModel.LINE_HEIGHT + KillFeedModel.LINE_GAP)
	local lines = frame("Lines", at, Vector2.new(width, room), feed)
	local line = Vector2.new(width, KillFeedModel.LINE_HEIGHT)
	return {
		line = { position = at, size = line },
		knockout = function()
			frame("Line1", Vector2.zero, line, lines)
		end,
		words = function(layer: number): CardIconsModel.Rect -- the pop-up words, as wide as they get
			local gui = Instance.new("ScreenGui")
			gui.Name = "BonkCallouts"
			gui.DisplayOrder = layer
			gui.Parent = playerGui
			local _, box = CalloutRules.place(size, (size.Y - 58) / 2)
			local spot = box :: Rect
			frame("Sticker", spot.Min, Vector2.new(spot.Width, spot.Height), gui)
			return { position = spot.Min, size = Vector2.new(spot.Width, spot.Height) }
		end,
		place = function(from: Vector2): Vector2
			return CardIconsModel.clearOf(from, size, CardIcons.hudBoxes(playerGui, root.AbsolutePosition))
		end,
		destroy = function()
			playerGui:Destroy()
		end,
	}
end

describe("CardIcons.hudBoxes", function()
	for _, s in
		{
			-- `level`: how far down the arrow is for a Leader level with you, to your right
			{ name = "a Galaxy A06", size = Vector2.new(705, 280), level = 98 },
			{ name = "the smallest phone, 568 x 320", size = Vector2.new(568, 262), level = 86 },
		}
	do
		it(`keeps the arrow off the kill feed with the Leader straight behind you, on {s.name}`, function()
			local screen = phone(s.size)
			local behind = Vector2.new(s.size.X / 2 + 1, EDGE) -- over the round timer
			local function overFeed(): boolean
				return CardIconsModel.overlaps(screen.line, screen.place(behind) - ARROW / 2, ARROW)
			end
			local empty = overFeed()
			screen.knockout()
			local showing = overFeed()
			screen.destroy()
			expect(empty).toBe(true) -- no line: the arrow takes the short way, as before
			expect(showing).toBe(false)
		end)

		it(`leaves the arrow above the SWAP button while one line shows, on {s.name}`, function()
			local screen = phone(s.size)
			local right = Vector2.new(s.size.X - EDGE, s.level)
			screen.knockout()
			local place = screen.place(right)
			screen.destroy()
			expect(place).toEqual(right) -- not pushed down past lines that aren't there
		end)

		it(`keeps the arrow off the pop-up words under the feed, on {s.name} (#347)`, function()
			local screen = phone(s.size)
			local right = Vector2.new(s.size.X - EDGE, s.level)
			local words = screen.words(CalloutRules.PHONE_LAYER)
			local place = screen.place(right)
			screen.destroy()
			expect(CardIconsModel.overlaps(words, right - ARROW / 2, ARROW)).toBe(true)
			expect(CardIconsModel.overlaps(words, place - ARROW / 2, ARROW)).toBe(false)
		end)
	end

	it("doesn't move the arrow for the words on a PC, as before", function()
		local screen = phone(Vector2.new(705, 280))
		local right = Vector2.new(705 - EDGE, 98)
		screen.words(CalloutRules.LAYER)
		local place = screen.place(right)
		screen.destroy()
		expect(place).toEqual(right)
	end)
end)
