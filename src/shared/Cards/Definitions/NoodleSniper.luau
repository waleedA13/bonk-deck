--!strict
-- Weapon card (#177, owner decision 2026-12-20): the Pool Noodle Sniper (long range, the 2x last noodle) in slot 2, equipped at once
-- with a full magazine. Based is the agent's call in #177; the owner can overrule it. Its numbers are the weapon's
-- own (WeaponConfig), shown on the card by CardText. Icon: #184. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "NoodleSniper",
	name = "Pool Noodle Sniper",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	effects = {
		{ kind = "weapon", weapon = "NoodleSniper" },
	},
	image = "rbxassetid://140485133128681",
}

return card
