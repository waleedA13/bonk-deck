--!strict
-- Plan card 6 (#14): a stat Upgrade with an upside and a drawback. Values from the plan's card table; "reload 10%
-- slower" is ReloadTime x1.1 (time-stat convention in ../README.md).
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
		{ kind = "stat", stat = "ReloadTime", mul = 1.1 },
	},
}

return card
