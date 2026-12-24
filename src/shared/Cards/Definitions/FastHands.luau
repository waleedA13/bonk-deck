--!strict
-- Plan card 9 (#14): a stat Upgrade. "Reload 50% faster" is ReloadTime x0.5 (HANDOFF §7, time stats); the balance
-- pass (#26) raised it from the plan's 40%, as it measured weakest of the Based cards.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "FastHands",
	name = "Fast Hands",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://102598016446071",
	effects = {
		{ kind = "stat", stat = "ReloadTime", mul = 0.5 },
	},
}

return card
