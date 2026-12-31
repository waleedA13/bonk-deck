--!strict
-- The shop on the server (#450). The rules are ShopRules'; this file is the state and the wiring.
--   Owning: Roblox holds it, so it is never saved. The server asks (GetPassOwnershipAsync, `Owned`) when a player joins
--     and when a purchase prompt ends. Until Roblox answers, an item is "Unknown" and the server asks again, 1 s to 30 s
--     apart, as long as the player is here: a failed check never becomes "not owned".
--   Buying: PromptGamePassPurchaseFinished only makes the server ask. It gives nothing by itself, because it also fires
--     for a free trial and a client can send it. After a purchase the item is "Unknown" until Roblox confirms it; if
--     Roblox says no ShopRules.ConfirmChecks times, it is "NotOwned" again. A cancelled prompt is asked about too, at
--     most every ShopRules.CancelSeconds: it also closes that way for somebody who bought the pass outside the game.
--   Equipping: EquipShopItem, checked by ShopRules, saved through DataRuntime. Once the save has loaded, every request
--     under the limit is answered with ShopState, a refused one too.
--   Showing: one Player attribute per slot (ShopItems.attribute), so every client sees it, players who join later too,
--     and a respawn changes nothing.
-- An item never does more than show: nothing here touches damage, health, speed, cards, packs or XP.
-- Spec: tests/unit/server/Shop/ShopService.spec.luau. The real prompt and Roblox's answer are checked in Studio.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local ShopRules = require(script.Parent.ShopRules)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)
local Types = require(ReplicatedStorage.Shared.Types)

export type Deps = {
	passId: (item: ShopItems.Item) -> number?, -- the item's pass here; nil: not for sale
	ask: (player: Player, passId: number) -> any, -- GetPassOwnershipAsync; yields, and throws when it fails
	wait: (seconds: number) -> (), -- task.wait
	saved: (player: Player) -> { [string]: string }?, -- DataRuntime.equippedShopItems: a copy, nil: not loaded
	save: (player: Player, slot: Types.ShopSlot, id: Types.ShopItemId?) -> boolean, -- DataRuntime.setEquippedShopItem
	whenLoaded: (player: Player, callback: (loaded: boolean) -> ()) -> (), -- DataRuntime.whenLoaded
	send: (player: Player, state: Types.ShopStatePayload) -> (), -- ShopState to that player
}

-- One player's shop while they are here.
type Shopper = {
	ownership: ShopRules.Ownership, -- Roblox's last answer per item, "Unknown" before the first
	checking: { [Types.ShopItemId]: { [any]: any } }, -- the running check's own mark: a newer check replaces it
	confirming: { [Types.ShopItemId]: number }, -- a purchase ended: after how many "not owned" answers to believe it
	prompted: { [Types.ShopItemId]: number }, -- when an ended prompt last started the check over (os.clock)
	requests: ShotRules.Limit, -- EquipShopItem
}

local ShopService = {}
ShopService.__index = ShopService

export type ShopService = typeof(setmetatable({} :: { _deps: Deps, _shoppers: { [Player]: Shopper } }, ShopService))

function ShopService.new(deps: Deps): ShopService
	return setmetatable({ _deps = deps, _shoppers = {} }, ShopService)
end

-- What the player is told: Roblox's last answer, and "Unknown" for an item whose purchase is being confirmed.
local function known(shopper: Shopper): ShopRules.Ownership
	local ownership = table.clone(shopper.ownership)
	for id in shopper.confirming do
		ownership[id] = "Unknown"
	end
	return ownership
end

-- Puts what the player has equipped on their attributes and sends them ShopState. Nothing before their save has loaded.
-- What shows goes by Roblox's last answer: a faked purchase event can't bring a refunded item back while it is checked.
local function publish(self: ShopService, player: Player, shopper: Shopper)
	local saved = self._deps.saved(player)
	if not saved then
		return
	end
	local showing = ShopRules.showing(saved, shopper.ownership)
	for _, item in ShopItems.List do
		player:SetAttribute(ShopItems.attribute(item.slot), showing[item.slot])
	end
	self._deps.send(player, { ownership = known(shopper), equipped = showing })
end

-- Roblox's answer about one pass: true, false, or nil when the check failed or can't be read. Yields.
local function ask(self: ShopService, player: Player, passId: number): (boolean?, unknown)
	local ok, answer = pcall(self._deps.ask, player, passId)
	local owned: unknown = if ok and type(answer) == "table" then (answer :: any).Owned else nil
	if type(owned) == "boolean" then
		return owned, nil
	end
	return nil, answer
end

-- Asks Roblox about one item until an answer settles it, the player leaves or a newer check of the item starts. Yields.
local function check(self: ShopService, player: Player, shopper: Shopper, item: ShopItems.Item, passId: number)
	local mark = {}
	shopper.checking[item.id] = mark
	local function replaced(): boolean
		return self._shoppers[player] ~= shopper or shopper.checking[item.id] ~= mark
	end
	local owned: boolean? = nil
	local try = 0
	while true do
		try += 1
		local problem
		owned, problem = ask(self, player, passId)
		if replaced() then
			return
		end
		local doubts = shopper.confirming[item.id] or 1 -- read after the answer: a purchase may have ended meanwhile
		if owned or (owned == false and doubts <= 1) then
			break
		end
		if owned == false then
			shopper.confirming[item.id] = doubts - 1
		elseif try == 1 then
			warn(`[Shop] {player.UserId}: Roblox didn't answer about {item.id}, asking again: {problem}`)
		end
		self._deps.wait(ShopRules.retryDelay(try))
		if replaced() then
			return
		end
	end
	if not owned and shopper.confirming[item.id] then
		warn(`[Shop] {player.UserId}: Roblox doesn't confirm the purchase of {item.id} (pass {passId})`)
	end
	local before = known(shopper)[item.id]
	shopper.checking[item.id] = nil
	shopper.confirming[item.id] = nil
	shopper.ownership[item.id] = if owned then "Owned" else "NotOwned"
	if shopper.ownership[item.id] ~= before then
		publish(self, player, shopper)
	end
end

-- Players.PlayerAdded: asks about every item at once, and publishes when the save has loaded.
function ShopService.playerAdded(self: ShopService, player: Player)
	if self._shoppers[player] then
		return
	end
	local shopper: Shopper = {
		ownership = {},
		checking = {},
		confirming = {},
		prompted = {},
		requests = ShotRules.newLimit(),
	}
	self._shoppers[player] = shopper
	for _, item in ShopItems.List do
		shopper.ownership[item.id] = if self._deps.passId(item) then "Unknown" else "NotOwned"
	end
	for _, item in ShopItems.List do
		local passId = self._deps.passId(item)
		if passId then
			task.spawn(check, self, player, shopper, item, passId)
		end
	end
	self._deps.whenLoaded(player, function()
		if self._shoppers[player] == shopper then
			publish(self, player, shopper) -- nothing if the save never loaded: they are being kicked
		end
	end)
end

-- Players.PlayerRemoving. A check that still runs or waits ends at its next step.
function ShopService.playerRemoving(self: ShopService, player: Player)
	self._shoppers[player] = nil
end

-- PromptGamePassPurchaseFinished: a prompt closed, `purchased` with a purchase or a free trial. Untrusted, a client can
-- send it: it only makes the server ask Roblox. A purchase starts the item's check over, so it doesn't sit out the long
-- wait of a check from before, and while it is being confirmed no other event restarts anything. A cancelled prompt does so at
-- most every ShopRules.CancelSeconds. So a flood of events costs a few questions a minute. Never yields. `now`: seconds
-- (os.clock).
function ShopService.purchaseEnded(self: ShopService, player: Player, passId: number, purchased: boolean, now: number)
	local shopper = self._shoppers[player]
	if not shopper then
		return
	end
	for _, item in ShopItems.List do
		if self._deps.passId(item) ~= passId or shopper.ownership[item.id] == "Owned" then
			continue
		end
		local buying = shopper.confirming[item.id] ~= nil
		if purchased then
			local before = known(shopper)[item.id]
			shopper.confirming[item.id] = ShopRules.ConfirmChecks
			if before ~= "Unknown" then
				publish(self, player, shopper)
			end
		end
		local again = now - (shopper.prompted[item.id] or -math.huge) >= ShopRules.CancelSeconds
		if not buying and (purchased or again) then
			shopper.prompted[item.id] = now
			task.spawn(check, self, player, shopper, item, passId)
		end
		return
	end
end

-- One EquipShopItem request. nil when it was done, else why not. Never yields. `now`: seconds (os.clock).
function ShopService.equip(self: ShopService, player: Player, payload: unknown, now: number): ShopRules.Refusal?
	local shopper = self._shoppers[player]
	if not shopper then
		return "NotLoaded"
	end
	if now ~= now or not ShotRules.allowRequest(shopper.requests, now, ShopRules.RequestsPerSecond) then
		return "RateLimited"
	end
	local item, equip = ShopRules.parse(payload)
	local refusal: ShopRules.Refusal? = "BadPayload"
	if item and equip ~= nil then
		refusal = ShopRules.refusal(item, equip, known(shopper))
		if refusal == nil then
			local saved = self._deps.saved(player)
			if saved == nil then
				refusal = "NotLoaded"
			elseif equip or saved[item.slot] == item.id then
				local done = self._deps.save(player, item.slot, if equip then item.id else nil)
				refusal = if done then nil else "NotLoaded"
			end
		end
	end
	publish(self, player, shopper)
	return refusal
end

-- How many players have state kept, for specs to catch leaks.
function ShopService.trackedCount(self: ShopService): number
	local n = 0
	for _ in self._shoppers do
		n += 1
	end
	return n
end

-- The running service --------------------------------------------------------------------------------------------

local started = false

-- Watches every player's shop, answers EquipShopItem and confirms purchases. Call once from the server entry point,
-- after DataRuntime.start.
function ShopService.start()
	if started then
		return
	end
	started = true
	local service = ShopService.new({
		passId = function(item: ShopItems.Item): number?
			return ShopItems.passId(item, game.GameId)
		end,
		ask = function(player: Player, passId: number): any
			return (MarketplaceService :: any):GetPassOwnershipAsync(player, passId)
		end,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		saved = DataRuntime.equippedShopItems,
		save = DataRuntime.setEquippedShopItem,
		whenLoaded = DataRuntime.whenLoaded,
		send = function(player: Player, state: Types.ShopStatePayload)
			Remotes.ShopState:FireClient(player, state)
		end,
	})
	Players.PlayerAdded:Connect(function(player: Player)
		service:playerAdded(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		service:playerRemoving(player)
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, purchased: boolean)
			service:purchaseEnded(player, passId, purchased == true, os.clock())
		end
	)
	-- lihfolk-ignore: remote-unvalidated-args (equip runs the rate limit, ShopRules.parse and the ownership check)
	Remotes.EquipShopItem.OnServerEvent:Connect(function(player: Player, payload: unknown)
		service:equip(player, payload, os.clock())
	end)
	for _, player in Players:GetPlayers() do
		service:playerAdded(player)
	end
end

return ShopService
