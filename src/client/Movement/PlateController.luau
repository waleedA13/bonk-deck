--!strict
-- The Kitchen's spinning plate on this client (#244). Its own body is simulated here, so the disc's surface velocity
-- is set here too (the server sets it for bots); every frame the parts drawn on the disc are turned to the angle the
-- server time gives (shared/Movement/PlateRules). Nothing is sent or received.
-- A plate is a part tagged `Interactive` with `Kind = "SpinningPlate"`; whatever is under it turns with it, so the art
-- can swap the graybox rings for one mesh. The server never turns them, so a part that streams in is still home; one
-- that leaves is put back there first, because streaming can bring the same part back.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PlateRules = require(ReplicatedStorage.Shared.Movement.PlateRules)

local PlateController = {}

local plates: { [BasePart]: () -> () } = {} -- stops turning it

local function turn(plate: BasePart)
	local centre = plate.Position
	local parts: { BasePart } = {}
	local homes: { CFrame } = {}
	local frames: { CFrame } = {}
	local function add(instance: Instance)
		if instance:IsA("BasePart") then
			table.insert(parts, instance)
			table.insert(homes, instance.CFrame)
		end
	end
	local function remove(instance: Instance)
		local i = if instance:IsA("BasePart") then table.find(parts, instance) else nil
		if i then
			parts[i].CFrame = homes[i]
			table.remove(parts, i)
			table.remove(homes, i)
		end
	end
	for _, instance in plate:GetDescendants() do
		add(instance)
	end
	local connections = {
		plate.DescendantAdded:Connect(add),
		plate.DescendantRemoving:Connect(remove),
		RunService.PreRender:Connect(function()
			local turned = PlateRules.turn(centre, PlateRules.angle(workspace:GetServerTimeNow()))
			table.clear(frames)
			for i, home in homes do
				frames[i] = turned * home
			end
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end),
	}
	plate.AssemblyAngularVelocity = PlateRules.velocity()
	plates[plate] = function()
		for _, connection in connections do
			connection:Disconnect()
		end
		for i, part in parts do
			part.CFrame = homes[i]
		end
	end
end

local function added(instance: Instance)
	if
		instance:IsA("BasePart")
		and instance:GetAttribute("Kind") == PlateRules.KIND
		and instance:IsDescendantOf(workspace)
		and not plates[instance]
	then
		turn(instance)
	end
end

local function removed(instance: Instance)
	local stop = if instance:IsA("BasePart") then plates[instance] else nil
	if stop then
		stop()
		plates[instance :: BasePart] = nil
	end
end

function PlateController.start()
	CollectionService:GetInstanceAddedSignal("Interactive"):Connect(added)
	CollectionService:GetInstanceRemovedSignal("Interactive"):Connect(removed)
	for _, instance in CollectionService:GetTagged("Interactive") do
		added(instance)
	end
end

return PlateController
