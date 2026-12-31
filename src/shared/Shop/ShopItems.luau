--!strict
-- The shop's items (#450): what is for sale, which slot each item goes in and its pass in each experience. Data only:
-- the server decides who owns and wears what (server/Shop), the page (#451) draws the list.
-- Fixed rules (owner, HANDOFF §7): looks only, fixed prices, nothing random. Cards, packs, card levels and XP are
-- never sold for Robux. The price is never written here: the page reads it from Roblox.
-- Pass ids come from the owner (#452). Test and Live each have their own, because Roblox sells a pass only in its own
-- experience. 0 means "not made yet": the item is listed but not for sale.
-- What a player has equipped is on their Player as one attribute per slot, set by the server for every client, also
-- for players who join later. Read it with `equippedBy`.
-- Spec: tests/unit/shared/Shop/ShopItems.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local TEST = Config.Experiences.TestUniverseId
local LIVE = Config.Experiences.LiveUniverseId

export type Item = {
	id: Types.ShopItemId, -- saved, so never rename one that has shipped
	slot: Types.ShopSlot,
	passIds: { [number]: number }, -- by universe id (game.GameId)
}

local function item(id: Types.ShopItemId, slot: Types.ShopSlot, test: number, live: number): Item
	return table.freeze({ id = id, slot = slot, passIds = table.freeze({ [TEST] = test, [LIVE] = live }) })
end

local ShopItems = {}

-- In the order the page shows them.
ShopItems.List = table.freeze({
	item("PopQuiz", "KnockoutEffect", 0, 0), -- whoever you knock out bursts into popcorn
	item("BigCheese", "WinCrown", 0, 0), -- a cheese crown lands on your head when you win the match
	item("Toasted", "LobbyPortrait", 0, 0), -- your lobby portrait sits in a slice of toast
}) :: { Item }

local byId: { [string]: Item } = {}
for _, entry in ShopItems.List do
	byId[entry.id] = entry
end

-- The item with this id, or nil. Takes anything, so it can check what a client sent or a save holds.
function ShopItems.get(id: unknown): Item?
	return if type(id) == "string" then byId[id] else nil
end

-- The item's pass in an experience (game.GameId): what the page asks the price of and prompts. nil: not for sale here.
-- Universe 0 is a place file that was never published, which only Studio opens: it gets Test's ids, so the page has
-- something to ask Roblox about. Whether a test purchase works there is not tried yet; it should in the Test place.
function ShopItems.passId(entry: Item, universeId: number): number?
	local id = entry.passIds[if universeId == 0 then TEST else universeId]
	return if id and id ~= 0 then id else nil
end

-- The Player attribute that holds the item equipped in a slot (no attribute: nothing). Only the server sets it.
function ShopItems.attribute(slot: Types.ShopSlot): string
	return `Shop{slot}`
end

-- The item a player has equipped in a slot, for drawing it on any client. nil: nothing, no player (a bot, or somebody
-- who left), or an item this version doesn't know.
function ShopItems.equippedBy(player: Instance?, slot: Types.ShopSlot): Types.ShopItemId?
	local entry = if player then ShopItems.get(player:GetAttribute(ShopItems.attribute(slot))) else nil
	return if entry and entry.slot == slot then entry.id else nil
end

return table.freeze(ShopItems)
