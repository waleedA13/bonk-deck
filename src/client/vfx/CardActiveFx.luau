--!strict
-- When each held card's effect fires (#138), as moments and not auras: Zoomies while sprinting on the ground, Moon
-- Shoes on jump and landing, Triple Jump on the air jump, Vampire Fangs / Extra Crispy on your shots and hits, Thicc
-- Skin when you are hit, Rocket Noodles and Spam Clicker on shots and their hits, Bigger Mag as a reload finishes.
-- Bots (#22) show theirs too. Only your own cards are heard: Sfx has no place in the world.
-- Who holds what comes from CardFxModel (fed by CardPicked); the look is CardActiveLook's (CardFxTiming). Every
-- client reads every holder's motion from the root's velocity, since other players' Humanoid states don't replicate
-- and air jumps send no event. Nothing here waits on or changes gameplay: a hit's effect plays when the server
-- confirms it, a shot's lead-in when the shot leaves.
-- One Heartbeat connection while a motion card is held by a present character, none otherwise.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Fighters = require(script.Parent.Parent.Fighters)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CardActiveLook = require(script.Parent.CardActiveLook)
local CardFxModel = require(script.Parent.CardFxModel)

local CardActiveFx = {}

local MOTION_CARDS = { "Zoomies", "MoonShoes", "TripleJump" }
local GROUND_RAY = 0.6 -- studs below the feet that still count as standing
local STRIDE = 16 / CardFxModel.FPS -- s: Zoomies' loop is one 16-frame stride
local FLIGHT_RATE = 20 -- frames a second: Rocket Noodles' six flight frames stretched over a real flight
local RELOAD_LEAD = 5 -- frames of Bigger Mag's approach before the reload ends
local INK_GAP = 0.4 -- s between Extra Crispy's full-screen frames: never more than three flashes a second
local HURT_SIDE = 0.34 -- screen heights from the aim: where Thicc Skin's plates brace on your own screen

type Tracked = { motion: CardFxModel.Motion, zooming: boolean, stride: number }

local state: CardFxModel.State? = nil
local tracked: { [Model]: Tracked } = {}
local heartbeat: RBXScriptConnection? = nil
local reloadSignals: { [Player]: RBXScriptConnection } = {}
local lastInk = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function rootOf(id: number): BasePart?
	local character = Fighters.find(id)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Your own effects in first person, everyone else's on their character. Reduced motion keeps the effects on the
-- gun, hands and target and drops the ones that fill the screen.
local function play(effect: string, id: number, root: BasePart, opts: CardActiveLook.Options?): boolean
	local o: CardActiveLook.Options = opts or {}
	if GuiService.ReducedMotionEnabled then
		o.screen = false
	end
	return CardActiveLook.play(effect, if id == Players.LocalPlayer.UserId then "own" else "world", root, o)
end

local function sound(s: CardFxModel.State, id: number, moment: string)
	if id == Players.LocalPlayer.UserId then
		for _, name in CardFxModel.sounds(s, id, moment) do
			Sfx.play(name)
		end
	end
end

local function holdsAnyMotion(s: CardFxModel.State, id: number): boolean
	for _, cardId in MOTION_CARDS do
		if CardFxModel.holds(s, id, cardId) then
			return true
		end
	end
	return false
end

local function grounded(character: Model, root: BasePart, humanoid: Humanoid): boolean
	rayParams.FilterDescendantsInstances = { character }
	local reach = root.Size.Y / 2 + humanoid.HipHeight + GROUND_RAY
	return Workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), rayParams) ~= nil
end

local function step(dt: number)
	local s = state
	if s == nil then
		return
	end
	local seen: { [Model]: boolean } = {}
	local bots = Fighters.bots()
	for id in s.held do
		local player = Players:GetPlayerByUserId(id)
		local character = if player then player.Character else bots[id]
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			character == nil
			or root == nil
			or not root:IsA("BasePart")
			or humanoid == nil
			or humanoid.Health <= 0
			or not holdsAnyMotion(s, id)
		then
			continue
		end
		seen[character] = true
		local t = tracked[character]
		if t == nil then
			t = { motion = CardFxModel.newMotion(), zooming = false, stride = STRIDE }
			tracked[character] = t
		end
		local v = root.AssemblyLinearVelocity
		local onGround = grounded(character, root, humanoid)
		local event = CardFxModel.motion(t.motion, v.Y, onGround, dt)
		if event then
			sound(s, id, event)
		end
		if event == "jump" and CardFxModel.holds(s, id, "MoonShoes") then
			play("MoonShoes", id, root)
		elseif event == "land" and CardFxModel.holds(s, id, "MoonShoes") then
			play("MoonShoes", id, root, { clock = "land" }) -- same key: an early landing ends the launch
		elseif event == "airJump" and CardFxModel.holds(s, id, "TripleJump") then
			play("TripleJump", id, root)
		end
		if CardFxModel.holds(s, id, "Zoomies") then
			local flat = Vector3.new(v.X, 0, v.Z).Magnitude
			local was = t.zooming
			t.zooming = CardFxModel.zooming(was, flat, humanoid.WalkSpeed, onGround)
			t.stride += dt
			if t.zooming and t.stride >= STRIDE then -- the loop restarts each stride while sprinting
				t.stride = 0
				play("Zoomies", id, root)
			elseif was and not t.zooming then -- takeoff or the sprint's end stops it at once
				t.stride = STRIDE
				CardActiveLook.cancel(root, "Zoomies")
			end
		end
	end
	for character in tracked do
		if not seen[character] then
			tracked[character] = nil
		end
	end
end

-- Call after every CardPicked: starts or stops the motion loop and the reload watch for holders.
function CardActiveFx.refresh(s: CardFxModel.State)
	state = s
	for player, watch in reloadSignals do -- left, or the match ended
		if not CardFxModel.holds(s, player.UserId, "BiggerMag") then
			watch:Disconnect()
			reloadSignals[player] = nil
		end
	end
	local any = false
	for id in s.held do
		any = any or holdsAnyMotion(s, id)
		local player = Players:GetPlayerByUserId(id) -- a bot's reload isn't sent to clients
		if player and CardFxModel.holds(s, id, "BiggerMag") and not reloadSignals[player] then
			reloadSignals[player] = player:GetAttributeChangedSignal("ReloadEndsAt"):Connect(function()
				local endsAt = player:GetAttribute("ReloadEndsAt")
				if typeof(endsAt) ~= "number" then
					return
				end
				-- The attribute is the server time the reload ends: the magazine's approach starts just before,
				-- so the latch lands on that moment.
				local lead = RELOAD_LEAD / CardFxModel.FPS
				task.delay(math.max(endsAt - Workspace:GetServerTimeNow() - lead, 0), function()
					local now = state -- cleared at match end: the watch stays, the effect doesn't
					local held = now ~= nil and CardFxModel.holds(now, id, "BiggerMag")
					local root = rootOf(id)
					if now and held and player:GetAttribute("ReloadEndsAt") == endsAt and root then
						play("BiggerMag", id, root, { at = -RELOAD_LEAD })
						task.delay(lead, sound, now, id, "reload")
					end
				end)
			end)
		end
	end
	if any and heartbeat == nil then
		heartbeat = RunService.Heartbeat:Connect(step)
	elseif not any and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

function CardActiveFx.onHit(s: CardFxModel.State, payload: { attacker: number, victim: number, position: Vector3 })
	local fx = CardFxModel.onHit(s, payload)
	local me = Players.LocalPlayer.UserId
	local attacker, victim = payload.attacker, payload.victim
	local attackerRoot, victimRoot = rootOf(attacker), rootOf(victim)
	local hit = payload.position
	sound(s, attacker, "hit")
	sound(s, victim, "hurt")
	if attackerRoot then
		if fx.fangs then
			play("VampireFangs", attacker, attackerRoot, { hit = hit, minFrame = 0 })
		end
		if fx.crispy then
			local now = os.clock()
			local ink = attacker == me and now - lastInk >= INK_GAP
			if ink then
				lastInk = now
			end
			play("ExtraCrispy", attacker, attackerRoot, { hit = hit, minFrame = 0, screen = ink })
		end
		if CardFxModel.holds(s, payload.attacker, "RocketNoodles") then
			CardActiveLook.cancel(attackerRoot, "RocketNoodles") -- the dart's wake ends where it hit
			play("RocketNoodles", attacker, attackerRoot, { clock = "contact", hit = hit, key = "RocketNoodlesHit" })
		end
		if CardFxModel.holds(s, payload.attacker, "SpamClicker") then
			local o = { binding = "contact", at = 2, hit = hit, key = "SpamClickerHit" }
			play("SpamClicker", attacker, attackerRoot, o)
		end
	end
	if fx.thicc and victimRoot then
		local sockets = nil
		if victim == me then -- the hit is on your own body: the plates brace on the side it came from
			local camera = Workspace.CurrentCamera
			local from = if attackerRoot then attackerRoot.Position else hit
			local right = if camera then (from - camera.CFrame.Position):Dot(camera.CFrame.RightVector) else 1
			sockets = { hit_point = { if right < 0 then -HURT_SIDE else HURT_SIDE, 0.08 } }
		end
		play("ThiccSkin", victim, victimRoot, { hit = hit, sockets = sockets })
	end
end

-- A shot by `attacker` from `origin` at `velocity` (studs/s): yours from FxController.shotFired, others' from
-- Remotes.ShotFired.
function CardActiveFx.onShot(s: CardFxModel.State, attacker: number, origin: Vector3, velocity: Vector3)
	local root = rootOf(attacker)
	if root == nil or velocity.Magnitude < 0.001 then
		return
	end
	if CardFxModel.holds(s, attacker, "RocketNoodles") then
		play(
			"RocketNoodles",
			attacker,
			root,
			{ clock = "flight", muzzle = origin, velocity = velocity, rate = FLIGHT_RATE }
		)
	end
	if CardFxModel.holds(s, attacker, "SpamClicker") then
		play("SpamClicker", attacker, root, { binding = "fire", muzzle = origin, velocity = velocity })
	end
	-- The hit cards' lead-in rides the shot itself; the bite and the crunch wait for the server's hit.
	for _, cardId in { "VampireFangs", "ExtraCrispy" } do
		if CardFxModel.holds(s, attacker, cardId) then
			local o = { maxFrame = -1, at = -3, muzzle = origin, velocity = velocity, key = cardId .. "Shot" }
			play(cardId, attacker, root, o)
		end
	end
end

function CardActiveFx.stop()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	for _, c in reloadSignals do
		c:Disconnect()
	end
	table.clear(reloadSignals)
	table.clear(tracked)
	state = nil
	CardActiveLook.stop()
end

return CardActiveFx
