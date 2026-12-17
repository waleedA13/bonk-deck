--!strict
-- Plan card 6 (#14): a stat Upgrade, +50% ammo. The balance pass (#26) took off the plan's "reload 10% slower"
-- drawback: most fights end inside one magazine, so the drawback cost more than the ammo gave. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "BiggerMag",
	name = "Bigger Mag",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://91875908964903",
	effects = {
		{ kind = "stat", stat = "MagSize", mul = 1.5 },
	},
}

return card
