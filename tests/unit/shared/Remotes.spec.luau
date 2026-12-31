--!strict
-- The shared remotes module (#2): every combat, round and draft event exists once, as a RemoteEvent.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- The issue's event list, plus PickCard (client to server draft pick), ShotFired (#4: other clients draw shots),
-- PickWeapon, Dodge and Dodged (#12), CurseState (#16: the Leader's curses, for #23's effects), and SaveDeck,
-- DeckSaveResult and DeckState (#104: saving a deck and the deck builder's data), and OpenPack, PackResult and
-- PackState (#107: opening an earned pack, and the unopened count), and MapVote, MapVoteOpen, MapVoteTally and
-- MapVoteResult (#128: the vote for the next map), and SetReady (#135: PLAY and the menu move a player in and out of
-- the match), and LauncherFired (#84: a food launcher's plate was stepped on, for the telegraph), and EquipSkin (#182:
-- the skin picker's pick), TrampolineBounced, SprinklerBurst, GnomeFired and Pushed (#101: the Backyard pieces'
-- telegraphs, and the push one player's own client does), ToasterFired and FridgeBlast (#244: the Kitchen pieces'
-- telegraphs), and MatchSummary (#25: the match's counts and rewards, for
-- the awards screen), and PlayCard, HandState and CardPlayed (#105: playing a card from the hand), and
-- OpenPracticeRange, LeavePracticeRange and RangeTeleportFailed (#24: the teleports to the Practice Range and back), and
-- AimedCurse (#106: the Curse running on a player), Reload (#351: a reload the player starts), and InputDevice (#309:
-- touch, gamepad or mouse, for the log), and ShopState and EquipShopItem (#450: which shop items a player owns and has
-- equipped, and equipping one).
local EXPECTED = {
	"Fire",
	"ShotFired",
	"HitLanded",
	"Knockout",
	"RoundState",
	"StormUpdate",
	"LeaderChanged",
	"SetReady",
	"MapChosen",
	"MapVote",
	"MapVoteOpen",
	"MapVoteTally",
	"MapVoteResult",
	"DraftOffers",
	"CardPicked",
	"PickCard",
	"PickWeapon",
	"Dodge",
	"Dodged",
	"CurseState",
	"SaveDeck",
	"DeckSaveResult",
	"DeckState",
	"OpenPack",
	"PackResult",
	"PackState",
	"LauncherFired",
	"EquipSkin",
	"TrampolineBounced",
	"SprinklerBurst",
	"GnomeFired",
	"Pushed",
	"ToasterFired",
	"FridgeBlast",
	"MatchSummary",
	"PlayCard",
	"HandState",
	"CardPlayed",
	"OpenPracticeRange",
	"LeavePracticeRange",
	"RangeTeleportFailed",
	"AimedCurse",
	"Reload",
	"InputDevice",
	"ShopState",
	"EquipShopItem",
}

-- The folder Remotes creates. Fails the test with a clear message if it is missing.
local function remotesFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	assert(folder and folder:IsA("Folder"), "ReplicatedStorage.Remotes is missing")
	return folder
end

local function sorted(list: { string }): { string }
	local copy = table.clone(list)
	table.sort(copy)
	return copy
end

describe("Remotes", function()
	it("creates every expected remote once, as a RemoteEvent in ReplicatedStorage.Remotes", function()
		local folder = remotesFolder()

		for _, name in EXPECTED do
			local remote = (Remotes :: any)[name]
			expect(`{name}: {if remote then remote.ClassName else "missing"}`).toBe(`{name}: RemoteEvent`)
			expect(remote.Parent).toBe(folder)

			local count = 0
			for _, child in folder:GetChildren() do
				if child.Name == name then
					count += 1
				end
			end
			expect(`{name} x{count}`).toBe(`{name} x1`)
		end
	end)

	it("has no remotes beyond the expected list, in the module or in the folder", function()
		local moduleNames = {}
		for name in Remotes :: any do
			table.insert(moduleNames, name)
		end
		expect(sorted(moduleNames)).toEqual(sorted(EXPECTED))

		local folderNames = {}
		for _, child in remotesFolder():GetChildren() do
			table.insert(folderNames, child.Name)
		end
		expect(sorted(folderNames)).toEqual(sorted(EXPECTED))
	end)

	it("is frozen, so no code can swap a remote out", function()
		expect(table.isfrozen(Remotes :: any)).toBe(true)
	end)

	it("errors clearly when something that isn't a RemoteEvent has a remote's name", function()
		local folder = remotesFolder()
		local real = folder:FindFirstChild("Fire")
		assert(real, "Remotes.Fire is missing")
		real.Name = "FireSaved"
		local impostor = Instance.new("Folder")
		impostor.Name = "Fire"
		impostor.Parent = folder
		-- A clone is a fresh module, so it looks the remotes up again.
		local fresh = (ReplicatedStorage.Shared :: any).Remotes:Clone()

		local ok, err = pcall(require, fresh)

		impostor:Destroy()
		real.Name = "Fire"
		expect(ok).toBe(false)
		expect(tostring(err)).toMatch("Fire is a Folder, not a RemoteEvent")
	end)

	it("errors clearly when something that isn't a Folder is called ReplicatedStorage.Remotes", function()
		local real = remotesFolder()
		real.Name = "RemotesSaved"
		local impostor = Instance.new("Configuration")
		impostor.Name = "Remotes"
		impostor.Parent = ReplicatedStorage
		local fresh = (ReplicatedStorage.Shared :: any).Remotes:Clone()

		local ok, err = pcall(require, fresh)

		impostor:Destroy()
		real.Name = "Remotes"
		expect(ok).toBe(false)
		expect(tostring(err)).toMatch("ReplicatedStorage.Remotes is a Configuration, not a Folder")
	end)
end)

return nil
