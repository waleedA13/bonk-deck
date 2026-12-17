--!strict
-- Plan card 15 (#16): a Curse on the Leader. Their next 2 reloads take twice as long (ReloadTime x2), never past the
-- round's end. Combat spends a use when a slowed reload starts. The plan's x1.5 barely slowed a Leader, so the balance
-- pass (#26) doubled the penalty.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "ButterFingers",
	name = "Butter Fingers",
	rarity = "Based",
	type = "Curse",
	target = "Leader",
	image = "rbxassetid://107150819396769",
	effects = {
		{ kind = "curse", stat = "ReloadTime", mul = 2, uses = 2 },
	},
}

return card
