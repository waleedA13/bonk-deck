--!strict
-- Studio-only preview for #17's by-eye check. It feeds made-up events, shaped like the remotes stubs, into the same
-- handlers the remotes call, so the draft screen, card icons, Leader crown and kill feed can be seen before #16
-- exists. Picks go nowhere. Five dummy players stand in front of the camera so the icons have heads to sit on.
-- Off unless both hold: running in Studio, and the Workspace attribute `DraftPreview` is true.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)
local DraftController = require(script.Parent.DraftController)
local DraftModel = require(script.Parent.DraftModel)
local CardBarController = require(script.Parent.Parent.CardBar.CardBarController)
local CardIcons = require(script.Parent.Parent.CardIcons.CardIcons)
local KillFeed = require(script.Parent.Parent.KillFeed.KillFeed)

local DraftPreview = {}

DraftPreview.ATTRIBUTE = "DraftPreview"

local DUMMIES = table.freeze({ 101, 102, 103, 104, 105 })
local NAMES = table.freeze({
	[101] = "NoodleKing",
	[102] = "Pickle_Rick99",
	[103] = "xXSporkXx",
	[104] = "MayoMaster",
	[105] = "Bun",
})
local COLORS = table.freeze({ "#FF7EB6", "#5BC0F8", "#8BE33B", "#A24CFF", "#FFB020" })

function DraftPreview.enabled(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(DraftPreview.ATTRIBUTE) == true
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

-- A blocky stand-in: a body and a head, anchored, around `origin`.
local function dummy(folder: Folder, id: number, position: Vector3, color: string): Model
	local model = Instance.new("Model")
	model.Name = `Dummy{id}`
	local body = Instance.new("Part")
	body.Name = "Torso"
	body.Size = Vector3.new(2, 3, 1.2)
	body.Color = Color3.fromHex(color)
	body.Anchored = true
	body.CanCollide = false
	body.CFrame = CFrame.new(position + Vector3.new(0, 1.5, 0))
	body.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.6, 1.6, 1.6)
	head.Color = Color3.fromHex("#FFE0BD")
	head.Anchored = true
	head.CanCollide = false
	head.CFrame = CFrame.new(position + Vector3.new(0, 3.8, 0))
	head.Parent = model
	model.PrimaryPart = body
	local humanoid = Instance.new("Humanoid") -- has the name, for the Leader's gold one
	humanoid.DisplayName = NAMES[id] or model.Name
	humanoid.RequiresNeck = false
	humanoid.Parent = model
	model.Parent = folder
	return model
end

local function spawnDummies(): { [number]: Model }
	local character = Players.LocalPlayer.Character or Players.LocalPlayer.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local origin = if root then root.Position else Vector3.new(0, 3, 0)
	-- Face the most open of 8 directions, so the dummies aren't hidden behind a wall or a fridge.
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local best, bestRoom = Vector3.new(0, 0, -1), -1
	for i = 0, 7 do
		local angle = i * math.pi / 4
		local direction = Vector3.new(math.sin(angle), 0, -math.cos(angle))
		local hit = Workspace:Raycast(origin, direction * 40, params)
		local room = if hit then hit.Distance else 40
		if room > bestRoom then
			best, bestRoom = direction, room
		end
	end
	local base = CFrame.lookAt(origin, origin + best)
	local depth = math.clamp(bestRoom * 0.6, 8, 22)
	if root then
		root.CFrame = base
	end
	-- A fixed, slightly raised camera so the heads sit mid-screen, clear of the HUD's round timer.
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame =
			CFrame.lookAt(origin - best * 4 + Vector3.new(0, 5, 0), origin + best * depth + Vector3.new(0, -1, 0))
	end
	local folder = Instance.new("Folder")
	folder.Name = "DraftPreviewDummies"
	folder.Parent = Workspace
	local models = {}
	for i, id in DUMMIES do
		-- A loose arc in front of the camera; the Leader (101) stands in the middle.
		local x = ({ 0, -6, 6, -12, 12 })[i]
		local spot = base:PointToWorldSpace(Vector3.new(x * depth / 20, 0, -depth))
		models[id] = dummy(folder, id, Vector3.new(spot.X, origin.Y - 3, spot.Z), COLORS[i])
	end
	return models
end

local CHARACTER_CARD = "ThiccSkin" -- stands in for the character card #105 deals each round
local hasCharacter = true
local held: { [string]: number } = {} -- the preview's stand-in for the hand #105 deals

local function pick(id: number, cardId: string)
	local payload = { playerId = id, cardId = cardId }
	CardIcons.onCardPicked(payload)
	DraftController.onCardPicked(payload)
	if id == Players.LocalPlayer.UserId then
		held[cardId] = (held[cardId] or 0) + 1
		CardBarController.setHand(DraftModel.handIds(held), if hasCharacter then CHARACTER_CARD else nil)
	end
end

local function run()
	local me = Players.LocalPlayer.UserId
	local models = spawnDummies()
	CardIcons.setResolver(function(id: number): Model?
		if models[id] then
			return models[id]
		end
		local player = Players:GetPlayerByUserId(id)
		return if player then player.Character else nil
	end)
	KillFeed.setNamer(function(id: number): string
		if id == me then
			return Players.LocalPlayer.DisplayName
		end
		return NAMES[id] or "Player"
	end)
	DraftController.setSender(function(cardId: string)
		print(`[DraftPreview] PickCard {cardId} (not sent)`)
		pick(me, cardId) -- stands in for the server's CardPicked, so the pick joins the hand
	end)

	CardBarController.start()
	CardBarController.setSender(function(cardId: string, target: number?)
		print(`[DraftPreview] PlayCard {cardId} {target or ""} (not sent)`)
		-- shortcut: the first play of this id counts as the character card, enough for a preview
		if cardId == CHARACTER_CARD and hasCharacter then
			hasCharacter = false
			return
		end
		local copies = held[cardId] or 0
		held[cardId] = if copies > 1 then copies - 1 else nil :: any
	end)

	-- Builds over the dummies' heads, a Leader, and a few knockouts in the feed.
	local builds = {
		[101] = { "Zoomies", "Zoomies", "ThiccSkin", "BiggerMag", "FastHands", "MoonShoes", "VampireFangs" },
		[102] = { "ThiccSkin", "Zoomies" },
		[103] = { "BiggerMag", "BiggerMag", "RocketNoodles" },
		[104] = { "MoonShoes" },
		[105] = {},
	}
	for id, list in builds do
		for _, cardId in list do
			pick(id, cardId)
		end
	end
	CardIcons.onLeaderChanged({ leader = 101 })
	CardIcons.setWins(101, 2)
	-- Knockouts keep coming (one every 1.5 s) so the feed always has its four lines to look at.
	local knockouts: { Types.KnockoutPayload } = {
		{ victim = 104, attacker = 103, weaponId = "NoodleSniper" },
		{ victim = 105, attacker = nil, weaponId = nil },
		{ victim = 102, attacker = me, weaponId = "ChickenBlaster" },
		{ victim = me, attacker = 101, weaponId = "ChickenBlaster" },
	}
	task.spawn(function()
		local i = 0
		while DraftPreview.enabled() do
			i += 1
			KillFeed.onKnockout(knockouts[(i - 1) % #knockouts + 1])
			task.wait(1.5)
		end
	end)

	-- Draft 1: three offers, one pick. Draft 2: four offers (first knocked out), two picks (last place).
	local round = 1
	while DraftPreview.enabled() do
		DraftController.onRoundState({ phase = "Draft", round = round, endsAt = now() + Config.Draft.Seconds })
		if round == 1 then
			-- A starting hand to fan (the 5-card start the owner asked for is #16's, not built yet).
			for _, cardId in { "ExtraCrispy", "MoonShoes", "SpamClicker", "ThiccSkin", "BananaDrop" } do
				pick(me, cardId)
			end
		end
		DraftController.onDraftOffers({
			offers = { "ButterFingers", "ExtraCrispy", "TripleJump" }, -- a curse, to show the CURSE tag
			picks = 1,
			endsAt = now() + Config.Draft.Seconds,
		})
		task.wait(Config.Draft.Seconds + 2)
		round += 1
		DraftController.onRoundState({ phase = "Draft", round = round, endsAt = now() + Config.Draft.Seconds })
		DraftController.onDraftOffers({
			offers = { "FastHands", "MoonShoes", "VampireFangs", "BananaDrop" },
			picks = 2,
			endsAt = now() + Config.Draft.Seconds,
		})
		task.wait(Config.Draft.Seconds + 2)
		round += 1
	end
end

function DraftPreview.start()
	if not DraftPreview.enabled() then
		return
	end
	task.spawn(run)
end

return DraftPreview
