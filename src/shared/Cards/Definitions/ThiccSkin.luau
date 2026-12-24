--!strict
-- Plan card 4 (#14): a stat Upgrade. +15 max HP: the balance pass (#26) cut it from the plan's +25, which made a Mid
-- card as strong as the Goated Bubble Wrap Armor. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "ThiccSkin",
	name = "Thicc Skin",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://134123750903239",
	effects = {
		{ kind = "stat", stat = "MaxHealth", add = 15 },
	},
}

return card
