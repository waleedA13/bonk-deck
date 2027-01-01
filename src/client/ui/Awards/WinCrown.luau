--!strict
-- The crown a player bought and wears when they win (#451), in place of the awards screen's free one. Everyone in the
-- match sees it. Each is a sheet of sixteen pictures like a trophy's; the first is its calm pose.
-- Spec: tests/unit/client/ui/Awards/WinCrown.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local AwardsMotion = require(script.Parent.AwardsMotion)

local WinCrown = {}

-- By the item's id in the shop (rbxassetid). While one is empty its owner wears the free crown.
WinCrown.Images = {
	BigCheese = "rbxassetid://123191270892640",
} :: { [string]: string }

local JUMP = AwardsMotion.HIT - 0.14 -- where its loop would have begun for the mouse to peek 0.11 s after the landing

-- The picture of the crown this player has equipped. nil: the free one, also for a bot or somebody who left.
function WinCrown.of(player: Instance?): string?
	local id = ShopItems.equippedBy(player, "WinCrown")
	local image = if id then WinCrown.Images[id] else nil
	return if image ~= "" then image else nil
end

-- Which picture of its sheet shows `t` seconds in: two eyes in the dark while it falls, the mouse jumps out as it
-- lands, and all of it once more with the winner's cheer.
function WinCrown.frame(t: number): number
	if t < AwardsMotion.CHEER then
		return if t < JUMP + AwardsMotion.PLAY / 8 then 1 else AwardsMotion.frame(t, JUMP)
	end
	return AwardsMotion.frame(t, AwardsMotion.CHEER)
end

return WinCrown
