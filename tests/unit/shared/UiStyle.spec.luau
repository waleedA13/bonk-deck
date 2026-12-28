--!strict
-- The shared style sheet in code (#7): the agreed values from vault Design/Bonk Deck Art Direction.md, "Chosen".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function hex(color: Color3): string
	return "#" .. color:ToHex():upper()
end

describe("UiStyle", function()
	it("has the style sheet's ink, panel and reserved colours", function()
		expect(hex(UiStyle.Colors.Ink)).toBe("#1A1A2E")
		expect(hex(UiStyle.Colors.Panel)).toBe("#191928") -- UI kit panel, the HUD's dark navy pill
		expect(hex(UiStyle.Colors.Action)).toBe("#FFDC5A")
		expect(hex(UiStyle.Colors.Danger)).toBe("#FF5532")
		expect(hex(UiStyle.Colors.Curse)).toBe("#8BE33B")
		expect(hex(UiStyle.Colors.Text)).toBe("#FFFFFF")
	end)

	it("has the world palette for models and props", function()
		expect(hex(UiStyle.World.CreamFloor)).toBe("#F3E3C3")
		expect(hex(UiStyle.World.SlateCheck)).toBe("#7E8CB8")
		expect(hex(UiStyle.World.ButterWall)).toBe("#FFE9A8")
		expect(hex(UiStyle.World.SkyTable)).toBe("#5BC0F8")
		expect(hex(UiStyle.World.Steel)).toBe("#B8C4D6")
		expect(hex(UiStyle.World.BerryMilk)).toBe("#FF7EB6")
		expect(hex(UiStyle.World.RubberYellow)).toBe("#FFF1B5")
	end)

	it("gives the menu its own clear colours: no cream, tan or brown on any face, lip or panel", function()
		local muddy = {}
		for name, paint in UiStyle.Menu.Paint do
			for _, color in { paint.face, paint.lip } :: { Color3 } do
				local hue, saturation, value = color:ToHSV()
				-- Brown and tan are orange to yellow hues that are dull or dark.
				if hue > 0.04 and hue < 0.18 and (value < 0.85 or (saturation > 0.05 and saturation < 0.6)) then
					table.insert(muddy, name)
				end
			end
		end
		expect(muddy).toEqual({})
		for _, color in { UiStyle.Menu.Panel, UiStyle.Menu.Row, UiStyle.Menu.Well } do
			expect(color.B).toBeGreaterThan(color.R) -- ice blue, not paper
		end
	end)

	it("has the outline widths: 3 px on buttons and panels, 4 px on card frames, 3 px art window", function()
		expect(UiStyle.Outline.Ui).toBe(3)
		expect(UiStyle.Outline.CardFrame).toBe(4)
		expect(UiStyle.Outline.ArtWindow).toBe(3)
		expect(UiStyle.Outline.TextStroke).toBe(2.5)
	end)

	it("uses FredokaOne for all text, and keeps phone minimums", function()
		expect(UiStyle.Font.Family).toBe(Font.fromEnum(Enum.Font.FredokaOne).Family)
		expect(UiStyle.MinTouch >= 44).toBe(true)
		expect(UiStyle.MinText >= 14).toBe(true)
	end)

	it("has five rarity tiers from Mid gray to Brainrot rainbow, with names and pips", function()
		local expected: { { any } } = {
			{ "Common", "Mid", "#9AA3AD", 1 },
			{ "Rare", "Based", "#3B8CFF", 2 },
			{ "Epic", "Goated", "#A24CFF", 3 },
			{ "Legendary", "Aura Farmer", "#FFB020", 4 },
			{ "Mythic", "Brainrot", nil, 5 },
		}
		expect(#UiStyle.RarityOrder).toBe(5)
		for i, row in expected do
			local tier = UiStyle.RarityOrder[i]
			expect(tier).toBe(row[1])
			local rarity = UiStyle.Rarity[tier]
			expect(rarity.name).toBe(row[2])
			expect(rarity.pips).toBe(row[4])
			if row[3] then
				expect(hex(rarity.color)).toBe(row[3])
				expect(rarity.rainbow).toBeNil()
			end
		end
	end)

	it("draws Brainrot as the six-colour rainbow, not one colour", function()
		local rainbow = UiStyle.Rarity.Mythic.rainbow :: ColorSequence
		expect(rainbow).never.toBeNil()
		local hexes = {}
		for _, key in rainbow.Keypoints do
			table.insert(hexes, hex(key.Value))
		end
		expect(hexes).toEqual({ "#FF4D4D", "#FF9A2E", "#FFE03D", "#4CD964", "#3B8CFF", "#A24CFF" })
	end)

	it("shows the meme tier name with Meme Mode on and the plain one with it off", function()
		expect(UiStyle.tierName("Epic", true)).toBe("Goated")
		expect(UiStyle.tierName("Epic", false)).toBe("Epic")
		expect(UiStyle.tierName("Legendary", false)).toBe("Legendary")
	end)

	it("falls back to the lowest tier for an unknown rarity", function()
		expect(UiStyle.rarity("Nope").name).toBe("Mid")
		expect(UiStyle.rarity("Rare").name).toBe("Based")
	end)

	it("is frozen, so nothing changes the style at runtime", function()
		expect(table.isfrozen(UiStyle)).toBe(true)
		expect(table.isfrozen(UiStyle.Colors)).toBe(true)
		expect(table.isfrozen(UiStyle.Rarity)).toBe(true)
	end)
end)
