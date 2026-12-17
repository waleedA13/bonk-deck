--!strict
-- Plan card 5 (#14): a stat Upgrade with an upside and a drawback. The balance pass (#26) swapped the plan's -10% damage
-- drawback for +15% reload time: with less damage per shot it lost more fights than it won. See ../README.md.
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
		{ kind = "stat", stat = "ReloadTime", mul = 1.15 },
	},
}

return card
