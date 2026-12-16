--!strict
-- Plan card 9 (#14): a stat Upgrade. Values from the plan's card table; "reload 40% faster" is ReloadTime x0.6
-- (HANDOFF §7, time stats).
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "FastHands",
	name = "Fast Hands",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://130754543171498",
	effects = {
		{ kind = "stat", stat = "ReloadTime", mul = 0.6 },
	},
}

return card
