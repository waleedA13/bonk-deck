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
