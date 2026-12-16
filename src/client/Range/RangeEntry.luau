--!strict
-- The way into and out of the Practice Range (#24). The main menu's Practice Range card calls `open` (#7's
-- MenuController looks this module up by name); the range's exit pad calls `leave`.
-- shortcut: the teleports are the programmer's (requested on issue #24); until Remotes has these two events both
-- calls do nothing. Rename them to the events the programmer picks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RangeEntry = {}

local function fire(name: string)
	local Remotes = require(ReplicatedStorage.Shared.Remotes) :: any
	local event = Remotes[name]
	if typeof(event) == "Instance" and event:IsA("RemoteEvent") then
		event:FireServer()
	end
end

function RangeEntry.open()
	fire("OpenPracticeRange")
end

function RangeEntry.leave()
	fire("LeavePracticeRange")
end

return RangeEntry
