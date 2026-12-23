--!strict
-- The map vote screen (#129): every image it can show is in the list that is loaded before the vote opens, and the
-- title says how the vote ended.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local MapVote = StarterPlayer.StarterPlayerScripts.Client.ui.MapVote
local MapVoteArt = require(MapVote.MapVoteArt)
local MapVoteModel = require(MapVote.MapVoteModel)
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

describe("MapVoteScreen.reveal", function()
	it("calls a tie a tie, and any other result the next map", function()
		-- A stand-in with no cards: the real ones draw the local player's face, and CI has no local player.
		local title, sign = Instance.new("TextLabel"), Instance.new("Frame")
		local screen: any = { cards = {}, title = title, clock = sign, versus = sign, reducedMotion = true }
		local choices = { { id = "CafeteriaClash" }, { id = "GrandmasBackyard" } }
		local function titleAfter(first: number, second: number): string
			local vote = assert(MapVoteModel.new({ choices = choices, endsAt = 10 }, 0))
			MapVoteModel.finish(vote, { id = "CafeteriaClash", counts = { first, second } })
			MapVoteScreen.reveal(screen, vote)
			return title.Text
		end
		expect(titleAfter(2, 2)).toBe("TIE!")
		expect(titleAfter(2, 1)).toBe("NEXT MAP")
		expect(titleAfter(0, 0)).toBe("NEXT MAP") -- nobody voted, so nothing was tied
		title:Destroy()
		sign:Destroy()
	end)
end)
