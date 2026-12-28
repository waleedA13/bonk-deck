--!strict
-- The pack screen's card on a small phone (#111): every word has room at MinText on the smallest one, and the tier's
-- frame only shows once it has loaded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local TextService = game:GetService("TextService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local ui = StarterPlayer.StarterPlayerScripts.Client.ui
local UiKit = require(ui.UiKit)
local PacksArt = require(ui.Packs.PacksArt)
local PacksModel = require(ui.Packs.PacksModel)
local PacksPhoneCard = require(ui.Packs.PacksPhoneCard)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- px, a summary card on a 568 x 320 phone (PacksScreen.spec): the least width of one, the least height of another that
-- keeps a strip free under its safe area
local SMALLEST = Vector2.new(143, 211)

local function build(tier: string, loads: boolean): Frame
	local fetch = UiKit.fetch
	UiKit.fetch = function(): boolean
		return loads
	end
	local card = PacksPhoneCard.new("Face", Instance.new("Folder"), {
		name = "Bubble Wrap Armor",
		tier = tier,
		effect = "+30 shield HP at round start",
	}, true)
	UiKit.fetch = fetch
	return card
end

local function label(card: Frame, name: string): TextLabel
	return card:FindFirstChild(name, true) :: TextLabel
end

describe("PacksPhoneCard.new", function()
	it("says the card's name, what it does and its rank", function()
		local card = build("Epic", true)
		expect(label(card, "Name").Text).toBe("Bubble Wrap Armor")
		expect(label(card, "Effect").Text).toBe("+30\u{A0}shield HP at round start")
		expect(label(card, "Tier").Text).toBe("Goated")
		local badge = card:FindFirstChild("Badge") :: ImageLabel
		expect(badge.Image).toBe(PacksArt.Emblems)
		expect(badge.ImageRectOffset).toEqual(Vector2.new(2 * 340, 0))
	end)

	it("has room for two lines of name, four of effect and the rank at MinText on the smallest phone", function()
		local card = build("Rare", true)
		local band = card:FindFirstChild("Band") :: ImageLabel
		local rooms: { [string]: number } = {
			Name = band.Size.Y.Scale * label(card, "Name").Size.Y.Scale / 2,
			Effect = label(card, "Effect").Size.Y.Scale / 4,
			Tier = label(card, "Tier").Size.Y.Scale,
		}
		for name, share in rooms do
			expect(`{name}: {share * SMALLEST.Y >= UiStyle.MinText}`).toBe(`{name}: true`)
			expect(label(card, name).TextScaled).toBe(true)
		end
		expect(label(card, "Name").TextWrapped and label(card, "Effect").TextWrapped).toBe(true)
		local paper = card:FindFirstChild("Paper") :: Frame
		local seen = paper.Position.Y.Scale + paper.Size.Y.Scale - band.Position.Y.Scale - band.Size.Y.Scale
		expect(seen * SMALLEST.Y >= 4 * UiStyle.MinText + 5).toBe(true) -- so four lines don't touch its edges
		local air = band.Size.Y.Scale * (1 - label(card, "Name").Size.Y.Scale)
		expect(air * SMALLEST.Y >= 9).toBe(true) -- nor two lines of name the band's
	end)

	it("fits every card's words at MinText on the smallest phone", function()
		local face = build("Rare", true)
		local band = face:FindFirstChild("Band") :: ImageLabel
		local function box(name: string, within: Vector2): Vector2
			local size = label(face, name).Size
			return Vector2.new(size.X.Scale * within.X, size.Y.Scale * within.Y)
		end
		local function fits(text: string, room: Vector2)
			local wrap = Vector2.new(room.X, 1e4)
			local high = TextService:GetTextSize(text, UiStyle.MinText, Enum.Font.FredokaOne, wrap).Y
			expect(`{text}: {high} px`).toBe(`{text}: {math.min(high, room.Y)} px`)
		end
		local nameBox = box("Name", Vector2.new(band.Size.X.Scale, band.Size.Y.Scale) * SMALLEST)
		for _, card in Cards.all() do
			local shown = PacksModel.reveal({ cardId = card.id, level = 1, new = true, brainCells = 0 })
			local made = PacksPhoneCard.new("Face", Instance.new("Folder"), shown, true)
			fits(label(made, "Name").Text, nameBox)
			fits(label(made, "Effect").Text, box("Effect", SMALLEST))
		end
	end)

	it("never leaves a number on one line and its word on the next", function()
		local made = PacksPhoneCard.new("Face", Instance.new("Folder"), {
			name = "Mewing Streak",
			tier = "Epic",
			effect = "4 shots/s, 40% damage past 90 studs, 3 s",
		}, true)
		expect(label(made, "Effect").Text).toBe("4\u{A0}shots/s, 40%\u{A0}damage past 90\u{A0}studs, 3\u{A0}s")
	end)

	it("lights one dot per rank step, so a tier never relies on colour alone", function()
		local steps: { [string]: number } = { Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5 }
		for tier, lit in steps do
			local white, all = 0, 0
			for _, piece in build(tier, true):GetChildren() do
				if piece.Name:match("^Pip%d$") then
					all += 1
					white += if (piece :: Frame).BackgroundColor3 == UiStyle.Colors.Text then 1 else 0
				end
			end
			expect(`{tier}: {white} of {all}`).toBe(`{tier}: {lit} of {math.max(3, lit)}`)
		end
	end)

	it("shows the tier's frame once it has loaded, its big badge covered with its own paint", function()
		for _, tier in { "Common", "Rare", "Epic" } do
			local card = build(tier, true)
			local picture = card:FindFirstChild("Picture") :: ImageLabel
			expect(picture.Image).toBe(UiKit.CARD_PICTURES[tier])
			expect(picture.ImageTransparency).toBe(0)
			expect(card.BackgroundTransparency).toBe(1)
			local left, right = 1, 0
			for _, name in { "PaintLeft", "PaintRight" } do
				local paint = picture:FindFirstChild(name) :: ImageLabel
				expect(paint.Visible and paint.Image == picture.Image).toBe(true)
				left = math.min(left, paint.Position.X.Scale)
				right = math.max(right, paint.Position.X.Scale + paint.Size.X.Scale)
			end
			expect(left <= 165 / 512 and right >= 349 / 512).toBe(true) -- the widest badge, in the 512 px picture
		end
	end)

	it("stays a flat card in its tier's colour while the frame is missing, or for a tier without one", function()
		for _, card in { build("Epic", false), build("Mythic", true) } do
			local picture = card:FindFirstChild("Picture") :: ImageLabel?
			expect(card.BackgroundTransparency).toBe(0)
			expect(picture == nil or picture.ImageTransparency == 1).toBe(true)
			expect(label(card, "Effect").Text).toBe("+30\u{A0}shield HP at round start")
		end
		local flat, purple = build("Epic", false), UiStyle.rarity("Epic").color
		expect(flat.BackgroundColor3).toBe(purple)
		expect((flat:FindFirstChild("Plate") :: Frame).BackgroundColor3).toBe(purple) -- what the card's picture stands on
		expect((build("Epic", true):FindFirstChild("Plate") :: Frame).BackgroundColor3).toBe(UiStyle.Colors.Ink)
	end)
end)
