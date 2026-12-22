--!strict
-- Skin picker (#30) wiring. The main menu (#52) calls `mount(body, parts)` to put the picker on its Characters
-- page; nothing shows until then. A tap shows at once and sends the pick; the server's `EquippedSkin` attribute
-- stays the truth, so a pick it rejects snaps back. Server side (EquipSkin, OwnedSkins, EquippedSkin) is
-- hatimthegoat-ui's half of #30; until it exists the picker runs on a local stub (see `send`).
-- In Studio, set the Workspace attribute `SkinPickerPreview = true` to see the picker on its own.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local SkinPicker = require(script.Parent.SkinPicker)
local SkinPickerModel = require(script.Parent.SkinPickerModel)

local SKINS = SkinPickerModel.SKINS
local SNAP_BACK_SECONDS = 2 -- how long a pick waits for the server's EquippedSkin before it snaps back

local SkinPickerController = {}

local player = Players.LocalPlayer

local function skinsFolder(): Instance?
	return ReplicatedStorage:FindFirstChild("Skins")
end

local function find(id: string): Model?
	local folder = skinsFolder()
	local model = folder and folder:FindFirstChild(id)
	return if model and model:IsA("Model") then model else nil
end

local function hasModel(id: string): boolean
	return find(id) ~= nil
end

local function chosen(): number
	local folder = skinsFolder()
	local equipped = player:GetAttribute("EquippedSkin")
	local default = folder and folder:GetAttribute("DefaultSkin")
	return SkinPickerModel.chosen(
		if type(equipped) == "string" then equipped else nil,
		if type(default) == "string" then default else nil,
		hasModel,
		SkinPickerModel.owned(player:GetAttribute("OwnedSkins"))
	)
end

local function send(id: string)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local remote = remotes and remotes:FindFirstChild("EquipSkin")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(id)
	else
		-- shortcut: no EquipSkin remote yet, so the pick only lives on this client for the session; delete once #30's server half ships.
		player:SetAttribute("EquippedSkin", id)
	end
end

-- The main menu's Characters page (#52) picks through the same path as this picker.
SkinPickerController.equip = send

export type Mounted = {
	idle: (on: boolean) -> (), -- run the burst only while the page shows
	-- Shows skin `index`'s head in `holder` (the menu's player badge); false when it has no model to show.
	setBadge: (holder: GuiObject, index: number) -> boolean,
	destroy: () -> (), -- stops listening and removes the picker (the menu calls it if it rebuilds its page)
}

-- Builds the picker into `body` and keeps it in step with the player's attributes. The returned functions
-- always reach the current build, also after OwnedSkins changes and the picker is rebuilt.
function SkinPickerController.mount(body: Frame, parts: SkinPicker.Parts?): Mounted
	local current: SkinPicker.Picker
	local holder: Frame? = nil
	local idleOn = false
	local pending: string? = nil

	-- The burst idles only while the page shows and Reduced Motion is off.
	local function applyIdle()
		current.idle(idleOn and not GuiService.ReducedMotionEnabled)
	end

	local function build()
		if holder then
			current.idle(false) -- stop the old loop before its frames go
			holder:Destroy()
		end
		local frame = Instance.new("Frame")
		frame.Name = "SkinPicker"
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromScale(1, 1)
		frame.Parent = body
		holder = frame
		local owned = SkinPickerModel.owned(player:GetAttribute("OwnedSkins"))
		local states: { SkinPickerModel.State } = {}
		for i, skin in SKINS do
			states[i] = SkinPickerModel.state(skin.id, hasModel(skin.id), owned)
		end
		current = SkinPicker.build(frame, SKINS, find, states, function(index: number)
			local id = SKINS[index].id
			pending = id
			current.setPicked(index, true)
			send(id)
			task.delay(SNAP_BACK_SECONDS, function()
				if pending == id and player:GetAttribute("EquippedSkin") ~= id then
					pending = nil
					current.setPicked(chosen(), true)
				end
			end)
		end, parts)
		current.setPicked(chosen(), false)
		applyIdle()
	end
	build()

	local connections = {
		player:GetAttributeChangedSignal("OwnedSkins"):Connect(build),
		player:GetAttributeChangedSignal("EquippedSkin"):Connect(function()
			pending = nil
			current.setPicked(chosen(), true) -- no motion when it is the tile already picked
		end),
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(applyIdle),
	}

	return {
		idle = function(on: boolean)
			idleOn = on
			applyIdle()
		end,
		setBadge = function(badge: GuiObject, index: number): boolean
			return current.setBadge(badge, index)
		end,
		destroy = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			pending = nil
			current.idle(false)
			if holder then
				holder:Destroy()
			end
		end,
	}
end

-- Studio only: the picker alone on a cream page, for checks and captures without the menu.
local function preview()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SkinPickerPreview"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10 -- over the HUD
	local free = Instance.new("TextButton") -- a Modal button frees the first-person mouse, as the menu does
	free.Modal = true
	free.Text = ""
	free.BackgroundTransparency = 1
	free.Size = UDim2.fromScale(1, 1)
	free.Parent = gui
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundColor3 = UiStyle.World.CreamFloor
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = UDim2.fromScale(1, 1) -- as big as the menu page, so tiles keep their phone size
	local shape = Instance.new("UIAspectRatioConstraint")
	shape.AspectRatio = 2.1
	shape.Parent = body
	body.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	SkinPickerController.mount(body).idle(true)
end

function SkinPickerController.start()
	if RunService:IsStudio() and Workspace:GetAttribute("SkinPickerPreview") == true then
		task.spawn(preview)
	end
end

return SkinPickerController
