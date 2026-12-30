--!strict
-- The card icons over each player and the Leader marker (#17): which icons show, in what order, and when.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardIconsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardIconsModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardIconsModel.add", function()
	it("keeps cards in the order they were picked, one icon per card with a copy count", function()
		local build = CardIconsModel.newBuild()
		CardIconsModel.add(build, "Zoomies")
		CardIconsModel.add(build, "ExtraCrispy")
		CardIconsModel.add(build, "Zoomies")
		local icons, overflow = CardIconsModel.icons(build)
		expect(#icons).toBe(2)
		expect(icons[1].cardId).toBe("Zoomies")
		expect(icons[1].count).toBe(2)
		expect(icons[2].cardId).toBe("ExtraCrispy")
		expect(icons[2].count).toBe(1)
		expect(overflow).toBe(0)
	end)

	it("never adds a Curse to the picker's build (it lands on the Leader)", function()
		local build = CardIconsModel.newBuild()
		expect(CardIconsModel.add(build, "SauceTrail", "Curse")).toBe(false)
		expect(#(CardIconsModel.icons(build))).toBe(0)
	end)
end)

describe("CardIconsModel.clears", function()
	it("with hands on, ends the played cards with their round", function()
		for _, phase in { "Draft", "MatchEnd", "Intermission" } do
			expect(CardIconsModel.clears(true, phase, 2, 2)).toBe(true)
		end
	end)

	it("with hands on, a running round clears nothing: a joiner may already have its cards", function()
		expect(CardIconsModel.clears(true, "Round", nil, 1)).toBe(false) -- joined in round 1
		expect(CardIconsModel.clears(true, "Round", nil, 3)).toBe(false)
		expect(CardIconsModel.clears(true, "Round", 2, 3)).toBe(false)
		expect(CardIconsModel.clears(true, "Round", 5, 1)).toBe(false) -- the phase before it cleared them
		expect(CardIconsModel.clears(true, nil, nil, 1)).toBe(false) -- the phase isn't known yet
	end)

	it("with hands off, drafted cards stay for the whole match", function()
		expect(CardIconsModel.clears(false, "Draft", 2, 2)).toBe(false)
		expect(CardIconsModel.clears(false, "MatchEnd", 4, 4)).toBe(false)
		expect(CardIconsModel.clears(false, "Intermission", 4, 1)).toBe(true)
		expect(CardIconsModel.clears(false, "Round", nil, 1)).toBe(true)
	end)
end)

describe("CardIconsModel.overHead (#421)", function()
	it("shows no cards over a head while you play, and all of them while you spectate", function()
		local build = CardIconsModel.newBuild()
		CardIconsModel.add(build, "Zoomies")
		CardIconsModel.add(build, "ExtraCrispy")
		expect(CardIconsModel.overHead(build, false)).toBeNil()
		expect(CardIconsModel.overHead(build, true)).toBe(build)
	end)

	it("has nothing to show for someone without a card", function()
		expect(CardIconsModel.overHead(nil, true)).toBeNil()
	end)
end)

describe("CardIconsModel.icons", function()
	it("shows at most MAX_ICONS and counts the rest as overflow", function()
		local build = CardIconsModel.newBuild()
		for i = 1, CardIconsModel.MAX_ICONS + 2 do
			CardIconsModel.add(build, `Card{i}`)
		end
		local icons, overflow = CardIconsModel.icons(build)
		expect(#icons).toBe(CardIconsModel.MAX_ICONS - 1)
		expect(overflow).toBe(3)
	end)

	it("shows exactly MAX_ICONS without an overflow chip when they all fit", function()
		local build = CardIconsModel.newBuild()
		for i = 1, CardIconsModel.MAX_ICONS do
			CardIconsModel.add(build, `Card{i}`)
		end
		local icons, overflow = CardIconsModel.icons(build)
		expect(#icons).toBe(CardIconsModel.MAX_ICONS)
		expect(overflow).toBe(0)
	end)
end)

describe("CardIconsModel.icons beside a Curse's marks", function()
	it("gives cards' room to the marks, so the row never gets wider and its owner stays clear", function()
		local full = CardIconsModel.width(CardIconsModel.MAX_ICONS, 0)
		for marks = 0, 2 do
			for cards = 0, CardIconsModel.MAX_ICONS + 2 do
				local build = CardIconsModel.newBuild()
				for i = 1, cards do
					CardIconsModel.add(build, `Card{i}`)
				end
				local icons, overflow = CardIconsModel.icons(build, marks)
				expect(#icons + overflow).toBe(cards)
				expect(CardIconsModel.width(#icons, overflow, marks)).toBeLessThanOrEqual(full)
				expect(#icons >= math.min(cards, 1)).toBe(true) -- a card still shows
			end
		end
	end)
end)

describe("CardIconsModel.countText", function()
	it("labels repeats and hides the count for a single copy", function()
		expect(CardIconsModel.countText(1)).toBeNil()
		expect(CardIconsModel.countText(2)).toBe("x2")
		expect(CardIconsModel.countText(12)).toBe("x12")
	end)
end)

describe("CardIconsModel.width", function()
	it("is the icons' width plus the gaps, so the billboard hugs its icons", function()
		local w = CardIconsModel.width(3, 0)
		expect(w).toBe(3 * CardIconsModel.ICON.X + 2 * CardIconsModel.GAP)
		expect(CardIconsModel.width(4, 2)).toBe(5 * CardIconsModel.ICON.X + 4 * CardIconsModel.GAP)
		expect(CardIconsModel.width(0, 0)).toBe(0)
		expect(CardIconsModel.width(0, 0, 1)).toBe(CardIconsModel.MARK) -- cursed before their first card
		expect(CardIconsModel.width(3, 0, 2)).toBe(w + 2 * (CardIconsModel.MARK + CardIconsModel.GAP))
	end)
end)

describe("CardIconsModel.leader", function()
	it("reads a LeaderChanged payload, nil for nobody or a bad payload", function()
		expect(CardIconsModel.leader({ leader = 42 })).toBe(42)
		expect(CardIconsModel.leader({ leader = nil })).toBeNil()
		expect(CardIconsModel.leader({ leader = "42" })).toBeNil()
		expect(CardIconsModel.leader(nil)).toBeNil()
	end)

	it("lights one win pip per round win, never more than the match needs", function()
		expect(CardIconsModel.winPips(2, 3)).toBe(2)
		expect(CardIconsModel.winPips(9, 3)).toBe(3)
		expect(CardIconsModel.winPips(-1, 3)).toBe(0)
	end)
end)

-- Enemy icons straight ahead sit right under the HUD's round timer, which always draws on top of them: the timer
-- fades while any player's icons overlap it (shakoifish-dotcom, 2026-12-13).
describe("CardIconsModel.overlaps", function()
	local pill = { position = Vector2.new(300, 10), size = Vector2.new(200, 80) }

	it("is true when an icon row touches the timer", function()
		expect(CardIconsModel.overlaps(pill, Vector2.new(450, 60), Vector2.new(100, 50))).toBe(true)
		expect(CardIconsModel.overlaps(pill, Vector2.new(250, 0), Vector2.new(400, 200))).toBe(true)
	end)

	it("is false when the row is clear of it, edges only touching included", function()
		expect(CardIconsModel.overlaps(pill, Vector2.new(500, 10), Vector2.new(50, 50))).toBe(false)
		expect(CardIconsModel.overlaps(pill, Vector2.new(300, 90), Vector2.new(50, 50))).toBe(false)
		expect(CardIconsModel.overlaps(pill, Vector2.new(0, 0), Vector2.new(100, 100))).toBe(false)
	end)

	it("ignores an empty row", function()
		expect(CardIconsModel.overlaps(pill, Vector2.new(350, 30), Vector2.zero)).toBe(false)
	end)
end)

describe("CardIconsModel.behind (#421)", function()
	local M = CardIconsModel
	-- The Leader without cards beside the timer on a Galaxy A06, px: the outer boxes overlap by 30 x 27.
	local AT, SIZE = Vector2.new(176, 72), Vector2.new(109, 60)
	local crown = { position = Vector2.new(22, 0), size = Vector2.new(64, 44) }
	local name = { position = Vector2.new(4, 36), size = Vector2.new(101, 24) }
	local face = { position = Vector2.new(280, 76), size = Vector2.new(21, 21) }

	it("doesn't count the empty corner beside the Leader's crown", function()
		local outer = { position = Vector2.new(255, 6), size = Vector2.new(195, 93) }
		expect(M.overlaps(outer, AT, SIZE)).toBe(true)
		expect(M.behind({ face }, { crown, name }, AT)).toBe(false)
	end)

	it("doesn't count a round skull whose box only touches a round face with its corner", function()
		local skull = { position = Vector2.new(4, 8), size = Vector2.new(M.MARK, M.MARK) }
		local seen = Vector2.new(253, 82) -- on the A06: 17 x 7 px of the boxes overlap, and the pictures are apart
		expect(M.behind({ face }, { skull }, seen)).toBe(false)
		expect(M.behind({ face }, { skull }, seen - Vector2.new(0, 6))).toBe(true)
	end)

	it("counts the crown, the name or a win dot once one is behind a part of the timer", function()
		expect(M.behind({ face }, { crown, name }, AT + Vector2.new(30, 0))).toBe(true) -- the crown
		expect(M.behind({ face }, { crown, name }, AT + Vector2.new(10, -24))).toBe(true) -- the name, wider
		local dot = { position = Vector2.zero, size = Vector2.new(M.DOT, M.DOT) }
		expect(M.behind({ face }, { dot }, face.position + Vector2.new(5, 5))).toBe(true)
	end)

	it("counts nothing when either shows nothing", function()
		expect(M.behind({}, { crown }, AT)).toBe(false)
		expect(M.behind({ face }, {}, AT)).toBe(false)
	end)
end)

describe("CardIconsModel.marker", function()
	local M = CardIconsModel

	it("sets the crown on the name's tag, with its foot behind it", function()
		local at = M.marker(true, true)
		expect(at.name).toBeLessThan(M.CROWN.Y)
		expect(at.name).toBeGreaterThan(M.CROWN.Y * 0.7) -- the points show
	end)

	it("leaves no hole where the win dots would be when nobody knows the wins (a bot)", function()
		local with, without = M.marker(true, true), M.marker(true, false)
		expect(with.dots).toBeGreaterThanOrEqual(with.name + M.TAG)
		expect(with.height - without.height).toBe(with.dots + M.DOT - (with.name + M.TAG))
		expect(without.height - M.HEIGHT).toBe(without.name + M.TAG)
	end)

	it("leaves no hole over the head of a Leader without cards", function()
		local at = M.marker(false, false)
		expect(at.height).toBe(at.name + M.TAG)
	end)

	it("grows up only, so the Leader's cards hang where everyone's do", function()
		for _, cards in { true, false } do
			for _, dots in { true, false } do
				local at = M.marker(cards, dots)
				local bottom = at.height * (0.5 - at.lift) -- px under the point the billboard hangs from
				expect(math.abs(bottom - M.HEIGHT / 2)).toBeLessThan(0.001)
			end
		end
	end)
end)

describe("CardIconsModel.faded", function()
	it("fades toward invisible, keeping what was already see-through", function()
		expect(CardIconsModel.faded(0, 0)).toBe(0)
		expect(CardIconsModel.faded(0, 0.75)).toBe(0.75)
		expect(CardIconsModel.faded(1, 0.75)).toBe(1)
		expect(CardIconsModel.faded(0.5, 0.75)).toBeCloseTo(0.5 + 0.5 * 0.75)
	end)
end)

describe("CardIconsModel.fade", function()
	it("fades the round timer over cards, and nearly away over a Curse's mark, which must stay bright", function()
		expect(CardIconsModel.fade(0)).toBe(CardIconsModel.FADE)
		expect(CardIconsModel.fade(1)).toBeGreaterThan(0.9)
		expect(CardIconsModel.fade(2)).toBe(CardIconsModel.fade(1))
		expect(CardIconsModel.fade(2)).toBeLessThan(1)
	end)
end)
