--!strict
-- A pack card (#206, values from the owner on #113): only packs give it. The first 2 copies count.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "BouncyBullets",
	name = "Bouncy Bullets",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://133328929641375",
	effects = {
		{ kind = "bounce", wallBounces = 1 },
	},
}

return card
