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
-- `skins`: ReplicatedStorage.Skins. `players`: what the players in the match wear.
function BotSkins.body(id: number, skins: Instance?, players: { string }, rng: Random): Model?
	local wearers: { [string]: number } = {}
	for _, name in players do
		wearers[name] = (wearers[name] or 0) + 1
	end
	for other, name in worn do
		if other ~= id then
			wearers[name] = (wearers[name] or 0) + 1
		end
	end
	local least: { Model } = {} -- the skins the fewest others wear
	local fewest = math.huge
	for _, item in if skins then skins:GetChildren() else {} do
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
	local skin = if #least > 0 then least[rng:NextInteger(1, #least)] else nil
	for _, model in least do
		if model.Name == worn[id] then
			skin = model
		end
	end
	worn[id] = if skin then skin.Name else nil
	return if skin then skin:Clone() else nil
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
