--!strict
-- Card pictures come from one sheet (11 Blender renders, 256 px cells): CardArt says where each card's picture is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local Cards = require(ReplicatedStorage.Shared.Cards)
local CardArt = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardArt)
local UiKit = require(StarterPlayer.StarterPlayerScripts.Client.ui.UiKit)

describe("CardArt.rect", function()
	-- The sheet's real picture order. A new card needs a new picture in the sheet first: adding only its id to ORDER
	-- would point at an empty cell. Until then it keeps the plain window.
	it("matches the pictures in the sheet", function()
		expect(CardArt.ORDER).toEqual({
			"Zoomies",
			"ExtraCrispy",
			"BiggerMag",
			"FastHands",
			"MoonShoes",
			"RocketNoodles",
			"SpamClicker",
			"ThiccSkin",
			"TripleJump",
			"VampireFangs",
			"BananaDrop",
		})
	end)

	it("gives each card its own cell inside the sheet", function()
		local seen = {}
		for _, id in CardArt.ORDER do
			local offset = assert(CardArt.rect(id))
			local key = `{offset.X},{offset.Y}`
			expect(seen[key]).toBeNil()
			seen[key] = true
			expect(offset.X % CardArt.CELL).toBe(0)
			expect(offset.Y % CardArt.CELL).toBe(0)
			expect(offset.X + CardArt.CELL <= CardArt.SHEET_SIZE.X).toBe(true)
			expect(offset.Y + CardArt.CELL <= CardArt.SHEET_SIZE.Y).toBe(true)
		end
	end)

	it("has none for a card it does not know", function()
		expect(CardArt.rect("NotACard")).toBeNil()
	end)

	it("names only real cards", function()
		for _, id in CardArt.ORDER do
			expect(`{id}: {Cards.has(id)}`).toBe(`{id}: true`)
		end
	end)
end)

describe("CardArt.apply", function()
	local function artWindow(): Frame
		local card = UiKit.card(
			"Card",
			Instance.new("Frame"),
			{ name = "Zoomies", tier = "Common" },
			{ compact = true }
		)
		return card:FindFirstChild("ArtWindow") :: Frame
	end

	local function pictures(window: Frame): { ImageLabel }
		local found = {}
		for _, child in window:GetChildren() do
			if child:IsA("ImageLabel") then
				table.insert(found, child)
			end
		end
		return found
	end

	-- Runs first: the module remembers that the sheet has loaded, and loading always takes at least a moment.
	it("keeps the plain window until the sheet has loaded", function()
		local window = artWindow()
		CardArt.apply(window, "Zoomies")
		expect(window.BackgroundTransparency).toBe(0)
	end)

	it("uses the card's own image label, also when applied twice", function()
		local window = artWindow()
		expect(CardArt.apply(window, "Zoomies")).toBe(true)
		expect(CardArt.apply(window, "FastHands")).toBe(true)
		local found = pictures(window)
		expect(#found).toBe(1)
		expect(found[1].Image).toBe(CardArt.SHEET)
		expect(found[1].ImageRectOffset).toBe(CardArt.rect("FastHands"))
	end)

	it("leaves the window alone for a card with no picture", function()
		local window = artWindow()
		expect(CardArt.apply(window, "NotACard")).toBe(false)
		expect(window.BackgroundTransparency).toBe(0)
		expect(pictures(window)[1].Image).toBe("")
	end)
end)
