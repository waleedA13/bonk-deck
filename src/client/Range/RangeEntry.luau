--!strict
-- The way into and out of the Practice Range (#24). The main menu's Practice Range card calls `open` (#7's
-- MenuController looks this module up by name); the range's exit pad calls `leave`. Both ask the server, which
-- checks the request and teleports the player (src/server/Range/): `open` to a range server of their own, `leave`
-- back to the main place's menu.
-- A trip that won't happen comes back as RangeTeleportFailed (the range place isn't made yet, the player pressed
-- PLAY, or the teleport failed; a tap while a trip is already on its way gets no answer: the menu stays closed while
-- it lands). The card closed the menu, so in the main place the menu opens again, unless the player is in a match by
-- then (`InMatch`) or has opened the menu already; in the range the player stays and can step on the exit again. The
-- Workspace attribute `PracticeRange` (set by the server) says which place this is.
-- Requests are sent at most once per SEND_GAP: the server drops faster ones without an answer (its two a second
-- limit), which would leave the card's closed menu shut. A quicker tap is sent once the gap has passed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local RangeEntry = {}

local SEND_GAP = 1.1 -- seconds; over twice the server's limit (two a second), so jitter can't bunch two together
local STALE_MATCH_SECONDS = 2 -- how long a refusal waits for an `InMatch` the server is about to clear

local listening = false
local lastSent = -math.huge
local queued = false

local function reopenMenu()
	if workspace:GetAttribute("PracticeRange") == true then
		return
	end
	local player = Players.LocalPlayer
	if player and player:GetAttribute("InMatch") == true then
		-- pressed PLAY meanwhile: the menu stays closed over the match. A quick PLAY then MENU can leave `InMatch`
		-- true for a moment (the server applies the MENU a little later), so wait for it before deciding.
		local since = os.clock()
		while player:GetAttribute("InMatch") == true and os.clock() - since < STALE_MATCH_SECONDS do
			task.wait(0.1)
		end
		if player:GetAttribute("InMatch") == true then
			return
		end
	end
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	local menuGui = playerGui and playerGui:FindFirstChild("MainMenu")
	if menuGui and menuGui:IsA("ScreenGui") and menuGui.Enabled then
		return -- back in the menu already (its MENU button): opening it again would throw them off the page they are on
	end
	local mainMenu = script.Parent.Parent:FindFirstChild("ui")
	local controller = mainMenu and mainMenu:FindFirstChild("MainMenu")
	local module = controller and controller:FindFirstChild("MenuController")
	if module and module:IsA("ModuleScript") then
		(require :: any)(module).open()
	end
end

local function listen()
	if not listening then
		listening = true
		Remotes.RangeTeleportFailed.OnClientEvent:Connect(reopenMenu)
	end
end

-- Fires `remote` now, or once SEND_GAP has passed since the last request (one queued request at most).
local function send(remote: RemoteEvent)
	listen()
	if queued then
		return
	end
	local wait = lastSent + SEND_GAP - os.clock()
	if wait <= 0 then
		lastSent = os.clock()
		remote:FireServer()
		return
	end
	queued = true
	task.delay(wait, function()
		queued = false
		lastSent = os.clock()
		remote:FireServer()
	end)
end

function RangeEntry.open()
	send(Remotes.OpenPracticeRange)
end

function RangeEntry.leave()
	send(Remotes.LeavePracticeRange)
end

return RangeEntry
