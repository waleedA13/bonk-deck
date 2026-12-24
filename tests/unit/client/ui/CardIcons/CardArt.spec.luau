--!strict
-- A card's picture is its own `image` (#10) when it has one, else its cell in the sheet (11 Blender renders, 256 px
-- cells): CardArt says which.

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

describe("CardArt.picture", function()
	-- Fake card data: the real ids go into the card files through #10.
	local OWN = "rbxassetid://123"

	it("uses a card's own image, uncropped", function()
		local picture = assert(CardArt.picture("Zoomies", { image = OWN }))
		expect(picture.image).toBe(OWN)
		expect(picture.offset).toBe(Vector2.zero)
		expect(picture.size).toBe(Vector2.zero)
	end)

	it("uses its own image also for a card with no cell in the sheet", function()
		expect(assert(CardArt.picture("ButterFingers", { image = OWN })).image).toBe(OWN)
	end)

	it("keeps the sheet cell for a card with no own image", function()
		local picture = assert(CardArt.picture("FastHands", {}))
		expect(picture.image).toBe(CardArt.SHEET)
		expect(picture.offset).toBe(CardArt.rect("FastHands"))
		expect(picture.size).toBe(Vector2.new(CardArt.CELL, CardArt.CELL))
	end)

	-- The whole sheet would show every other card's picture
	it("never draws the whole sheet as a card's own image", function()
		expect(assert(CardArt.picture("FastHands", { image = CardArt.SHEET })).offset).toBe(CardArt.rect("FastHands"))
		expect(CardArt.picture("ButterFingers", { image = CardArt.SHEET })).toBeNil()
	end)

	it("has none for a card with no image and no cell, or an unknown card", function()
		expect(CardArt.picture("ButterFingers", {})).toBeNil()
		expect(CardArt.picture("NotACard", nil)).toBeNil()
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

	-- Runs first: the module remembers which pictures have loaded, and loading always takes at least a moment.
	it("keeps the plain window until the card's picture has loaded", function()
		local window = artWindow()
		CardArt.apply(window, "Zoomies")
		expect(window.BackgroundTransparency).toBe(0)
	end)

	it("uses the card's own image label, also when applied twice", function()
		local window = artWindow()
		expect(CardArt.apply(window, "Zoomies")).toBe(true)
		-- As if the label last showed a sheet cell: a reused label must not keep that crop on an own image
		local label = pictures(window)[1]
		label.ImageRectOffset = Vector2.new(CardArt.CELL, 0)
		label.ImageRectSize = Vector2.new(CardArt.CELL, CardArt.CELL)
		expect(CardArt.apply(window, "FastHands")).toBe(true)
		local found = pictures(window)
		expect(#found).toBe(1)
		expect(found[1].Image).toBe(assert(Cards.get("FastHands")).image)
		expect(found[1].ImageRectOffset).toBe(Vector2.zero)
		expect(found[1].ImageRectSize).toBe(Vector2.zero)
	end)

	it("leaves the window alone for a card with no picture", function()
		local window = artWindow()
		expect(CardArt.apply(window, "NotACard")).toBe(false)
		expect(window.BackgroundTransparency).toBe(0)
		expect(pictures(window)[1].Image).toBe("")
	end)
end)

describe("CardArt.preload", function()
	-- So a card that slams onto the screen (#138) never shows its blank window first
	it("starts each card picture's load once", function()
		local images = {}
		for _, card in Cards.all() do
			local picture = CardArt.picture(card.id, card)
			if picture then
				images[picture.image] = true
			end
		end
		local count = 0
		for _ in images do
			count += 1
		end
		-- Zoomies and FastHands started loading in the apply tests above: they start again only if that load failed
		local started = CardArt.preload()
		expect(started).toBeGreaterThanOrEqual(count - 2)
		expect(started).toBeLessThanOrEqual(count)
		expect(CardArt.preload()).toBe(0)
	end)
end)
