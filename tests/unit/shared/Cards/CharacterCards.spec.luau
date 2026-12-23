--!strict
-- Character cards (#105): which card a player's equipped skin gives them, and that these cards stay out of decks,
-- packs and the draft. Runs on the real catalog, so a new character card is checked too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CharacterCards = require(ReplicatedStorage.Shared.Cards.CharacterCards)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)
local Offers = require(ServerScriptService.Server.Draft.Offers)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)
local PackRoller = require(ServerScriptService.Server.Packs.PackRoller)
local SkinPickerModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.SkinPicker.SkinPickerModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local characterCards: { Cards.Card } = {}
for _, card in Cards.all() do
	if card.character ~= nil then
		table.insert(characterCards, card)
	end
end

local function isCharacterCard(id: string): boolean
	return (Cards.get(id) :: Cards.Card).character ~= nil
end

-- A save that owns the whole catalog, character cards included: the worst case for the checks below.
local function ownsEverything(): { [string]: { level: number, dupes: number } }
	local owned = {}
	for _, card in Cards.all() do
		owned[card.id] = { level = 1, dupes = 0 }
	end
	return owned
end

describe("CharacterCards.forSkin", function()
	it("gives Paper Plate Armor to Sir Yapsalot and the four skins on his body", function()
		for _, skin in { "SirYapsalot", "Forge", "Iris", "Rook", "Gilt" } do
			expect(`{skin} {CharacterCards.forSkin(skin)}`).toBe(`{skin} PaperPlateArmor`)
		end
	end)

	it("gives Finger Guns to Lil Rizzler", function()
		expect(CharacterCards.forSkin("LilRizzler")).toBe("FingerGuns")
	end)

	it("gives Hot Spring to Capy Bara-Ba", function()
		expect(CharacterCards.forSkin("CapyBaraBa")).toBe("HotSpring")
	end)

	it("gives nothing for an unknown skin or no skin", function()
		expect(CharacterCards.forSkin("NotASkin")).toBeNil()
		expect(CharacterCards.forSkin("")).toBeNil()
		expect(CharacterCards.forSkin(nil)).toBeNil()
	end)

	it("has a character and a card for every skin in the picker", function()
		for _, skin in SkinPickerModel.SKINS do
			expect(`{skin.id} {CharacterCards.characterOf(skin.id) ~= nil}`).toBe(`{skin.id} true`)
			expect(`{skin.id} {CharacterCards.forSkin(skin.id) ~= nil}`).toBe(`{skin.id} true`)
		end
	end)
end)

describe("character cards stay outside the deck, the packs and the draft", function()
	it("has character cards to check", function()
		expect(#characterCards >= 3).toBe(true)
	end)

	it("are refused by the deck rules, even when a save owns one", function()
		for _, card in characterCards do
			local ok, reason, cardId = DeckRules.check({ card.id }, ownsEverything())
			expect(`{ok} {reason} {cardId}`).toBe(`false CharacterCard {card.id}`)
		end
	end)

	it("are never in an Auto Build deck", function()
		for seed = 1, 50 do
			for _, id in AutoBuild.build(ownsEverything(), "balanced", Random.new(seed)) :: { string } do
				expect(`seed {seed} {id} {isCharacterCard(id)}`).toBe(`seed {seed} {id} false`)
			end
		end
	end)

	it("are not in the starter set", function()
		for _, id in Config.Deck.StarterCards do
			expect(`{id} {isCharacterCard(id)}`).toBe(`{id} false`)
		end
	end)

	it("have no pack odds and never drop, pity pack included", function()
		for _, tier in PackOdds.tiers(Cards.all()) do
			for _, card in tier.cards do
				expect(`{card.id} {isCharacterCard(card.id)}`).toBe(`{card.id} false`)
			end
		end
		for seed = 1, 300 do
			for _, id in PackRoller.roll({}, seed % Config.Packs.PityEvery, Random.new(seed)) do
				expect(`seed {seed} {id} {isCharacterCard(id)}`).toBe(`seed {seed} {id} false`)
			end
		end
	end)

	it("are never offered by the draft, even when it offers every card it can", function()
		local offers = Offers.generate({
			pool = Cards.all(),
			owned = {},
			count = #Cards.all(),
			allowCurses = true,
			weights = Config.Draft.RarityWeights :: any,
			maxCurses = #Cards.all(),
		}, Random.new(105))
		expect(#offers).toBe(#Cards.all() - #characterCards)
		for _, id in offers do
			expect(`{id} {isCharacterCard(id)}`).toBe(`{id} false`)
		end
	end)
end)

return nil
