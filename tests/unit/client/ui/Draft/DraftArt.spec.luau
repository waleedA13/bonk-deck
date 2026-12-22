--!strict
-- Spec for src/client/ui/Draft/DraftArt.luau: the draft screen's drawn parts on one sheet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local DraftArt = require(StarterPlayer.StarterPlayerScripts.Client.ui.Draft.DraftArt)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("DraftArt.PARTS", function()
	it("keeps every part inside the sheet, with a gap so no part bleeds into another", function()
		local sheet = DraftArt.SHEET_SIZE
		for name, a in DraftArt.PARTS do
			expect(`{name} {a.Min.X >= 1 and a.Min.Y >= 1 and a.Max.X < sheet.X and a.Max.Y < sheet.Y}`).toBe(
				`{name} true`
			)
			for other, b in DraftArt.PARTS do
				local apart = a.Max.X + 2 <= b.Min.X
					or b.Max.X + 2 <= a.Min.X
					or a.Max.Y + 2 <= b.Min.Y
					or b.Max.Y + 2 <= a.Min.Y
				expect(`{name} {other} {name == other or apart}`).toBe(`{name} {other} true`)
			end
		end
	end)
end)

describe("DraftArt.badge", function()
	it("gives every tier its own drawn badge, so a tier never relies on colour alone", function()
		local seen: { [string]: boolean } = {}
		for _, tier in UiStyle.RarityOrder do
			local part = DraftArt.badge(tier :: any)
			expect(DraftArt.PARTS[part]).never.toBeNil()
			expect(seen[part]).toBeNil()
			seen[part] = true
		end
	end)
end)

describe("DraftArt.set", function()
	it("crops a label to the part", function()
		local label = Instance.new("ImageLabel")
		DraftArt.set(label, "star")
		local part = DraftArt.PARTS.star
		expect(label.Image).toBe(DraftArt.SHEET)
		expect(label.ImageRectOffset).toEqual(part.Min)
		expect(label.ImageRectSize).toEqual(part.Max - part.Min)
		label:Destroy()
	end)
end)
