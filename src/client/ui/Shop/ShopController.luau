--!strict
-- The shop page's brain: keeps what is known about each item, asks the store, and tells the page what to show.
-- It only ever asks. Roblox sells, the server decides who owns and wears what, and every button waits for their word.
-- Spec: tests/unit/client/ui/Shop/ShopController.spec.luau

local MenuPages = require(script.Parent.Parent.MainMenu.MenuPages)
local ShopModel = require(script.Parent.ShopModel)
local ShopPage = require(script.Parent.ShopPage)
local ShopStore = require(script.Parent.ShopStore)

local ShopController = {}

local CANCELLED_SECONDS = 1.6 -- how long a button says CANCELLED before it is BUY again

export type Hooks = {
	openPacks: (from: GuiButton) -> (),
	play: () -> (),
	followPacks: (set: (waiting: number?) -> ()) -> (),
}

export type Shop = {
	page: ShopPage.Page,
	facts: { [string]: ShopModel.Facts },
	store: ShopStore.Store,
	hooks: Hooks,
	stop: () -> (),
	stopped: boolean,
}

local function refresh(shop: Shop)
	if shop.stopped then
		return
	end
	local mine = shop.store.mine()
	for id, facts in shop.facts do
		facts.owned = if mine then mine.owned[id] == true else nil
		facts.worn = mine ~= nil and mine.worn[id] == true
		if facts.owned then
			facts.bought = nil
		end
		ShopPage.setItem(shop.page, id, ShopModel.state(facts), facts.product)
	end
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
		facts.product = shop.store.product(passId)
		facts.failed = facts.product == nil
		refresh(shop)
	end)
end

function ShopController.start(
	body: Frame,
	parts: MenuPages.Parts,
	store: ShopStore.Store,
	passes: { [string]: number },
	hooks: Hooks
): Shop
	local shop: Shop
	local page = ShopPage.new(body, parts, function(id)
		ShopController.press(shop, id)
	end, function()
		ShopController.pressPacks(shop)
	end)
	local facts: { [string]: ShopModel.Facts } = {}
	for _, item in ShopModel.ITEMS do
		facts[item.id] = { passId = passes[item.id] }
	end
	shop = { page = page, facts = facts, store = store, hooks = hooks, stop = function() end, stopped = false }
	shop.stop = store.follow(function()
		refresh(shop)
	end, function(passId, bought)
		for _, entry in facts do
			if entry.passId == passId then
				entry.asking = nil
				entry.bought = bought or entry.bought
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
	hooks.followPacks(function(waiting)
		ShopPage.setPacks(page, waiting)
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

function ShopController.press(shop: Shop, id: string)
	local facts = shop.facts[id]
	local state = ShopModel.state(facts)
	if (state == "Buy" or state == "Cancelled") and facts.passId then
		facts.cancelled = nil
		facts.asking = shop.store.prompt(facts.passId)
		facts.failed = not facts.asking
	elseif state == "Failed" then
		facts.failed = nil
		load(shop, facts)
	elseif state == "Equip" or state == "Equipped" then
		shop.store.wear(id, state == "Equip")
	end
	refresh(shop)
end

function ShopController.pressPacks(shop: Shop)
	local packs = shop.page.packs
	if packs.waiting == 0 then
		shop.hooks.play()
	elseif packs.waiting then
		shop.hooks.openPacks(packs.open.button)
	end
end

function ShopController.stop(shop: Shop)
	shop.stopped = true
	shop.stop()
	ShopPage.idle(shop.page, false)
end

return ShopController
