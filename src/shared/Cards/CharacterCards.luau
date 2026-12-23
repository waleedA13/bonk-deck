--!strict
-- Which character card a player's equipped skin gives them (#105). The character is the skin (design note, vault
-- Ideas/Bonk Deck Hands, Decks and Character Cards.md): Forge, Iris, Rook and Gilt are skins on Sir Yapsalot's body,
-- so they play his card. A character's card is the catalog card whose `character` names it.
-- Pure. Spec: tests/unit/shared/Cards/CharacterCards.spec.luau

local CardTypes = require(script.Parent.CardTypes)
local Cards = require(script.Parent)

-- By skin id: the model's name in ReplicatedStorage.Skins, as the Player attribute `EquippedSkin` holds it.
local CHARACTER_OF_SKIN: { [string]: CardTypes.Character } = {
	SirYapsalot = "SirYapsalot",
	Forge = "SirYapsalot",
	Iris = "SirYapsalot",
	Rook = "SirYapsalot",
	Gilt = "SirYapsalot",
	CapyBaraBa = "CapyBaraBa",
	LilRizzler = "LilRizzler",
}

local cardOf: { [string]: string } = {}
for _, card in Cards.all() do
	if card.character then
		cardOf[card.character] = card.id
	end
end

local CharacterCards = {}

-- The character a skin plays as; nil for no skin or one that isn't listed above.
function CharacterCards.characterOf(skinId: string?): CardTypes.Character?
	return if skinId then CHARACTER_OF_SKIN[skinId] else nil
end

-- The id of the card a skin gives each round; nil when its character has no card (Capy Bara-Ba until Hot Spring) or
-- the skin has no character.
function CharacterCards.forSkin(skinId: string?): string?
	local character = CharacterCards.characterOf(skinId)
	return if character then cardOf[character] else nil
end

return table.freeze(CharacterCards)
