--!strict
-- Sir Yapsalot's character card (#105, values from the design note): free every round, never in a deck or a pack.
-- PLACEHOLDER rarity: the format needs one and the note gives none; it only colours the frame. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "PaperPlateArmor",
	name = "Paper Plate Armor",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	character = "SirYapsalot",
	image = "rbxassetid://86995385811317",
	effects = {
		{ kind = "stat", stat = "MaxHealth", add = 40 },
		{ kind = "stat", stat = "MoveSpeed", mul = 0.9 },
	},
}

return card
