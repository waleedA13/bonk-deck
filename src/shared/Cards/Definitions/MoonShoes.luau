--!strict
-- Plan card 2 (#14): a stat Upgrade. Values from the plan's card table; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "MoonShoes",
	name = "Moon Shoes",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://94763276522030",
	effects = {
		{ kind = "stat", stat = "JumpHeight", mul = 1.4 },
	},
}

return card
