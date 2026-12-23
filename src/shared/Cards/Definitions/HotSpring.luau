--!strict
-- Capy Bara-Ba's character card (#105, values from the design note): free every round, never in a deck or a pack.
-- Healing pauses outside the Storm circle (owner, #113).
-- PLACEHOLDER rarity: the format needs one and the note gives none; it only colours the frame. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "HotSpring",
	name = "Hot Spring",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	character = "CapyBaraBa",
	image = "rbxassetid://103749799217850",
	effects = {
		{ kind = "heal", perSecond = 5, waitSeconds = 1, restartsOn = "Moving" },
	},
}

return card
