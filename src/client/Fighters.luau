--!strict
-- Everyone in a match by combatant id: a player's UserId, or a bot's negative id (#22). Bots have no Player: the
-- server keeps their bodies in Workspace.Bots with the attributes BotId, DisplayName and InRound. A screen that
-- shows or names whoever is in the match asks here, so it can't leave the bots out.
-- Spec: tests/unit/client/Fighters.spec.luau

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MenuIcons = require(script.Parent.ui.MainMenu.MenuIcons)

local Fighters = {}

local function botId(child: Instance): number?
	local id = child:GetAttribute("BotId")
	return if child:IsA("Model") and type(id) == "number" then id else nil
end

-- Every bot's body, by its id.
function Fighters.bots(): { [number]: Model }
	local found: { [number]: Model } = {}
	local folder = Workspace:FindFirstChild("Bots")
	if folder then
		for _, child in folder:GetChildren() do
			local id = botId(child)
			if id then
				found[id] = child :: Model
			end
		end
	end
	return found
end

-- Calls `seen` with every bot body there is and every one that comes later (the server makes the folder with the
-- first bot, and a new body when one respawns). Adds its connections to `connections`.
function Fighters.watchBots(connections: { RBXScriptConnection }, seen: (id: number, model: Model) -> ())
	local function add(child: Instance)
		local id = botId(child)
		if id then
			seen(id, child :: Model)
		end
	end
	local function addFolder(child: Instance)
		if child.Name == "Bots" then
			table.insert(connections, child.ChildAdded:Connect(add))
			for _, model in child:GetChildren() do
				add(model)
			end
		end
	end
	table.insert(connections, Workspace.ChildAdded:Connect(addFolder))
	local folder = Workspace:FindFirstChild("Bots")
	if folder then
		addFolder(folder)
	end
end

function Fighters.find(id: number): Model?
	local player = Players:GetPlayerByUserId(id)
	return if player then player.Character else Fighters.bots()[id]
end

-- For a ray to a fighter's head, or to the floor under them: it stops at anything solid but the fighters themselves.
function Fighters.sight(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local bots = Workspace:FindFirstChild("Bots")
	if bots then
		params:AddToFilter(bots)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			params:AddToFilter(player.Character)
		end
	end
	return params
end

-- Whose body `part` belongs to, by combatant id.
function Fighters.of(part: Instance): number?
	local model = part:FindFirstAncestorWhichIsA("Model")
	while model do
		local player = Players:GetPlayerFromCharacter(model)
		local id = if player then player.UserId else botId(model)
		if id then
			return id
		end
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return nil
end

function Fighters.name(id: number): string?
	local player = Players:GetPlayerByUserId(id)
	if player then
		return player.DisplayName
	end
	local model = Fighters.bots()[id]
	local name = model and model:GetAttribute("DisplayName")
	return if type(name) == "string" then name else nil
end

-- Their face in `image`: a player's avatar (`size` px, one Roblox makes), or the menu's robot for a bot.
function Fighters.headshot(image: ImageLabel, id: number, size: number)
	local robot = MenuIcons.ROBOT
	local bot = id < 0
	image.Image = if bot then robot.image else `rbxthumb://type=AvatarHeadShot&id={id}&w={size}&h={size}`
	image.ImageRectOffset = if bot then robot.offset else Vector2.zero
	image.ImageRectSize = if bot then robot.size else Vector2.zero
end

return Fighters
