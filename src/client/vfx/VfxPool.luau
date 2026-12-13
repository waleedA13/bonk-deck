--!strict
-- Pooled effect rigs (#7). A pool makes `size` invisible anchored parts once, each with an Attachment and its
-- ParticleEmitters (disabled: effects only Emit bursts). Playing an effect moves a free rig and emits; nothing is
-- created or destroyed per effect, and no loop runs: a rig is busy until `busyUntil`, checked when the next
-- effect asks. Emitted particles live in world space (LockedToPart off), so moving a rig never drags them.
-- Spec: tests/unit/client/vfx/VfxPool.spec.luau

local VfxPool = {}

export type Rig = {
	part: Part,
	attachment: Attachment,
	emitters: { [string]: ParticleEmitter },
	startedAt: number,
	busyUntil: number,
	particles: number, -- emitted by the current effect, for the live-particle count
}

export type Pool = {
	name: string,
	rigs: { Rig },
}

local function newRig(name: string, build: (Attachment) -> { [string]: ParticleEmitter }, parent: Instance): Rig
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = CFrame.new(0, 10000, 0) -- parked far above the map, not below FallenPartsDestroyHeight
	local attachment = Instance.new("Attachment")
	attachment.Parent = part
	local emitters = build(attachment)
	for _, emitter in emitters do
		emitter.Enabled = false
		emitter.LockedToPart = false
	end
	part.Parent = parent
	return {
		part = part,
		attachment = attachment,
		emitters = emitters,
		startedAt = -math.huge,
		busyUntil = -math.huge,
		particles = 0,
	}
end

function VfxPool.new(
	name: string,
	size: number,
	build: (Attachment) -> { [string]: ParticleEmitter },
	parent: Instance
): Pool
	local rigs = {}
	for i = 1, size do
		table.insert(rigs, newRig(`{name}{i}`, build, parent))
	end
	return { name = name, rigs = rigs }
end

-- A free rig, marked busy for `life` seconds from `now`. With none free, an important effect takes the rig that
-- started first; anything else is skipped (nil), which is how the pool size caps an effect.
function VfxPool.acquire(pool: Pool, now: number, life: number, important: boolean): Rig?
	local chosen: Rig? = nil
	local oldest: Rig? = nil
	for _, rig in pool.rigs do
		if rig.busyUntil <= now then
			chosen = rig
			break
		end
		if oldest == nil or rig.startedAt < (oldest :: Rig).startedAt then
			oldest = rig
		end
	end
	if chosen == nil and important then
		chosen = oldest
	end
	local rig = chosen
	if rig then
		rig.startedAt = now
		rig.busyUntil = now + life
		rig.particles = 0
	end
	return rig
end

-- Particles emitted by rigs still busy at `now` (over-counts until the effect ends, which is the safe side).
function VfxPool.live(pool: Pool, now: number): number
	local total = 0
	for _, rig in pool.rigs do
		if rig.busyUntil > now then
			total += rig.particles
		end
	end
	return total
end

function VfxPool.destroy(pool: Pool)
	for _, rig in pool.rigs do
		rig.part:Destroy()
	end
	table.clear(pool.rigs)
end

return VfxPool
