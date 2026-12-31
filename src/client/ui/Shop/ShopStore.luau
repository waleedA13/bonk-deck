--!strict
-- What the shop asks of the world: Roblox for a pass's name and price and for its purchase window, the server for what
-- the player owns and wears. The page never decides either, and nothing here grants anything.
-- The specs hand ShopController a fake one.
-- shortcut: the server's half (programmer) isn't in the game yet. Until it sets OWNED and WORN, `mine` is nil and
-- nothing can be bought; when it lands under other names, only the three below change.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShopModel = require(script.Parent.ShopModel)

local ShopStore = {}

-- Player attributes, item ids joined by commas, as OwnedSkins is; and the remote that asks to put one on or take it off.
ShopStore.OWNED, ShopStore.WORN, ShopStore.WEAR = "OwnedCosmetics", "EquippedCosmetics", "EquipCosmetic"

export type Mine = { owned: { [string]: boolean }, worn: { [string]: boolean } }

export type Store = {
	product: (passId: number) -> ShopModel.Product?, -- may wait; nil: Roblox couldn't say
	prompt: (passId: number) -> boolean, -- opens Roblox's purchase window; false: it couldn't
	mine: () -> Mine?, -- nil: the server hasn't said yet
	wear: (id: string, on: boolean) -> (), -- asks the server; `mine` changes if it agrees
	-- Runs `changed` when `mine` may have changed, and `closed` when Roblox's window closes. Returns what stops it.
	follow: (changed: () -> (), closed: (passId: number, bought: boolean) -> ()) -> () -> (),
}

-- "PopQuiz,Toasted" as a set; nil for anything but text.
function ShopStore.ids(value: unknown): { [string]: boolean }?
	if type(value) ~= "string" then
		return nil
	end
	local set = {}
	for _, id in string.split(value, ",") do
		if id ~= "" then
			set[id] = true
		end
	end
	return set
end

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

function ShopStore.live(): Store
	local player = Players.LocalPlayer
	return {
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
		mine = function()
			local owned = ShopStore.ids(player:GetAttribute(ShopStore.OWNED))
			return if owned
				then { owned = owned, worn = ShopStore.ids(player:GetAttribute(ShopStore.WORN)) or {} }
				else nil
		end,
		wear = function(id, on)
			local remote = (Remotes :: any)[ShopStore.WEAR]
			if typeof(remote) == "Instance" and remote:IsA("RemoteEvent") then
				remote:FireServer({ id = id, on = on })
			end
		end,
		follow = function(changed, closed)
			local links = {
				player:GetAttributeChangedSignal(ShopStore.OWNED):Connect(changed),
				player:GetAttributeChangedSignal(ShopStore.WORN):Connect(changed),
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
