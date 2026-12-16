--!strict
-- Plan card 5 (#14): a stat Upgrade with an upside and a drawback. Values from the plan's card table; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "SpamClicker",
	name = "Spam Clicker",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://138873287680007",
	effects = {
		{ kind = "stat", stat = "FireRate", mul = 1.25 },
		{ kind = "stat", stat = "Damage", mul = 0.9 },
	},
}

return card
