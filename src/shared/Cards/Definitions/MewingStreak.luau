--!strict
-- Plan card 13: +5% damage per 3 s without taking damage, max 30%, lost when hit (#15). Any hit restarts it, even one
-- a shield takes whole (HANDOFF §7). The streak glow is feel's VFX.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "MewingStreak",
	name = "Mewing Streak",
	rarity = "Goated",
	type = "Upgrade",
	target = "Self",
	flavour = "Jaw set, nerves calm. One hit and the focus is gone.",
	image = "rbxassetid://85294805590911",
	effects = {
		{ kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 },
	},
}

return card
