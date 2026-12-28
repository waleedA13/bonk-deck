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

	it("paints a button in its own face and lip colours, also one that is no kit button", function()
		local plain = Instance.new("TextButton")
		plain.Parent = root
		for _, button in { UiKit.button("A", root, "A", "Secondary", function() end), plain } do
			for _, paint in UiStyle.Menu.Paint do
				UiKit.paint(button, paint)
				expect(button.BackgroundColor3).toEqual(paint.face)
				local keys = child(button, "Slab").Color.Keypoints
				local lip = keys[#keys].Value -- the gradient is multiplied over the face
				for _, channel in { "R", "G", "B" } do
					local drawn = (paint.face :: any)[channel] * lip[channel]
					expect(math.abs(drawn - (paint.lip :: any)[channel])).toBeLessThan(0.01)
				end
			end
			local slabs = 0
			for _, object in button:GetChildren() do
				slabs += if object:IsA("UIGradient") then 1 else 0
			end
			expect(slabs).toBe(1)
		end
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

	describe("with a picture for the tier", function()
		local before, fetch = table.clone(UiKit.CARD_PICTURES), UiKit.fetch
		beforeEach(function()
			for tier in before do
				UiKit.CARD_PICTURES[tier] = "rbxassetid://0"
			end
		end)
		afterEach(function()
			for tier, id in before do
				UiKit.CARD_PICTURES[tier] = id
			end
			UiKit.fetch = fetch
		end)

		-- What a card shows: the picture alone, or the flat card with the picture too faint to see.
		local function look(card: any): string
			local seen = child(card, "Picture").ImageTransparency
			if card.BackgroundTransparency == 1 then
				return if seen == 0 then "picture" else "nothing"
			end
			return if seen >= 0.98 then "flat" else "both"
		end

		it("puts it behind a full Mid, Based or Goated card and keeps the name, the word and the pips", function()
			for _, tier in { "Common", "Rare", "Epic" } do
				local card = UiKit.card("Card", root, { name = "X", tier = tier }, {})
				local picture = child(card, "Picture")
				expect(picture.Image).toBe("rbxassetid://0")
				for _, name in { "ArtWindow", "Banner", "Effect", "Tier", "Pips" } do
					expect(child(card, name).ZIndex > picture.ZIndex).toBe(true)
				end
			end
		end)

		it("keeps the words inside the picture's panels and gives the effect all of its panel", function()
			local card = UiKit.card("Card", root, { name = "X", tier = "Rare" }, {})
			UiKit.showPicture(card)
			local effect = child(card, "Effect")
			expect(child(card, "Banner").Size.X.Scale <= 0.846).toBe(true)
			expect(effect.Size.X.Scale <= 0.857).toBe(true)
			expect(effect.Position.Y.Scale >= 0.6).toBe(true)
			expect(effect.Position.Y.Scale + effect.Size.Y.Scale <= 0.781).toBe(true) -- the panel ends at 0.777
			-- Three lines at the smallest size on the pack summary of a small phone (a card 143 px tall).
			local smallest = (effect:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MinTextSize
			expect(3 * smallest <= effect.Size.Y.Scale * 143).toBe(true)
		end)

		it("puts the rank word left of the picture's badge and the pips right of it", function()
			local card = UiKit.card("Card", root, { name = "X", tier = "Epic" }, {})
			UiKit.showPicture(card)
			local word, row = child(card, "Tier"), child(card, "Pips")
			local function sides(piece: any): (number, number)
				local left = piece.Position.X.Scale - piece.AnchorPoint.X * piece.Size.X.Scale
				return left, left + piece.Size.X.Scale
			end
			local wordLeft, wordRight = sides(word)
			local rowLeft, rowRight = sides(row)
			expect(wordLeft >= 0.055 and wordRight <= 0.32).toBe(true) -- the badges reach from 0.32 to 0.68
			-- "Common" is 26.2 px wide at 7 in the font, in a box of 26.4 px on the pack summary of a small phone.
			expect((word:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MinTextSize <= 7).toBe(
				true
			)
			expect(rowLeft >= 0.68 and rowRight <= 0.945).toBe(true)
			-- A pip is as wide as the row is tall, on a card of 512 by 720, with 0.04 of the row between two.
			expect(3 * row.Size.Y.Scale * 720 / 512 <= (1 - 2 * 0.04) * row.Size.X.Scale).toBe(true)
			for _, piece in { word, row } do
				local top = piece.Position.Y.Scale - piece.AnchorPoint.Y * piece.Size.Y.Scale
				expect(top >= 0.8 and top + piece.Size.Y.Scale <= 0.96).toBe(true)
			end
		end)

		it("drops the flat fill and outlines for a loaded picture, also when the icon's window turns white", function()
			local card = UiKit.card("Card", root, { name = "X", tier = "Epic" }, {})
			UiKit.showPicture(card)
			local art = child(card, "ArtWindow")
			art.BackgroundTransparency = 0 -- what CardArt does while an icon loads
			expect(child(card, "Picture").ImageTransparency).toBe(0)
			expect(card.BackgroundTransparency).toBe(1)
			expect(card:FindFirstChildOfClass("UIStroke")).toBeNil()
			expect(art:FindFirstChildOfClass("UIStroke")).toBeNil()
			expect(art:FindFirstChildOfClass("UIGradient").Transparency).toEqual(NumberSequence.new(1))
		end)

		it("leaves small cards, Aura Farmer and Brainrot flat", function()
			local small = UiKit.card("Card", root, { name = "X", tier = "Epic" }, { compact = true })
			expect(small:FindFirstChild("Picture")).toBeNil()
			for _, tier in { "Legendary", "Mythic" } do
				local card = UiKit.card("Card", root, { name = "X", tier = tier }, {})
				expect(card:FindFirstChild("Picture")).toBeNil()
			end
		end)

		it("draws every tier's picture once ahead of the first card, too small to see and under everything", function()
			UiKit.warmPictures(root)
			UiKit.warmPictures(root) -- a second HUD adds nothing
			local guis = 0
			for _, piece in root:GetChildren() do
				guis += if piece.Name == "CardPictures" then 1 else 0
			end
			expect(guis).toBe(1)
			local gui = child(root, "CardPictures")
			expect(gui.DisplayOrder < 0).toBe(true)
			for tier, id in UiKit.CARD_PICTURES do
				local picture = child(gui, tier)
				expect(picture.Image).toBe(id)
				expect(picture.ImageTransparency >= 0.98).toBe(true)
				expect(picture.Size).toEqual(UDim2.fromOffset(2, 2))
			end
		end)

		it("warms the pictures that show for a moment too, and skips one with no id yet", function()
			UiKit.warmPictures(root, { "rbxassetid://4", "" })
			local moments = {}
			for _, piece in child(root, "CardPictures"):GetChildren() do
				if piece.Name == "Moment" then
					table.insert(moments, (piece :: ImageLabel).Image)
				end
			end
			expect(moments).toEqual({ "rbxassetid://4" })
		end)

		it("starts a card with its picture once that is warm", function()
			UiKit.CARD_PICTURES.Rare = "rbxassetid://1" -- what is warm stays so for the whole file: an id of its own
			UiKit.fetch = function(picture)
				return picture.Image == "rbxassetid://1"
			end
			UiKit.warmPictures(root)
			expect(child(child(root, "CardPictures"), "Rare").ImageTransparency < 1).toBe(true) -- at 1 it isn't drawn
			task.wait(0.2)
			expect(look(UiKit.card("Card", root, { name = "X", tier = "Rare" }, {}))).toBe("picture")
		end)

		it("stays flat when its picture never loads", function()
			UiKit.CARD_PICTURES.Rare = "rbxassetid://2"
			UiKit.fetch = function()
				return false
			end
			UiKit.warmPictures(root)
			local card = UiKit.card("Card", root, { name = "X", tier = "Rare" }, {})
			task.wait(0.2)
			expect(look(card)).toBe("flat")
		end)

		it("goes from flat to its picture in one step, and does so for every card while nothing is warm", function()
			UiKit.CARD_PICTURES.Rare = "rbxassetid://3"
			UiKit.fetch = function()
				return true
			end
			for _ = 1, 2 do
				local card = UiKit.card("Card", root, { name = "X", tier = "Rare" }, {})
				expect(look(card)).toBe("flat")
				task.wait(0.2)
				expect(look(card)).toBe("picture")
			end
		end)

		it("looks exactly like the flat card until the picture has loaded", function()
			local card = UiKit.card("Card", root, { name = "X", tier = "Rare" }, {})
			UiKit.CARD_PICTURES.Rare = ""
			local flat = UiKit.card("Flat", root, { name = "X", tier = "Rare" }, {})
			expect(child(card, "Picture").ImageTransparency).toBe(1)
			expect(card.BackgroundTransparency).toBe(0)
			expect(border(card).Enabled).toBe(true)
			for _, name in { "ArtWindow", "Banner", "Effect", "Tier", "Pips" } do
				local piece, same = child(card, name), child(flat, name)
				expect(piece.Position).toEqual(same.Position)
				expect(piece.Size).toEqual(same.Size)
				local limit = piece:FindFirstChildOfClass("UITextSizeConstraint")
				if limit then
					expect(limit.MinTextSize).toBe(same:FindFirstChildOfClass("UITextSizeConstraint").MinTextSize)
				end
			end
		end)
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
