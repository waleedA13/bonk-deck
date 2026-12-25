--!strict
-- Weapon card (#177, owner decision 2026-12-20): the Rubber Chicken Blaster (the all-rounder) in slot 2, equipped at once
-- with a full magazine. Based is the agent's call in #177; the owner can overrule it. Its numbers are the weapon's
-- own (WeaponConfig), shown on the card by CardText. Icon: #248. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "ChickenBlaster",
	name = "Rubber Chicken Blaster",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	effects = {
		{ kind = "weapon", weapon = "ChickenBlaster" },
	},
	image = "rbxassetid://88473924311751",
}

return card
