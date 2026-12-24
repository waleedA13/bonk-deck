--!strict
-- The pack screen's art list (#111): nothing ships with a missing picture, mesh or texture.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local PacksArt = require(StarterPlayer.StarterPlayerScripts.Client.ui.Packs.PacksArt)

local it = JestGlobals.it
local expect = JestGlobals.expect

local function missing(list: { [string]: any }, path: string, found: { string }): { string }
	for name, value in list do
		if typeof(value) == "table" then
			missing(value, `{path}{name}.`, found)
		elseif typeof(value) == "string" and string.match(value, "^rbxassetid://[1-9]%d*$") == nil then
			table.insert(found, path .. name)
		end
	end
	return found
end

it("has an uploaded id for every picture, mesh and texture", function()
	expect(missing(PacksArt :: any, "", {})).toEqual({})
end)
