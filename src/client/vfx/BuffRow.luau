--!strict
-- Where the card buff icons sit (#15): in one row by the HUD's health bar (`Vitals` in the `Hud` ScreenGui), the way
-- shooters keep buffs beside health so both read at one glance. Above the bar when it sits low on the screen (PC),
-- under it when it sits high (phones put it under the owned cards). No HUD (tests, previews): bottom-left.
-- With hands on (#109) the played cards are under the bar on touch, so there the icons go under the cards: on a phone
-- under the hand too, right of the thumbstick, and the shield under the streak where both don't fit before the weapons.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CardBarModel = require(script.Parent.Parent.ui.CardBar.CardBarModel)
local HudModel = require(script.Parent.Parent.ui.HudModel)

local BuffRow = {}

local STICK_RIGHT = 111 -- px: Roblox's thumbstick ring at rest ends at 103 (KnockoutLayout)
local SLOTS_LEFT = 0.4 -- share of the screen: the weapon slots start there on touch (WeaponBarModel.TOUCH_LEFT, #304)

BuffRow.GAP = 6 -- between the bar and the row
BuffRow.SPACING = 10 -- between two icons
BuffRow.MARGIN = 12
BuffRow.ORDER = table.freeze({ "StreakChip", "ShieldChip" }) -- left to right

export type Spot = { position: Vector2, anchor: Vector2, right: number? } -- `right`: no chip of the row may pass it

-- Where the row's corner goes, in the chip ScreenGui's space: `screen` is that gui's size, `barPosition` and
-- `barSize` the health bar in the same space (nil without a HUD), `hands` whether hands are on.
function BuffRow.spot(screen: Vector2, barPosition: Vector2?, barSize: Vector2?, hands: boolean?): Spot
	if not (barPosition and barSize) then
		return { position = Vector2.new(BuffRow.MARGIN, screen.Y - BuffRow.MARGIN), anchor = Vector2.new(0, 1) }
	elseif barPosition.Y + barSize.Y / 2 > screen.Y / 2 then
		return { position = Vector2.new(barPosition.X, barPosition.Y - BuffRow.GAP), anchor = Vector2.new(0, 1) }
	elseif hands and screen.Y < HudModel.PHONE_HEIGHT then
		local _, _, hand = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, 1, screen) -- a full one hangs lowest
		local under = hand.position.Y + hand.size.Y + BuffRow.GAP
		return { position = Vector2.new(STICK_RIGHT, under), anchor = Vector2.zero, right = screen.X * SLOTS_LEFT }
	elseif hands then
		local under = HudModel.playedBottom(screen) + BuffRow.GAP
		return { position = Vector2.new(barPosition.X, under), anchor = Vector2.zero }
	end
	return { position = Vector2.new(barPosition.X, barPosition.Y + barSize.Y + BuffRow.GAP), anchor = Vector2.zero }
end

-- Where a chip of `size` goes after the ones in `before` (their sizes, in order): next to them, or under them if it
-- would pass the row's `right` there.
function BuffRow.nextTo(spot: Spot, before: { Vector2 }, size: Vector2): Vector2
	local x, down = 0, 0
	for _, other in before do
		x += other.X + BuffRow.SPACING
		down = math.max(down, other.Y + BuffRow.GAP)
	end
	if spot.right and spot.position.X + x + size.X > spot.right then
		return spot.position + Vector2.new(0, down)
	end
	return spot.position + Vector2.new(x, 0)
end

-- A chip's size on screen: its holder's size times its own UIScale (not AbsoluteSize, which may not be laid out
-- yet when this runs).
local function sizeOf(holder: GuiObject): Vector2
	local scale = holder:FindFirstChildOfClass("UIScale")
	return Vector2.new(holder.Size.X.Offset, holder.Size.Y.Offset) * (if scale then scale.Scale else 1)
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
	local otherConnections: { RBXScriptConnection } = {}
	local watched: GuiObject? = nil

	local function place()
		local vitals = vitalsOf(parent)
		local origin = gui.AbsolutePosition
		local spot = BuffRow.spot(
			gui.AbsoluteSize,
			if vitals then vitals.AbsolutePosition - origin else nil,
			if vitals then vitals.AbsoluteSize else nil,
			Config.Hands.Enabled
		)
		local before = {}
		for _, name in BuffRow.ORDER do
			if name == key then
				break
			end
			local other = parent:FindFirstChild(name)
			local otherHolder = other and other:FindFirstChild("Holder")
			if otherHolder and otherHolder:IsA("GuiObject") then
				table.insert(before, sizeOf(otherHolder))
			end
		end
		local at = BuffRow.nextTo(spot, before, sizeOf(holder))
		holder.AnchorPoint = spot.anchor
		holder.Position = UDim2.fromOffset(at.X, at.Y)
	end

	local function clear(list: { RBXScriptConnection })
		for _, c in list do
			c:Disconnect()
		end
		table.clear(list)
	end

	local watch: () -> ()
	function watch()
		local hud = parent:FindFirstChild("Hud")
		local vitals = vitalsOf(parent)
		if vitals ~= watched or (hud and not vitals) then
			clear(barConnections)
			watched = vitals
			if vitals then
				table.insert(barConnections, vitals:GetPropertyChangedSignal("AbsolutePosition"):Connect(place))
				table.insert(barConnections, vitals:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
			elseif hud then
				-- The HUD's gui can be parented before its bar is built: wait for the bar inside it.
				table.insert(
					barConnections,
					hud.DescendantAdded:Connect(function(added)
						if added.Name == "Vitals" then
							watch()
						end
					end)
				)
			end
		end
		-- The chips before this one: their size or scale moves this one along.
		clear(otherConnections)
		for _, name in BuffRow.ORDER do
			if name == key then
				break
			end
			local other = parent:FindFirstChild(name)
			local otherHolder = other and other:FindFirstChild("Holder")
			if otherHolder and otherHolder:IsA("GuiObject") then
				table.insert(otherConnections, otherHolder:GetPropertyChangedSignal("Size"):Connect(place))
				local scale = otherHolder:FindFirstChildOfClass("UIScale")
				if scale then
					table.insert(otherConnections, scale:GetPropertyChangedSignal("Scale"):Connect(place))
				end
			end
		end
		place()
	end

	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
	local ownScale = holder:FindFirstChildOfClass("UIScale")
	if ownScale then
		table.insert(connections, ownScale:GetPropertyChangedSignal("Scale"):Connect(place))
	end
	table.insert(connections, parent.ChildAdded:Connect(watch)) -- the HUD or the other chip arriving
	table.insert(connections, parent.ChildRemoved:Connect(watch))
	gui.Destroying:Once(function()
		clear(connections)
		clear(barConnections)
		clear(otherConnections)
	end)
	watch()
end

return table.freeze(BuffRow)
