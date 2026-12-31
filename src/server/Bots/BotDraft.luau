--!strict
-- How a bot drafts (#22), pure. Each bot gets one theme for the match and takes cards of that theme first, so its
-- build reads at a glance (Vee): a Spray bot stacks fire rate and magazine, a Tank bot health, and so on. Off its
-- theme it takes the rarest card; a Curse only when it trails the Leader (never one against itself), and still
-- after its own theme. Never a card of BotConfig.SkipCards. Ties keep the offer order.
-- Spec: tests/unit/server/Bots/BotDraft.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local BotConfig = require(script.Parent.BotConfig)

export type Theme = "Spray" | "Hitter" | "Tank" | "Mover"
export type Context = {
	theme: Theme,
	leaderGap: number, -- the Leader's round wins minus the bot's (0 when the bot leads or ties)
}

local THEMES: { Theme } = { "Spray", "Hitter", "Tank", "Mover" }

-- #177: a weapon card's theme is its weapon's: the fast all-rounder sprays, the long-range noodle hits hard.
local WEAPON_THEME: { [string]: Theme } = {
	ChickenBlaster = "Spray",
	NoodleSniper = "Hitter",
}

-- The theme of a card's main effect: its first one.
local STAT_THEME: { [string]: Theme } = {
	FireRate = "Spray",
	MagSize = "Spray",
	ReloadTime = "Spray",
	Damage = "Hitter",
	MaxHealth = "Tank",
	MoveSpeed = "Mover",
	JumpHeight = "Mover",
}
local KIND_THEME: { [string]: Theme } = {
	onHit = "Hitter",
	streak = "Hitter",
	lastTwo = "Hitter",
	underdog = "Hitter",
	farDamage = "Hitter",
	bounce = "Hitter",
	shield = "Tank",
	heal = "Tank",
	jump = "Mover",
	glide = "Mover", -- does nothing for a bot (the slow fall runs on a player's client), like Banana Drop
	onDodge = "Mover",
}

local THEME_BONUS = 100
local CURSE_BONUS = 50

local BotDraft = {}

function BotDraft.themeOf(card: CardTypes.Card): Theme?
	if card.type ~= "Upgrade" then
		return nil
	end
	local first = card.effects[1]
	if not first then
		return nil
	end
	if first.kind == "stat" then
		return STAT_THEME[(first :: CardTypes.StatEffect).stat]
	elseif first.kind == "weapon" then
		return WEAPON_THEME[(first :: CardTypes.WeaponEffect).weapon]
	end
	return KIND_THEME[first.kind]
end

function BotDraft.pickTheme(rng: Random): Theme
	return THEMES[rng:NextInteger(1, #THEMES)]
end

-- How much the bot wants `card`; nil: never (one bots leave alone, or a Curse when it doesn't trail the Leader).
local function score(card: CardTypes.Card, context: Context): number?
	if BotConfig.SkipCards[card.id] then
		return nil
	end
	local rarity = table.find(CardTypes.Rarities, card.rarity) or 0
	if card.type == "Curse" then
		return if context.leaderGap > 0 then CURSE_BONUS + rarity else nil
	end
	return (if BotDraft.themeOf(card) == context.theme then THEME_BONUS else 0) + rarity
end

-- The ids of up to `picks` cards from `offers`, best first.
function BotDraft.choose(offers: { CardTypes.Card }, picks: number, context: Context): { string }
	local ranked: { { id: string, score: number, order: number } } = {}
	for i, card in offers do
		local s = score(card, context)
		if s then
			table.insert(ranked, { id = card.id, score = s, order = i })
		end
	end
	table.sort(ranked, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.order < b.order
	end)
	local chosen = {}
	for i = 1, math.min(picks, #ranked) do
		table.insert(chosen, ranked[i].id)
	end
	return chosen
end

return table.freeze(BotDraft)
