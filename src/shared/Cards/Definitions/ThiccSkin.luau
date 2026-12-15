--!strict
-- Plan card 4 (#14): a stat Upgrade. Values from the plan's card table; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "ThiccSkin",
	name = "Thicc Skin",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	effects = {
		{ kind = "stat", stat = "MaxHealth", add = 25 },
	},
}

return card
