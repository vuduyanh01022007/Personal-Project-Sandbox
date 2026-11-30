--!nolint
-- Solo practice court: no opponents. Ball behaviour is driven entirely by
-- BallPhysics, so every hit (bump/set/spike/serve) and every special uses the
-- same trajectory code path as the 2v2 match.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Config.Shared)
local StylesConfig = require(ReplicatedStorage.Config.StylesConfig)
local Util = require(ReplicatedStorage.Config.Util)
local BallPhysics = require(script.Parent.BallPhysics)
local CourtBuilder = require(script.Parent.CourtBuilder)
local DataService = require(script.Parent.DataService)

local PracticeService = {}

local remotes
local sessions = {}
local stateTimer = 0

-- Special -> trajectory effect.
local SPECIAL_EFFECTS = {
	["Blink Dash"] = "blink",
	["Stretch"] = "reach",
	["Ghost Arms"] = "reach",
	["Rage"] = "power",
	["Rolling Thunder"] = "power",
	["Divine Strength"] = "power",
	["Shield Breaker"] = "power",
	["Super Spike"] = "power",
	["Rift Spike"] = "power",
	["Jetpack"] = "jump",
	["Boom Jump"] = "jump",
	["Super Jump"] = "jump",
	["Super Set"] = "set",
	["Zero Gravity Set"] = "set",
	["Moonball"] = "set",
	["Clone Toss"] = "set",
	["Float Serve"] = "float",
	["Rainbow Serve"] = "curve",
	["Curve Break"] = "curve",
	["Parry"] = "receive",
	["Magnetic Pull"] = "receive",
	["Vine Wall"] = "block",
	["Steel Block"] = "block",
	["REBOUND"] = "block",
	["Mode Switch"] = "all",
	["Mode Shift"] = "all",
	["Timeskip"] = "speed",
	["Super Sprint"] = "speed",
	["Extra Touch"] = "extra",
	["Form Switch"] = "all",
	["Tilt"] = "curve",
	["Curve"] = "curve",
	["Super Tilt"] = "curve",
	["Front Row"] = "power",
	["Charged Dive"] = "receive",
	["Moonball Bump"] = "set",
	["Dump Set"] = "set",
	["Captain"] = "all",
	["Agility"] = "speed",
	["Rocket"] = "power",
	["Precision"] = "set",
	["Dash"] = "blink",
	["Clone"] = "set",
	["Mastery"] = "power",
}

local function makePart(props, parent)
	local part = Instance.new("Part")
	part.Name = props.name or "Part"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = props.shadow ~= false
	part.Size = props.size or Vector3.new(1, 1, 1)
	part.CFrame = props.cframe or CFrame.new()
	part.Color = props.color or Color3.fromRGB(240, 240, 240)
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		part.Shape = props.shape
	end
	part.Parent = parent
	return part
end

local function reachOf(hitter)
	local reach = Shared.HitReach * (0.85 + (hitter.style.speed or 65) / 150)
	if hitter.buff and hitter.buff.reachMul then
		reach = reach * hitter.buff.reachMul
	end
	return reach
end

local function powerOf(hitter)
	local power = 1 + (hitter.style.spike or 65) / 200
	if hitter.buff and hitter.buff.powerMul then
		power = power * hitter.buff.powerMul
	end
	return power
end

local function resetBall(p)
	p.ball.state = "idle"
	BallPhysics.park(p.ball, Vector3.new(p.hitter.pos.X, Shared.CourtTop + Shared.BallRadius, -22))
	p.ball.part.CFrame = CFrame.new(p.ball.pos)
end

local function spawnBall(p)
	p.ball.state = "inPlay"
	BallPhysics.park(p.ball, Vector3.new(p.hitter.pos.X, Shared.CourtTop + 8, -4))
	p.ball.part.CFrame = CFrame.new(p.ball.pos)
end

local function tossBall(p)
	p.ball.state = "tossed"
	p.ball.pos = Vector3.new(p.hitter.pos.X, Shared.CourtTop + 3.5, p.hitter.pos.Z)
	p.ball.vel = Vector3.new(0, 13, 0)
	p.ball.extraDown = 0
	p.ball.curve = 0
	p.ball.float = 0
	p.ball.part.CFrame = CFrame.new(p.ball.pos)
end

local function serveHit(p)
	if p.ball.state ~= "tossed" then
		return
	end
	local height = p.ball.pos.Y
	local power = Util.clamp((height - 3) / 5, 0.35, 1)
	local buff = p.hitter.buff or {}

	local tx = Util.clamp(p.hitter.pos.X + (math.random() - 0.5) * 8, -12, 12)
	local target = Vector3.new(tx, 0.6, 6 + power * 18)
	local time = 0.95 - power * 0.35

	p.ball.state = "inPlay"
	BallPhysics.launch(p.ball, p.ball.pos, target, time, {
		extraDown = buff.float and 0 or 10,
		curve = buff.curve or 0,
		float = buff.float and 22 or 0,
	})
	setFeed(p, buff.float and "FLOAT SERVE" or (buff.curve and "CURVE SERVE" or "SERVE"))
end

local function setFeed(p, text)
	p.feed = text
	p.feedUntil = os.clock() + 2
end

local function notify(player, text)
	if remotes and player and player.Parent then
		remotes.Notify:FireClient(player, text, "info")
	end
end

local function tryHit(p, action)
	local ball = p.ball
	if ball.state == "idle" then
		return
	end

	local hitter = p.hitter
	local buff = hitter.buff or {}
	local char = p.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local rootPos = hrp.Position

	local isBlock = (action == "block")
	local isSpike = (action == "spike")
	local isBump = (action == "bump")
	local isSet = (action == "set" or action == "jumpset")

	-- Block: near the net while the ball is on the far side.
	if isBlock or (math.abs(rootPos.Z) < 4 and ball.pos.Z > 0) then
		hitter.blocking = true
		hitter.blockUntil = os.clock() + 0.9
		return
	end

	if (ball.pos - rootPos).Magnitude > reachOf(hitter) then
		return
	end

	local target
	local time
	local opts = {}

	local hitType
	if isSpike then
		hitType = "spike"
	elseif isSet then
		hitType = "set"
	elseif isBump then
		hitType = "bump"
	elseif ball.pos.Y > rootPos.Y + 4.5 and math.abs(rootPos.Z) < 12 then
		hitType = "spike"
	elseif ball.pos.Y > rootPos.Y + 2.5 then
		hitType = "set"
	else
		hitType = "bump"
	end

	if hitType == "spike" then
		-- Spike: fast, with topspin drop and optional curve.
		local look = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.LookVector or Vector3.new(0, 0, 1)
		local tx = Util.clamp(ball.pos.X + look.X * 12, -12, 12)
		local spikeTargetZ = 4 + math.abs(ball.pos.Z) * 0.5

		local timing = "normal"
		if ball.pos.Y < 4 then
			timing = "low"
		elseif ball.pos.Y >= 7 and ball.pos.Y <= 10 then
			timing = "perfect"
		end

		if timing == "low" then
			target = Vector3.new(Util.clamp(ball.pos.X, -12, 12), 0.6, 1.5)
			time = 0.55
			opts.extraDown = 10
			setFeed(p, "TOO LOW!")
		elseif timing == "perfect" then
			target = Vector3.new(tx, 0.6, spikeTargetZ)
			time = 0.26 / powerOf(hitter)
			opts.extraDown = 42
			setFeed(p, "PERFECT!")
			if remotes and remotes.Shake then
				remotes.Shake:FireClient(p.player, 0.6)
			end
		else
			target = Vector3.new(tx, 0.6, spikeTargetZ)
			time = 0.32 / powerOf(hitter)
			opts.extraDown = 32
		end
		opts.curve = buff.curve or 0
	elseif hitType == "set" then
		-- Set: pop it up in front so you can spike.
		local lift = buff.setPrecise and 12.5 or 10.5
		target = Vector3.new(ball.pos.X, lift, Util.clamp(rootPos.Z + 2, -14, -2))
		time = buff.setPrecise and 0.9 or 0.8
	else
		-- Bump: forward and up.
		local lift = buff.receivePrecise and 8 or 7
		target = Vector3.new(ball.pos.X, lift, Util.clamp(rootPos.Z + 4, -14, -2))
		time = buff.receivePrecise and 0.75 or 0.7
	end

	BallPhysics.launch(ball, ball.pos, target, time, opts)
	ball.state = "inPlay"
end

local function tryDive(p)
	local char = p.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local look = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.LookVector or Vector3.new(0, 0, -1)
	local dir = Vector3.new(look.X, 0, look.Z)
	if dir.Magnitude < 0.01 then
		dir = Vector3.new(0, 0, -1)
	end
	dir = dir.Unit

	local target = hrp.Position + dir * 8
	target = Vector3.new(Util.clamp(target.X, -16, 16), hrp.Position.Y, Util.clamp(target.Z, -34, 34))
	pcall(function()
		char:PivotTo(CFrame.new(target))
	end)
	p.hitter.buff = p.hitter.buff or {}
	p.hitter.buff.reachMul = 1.4
	p.hitter.buff.expires = os.clock() + 0.6
end

local function applySpecial(p)
	local hitter = p.hitter
	local name = hitter.style.special or hitter.equippedAbility or hitter.style.ability or "power"
	local effect = SPECIAL_EFFECTS[name] or "power"
	local now = os.clock()

	if hitter.specialReadyAt and now < hitter.specialReadyAt then
		return
	end
	hitter.specialReadyAt = now + 10

	hitter.buff = { expires = now + 5 }

	if effect == "blink" then
		local target = Vector3.new(p.ball.pos.X, 0, p.ball.pos.Z + 2)
		local char = p.player.Character
		if char then
			pcall(function()
				char:PivotTo(CFrame.new(target + Vector3.new(0, 3, 0)))
			end)
		end
		hitter.pos = target
		hitter.buff.reachMul = 1.3
	elseif effect == "reach" then
		hitter.buff.reachMul = 1.6
	elseif effect == "power" then
		hitter.buff.powerMul = 1.65
	elseif effect == "jump" then
		hitter.buff.jumpMul = 1.7
		local char = p.player.Character
		if char and char:FindFirstChild("Humanoid") then
			char.Humanoid.JumpPower = 55 * 1.7
		end
	elseif effect == "set" then
		hitter.buff.setPrecise = true
	elseif effect == "receive" then
		hitter.buff.receivePrecise = true
	elseif effect == "block" then
		hitter.buff.blockMul = 1.6
	elseif effect == "float" then
		hitter.buff.float = true
	elseif effect == "curve" then
		hitter.buff.curve = 40
	elseif effect == "speed" then
		hitter.buff.reachMul = 1.3
	elseif effect == "all" then
		hitter.buff.reachMul = 1.25
		hitter.buff.powerMul = 1.25
	elseif effect == "extra" then
		hitter.buff.extraTouch = true
	end

	notify(p.player, "Special: " .. name)
	setFeed(p, name:upper())
end

local function stepBall(p, dt)
	local ball = p.ball
	if ball.state ~= "inPlay" and ball.state ~= "tossed" then
		return
	end

	BallPhysics.step(ball, dt)

	-- Net collision: reflect if crossing below the net band.
	local prevZ = ball.pos.Z - ball.vel.Z * dt
	if (prevZ < 0 and ball.pos.Z >= 0) or (prevZ >= 0 and ball.pos.Z < 0) then
		if ball.pos.Y < Shared.NetHeight - 0.2 then
			ball.vel = Vector3.new(ball.vel.X, ball.vel.Y, -ball.vel.Z * 0.6)
			ball.pos = Vector3.new(ball.pos.X, ball.pos.Y, prevZ < 0 and -0.3 or 0.3)
		end
	end

	-- Floor bounce.
	if ball.pos.Y <= Shared.CourtTop + Shared.BallRadius and ball.vel.Y < 0 then
		ball.pos = Vector3.new(ball.pos.X, Shared.CourtTop + Shared.BallRadius, ball.pos.Z)
		ball.vel = Vector3.new(ball.vel.X * 0.85, -ball.vel.Y * 0.55, ball.vel.Z * 0.85)
		ball.extraDown = 0
		ball.curve = 0
		ball.float = 0
		if math.abs(ball.vel.Y) < 3 then
			ball.vel = Vector3.new(ball.vel.X, 0, ball.vel.Z)
		end
	end

	-- Settled on the floor -> reset to a clean serve state.
	if ball.pos.Y <= Shared.CourtTop + Shared.BallRadius + 0.2 and ball.vel.Magnitude < 1.5 and ball.state ~= "tossed" then
		resetBall(p)
		return
	end

	-- Out of bounds -> reset.
	if math.abs(ball.pos.X) > Shared.CourtWidth / 2 + 4 or math.abs(ball.pos.Z) > Shared.CourtLength / 2 + 10 then
		resetBall(p)
		return
	end

	ball.part.CFrame = CFrame.new(ball.pos)
end

local function stepBuffs(p)
	local hitter = p.hitter
	if hitter.buff and hitter.buff.expires and os.clock() > hitter.buff.expires then
		hitter.buff = {}
		local char = p.player.Character
		if char and char:FindFirstChild("Humanoid") then
			char.Humanoid.JumpPower = 55
		end
	end
end

local function updateHitter(p)
	local hitter = p.hitter
	local char = p.player.Character
	if char and char:FindFirstChild("HumanoidRootPart") then
		local hrp = char.HumanoidRootPart
		hitter.pos = Vector3.new(hrp.Position.X, 0, hrp.Position.Z)
	end
end

local function broadcast(p)
	if not remotes then
		return
	end
	local hitter = p.hitter
	local now = os.clock()
	remotes.MatchState:FireClient(p.player, {
		mode = "practice",
		ballState = p.ball.state,
		machine = p.machine,
		setTarget = p.setTarget,
		specialReady = not hitter.specialReadyAt or now >= hitter.specialReadyAt,
		feed = (p.feed and now < p.feedUntil) and p.feed or "",
	})
end

local function startSession(player)
	if sessions[player] then
		return
	end

	local data = DataService.get(player)
	local style = data and StylesConfig.getStyle(data.equipped) or StylesConfig.getStyle("hinto")

	local folder = Instance.new("Folder")
	folder.Name = "Practice_" .. player.Name
	folder.Parent = workspace

	local ballPart = makePart({
		name = "Ball",
		size = Vector3.new(Shared.BallRadius * 2, Shared.BallRadius * 2, Shared.BallRadius * 2),
		cframe = CFrame.new(0, Shared.CourtTop + Shared.BallRadius, -22),
		color = Color3.fromRGB(255, 244, 214),
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Ball,
	}, folder)

	local session = {
		player = player,
		folder = folder,
		accum = 0,
		hitter = {
			kind = "player",
			style = style,
			stats = style,
			player = player,
			pos = Vector3.new(0, 0, -16),
			buff = {},
			blocking = false,
			specialReadyAt = 0,
			equippedAbility = data and data.equippedAbility or nil,
		},
		ball = {
			part = ballPart,
			pos = Vector3.new(0, Shared.CourtTop + Shared.BallRadius, -22),
			vel = Vector3.new(0, 0, 0),
			extraDown = 0,
			curve = 0,
			float = 0,
			floatPhase = 0,
			age = 0,
			state = "idle",
		},
		machine = false,
		machineTimer = 0,
		setTarget = false,
		feed = "",
		feedUntil = 0,
	}

	sessions[player] = session

	local char = player.Character
	if char then
		pcall(function()
			char:PivotTo(CFrame.new(0, Shared.CourtTop + 3, -18))
		end)
	end

	broadcast(session)
	notify(player, "Practice: LMB bump/spike · Q set · Ctrl dive · F special.")
end

function PracticeService.init(remoteFolder)
	remotes = remoteFolder

	remotes.Hit.OnServerEvent:Connect(function(player, action)
		local p = sessions[player]
		if p then
			tryHit(p, action)
		end
	end)

	remotes.Serve.OnServerEvent:Connect(function(player)
		local p = sessions[player]
		if not p then
			return
		end
		if p.ball.state == "idle" then
			tossBall(p)
			setFeed(p, "TOSS — click to serve")
		elseif p.ball.state == "tossed" then
			serveHit(p)
		end
	end)

	remotes.Special.OnServerEvent:Connect(function(player)
		local p = sessions[player]
		if p then
			applySpecial(p)
		end
	end)

	remotes.Dive.OnServerEvent:Connect(function(player)
		local p = sessions[player]
		if p then
			tryDive(p)
		end
	end)

	remotes.Practice.OnServerEvent:Connect(function(player, action)
		local p = sessions[player]
		if not p then
			return
		end
		if action == "spawn" then
			spawnBall(p)
		elseif action == "machine" then
			p.machine = not p.machine
			notify(player, p.machine and "Ball machine ON" or "Ball machine OFF")
		elseif action == "setTarget" then
			p.setTarget = not p.setTarget
			notify(player, p.setTarget and "Set target ON" or "Set target OFF")
		elseif action == "reset" then
			resetBall(p)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)

		for player, p in pairs(sessions) do
			updateHitter(p)
			stepBuffs(p)

			-- Fixed-timestep ball physics for consistent, smooth motion.
			p.accum = p.accum + dt
			while p.accum >= BallPhysics.FIXED_DT do
				p.accum = p.accum - BallPhysics.FIXED_DT
				stepBall(p, BallPhysics.FIXED_DT)
			end

			if p.machine then
				p.machineTimer = p.machineTimer + dt
				if p.machineTimer >= 3.5 then
					p.machineTimer = 0
					spawnBall(p)
				end
			end
		end

		stateTimer = stateTimer + dt
		if stateTimer >= 0.2 then
			stateTimer = 0
			for player, p in pairs(sessions) do
				broadcast(p)
			end
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		task.wait(1)
		startSession(player)
	end)
end

function PracticeService.endSession(player)
	local p = sessions[player]
	if p then
		sessions[player] = nil
		p.folder:Destroy()
	end
end

PracticeService.startSession = startSession

return PracticeService
