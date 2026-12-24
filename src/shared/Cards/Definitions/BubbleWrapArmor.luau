--!strict
-- Plan card 12: a 30 HP shield at round start, taken before health (#15). The pop on hit is feel's VFX and sound.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "BubbleWrapArmor",
	name = "Bubble Wrap Armor",
	rarity = "Goated",
	type = "Upgrade",
	target = "Self",
	flavour = "Every hit pops a bubble before it pops you.",
	image = "rbxassetid://107693725788514",
	effects = {
		{ kind = "shield", amount = 30 },
	},
}

return card
