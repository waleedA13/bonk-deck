--!strict
-- What the shop asks of the world: Roblox for a pass's name and price and for its purchase window, the server for what
-- the player owns and wears (#450). The page never decides either, and nothing here grants anything.
-- The specs hand ShopController a fake one.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local Types = require(ReplicatedStorage.Shared.Types)
local ShopModel = require(script.Parent.ShopModel)

local ShopStore = {}

export type Store = {
	passes: { [string]: number }, -- by item id; one with none here is not for sale
	product: (passId: number) -> ShopModel.Product?, -- may wait; nil: Roblox couldn't say
	prompt: (passId: number) -> boolean, -- opens Roblox's purchase window; false: it couldn't
	equip: (id: string, on: boolean) -> (), -- asks the server, which answers with its state
	-- Runs `told` with every state the server sends, and `closed` when Roblox's window closes. Returns what stops it.
	follow: (
		told: (state: Types.ShopStatePayload) -> (),
		closed: (passId: number, bought: boolean) -> ()
	) -> () -> (),
}

-- What Roblox answers about a pass, as the page needs it; nil when it isn't an answer.
function ShopStore.read(info: unknown): ShopModel.Product?
	if type(info) ~= "table" then
		return nil
	end
	local name, price, sold = (info :: any).Name, (info :: any).PriceInRobux, (info :: any).IsForSale
	if type(name) ~= "string" then
		return nil
	end
	return { name = name, price = if sold and type(price) == "number" then price else nil }
end

-- The passes an experience sells, by item id.
function ShopStore.passes(universeId: number): { [string]: number }
	local passes = {}
	for _, item in ShopItems.List do
		local passId = ShopItems.passId(item, universeId)
		if passId and not ShopModel.WAITS[item.id] then
			passes[item.id] = passId
		end
	end
	return passes
end

function ShopStore.live(): Store
	local player = Players.LocalPlayer
	return {
		passes = ShopStore.passes(game.GameId),
		product = function(passId)
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(passId, Enum.InfoType.GamePass)
			end)
			return if ok then ShopStore.read(info) else nil
		end,
		prompt = function(passId)
			return (pcall(function()
				MarketplaceService:PromptGamePassPurchase(player, passId)
			end))
		end,
		equip = function(id, on)
			Remotes.EquipShopItem:FireServer({ itemId = id, equip = on })
		end,
		follow = function(told, closed)
			local links = {
				Remotes.ShopState.OnClientEvent:Connect(told),
				MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, passId, bought)
					if who == player then
						closed(passId, bought)
					end
				end),
			}
			return function()
				for _, link in links do
					link:Disconnect()
				end
			end
		end,
	}
end

return ShopStore
