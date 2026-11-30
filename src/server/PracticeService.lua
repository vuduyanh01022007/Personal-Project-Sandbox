--!nolint
-- Solo practice court: no AI, just you, a ball, and a few helper tools.
-- LMB = bump/spike, Q = set/block, Ctrl = dive, F = special.
-- Serve = two clicks (toss, then power).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local CourtBuilder = require(script.Parent.CourtBuilder)
local DataService = require(script.Parent.DataService)

local PracticeService = {}

local remotes
local sessions = {}
local stateTimer = 0

local SPECIAL_EFFECTS = {
	["Blink Dash"] = "blink",
	["Stretch"] = "reach",
	["Ghost Arms"] = "reach",
	["Rage"] = "power",
	["Rolling Thunder"] = "power",
	["Divine Strength"] = "power",
	["Shield Breaker"] = "power",
	["Jetpack"] = "jump",
	["Boom Jump"] = "jump",
	["Super Set"] = "set",
	["Zero Gravity Set"] = "set",
	["Moonball"] = "set",
	["Clone Toss"] = "set",
	["Rainbow Serve"] = "power",
	["Curve Break"] = "power",
	["Parry"] = "receive",
	["Magnetic Pull"] = "receive",
	["Vine Wall"] = "block",
	["Steel Block"] = "block",
	["REBOUND"] = "block",
	["Mode Switch"] = "all",
	["Super Sprint"] = "speed",
	["Extra Touch"] = "extra",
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

local function arcVelocity(from, to, time)
	if time <= 0 then
		time = 0.3
	end
	local g = Config.Gravity
	local vel = (to - from) / time
	vel = vel + Vector3.new(0, 0.5 * g * time, 0)
	return vel
end

local function reachOf(hitter)
	local style = hitter.style
	local reach = Config.HitReach * (0.85 + (style.speed or 65) / 150)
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
	p.ball.pos = Vector3.new(p.hitter.pos.X, Config.BallRadius, -22)
	p.ball.vel = Vector3.new(0, 0, 0)
	p.ball.part.CFrame = CFrame.new(p.ball.pos)
end

local function spawnBall(p)
	p.ball.state = "inPlay"
	p.ball.pos = Vector3.new(p.hitter.pos.X, 8, -4)
	p.ball.vel = Vector3.new(0, 0, 0)
	p.ball.part.CFrame = CFrame.new(p.ball.pos)
end

local function tossBall(p)
	p.ball.state = "tossed"
	p.ball.pos = Vector3.new(p.hitter.pos.X, 3.5, p.hitter.pos.Z)
	p.ball.vel = Vector3.new(0, 13, 0)
	p.ball.part.CFrame = CFrame.new(p.ball.pos)
end

local function serveHit(p)
	if p.ball.state ~= "tossed" then
		return
	end
	local height = p.ball.pos.Y
	local power = Util.clamp((height - 3) / 5, 0.35, 1)
	local tx = Util.clamp(p.hitter.pos.X + (math.random() - 0.5) * 8, -12, 12)
	local target = Vector3.new(tx, 0.6, 6 + power * 18)
	local time = 0.95 - power * 0.35

	p.ball.state = "inPlay"
	p.ball.vel = arcVelocity(p.ball.pos, target, time)
	setFeed(p, "SERVE")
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
	local char = p.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local rootPos = hrp.Position

	-- Block: near the net while the ball is on the far side.
	if math.abs(rootPos.Z) < 4 and ball.pos.Z > 0 then
		hitter.blocking = true
		hitter.blockUntil = os.clock() + 0.9
		return
	end

	if (ball.pos - rootPos).Magnitude > reachOf(hitter) then
		return
	end

	local target
	local time
	local isSet = (action == "set")

	if not isSet and ball.pos.Y > rootPos.Y + 4.5 and math.abs(rootPos.Z) < 12 then
		-- Spike.
		local look = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.LookVector or Vector3.new(0, 0, 1)
		local tx = Util.clamp(ball.pos.X + look.X * 12, -12, 12)
		target = Vector3.new(tx, 0.6, 4 + math.abs(ball.pos.Z) * 0.5)
		time = 0.32 / powerOf(hitter)
	elseif isSet or ball.pos.Y > rootPos.Y + 2.5 then
		-- Set: pop it up in front so you can spike.
		target = Vector3.new(ball.pos.X, 10.5, Util.clamp(rootPos.Z + 2, -14, -2))
		time = 0.8
	else
		-- Bump: forward and up.
		target = Vector3.new(ball.pos.X, 7, Util.clamp(rootPos.Z + 4, -14, -2))
		time = 0.7
	end

	ball.vel = arcVelocity(ball.pos, target, time)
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
	local name = hitter.style.special or hitter.style.ability or "power"
	local effect = SPECIAL_EFFECTS[name] or "power"
	local now = os.clock()

	if hitter.specialReadyAt and now < hitter.specialReadyAt then
		return
	end
	hitter.specialReadyAt = now + 10

	hitter.buff = { expires = now + 4 }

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
		hitter.buff.powerMul = 1.6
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

	ball.vel = ball.vel - Vector3.new(0, Config.Gravity * dt, 0)
	local newPos = ball.pos + ball.vel * dt

	-- Net collision: reflect if below the net band.
	local crossed = (ball.pos.Z < 0 and newPos.Z >= 0) or (ball.pos.Z >= 0 and newPos.Z < 0)
	if crossed and newPos.Y < Config.NetHeight - 0.2 then
		ball.vel = Vector3.new(ball.vel.X, ball.vel.Y, -ball.vel.Z * 0.6)
		newPos = Vector3.new(newPos.X, newPos.Y, ball.pos.Z < 0 and -0.3 or 0.3)
	end

	ball.pos = newPos

	-- Floor bounce.
	if ball.pos.Y <= Config.BallRadius and ball.vel.Y < 0 then
		ball.pos = Vector3.new(ball.pos.X, Config.BallRadius, ball.pos.Z)
		ball.vel = Vector3.new(ball.vel.X * 0.85, -ball.vel.Y * 0.55, ball.vel.Z * 0.85)
		if math.abs(ball.vel.Y) < 3 then
			ball.vel = Vector3.new(ball.vel.X, 0, ball.vel.Z)
		end
	end

	-- Out of bounds → reset.
	if math.abs(ball.pos.X) > Config.CourtWidth / 2 + 4 or math.abs(ball.pos.Z) > Config.CourtLength / 2 + 10 then
		resetBall(p)
		return
	end

	ball.part.CFrame = CFrame.new(ball.pos)
end

local function stepBuffs(p, dt)
	local hitter = p.hitter
	if hitter.buff and hitter.buff.expires and os.clock() > hitter.buff.expires then
		local jump = hitter.buff.jumpMul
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
	local style = data and Config.getStyle(data.equipped) or Config.getStyle("hinto")

	local folder = Instance.new("Folder")
	folder.Name = "Practice_" .. player.Name
	folder.Parent = workspace

	local ballPart = makePart({
		name = "Ball",
		size = Vector3.new(Config.BallRadius * 2, Config.BallRadius * 2, Config.BallRadius * 2),
		cframe = CFrame.new(0, Config.BallRadius, -22),
		color = Color3.fromRGB(255, 244, 214),
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Ball,
	}, folder)

	local session = {
		player = player,
		folder = folder,
		hitter = {
			kind = "player",
			style = style,
			stats = style,
			player = player,
			pos = Vector3.new(0, 0, -16),
			buff = {},
			blocking = false,
			specialReadyAt = 0,
		},
		ball = {
			part = ballPart,
			pos = Vector3.new(0, Config.BallRadius, -22),
			vel = Vector3.new(0, 0, 0),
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
			char:PivotTo(CFrame.new(0, 3, -18))
		end)
	end

	broadcast(session)
	notify(player, "Practice court: LMB bump/spike · Q set · Ctrl dive · F special.")
end

function PracticeService.init(remoteFolder)
	remotes = remoteFolder

	remotes.StartMatch.OnServerEvent:Connect(function(player)
		startSession(player)
	end)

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
		local now = os.clock()
		for player, p in pairs(sessions) do
			updateHitter(p)
			stepBuffs(p, dt)
			stepBall(p, dt)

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

	-- Auto-start a session for everyone who joins.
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

return PracticeService
