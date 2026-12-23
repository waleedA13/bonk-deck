--!strict
-- Lil Rizzler's character card (#105, values from the design note): free every round, never in a deck or a pack.
-- PLACEHOLDER rarity: the format needs one and the note gives none; it only colours the frame. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "FingerGuns",
	name = "Finger Guns",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	character = "LilRizzler",
	image = "rbxassetid://87393732679995",
	effects = {
		{ kind = "stat", stat = "FireRate", mul = 1.3 },
		{ kind = "stat", stat = "Damage", mul = 0.85 },
	},
}

return card
