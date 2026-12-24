--!strict
-- A pack card (#205, values from the owner on #113): only packs give it. Being hit doesn't restart the 3 s, and healing
-- pauses outside the Storm circle.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "SnackBreak",
	name = "Snack Break",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://124492056313552",
	effects = {
		{ kind = "heal", perSecond = 3, waitSeconds = 3, restartsOn = "Shooting" },
	},
}

return card
