--!strict
-- The map vote screen (#129): every image it can show is in the list that is loaded before the vote opens.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local MapVote = StarterPlayer.StarterPlayerScripts.Client.ui.MapVote
local MapVoteArt = require(MapVote.MapVoteArt)
local MapVoteScreen = require(MapVote.MapVoteScreen)

describe("MapVoteScreen.pictures", function()
	it("lists the frame, the VS burst, the banner, the vote token and every map", function()
		local found: { [string]: boolean } = {}
		local gui = Instance.new("ScreenGui")
		for _, id in { MapVoteArt.CardFrame, MapVoteArt.VsBurst, MapVoteArt.NextBanner, MapVoteArt.VoteToken } do
			local label = Instance.new("ImageLabel")
			label.Image = id
			label.Parent = gui
		end
		Instance.new("ImageLabel").Parent = gui -- an empty picture has nothing to load
		for _, picture in MapVoteScreen.pictures({ gui = gui } :: any) do
			local id = (picture :: ImageLabel).Image
			expect(id).never.toBe("")
			found[id] = true
		end
		for _, id in { MapVoteArt.CardFrame, MapVoteArt.VsBurst, MapVoteArt.NextBanner, MapVoteArt.VoteToken } do
			expect(found[id]).toBe(true)
		end
		for _, id in MapVoteArt.Maps do
			expect(found[id]).toBe(true)
		end
		gui:Destroy()
	end)
end)
