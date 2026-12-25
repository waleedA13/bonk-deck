--!strict
-- The phone crosshair (#254). Stub: the spec comes first.

local Crosshair = {}

function Crosshair.shows(_input: Enum.PreferredInput, _weaponShown: boolean, _shooting: boolean): boolean
	return false
end

function Crosshair.build(): ScreenGui
	local gui = Instance.new("ScreenGui")
	local mark = Instance.new("Frame")
	mark.Name = "Mark"
	mark.Parent = gui
	return gui
end

return Crosshair
