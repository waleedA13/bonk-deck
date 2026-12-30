--!strict
-- Which of our skins each bot wears (#430): another one for every bot, and none that a player in the match wears, as
-- far as the skins go round. A bot keeps its skin from life to life; when a player wears it too, the bot changes at
-- its next body. A bot in a leaver's slot goes on in the leaver's skin. HandRounds reads the skin for the bot's
-- character card. Only a look: the hit zones are the same for every body, and the head zone follows the skin's
-- `HeadOffset`, as for players (#307).
-- Spec: tests/unit/server/Bots/BotSkins.spec.luau

local BotSkins = {}

local worn: { [number]: string } = {} -- by bot id, until the bot is gone

-- A new body for bot `id` in its skin, or nil when the place has no usable skin (BotBody then builds the plain one).
-- `skins`: ReplicatedStorage.Skins. `players`: the players in the match.
function BotSkins.body(id: number, skins: Instance?, players: { Player }, rng: Random): Model?
	local wearers: { [string]: number } = {}
	for _, player in players do
		local name = player:GetAttribute("EquippedSkin") -- SkinService sets it once the save has loaded
		if typeof(name) == "string" then
			wearers[name] = (wearers[name] or 0) + 1
		end
	end
	for other, name in worn do
		if other ~= id then
			wearers[name] = (wearers[name] or 0) + 1
		end
	end
	local least: { Model } = {} -- the skins the fewest others wear
	local fewest = math.huge
	local items: { Instance } = if skins then skins:GetChildren() else {}
	for _, item in items do
		-- SkinService measures every skin it can use at start and leaves the others without
		if item:IsA("Model") and item:GetAttribute("HeadOffset") ~= nil then
			local count = wearers[item.Name] or 0
			if count < fewest then
				fewest = count
				table.clear(least)
			end
			if count == fewest then
				table.insert(least, item)
			end
		end
	end
	if #least == 0 then
		worn[id] = nil
		return nil
	end
	local skin = least[rng:NextInteger(1, #least)]
	for _, model in least do
		if model.Name == worn[id] then
			skin = model
		end
	end
	worn[id] = skin.Name
	return skin:Clone()
end

function BotSkins.choose(id: number, _skins: Instance?, _players: { Player }, _rng: Random): string?
	return worn[id]
end

-- The skin bot `id` wears; nil for the plain body, or before its first one.
function BotSkins.of(id: number): string?
	return worn[id]
end

-- Bot `id` takes a slot whose holder wore `skin`.
function BotSkins.give(id: number, skin: string)
	worn[id] = skin
end

function BotSkins.forget(id: number)
	worn[id] = nil
end

return table.freeze(BotSkins)
