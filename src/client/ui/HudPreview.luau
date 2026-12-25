--!strict
-- Studio-only preview for the by-eye check of #7 (PR checklist). It feeds made-up events into the same handlers the
-- server's remotes call, so the HUD, card pop, storm wall, warning and placeholder effects can be seen before #4,
-- #13 and #16 exist. Nothing reaches the server.
-- Off unless both hold: running in Studio, and the Workspace attribute `HudPreview` is true (set it in the
-- Properties panel before pressing Play). A live server never runs it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local HudController = require(script.Parent.HudController)
local FxController = require(script.Parent.Parent.vfx.FxController)

local HudPreview = {}

HudPreview.ATTRIBUTE = "HudPreview"

function HudPreview.enabled(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(HudPreview.ATTRIBUTE) == true
end

local function rootPosition(): Vector3
	local character = Players.LocalPlayer.Character or Players.LocalPlayer.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart", 10)
	return if root and root:IsA("BasePart") then root.Position else Vector3.zero
end

-- One loop through everything #7 draws, about 30 s, then it repeats.
local function run()
	local me = Players.LocalPlayer.UserId
	local round = 1
	while HudPreview.enabled() do
		if round == 1 then
			-- A new match, as #13 will send it: the fan empties, so the loop never piles up cards.
			HudController.onRoundState({ phase = "Intermission", round = 1, endsAt = Workspace:GetServerTimeNow() + 2 })
			task.wait(2)
		end
		local start = Workspace:GetServerTimeNow()
		HudController.onRoundState({ phase = "Round", round = round, endsAt = start + Config.Round.RoundSeconds })
		HudController.setAmmo(12, 12)
		HudController.setWins((round - 1) % (Config.Match.WinsNeeded + 1))

		-- Fire and hit placeholders around the player: own shots, own hits and someone else's hit.
		local origin = rootPosition()
		for i = 1, 6 do
			local forward = Vector3.new(math.cos(i), 0, math.sin(i))
			FxController.shotFired({
				shotId = i,
				origin = origin + Vector3.new(0, 2, 0),
				direction = forward,
				firedAt = 0,
			})
			HudController.setAmmo(12 - i, 12)
			FxController.onHitLanded({
				shotId = i,
				attacker = if i % 2 == 0 then me else 1,
				victim = if i % 2 == 0 then 1 else me, -- yours show the red edge
				weaponId = "Preview",
				position = origin + forward * 12 + Vector3.new(0, 2, 0),
			})
			task.wait(0.4)
		end

		-- Storm: a circle around the player that shrinks in steps until they are outside it (wall + warning).
		local centre = origin + Vector3.new(30, -3, 0)
		for _, radius in { 80, 60, 40, 25, 15 } do
			HudController.onStormUpdate({ centre = centre, radius = radius })
			task.wait(2)
		end

		-- Draft: two picks join the fan and pop; a Brainrot one shows the rainbow.
		HudController.onRoundState({ phase = "Draft", round = round, endsAt = Workspace:GetServerTimeNow() + 6 })
		-- Real cards from the config (#5), so the pop shows a real effect line; the 3rd Zoomies shows half value.
		HudController.onCardPicked({ playerId = me, cardId = if round % 2 == 1 then "Zoomies" else "ExtraCrispy" })
		task.wait(2)
		HudController.popCard({ name = "Brainrot Preview", tier = "Mythic" })
		task.wait(3)
		round = round % Config.Match.MaxRounds + 1
	end
end

function HudPreview.start()
	if HudPreview.enabled() then
		task.spawn(run)
	end
end

return HudPreview
