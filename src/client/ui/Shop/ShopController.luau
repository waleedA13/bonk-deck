--!strict
-- The shop page's brain: keeps what is known about each item, asks the store, and tells the page what to show.
-- It only ever asks. Roblox sells, the server decides who owns and wears what, and every button waits for their word.
-- Spec: tests/unit/client/ui/Shop/ShopController.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local Types = require(ReplicatedStorage.Shared.Types)
local MenuPages = require(script.Parent.Parent.MainMenu.MenuPages)
local ShopModel = require(script.Parent.ShopModel)
local ShopPage = require(script.Parent.ShopPage)
local ShopScene = require(script.Parent.ShopScene)
local ShopStore = require(script.Parent.ShopStore)

local ShopController = {}

local CANCELLED_SECONDS = 1.6 -- how long a button says CANCELLED before it is BUY again
local WINDOW_SECONDS = 3 -- Roblox's window is up by then, and no press gets past it
local FOCUS_SECONDS = 0.5 -- Roblox's window has gone by then

export type Shop = {
	page: ShopPage.Page,
	facts: { [string]: ShopModel.Facts },
	store: ShopStore.Store,
	stop: () -> (),
	stopped: boolean,
}

local function refresh(shop: Shop)
	if shop.stopped then
		return
	end
	for id, facts in shop.facts do
		if facts.bought and facts.owned == "Owned" then -- Roblox's window and the server agree: this is the moment, once
			facts.bought, facts.checked = nil, nil
			ShopPage.cheer(shop.page, id)
		end
		ShopPage.setItem(shop.page, id, ShopModel.state(facts), facts.product)
	end
end

-- The server's word, whole each time. It settles a purchase too, unless it is still asking Roblox.
local function hear(shop: Shop, state: Types.ShopStatePayload)
	for _, item in ShopItems.List do
		local facts = shop.facts[item.id]
		facts.owned = state.ownership[item.id]
		facts.worn = state.equipped[item.slot] == item.id
		if facts.bought and facts.owned == "Unknown" then
			facts.checked = true
		end
	end
	refresh(shop)
end

-- Asks Roblox for the name and price, once; again after a failure.
local function load(shop: Shop, facts: ShopModel.Facts)
	local passId = facts.passId
	if not passId or facts.product then
		return
	end
	facts.failed = nil
	refresh(shop)
	task.spawn(function()
		facts.product = shop.store.product(passId) or facts.product -- the page can ask twice; a miss never undoes an answer
		facts.failed = facts.product == nil
		refresh(shop)
	end)
end

-- Roblox's window can take a gamepad's selection with it: back to the item it was about.
local function refocus(shop: Shop, id: string)
	if
		shop.page.shown
		and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		and not GuiService.SelectedObject
		and not ShopController.asking(shop) -- the next window is up already
	then
		GuiService.SelectedObject = shop.page.lockers[id].buy.button
	end
end

function ShopController.start(body: Frame, parts: MenuPages.Parts, store: ShopStore.Store): Shop
	local shop: Shop
	local page = ShopPage.new(body, parts, function(id)
		ShopController.press(shop, id)
	end)
	local facts: { [string]: ShopModel.Facts } = {}
	for _, item in ShopModel.ITEMS do
		facts[item.id] = { passId = store.passes[item.id] }
	end
	shop = { page = page, facts = facts, store = store, stop = function() end, stopped = false }
	shop.stop = store.follow(function(state)
		hear(shop, state)
	end, function(passId, bought)
		for id, entry in facts do
			if entry.passId == passId then
				task.delay(FOCUS_SECONDS, refocus, shop, id)
				if bought and (entry.asking or entry.owned ~= "Owned") then -- not a second word about the same purchase
					entry.bought, entry.checked = true, entry.owned == "Unknown"
				end
				for _, other in facts do
					other.asking = nil -- there is one window: a second request while it was slow to open went nowhere
				end
				entry.cancelled = not bought
				if not bought then
					task.delay(CANCELLED_SECONDS, function()
						entry.cancelled = nil
						refresh(shop)
					end)
				end
			end
		end
		refresh(shop)
	end)
	refresh(shop)
	return shop
end

-- The page came up: a purchase window that never answered is forgotten, and prices that failed are asked for again.
function ShopController.opened(shop: Shop)
	for _, facts in shop.facts do
		facts.asking = nil
		load(shop, facts)
	end
	refresh(shop)
end

-- Roblox's own window is up.
function ShopController.asking(shop: Shop): boolean
	for _, facts in shop.facts do
		if facts.asking then
			return true
		end
	end
	return false
end

function ShopController.press(shop: Shop, id: string)
	for _, entry in shop.facts do
		if entry.asking and os.clock() - entry.asking > WINDOW_SECONDS then
			entry.asking = nil -- Roblox never told us that it closed
		end
	end
	local facts = shop.facts[id]
	local state = ShopModel.state(facts)
	ShopScene.hush(shop.page.scene)
	ShopPage.pick(shop.page, id) -- nobody pays while the board speaks of another item
	if (state == "Buy" or state == "Cancelled") and facts.passId and not ShopController.asking(shop) then
		facts.cancelled = nil
		facts.asking = if shop.store.prompt(facts.passId) then os.clock() else nil
		facts.failed = facts.asking == nil
	elseif state == "Failed" then
		facts.failed = nil
		load(shop, facts)
	elseif state == "Equip" or state == "Equipped" then
		shop.store.equip(id, state == "Equip")
	end
	refresh(shop)
end

function ShopController.stop(shop: Shop)
	shop.stopped = true
	shop.stop()
	ShopPage.idle(shop.page, false)
end

return ShopController
