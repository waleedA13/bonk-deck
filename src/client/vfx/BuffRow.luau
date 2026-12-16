--!strict
-- Where the card buff icons sit (#15): in one row by the HUD's health bar (`Vitals` in the `Hud` ScreenGui), the way
-- shooters keep buffs beside health so both read at one glance. Above the bar when it sits low on the screen (PC),
-- under it when it sits high (phones put it under the owned cards). No HUD (tests, previews): bottom-left.
local BuffRow = {}

BuffRow.GAP = 6 -- between the bar and the row
BuffRow.SPACING = 10 -- between two icons
BuffRow.MARGIN = 12
BuffRow.ORDER = table.freeze({ "StreakChip", "ShieldChip" }) -- left to right

export type Spot = { position: Vector2, anchor: Vector2 }

-- Where the row's corner goes, in the chip ScreenGui's space: `screen` is that gui's size, `barPosition` and
-- `barSize` the health bar in the same space (nil without a HUD).
function BuffRow.spot(screen: Vector2, barPosition: Vector2?, barSize: Vector2?): Spot
	if not (barPosition and barSize) then
		return { position = Vector2.new(BuffRow.MARGIN, screen.Y - BuffRow.MARGIN), anchor = Vector2.new(0, 1) }
	elseif barPosition.Y + barSize.Y / 2 > screen.Y / 2 then
		return { position = Vector2.new(barPosition.X, barPosition.Y - BuffRow.GAP), anchor = Vector2.new(0, 1) }
	end
	return { position = Vector2.new(barPosition.X, barPosition.Y + barSize.Y + BuffRow.GAP), anchor = Vector2.zero }
end

local function vitalsOf(parent: Instance): GuiObject?
	local hud = parent:FindFirstChild("Hud")
	local vitals = hud and hud:FindFirstChild("Vitals", true)
	return if vitals and vitals:IsA("GuiObject") then vitals else nil
end

-- Keeps `holder` (inside `gui`, one of BuffRow.ORDER as `key`) in its place in the row: it moves with the bar, the
-- screen size and the chips before it. Everything is let go when `gui` is destroyed.
function BuffRow.attach(gui: ScreenGui, holder: GuiObject, parent: Instance, key: string)
	local connections: { RBXScriptConnection } = {}
	local barConnections: { RBXScriptConnection } = {}
	local watched: GuiObject? = nil

	local function place()
		local vitals = vitalsOf(parent)
		local origin = gui.AbsolutePosition
		local spot = BuffRow.spot(
			gui.AbsoluteSize,
			if vitals then vitals.AbsolutePosition - origin else nil,
			if vitals then vitals.AbsoluteSize else nil
		)
		local x = spot.position.X
		for _, name in BuffRow.ORDER do
			if name == key then
				break
			end
			local other = parent:FindFirstChild(name)
			local otherHolder = other and other:FindFirstChild("Holder")
			if otherHolder and otherHolder:IsA("GuiObject") then
				x += otherHolder.AbsoluteSize.X + BuffRow.SPACING
			end
		end
		holder.AnchorPoint = spot.anchor
		holder.Position = UDim2.fromOffset(x, spot.position.Y)
	end

	local function watch()
		local vitals = vitalsOf(parent)
		if vitals ~= watched then
			for _, c in barConnections do
				c:Disconnect()
			end
			table.clear(barConnections)
			watched = vitals
			if vitals then
				table.insert(barConnections, vitals:GetPropertyChangedSignal("AbsolutePosition"):Connect(place))
				table.insert(barConnections, vitals:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
			end
		end
		place()
	end

	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
	table.insert(connections, parent.ChildAdded:Connect(watch)) -- the HUD or the other chip arriving
	table.insert(connections, parent.ChildRemoved:Connect(watch))
	gui.Destroying:Once(function()
		for _, c in connections do
			c:Disconnect()
		end
		for _, c in barConnections do
			c:Disconnect()
		end
	end)
	watch()
end

return table.freeze(BuffRow)
