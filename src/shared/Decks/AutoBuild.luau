--!strict
-- Auto Build (#104): a legal deck from a player's owned cards, for a playstyle. Pure: the caller passes the Random,
-- so the same seed gives the same deck. The starter deck is an Auto Build deck (DataService), a saved deck that is no
-- longer legal falls back to one for that match, the builder's Auto Build button (#110) calls it, and bots (#105)
-- can too.
-- "balanced": every eligible owned card once in a shuffled order, then again, until the deck has MinCards cards. A
-- copy goes in only if the rest of the deck can still be filled from the cheapest copies left within MaxAura, so it
-- never paints itself over the cap.
-- Spec: tests/unit/shared/Decks/AutoBuild.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(script.Parent.DeckRules)

export type Style = "balanced"

local AutoBuild = {}

local STYLES: { Style } = { "balanced" }
AutoBuild.Styles = table.freeze(STYLES)

-- A legal deck (card ids sorted, exactly Config.Deck.MinCards of them) built from `owned`, or nil when the owned
-- cards can't make one. Character cards and ids the catalog doesn't know are skipped. Never changes `owned`.
function AutoBuild.build(owned: DeckRules.Owned, style: Style, rng: Random, lookup: DeckRules.Lookup?): { string }?
	if not table.find(AutoBuild.Styles, style) then
		error(`AutoBuild: unknown style {style}`, 2)
	end
	local find: DeckRules.Lookup = lookup or DeckRules.lookup
	local rules = Config.Deck

	-- Eligible cards, sorted first so the shuffle depends only on the seed, not on table order.
	local ids: { string } = {}
	local costOf: { [string]: number } = {}
	local isBrainrot: { [string]: boolean } = {}
	for id in owned do
		local info = if type(id) == "string" then find(id) else nil
		local cost = if info then DeckRules.cost(info.rarity) else nil
		if info and cost and info.character == nil then
			table.insert(ids, id)
			costOf[id] = cost
			isBrainrot[id] = info.rarity == "Brainrot"
		end
	end
	table.sort(ids)
	for i = #ids, 2, -1 do
		local j = rng:NextInteger(1, i)
		ids[i], ids[j] = ids[j], ids[i]
	end

	local copies: { [string]: number } = {}
	local cards: { string } = {}
	local aura, brainrot = 0, 0

	-- The least Aura that fills `slots` more cards from the copies still allowed; math.huge if they can't.
	local function cheapestFill(slots: number): number
		if slots <= 0 then
			return 0
		end
		local costs = {}
		for _, id in ids do
			local left = rules.MaxCopies - (copies[id] or 0)
			if isBrainrot[id] then
				left = math.min(left, rules.MaxBrainrot - brainrot)
			end
			for _ = 1, left do
				table.insert(costs, costOf[id])
			end
		end
		if #costs < slots then
			return math.huge
		end
		table.sort(costs)
		local total = 0
		for i = 1, slots do
			total += costs[i]
		end
		return total
	end

	if cheapestFill(rules.MinCards) > rules.MaxAura then
		return nil
	end
	-- Each pass adds at most one copy of each card. While a deck is still possible, the cheapest copy left always
	-- fits, so every pass adds something until the deck is full.
	while #cards < rules.MinCards do
		local added = false
		for _, id in ids do
			if #cards >= rules.MinCards then
				break
			end
			local fits = (copies[id] or 0) < rules.MaxCopies and not (isBrainrot[id] and brainrot >= rules.MaxBrainrot)
			if fits then
				copies[id] = (copies[id] or 0) + 1
				brainrot += if isBrainrot[id] then 1 else 0
				if aura + costOf[id] + cheapestFill(rules.MinCards - #cards - 1) <= rules.MaxAura then
					aura += costOf[id]
					table.insert(cards, id)
					added = true
				else
					copies[id] -= 1
					brainrot -= if isBrainrot[id] then 1 else 0
				end
			end
		end
		if not added then
			return nil
		end
	end
	table.sort(cards)
	return if DeckRules.check(cards, owned, find) then cards else nil
end

return table.freeze(AutoBuild)
