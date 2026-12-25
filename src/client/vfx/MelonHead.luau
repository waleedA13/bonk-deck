--!strict
-- Melon Head (#115): grows the drawn head of every fighter whose model carries the server's `HeadScale` attribute
-- (#114, CombatService.setHeadScale: 1 is normal, up to 2) and shrinks it back when the server sets 1 again, so the
-- head players aim at is the head zone the server judges. It resizes the Head, its attachments and the hats on it;
-- moving the neck attachment is what makes it grow up from the neck, like the server's zone. The Humanoid's own
-- HeadScale value is no use here: a client can write it, but only the server's write resizes the body (Studio,
-- 2026-12-21). Client only and cosmetic: nothing here decides a headshot. How long it lasts is the server's (the
-- Curse, #106).
-- Spec: tests/unit/client/vfx/MelonHead.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local MelonHead = {}

MelonHead.ATTRIBUTE = "HeadScale"
MelonHead.MAX_SCALE = 2 -- CombatConfig.MaxHeadScale (#114, server only); update both together
-- Astra's timing: grow in 0.2 s, shrink back in 0.24 s, no squash or overshoot. Reduce Motion keeps both (the size
-- is gameplay) but eases both with Sine InOut.
MelonHead.GROW = TweenInfo.new(0.2, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
MelonHead.SHRINK = TweenInfo.new(0.24, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
MelonHead.STILL_GROW = TweenInfo.new(0.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

-- The scale to draw for an attribute value: 1..MAX_SCALE, and 1 for anything that isn't a finite number.
function MelonHead.scaleOf(value: any): number
	if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return 1
	end
	return math.clamp(value, 1, MelonHead.MAX_SCALE)
end

type Piece = { thing: any, property: string, base: Vector3 }
type Watched = { scale: NumberValue, pieces: { Piece }?, tween: Tween?, connections: { RBXScriptConnection } }

local watched: { [Model]: Watched } = {}
local connections: { RBXScriptConnection } = {}

-- Everything that has to scale for the head to look bigger, at its normal size.
local function headPieces(model: Model): { Piece }
	local pieces: { Piece } = {}
	local function add(part: BasePart)
		table.insert(pieces, { thing = part, property = "Size", base = part.Size })
		for _, child in part:GetChildren() do
			if child:IsA("Attachment") then
				table.insert(pieces, { thing = child, property = "Position", base = child.Position })
			elseif child:IsA("SpecialMesh") and child.MeshType == Enum.MeshType.FileMesh then
				table.insert(pieces, { thing = child, property = "Scale", base = child.Scale }) -- ignores part Size
			end
		end
	end
	local head = model:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return pieces
	end
	add(head)
	for _, accessory in model:GetChildren() do
		local handle = if accessory:IsA("Accessory") then accessory:FindFirstChild("Handle") else nil
		local at = handle and handle:FindFirstChildOfClass("Attachment")
		if handle and handle:IsA("BasePart") and at and head:FindFirstChild(at.Name) then
			add(handle)
		end
	end
	return pieces
end

-- shortcut: the parts are listed once per growth (and when a Head arrives), so a hat swapped or streamed in while the head is big
-- keeps its own size until the next Melon Head; list them again on a swap if skins ever change mid-round.
local function draw(model: Model, w: Watched, scale: number)
	local pieces = w.pieces or headPieces(model)
	for _, piece in pieces do
		piece.thing[piece.property] = piece.base * scale
	end
	w.pieces = if scale == 1 then nil else pieces
end

local function unwatch(model: Model)
	local w = watched[model]
	if w == nil then
		return
	end
	watched[model] = nil
	for _, c in w.connections do
		c:Disconnect()
	end
	if w.tween then
		w.tween:Cancel()
	end
	draw(model, w, 1)
end

local function apply(model: Model)
	local w = watched[model]
	if w == nil then
		return
	end
	local target = MelonHead.scaleOf(model:GetAttribute(MelonHead.ATTRIBUTE))
	if w.tween then
		w.tween:Cancel()
		w.tween = nil
	end
	local grow = target > w.scale.Value
	local info = if not grow
		then MelonHead.SHRINK
		elseif GuiService.ReducedMotionEnabled then MelonHead.STILL_GROW
		else MelonHead.GROW
	local tween = TweenService:Create(w.scale, info, { Value = target })
	w.tween = tween
	tween:Play()
end

local function watch(model: Model)
	if watched[model] then
		return
	end
	local scale = Instance.new("NumberValue")
	scale.Value = 1
	local w: Watched = { scale = scale, pieces = nil, tween = nil, connections = {} }
	watched[model] = w
	table.insert(
		w.connections,
		scale.Changed:Connect(function(value)
			draw(model, w, value)
		end)
	)
	table.insert(
		w.connections,
		model:GetAttributeChangedSignal(MelonHead.ATTRIBUTE):Connect(function()
			apply(model)
		end)
	)
	-- The head can arrive after its model, or stream out and back at its normal size.
	table.insert(
		w.connections,
		model.ChildAdded:Connect(function(child)
			if child.Name == "Head" and w.pieces then
				draw(model, w, 1) -- first, so hats that stayed big aren't listed at that size and grown twice
				draw(model, w, scale.Value)
			end
		end)
	)
	table.insert(
		w.connections,
		model.AncestryChanged:Connect(function()
			if not model.Parent then
				unwatch(model)
			end
		end)
	)
	if model:GetAttribute(MelonHead.ATTRIBUTE) ~= nil then
		apply(model)
	end
end

local function watchPlayer(player: Player)
	-- Not your own: first person never shows it, and your client simulates your body, so a bigger head could catch
	-- on doorways the server's zone doesn't.
	if player == Players.LocalPlayer then
		return
	end
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(character)
			watch(character)
		end)
	)
	if player.Character then
		watch(player.Character)
	end
end

local function watchBots(folder: Instance)
	table.insert(
		connections,
		folder.ChildAdded:Connect(function(child)
			if child:IsA("Model") then
				watch(child)
			end
		end)
	)
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			watch(child)
		end
	end
end

function MelonHead.start()
	if #connections > 0 then
		return
	end
	table.insert(connections, Players.PlayerAdded:Connect(watchPlayer))
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	-- Bots live in Workspace.Bots (BotBody), which can appear after this starts.
	table.insert(
		connections,
		Workspace.ChildAdded:Connect(function(child)
			if child.Name == "Bots" then
				watchBots(child)
			end
		end)
	)
	local bots = Workspace:FindFirstChild("Bots")
	if bots then
		watchBots(bots)
	end
end

function MelonHead.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for model in watched do
		unwatch(model)
	end
end

return MelonHead
