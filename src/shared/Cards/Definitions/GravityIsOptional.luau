--!strict
-- A pack card (#205, values from the owner on #113): only packs give it. Only the 1st copy counts.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "GravityIsOptional",
	name = "Gravity Is Optional",
	rarity = "Goated",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://70972944797677",
	effects = {
		{ kind = "glide", fallSpeedCut = 0.75 },
	},
}

return card
