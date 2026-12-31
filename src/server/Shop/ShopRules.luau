--!strict
-- The shop's rules on the server (#450), pure: what an EquipShopItem request may ask, who may equip what, which saved
-- picks show, and how long to wait between two ownership checks. The state and the wiring are ShopService's.
-- Spec: tests/unit/server/Shop/ShopRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local Types = require(ReplicatedStorage.Shared.Types)

export type Ownership = { [Types.ShopItemId]: Types.ShopOwnership }
export type Refusal = "RateLimited" | "BadPayload" | "NotOwned" | "NotKnownYet" | "NotLoaded"

local ShopRules = {}

-- EquipShopItem per second and player, like EquipSkin.
ShopRules.RequestsPerSecond = 4

-- Seconds between two ended prompts of one item that each start an ownership check over. A cancelled prompt within this
-- time isn't asked about, a purchase always is.
ShopRules.PromptSeconds = 30

-- After a purchase, how often Roblox may answer "not owned" before the server believes it. With `retryDelay` that is
-- about a minute and a half.
ShopRules.ConfirmChecks = 8

local MAX_RETRY_SECONDS = 30

-- The item and `equip` of exactly { itemId, equip }: no other keys, no metatable, an item from the list. nil: refuse.
function ShopRules.parse(payload: unknown): (ShopItems.Item?, boolean?)
	if type(payload) ~= "table" or getmetatable(payload :: any) ~= nil then
		return nil, nil
	end
	for key in payload :: any do
		if key ~= "itemId" and key ~= "equip" then
			return nil, nil
		end
	end
	local item = ShopItems.get(rawget(payload :: any, "itemId"))
	local equip = rawget(payload :: any, "equip")
	if item == nil or type(equip) ~= "boolean" then
		return nil, nil
	end
	return item, equip
end

-- nil when the player may do it. Putting an item on needs the server's own "Owned"; taking one off is always fine.
function ShopRules.refusal(item: ShopItems.Item, equip: boolean, ownership: Ownership): Refusal?
	local state = ownership[item.id]
	if not equip or state == "Owned" then
		return nil
	end
	return if state == "Unknown" then "NotKnownYet" else "NotOwned"
end

-- What the player has equipped, by slot, from their save. A pick Roblox says they don't own (refunded), one from
-- another version and one in the wrong slot don't show. "Unknown" does: they owned it when they picked it. The save
-- keeps every pick, so one that comes back shows again.
function ShopRules.showing(saved: { [string]: string }, ownership: Ownership): { [Types.ShopSlot]: Types.ShopItemId }
	local showing: { [Types.ShopSlot]: Types.ShopItemId } = {}
	for _, item in ShopItems.List do
		local state = ownership[item.id]
		if saved[item.slot] == item.id and (state == "Owned" or state == "Unknown") then
			showing[item.slot] = item.id
		end
	end
	return showing
end

-- Seconds to wait after the `try`th ownership check in a row that didn't settle it: 1, 2, 4, 8, 16, then 30.
function ShopRules.retryDelay(try: number): number
	return math.min(2 ^ (try - 1), MAX_RETRY_SECONDS)
end

return ShopRules
