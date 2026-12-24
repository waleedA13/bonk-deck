--!strict
-- A pack card (#205, values from the owner on #113): only packs give it. Only the 1st copy counts.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "UnderdogArc",
	name = "Underdog Arc",
	rarity = "Goated",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://123264659201016",
	effects = {
		{ kind = "underdog", bonus = 0.15, maxBonus = 0.3 },
	},
}

return card
