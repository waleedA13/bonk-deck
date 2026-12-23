--!strict
-- The UI kit (#7, ported from ragdoll-meme-party #140): every HUD and menu builds from these pieces, so they keep
-- the style sheet's look (vault Design/Bonk Deck Art Direction.md, "Chosen") and stay tappable.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(StarterPlayer.StarterPlayerScripts.Client.ui.UiKit)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local root: Frame

beforeEach(function()
	root = Instance.new("Frame")
end)

afterEach(function()
	root:Destroy()
end)

local function minSize(object: GuiObject): Vector2
	local constraint = object:FindFirstChildOfClass("UISizeConstraint")
	return if constraint then constraint.MinSize else Vector2.zero
end

local function border(object: GuiObject): UIStroke
	local stroke = object:FindFirstChildOfClass("UIStroke")
	assert(stroke, `{object.Name} has no UIStroke`)
	return stroke
end

-- A child the piece must have: a missing one fails the spec with its name.
local function child(parent: Instance, name: string): any
	local found = parent:FindFirstChild(name)
	assert(found, `{parent.Name} has no {name}`)
	return found
end

describe("UiKit pieces", function()
	it("keeps every tappable piece at least the minimum touch size", function()
		local pieces: { GuiObject } = {
			UiKit.button("Play", root, "Play", "Primary", function() end),
			UiKit.button("Back", root, "Back", "Secondary", function() end),
			UiKit.closeButton(root, function() end),
		}
		for _, piece in pieces do
			local size = minSize(piece)
			expect(size.X >= UiStyle.MinTouch).toBe(true)
			expect(size.Y >= UiStyle.MinTouch).toBe(true)
		end
	end)

	it("colours the primary button HUD yellow and the secondary one the light panel colour", function()
		expect(UiKit.button("A", root, "A", "Primary", function() end).BackgroundColor3).toEqual(UiStyle.Colors.Action)
		expect(UiKit.button("B", root, "B", "Secondary", function() end).BackgroundColor3).toEqual(
			UiStyle.Colors.PanelLight
		)
	end)

	it("outlines buttons with a solid 3 px ink border, like a sticker", function()
		for _, piece in
			{ UiKit.button("Play", root, "Play", "Primary", function() end), UiKit.closeButton(root, function() end) }
		do
			local stroke = border(piece)
			expect(stroke.ApplyStrokeMode).toBe(Enum.ApplyStrokeMode.Border)
			expect(stroke.Color).toEqual(UiStyle.Colors.Ink)
			expect(stroke.Thickness).toBe(UiStyle.Outline.Ui)
		end
	end)

	it("draws buttons as a slab and flattens a disabled one", function()
		local button = UiKit.button("A", root, "A", "Primary", function() end)
		local slab = child(button, "Slab")
		expect(slab.Enabled).toBe(true)
		UiKit.setEnabled(button, false)
		expect(slab.Enabled).toBe(false)
		expect(button.BackgroundColor3).toEqual(UiStyle.Colors.Disabled)
		expect(button.Interactable).toBe(false)
		UiKit.setEnabled(button, false) -- twice must not lose the real colours
		UiKit.setEnabled(button, true)
		expect(slab.Enabled).toBe(true)
		expect(button.BackgroundColor3).toEqual(UiStyle.Colors.Action)
	end)

	it("makes the close button the danger colour", function()
		expect(UiKit.closeButton(root, function() end).BackgroundColor3).toEqual(UiStyle.Colors.Danger)
	end)

	it("writes labels in the HUD style: FredokaOne, white, 2.5 px bevelled ink stroke, phone minimum", function()
		local label = UiKit.label("Title", root, 32)
		expect(label.FontFace.Family).toBe(UiStyle.Font.Family)
		expect(label.TextColor3).toEqual(UiStyle.Colors.Text)
		local stroke = border(label)
		expect(stroke.Color).toEqual(UiStyle.Colors.Ink)
		expect(stroke.Thickness).toBe(UiStyle.Outline.TextStroke)
		expect(stroke.LineJoinMode).toBe(Enum.LineJoinMode.Bevel)
		local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
		assert(limit, "label has no UITextSizeConstraint")
		expect(limit.MinTextSize >= UiStyle.MinText).toBe(true)
	end)

	it("writes changing numbers at a fixed size in a fixed box, so they don't jump as they count", function()
		local number = UiKit.number("Timer", root, 30)
		expect(number.TextScaled).toBe(false)
		expect(number.TextSize).toBe(30)
		expect(number.AutomaticSize).toBe(Enum.AutomaticSize.None)
		expect(number.FontFace.Family).toBe(UiStyle.Font.Family)
		expect(border(number).LineJoinMode).toBe(Enum.LineJoinMode.Bevel)
	end)

	it("builds a rounded dark navy panel", function()
		local panel = UiKit.panel("Pill", root)
		expect(panel.BackgroundColor3).toEqual(UiStyle.Colors.Panel)
		expect(panel.BackgroundTransparency).toBe(UiStyle.PanelTransparency)
		expect(panel:FindFirstChildOfClass("UICorner")).never.toBeNil()
	end)

	it("builds a sticker: a flat fill in a 3 px ink outline over a hard ink shadow", function()
		local face, holder = UiKit.sticker("Timer", root, UiStyle.Colors.Action)
		expect(holder.Name).toBe("Timer")
		expect(holder.Parent).toBe(root)
		expect(face.Parent).toBe(holder)
		expect(face.BackgroundColor3).toEqual(UiStyle.Colors.Action)
		expect(border(face).Thickness).toBe(UiStyle.Outline.Ui)
		expect(border(face).Color).toEqual(UiStyle.Colors.Ink)
		local shadow = child(holder, "Shadow")
		expect(shadow.BackgroundColor3).toEqual(UiStyle.Colors.Ink)
		expect(shadow.Position.Y.Offset > 0).toBe(true) -- below the face, so it reads as a sticker lifted off the screen
		expect(holder.Active).toBe(false)
		expect(face.Interactable).toBe(false)
	end)

	it("keeps read-only pieces from catching touches meant for the thumbstick or camera", function()
		local pieces: { GuiObject } =
			{ UiKit.panel("P", root), UiKit.label("L", root, 20), UiKit.number("N", root, 20) }
		for _, piece in pieces do
			expect(piece.Active).toBe(false)
			expect(piece.Interactable).toBe(false)
		end
	end)
end)

describe("UiKit.card", function()
	it("fills the frame with the rarity colour inside a 4 px ink outline", function()
		local card = UiKit.card("Card", root, { name = "Zoomies", tier = "Rare" }, {})
		expect(card.BackgroundColor3).toEqual(UiStyle.Rarity.Rare.color)
		local stroke = border(card)
		expect(stroke.Color).toEqual(UiStyle.Colors.Ink) -- black, never the rarity colour (it vanishes on a bright face)
		expect(stroke.Thickness).toBe(UiStyle.Outline.CardFrame)
	end)

	it("has a white art window with a 3 px ink outline", function()
		local card = UiKit.card("Card", root, { name = "Zoomies", tier = "Common" }, {})
		local art = child(card, "ArtWindow")
		expect(art.BackgroundColor3).toEqual(Color3.new(1, 1, 1))
		expect(border(art).Thickness).toBe(UiStyle.Outline.ArtWindow)
		expect(border(art).Color).toEqual(UiStyle.Colors.Ink)
	end)

	it("shows the tier with pips, so rarity never relies on colour alone", function()
		for _, tier in UiStyle.RarityOrder do
			local card = UiKit.card("Card", root, { name = "X", tier = tier }, { compact = true })
			local pips = child(card, "Pips")
			local count = 0
			for _, pip in pips:GetChildren() do
				if pip:IsA("Frame") then
					count += 1
				end
			end
			expect(count).toBe(UiStyle.Rarity[tier].pips)
		end
	end)

	it("puts the name on a top banner and the tier word on the full card, not on the small fan icon", function()
		local full = UiKit.card("Card", root, { name = "Moon Shoes", tier = "Epic" }, { memeMode = true })
		expect(child(full, "Banner").Text).toBe("Moon Shoes")
		expect(child(full, "Tier").Text).toBe("Goated")
		local plain = UiKit.card("Card", root, { name = "Moon Shoes", tier = "Epic" }, { memeMode = false })
		expect(child(plain, "Tier").Text).toBe("Epic")
		local icon = UiKit.card("Icon", root, { name = "Moon Shoes", tier = "Epic" }, { compact = true })
		expect(icon:FindFirstChild("Banner")).toBeNil()
		expect(icon:FindFirstChild("Tier")).toBeNil()
	end)

	it("covers a Brainrot card in the rainbow gradient", function()
		local card = UiKit.card("Card", root, { name = "X", tier = "Mythic" }, {})
		local gradient = child(card, "Rainbow")
		expect(gradient).never.toBeNil()
		expect(gradient.Color).toEqual(UiStyle.Rarity.Mythic.rainbow)
		local mid = UiKit.card("Mid", root, { name = "X", tier = "Common" }, {})
		expect(mid:FindFirstChild("Rainbow")).toBeNil()
	end)

	it("draws an arrow in one colour over an ink edge, square, and lets taps through", function()
		local arrow = UiKit.arrow("Arrow", root, UiStyle.Colors.Danger)
		expect(arrow:FindFirstChildOfClass("UIAspectRatioConstraint")).never.toBeNil()
		local fills, edges = 0, 0
		for _, bar in arrow:GetChildren() do
			if bar:IsA("Frame") then
				expect(bar.Active).toBe(false)
				if bar.BackgroundColor3 == UiStyle.Colors.Danger then
					fills += 1
					expect(bar.ZIndex).toBe(2) -- over both edges, so no seam at the tip
				else
					edges += 1
					expect(bar.BackgroundColor3).toEqual(UiStyle.Colors.Ink)
				end
			end
		end
		expect(fills).toBe(2)
		expect(edges).toBe(2)
	end)

	it("treats an unknown tier as Mid instead of erroring", function()
		local card = UiKit.card("Card", root, { name = "X", tier = "Nope" }, {})
		expect(card.BackgroundColor3).toEqual(UiStyle.Rarity.Common.color)
	end)
end)
