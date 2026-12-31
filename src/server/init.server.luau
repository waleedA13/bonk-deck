--!strict
-- Server entry point. Services (combat, rounds, draft, data) go in this folder and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataRuntime = require(script.Data.DataRuntime)

print(`[Server] {Config.GameName} starting`)

-- Creates ReplicatedStorage.Remotes now. Clients wait for it, so without this the client would hang until some
-- server code first happened to require it.
require(ReplicatedStorage.Shared.Remotes)

-- First person only (#60): every player's camera, before anyone spawns.
require(script.CameraLock).start()

-- Player data (ProfileStore sessions, match rewards) and analytics (#21).
DataRuntime.start()
-- #182: skin picks (EquipSkin, the OwnedSkins and EquippedSkin attributes); RoundService spawns players through it.
require(script.Skins.SkinService).start()
-- #450: the shop. Who owns which item, what is equipped (EquipShopItem) and showing it to everybody.
require(script.Shop.ShopService).start()

-- Combat (#4): Fire handler, and what each shot hits, on the server.
require(script.Combat.CombatService).start()

-- Practice Range (#24): the range place runs only the above (first person, data, skins, shop, combat) and its own server,
-- never the round loop, draft, bots, maps or hazards below, so nothing there has rounds or pays out.
local RangeService = require(script.Range.RangeService)
RangeService.tellClients() -- which place this is: clients read it once, so set it before anything here can wait
if RangeService.isRange() then
	RangeService.start()
	return
end

-- The draft between rounds (#16): listens to the round loop, so it starts first and sees the first Intermission.
-- It also loads the card catalog, so a broken card file fails at server start.
require(script.Draft.DraftService).start()
-- #105: the PlayCard remote, and the hands dealt each round in place of the draft's offers. Both do nothing while
-- Config.Hands.Enabled is false.
require(script.Hands.HandService).start()
require(script.Hands.HandRounds).start()
-- #22: bots fill empty slots and take over leavers; listens to the round loop, so it starts before it.
require(script.Bots.BotService).start()

-- Rounds and matches (#13): the phase loop, the storm, the kill floor, spawns and respawns, the Leader.
local RoundService = require(script.Rounds.RoundService)
RoundService.start()
-- #135: players join the match on PLAY and leave it from the main menu (the SetReady remote).
require(script.Rounds.MatchEntryService).start()
-- #135: a player with no character streams the map round the menu backdrop (after the first map has loaded).
require(script.Rounds.MenuFocus).start()

-- #24: the main menu's Practice Range card (OpenPracticeRange) teleports a player in the menu to the range place.
require(script.Range.RangeEntryService).start()

-- #84: food launchers (plates, the jelly's ring and its damage), during rounds only; reads the round loop's phases.
require(script.Interactives.FoodLauncherService).start()

-- #101: Grandma's Backyard's trampolines, sprinkler and gnome turret, during rounds only, on a map that has them.
require(script.Interactives.BackyardService).start()

-- #244: the Microwave Kitchen's spinning plate, toaster and fridge, on a map that has them.
require(script.Interactives.KitchenService).start()

-- Banana Drop (#66): every round phase change clears the peels on the floor.
local BananaPeels = require(script.Movement.BananaPeels)
RoundService.onPhase(function()
	BananaPeels.clear()
end)
