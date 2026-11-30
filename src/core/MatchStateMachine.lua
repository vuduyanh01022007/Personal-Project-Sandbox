--!nolint
-- 2v2 match: you + an AI teammate (real Roblox avatars) vs two AI opponents.
-- The ball is driven by BallPhysics — identical trajectory code as practice.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Config.Shared)
local StylesConfig = require(ReplicatedStorage.Config.StylesConfig)
local Util = require(ReplicatedStorage.Config.Util)
local BallPhysics = require(script.Parent.BallPhysics)
local DataService = require(script.Parent.DataService)
local MetaService = require(script.Parent.MetaService)

local MatchStateMachine = {}

local remotes
local matches = {}
local stateTimer = 0

local SIDE_SIGN = { A = -1, B = 1 }

local SPECIAL_EFFECTS = {
	["Blink Dash"] = "blink",
	["Stretch"] = "reach",
	["Ghost Arms"] = "reach",
	["Rage"] = "power",
	["Super Spike"] = "power",
	["Rift Spike"] = "power",
	["Rolling Thunder"] = "power",
	["Divine Strength"] = "power",
	["Shield Breaker"] = "power",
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

local function otherSide(side)
	return side == "A" and "B" or "A"
end

local function sideSign(side)
	return SIDE_SIGN[side] or 1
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

-- Create an AI using a real Roblox avatar (recolored for team identity).
local function createAvatar(color, name)
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = color
	desc.TorsoColor = color
	desc.LeftArmColor = color
	desc.RightArmColor = color
	desc.LeftLegColor = color
	desc.RightLegColor = color

	local model
	local ok = pcall(function()
		model = Players:CreateHumanoidModelFromDescription(desc)
	end)
	if not ok or not model then
		return nil
	end
	model.Name = name
	model.Parent = workspace

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = name
		humanoid.WalkSpeed = 20
		humanoid.AutoRotate = false
	end
	return model
end

local function buildAiHitter(style, side, role, homePos, color)
	local model = createAvatar(color, style.name)
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")

	if not humanoid or not root then
		if model then
			model:Destroy()
		end
		return nil
	end

	root.CFrame = CFrame.new(homePos + Vector3.new(0, 3, 0))

	return {
		kind = "ai",
		side = side,
		role = role,
		style = style,
		stats = style,
		model = model,
		humanoid = humanoid,
		root = root,
		pos = homePos,
		homePos = homePos,
		buff = {},
		cooldown = 0,
		blocking = false,
		moveTimer = 0,
	}
end

local function moveAi(ai, targetPos, dt)
	ai.pos = Vector3.new(ai.root.Position.X, 0, ai.root.Position.Z)
	local desired = Vector3.new(Util.clamp(targetPos.X, -14, 14), 0, targetPos.Z)

	ai.moveTimer = (ai.moveTimer or 0) + dt
	if ai.moveTimer >= 0.2 then
		ai.moveTimer = 0
		if (desired - ai.pos).Magnitude > 2 then
			pcall(function()
				ai.humanoid:MoveTo(desired)
			end)
		end
	end
end

local function teamOf(m, side)
	return side == "A" and m.teamA or m.teamB
end

local function getSetter(team)
	for _, hitter in ipairs(team.hitters) do
		if hitter.role == "setter" then
			return hitter
		end
	end
	return team.hitters[2]
end

local function getSpiker(team)
	for _, hitter in ipairs(team.hitters) do
		if hitter.role ~= "setter" then
			return hitter
		end
	end
	return team.hitters[1]
end

local function spikeTarget(ai, side)
	local opp = otherSide(side)
	local s = sideSign(opp)
	local tx = Util.clamp(ai.pos.X + (math.random() - 0.5) * 12, -12, 12)
	local tz = s * (4 + math.random() * 11)
	return Vector3.new(tx, 0.6, tz)
end

local function setFeed(m, text)
	m.feed = text
	m.feedUntil = os.clock() + 2
end

local function notify(player, text)
	if remotes and player and player.Parent then
		remotes.Notify:FireClient(player, text, "info")
	end
end

local function doHit(m, hitter, target, time, opts)
	local ball = m.ball
	local side = hitter.side
	local team = teamOf(m, side)

	if ball.lastTouchedBy == side and team.touches >= 3 then
		if not (hitter.buff and hitter.buff.extraTouch) then
			pointAgainst(m, side)
			return
		end
	end

	if ball.lastTouchedBy == side then
		team.touches = team.touches + 1
	else
		team.touches = 1
	end
	ball.lastTouchedBy = side
	ball.lastHitBy = hitter
	ball.served = false
	BallPhysics.launch(ball, ball.pos, target, time, opts or {})
end

local function doBlock(m, hitter, target)
	local ball = m.ball
	BallPhysics.launch(ball, ball.pos, target, 0.4, { extraDown = 18 })
	ball.lastTouchedBy = hitter.side
	ball.lastHitBy = hitter
	teamOf(m, hitter.side).touches = 0
end

local function pointFor(m, side)
	m.score[side] = m.score[side] + 1
	m.teamA.touches = 0
	m.teamB.touches = 0
	m.ball.inPlay = false

	local won = m.score[side] >= Shared.TargetScore and (m.score[side] - m.score[otherSide(side)]) >= Shared.WinBy
	if won then
		finishMatch(m, side)
		return
	end

	m.servingSide = side
	m.serveIndex[side] = (m.serveIndex[side] % #teamOf(m, side).hitters) + 1
	beginServe(m, side)
end

local function pointAgainst(m, side)
	pointFor(m, otherSide(side))
end

local function beginServe(m, side)
	m.servePhase = true
	m.ball.inPlay = false
	m.ball.tossed = false
	m.serveCharge = 0
	m.serveCharging = true
	m.serveDir = 1

	local team = teamOf(m, side)
	local hitter = team.hitters[m.serveIndex[side]]
	m.serveHitter = hitter

	m.ball.pos = Vector3.new(hitter.pos.X, Shared.CourtTop + Shared.BallRadius, sideSign(side) * (Shared.CourtLength / 2 - 3))
	m.ball.vel = Vector3.new(0, 0, 0)
	m.ball.part.CFrame = CFrame.new(m.ball.pos)

	if hitter.kind == "ai" then
		task.delay(1.4, function()
			if m.servePhase and m.serveHitter == hitter then
				serveBall(m, hitter, 0.6 + math.random() * 0.4)
			end
		end)
	else
		notify(m.player, "Your serve — click to toss, click again to serve.")
		setFeed(m, "YOUR SERVE")
	end
end

local function serveBall(m, hitter, power)
	if not m.servePhase then
		return
	end
	m.servePhase = false
	m.serveCharging = false
	m.ball.inPlay = true
	m.ball.tossed = false

	local side = hitter.side
	local opp = otherSide(side)
	local s = sideSign(opp)
	local charge = Util.clamp(power or m.serveCharge, 0, 1)
	local buff = hitter.buff or {}

	local tx = Util.clamp(hitter.pos.X + (math.random() - 0.5) * 8, -12, 12)
	local tz = s * (6 + charge * 18)
	local target = Vector3.new(tx, 0.6, tz)
	local time = 1.0 - charge * 0.4

	BallPhysics.launch(m.ball, m.ball.pos, target, time, {
		extraDown = buff.float and 0 or 10,
		curve = buff.curve or 0,
		float = buff.float and 22 or 0,
	})
	m.ball.lastTouchedBy = side
	m.ball.lastHitBy = hitter
	m.ball.served = true
	m.teamA.touches = 0
	m.teamB.touches = 0

	setFeed(m, hitter.kind == "ai" and (hitter.style.name .. " serves") or "You serve")
end

local function tossBall(m, hitter)
	m.ball.pos = Vector3.new(hitter.pos.X, Shared.CourtTop + 3.5, hitter.pos.Z)
	m.ball.vel = Vector3.new(0, 13, 0)
	m.ball.extraDown = 0
	m.ball.curve = 0
	m.ball.float = 0
	m.ball.tossed = true
	m.ball.part.CFrame = CFrame.new(m.ball.pos)
end

local function finishMatch(m, winningSide)
	m.over = true
	m.active = false
	m.ball.inPlay = false
	m.servePhase = false

	local won = (winningSide == "A")
	local result = {
		won = won,
		pointsFor = m.score.A,
		pointsAgainst = m.score.B,
		scoreA = m.score.A,
		scoreB = m.score.B,
	}

	local rewards = MetaService.grantMatchRewards(m.player, result)
	m.result = result
	m.rewards = rewards

	setFeed(m, won and "VICTORY!" or "DEFEAT")
	notify(m.player, won and ("You won " .. m.score.A .. "-" .. m.score.B .. "!") or ("You lost " .. m.score.A .. "-" .. m.score.B .. "."))

	cleanup(m)
end

local function cleanup(m)
	for _, team in ipairs({ m.teamA, m.teamB }) do
		for _, hitter in ipairs(team.hitters) do
			if hitter.kind == "ai" and hitter.model then
				hitter.model:Destroy()
			end
		end
	end
	m.folder:Destroy()
	matches[m.player] = nil

	local char = m.player.Character
	if char then
		pcall(function()
			char:PivotTo(CFrame.new(0, Shared.CourtTop + 3, -24))
		end)
	end
end

local function ballOnSide(pos, side)
	return (pos.Z < 0 and side == "A") or (pos.Z >= 0 and side == "B")
end

local function doAiHit(m, ai, side)
	local team = teamOf(m, side)
	local touches = team.touches
	local target
	local time
	local opts = {}

	if touches == 0 then
		local setter = getSetter(team)
		target = setter.pos + Vector3.new(0, 5, 0)
		time = 0.85
	elseif touches == 1 then
		local spiker = getSpiker(team)
		target = spiker.pos + Vector3.new(0, 10, -sideSign(side) * 3)
		time = 0.85
	else
		target = spikeTarget(ai, side)
		time = 0.35
		opts.extraDown = 32
	end

	if touches >= 2 and ai.humanoid then
		pcall(function()
			ai.humanoid.Jump = true
		end)
	end

	doHit(m, ai, target, time, opts)
	ai.cooldown = 0.4
end

local function updateAi(m, dt)
	for _, team in ipairs({ m.teamA, m.teamB }) do
		for _, ai in ipairs(team.hitters) do
			if ai.kind == "ai" and ai.root then
				ai.cooldown = ai.cooldown - dt
				ai.pos = Vector3.new(ai.root.Position.X, 0, ai.root.Position.Z)
			end
		end
	end

	for _, side in ipairs({ "A", "B" }) do
		local team = teamOf(m, side)
		if m.ball.inPlay and not m.servePhase and ballOnSide(m.ball.pos, side) and team.touches < 3 then
			local best = nil
			for _, ai in ipairs(team.hitters) do
				if ai.kind == "ai" and ai.cooldown <= 0 and ai.root then
					if best == nil or (ai.pos - m.ball.pos).Magnitude < (best.pos - m.ball.pos).Magnitude then
						best = ai
					end
				end
			end

			if best then
				-- Move toward where the ball will land (receiver), not where it is.
				local landing = BallPhysics.predictLanding(m.ball)
				local targetPos = Vector3.new(landing.X, 0, landing.Z - sideSign(side) * 2)
				moveAi(best, targetPos, dt)

				if (best.pos - m.ball.pos).Magnitude < reachOf(best) then
					doAiHit(m, best, side)
				end
			end
		else
			for _, ai in ipairs(team.hitters) do
				if ai.kind == "ai" then
					moveAi(ai, ai.homePos, dt)
				end
			end
		end
	end
end

local function updatePlayerHitter(m)
	local hitter = m.playerHitter
	local char = m.player.Character
	if char and char:FindFirstChild("HumanoidRootPart") then
		local hrp = char.HumanoidRootPart
		hitter.pos = Vector3.new(hrp.Position.X, 0, hrp.Position.Z)
		hitter.jumping = hrp.Position.Y > 3
	end
end

local function stepBall(m, dt)
	local ball = m.ball
	if not ball.inPlay then
		if ball.tossed then
			BallPhysics.step(ball, dt)
			ball.part.CFrame = CFrame.new(ball.pos)
		end
		return
	end

	BallPhysics.step(ball, dt)

	local prevZ = ball.pos.Z - ball.vel.Z * dt
	local crossed = (prevZ < 0 and ball.pos.Z >= 0) or (prevZ >= 0 and ball.pos.Z < 0)
	if crossed then
		if ball.pos.Y < Shared.NetHeight - 0.3 then
			-- Ball struck the net: bounce it back onto the same side (still playable).
			ball.vel = Vector3.new(ball.vel.X, ball.vel.Y, -ball.vel.Z * 0.5)
			ball.pos = Vector3.new(ball.pos.X, ball.pos.Y, prevZ < 0 and -0.4 or 0.4)
			ball.part.CFrame = CFrame.new(ball.pos)
			setFeed(m, "NET!")
			return
		end
		local receiving = ball.pos.Z >= 0 and "B" or "A"

		local blocker = nil
		for _, h in ipairs(teamOf(m, receiving).hitters) do
			if h.blocking and os.clock() < (h.blockUntil or 0) then
				local pos = h.pos
				if math.abs(pos.X - ball.pos.X) < Shared.BlockReachX and math.abs(pos.Z) < Shared.BlockReachZ and ball.pos.Y < Shared.NetHeight + 3 then
					blocker = h
				end
			end
		end
		if blocker then
			local opp = otherSide(receiving)
			local target = Vector3.new(Util.clamp(ball.pos.X, -12, 12), 0.6, sideSign(opp) * (3 + math.random() * 6))
			doBlock(m, blocker, target)
			setFeed(m, "BLOCK!")
			return
		end

		teamOf(m, receiving).touches = 0
	end

	if ball.pos.Y <= Shared.CourtTop + Shared.BallRadius then
		local landedSide = ball.pos.Z < 0 and "A" or "B"
		if ball.served and ball.lastTouchedBy == otherSide(landedSide) then
			setFeed(m, "ACE!")
		end
		pointFor(m, otherSide(landedSide))
		return
	end

	if math.abs(ball.pos.X) > Shared.CourtWidth / 2 + 2 or math.abs(ball.pos.Z) > Shared.CourtLength / 2 + 2 then
		setFeed(m, "BALL OUT OF BOUNDS!")
		pointAgainst(m, ball.lastTouchedBy)
		return
	end

	ball.part.CFrame = CFrame.new(ball.pos)
end

local function stepServeCharge(m, dt)
	if not m.servePhase then
		return
	end
	-- Ping-pong power bar: the player clicks to lock the value.
	m.serveCharge = m.serveCharge + dt * (m.serveDir or 1) * 1.5
	if m.serveCharge >= 1 then
		m.serveCharge = 1
		m.serveDir = -1
	elseif m.serveCharge <= 0 then
		m.serveCharge = 0
		m.serveDir = 1
	end
end

local function stepBuffs(m)
	local now = os.clock()
	for _, team in ipairs({ m.teamA, m.teamB }) do
		for _, hitter in ipairs(team.hitters) do
			if hitter.buff and hitter.buff.expires and now > hitter.buff.expires then
				hitter.buff = {}
				if hitter.kind == "player" then
					applyJumpPower(hitter, false)
				end
			end
		end
	end
end

local function applyJumpPower(hitter, boosted)
	local char = hitter.player and hitter.player.Character
	if char and char:FindFirstChild("Humanoid") then
		char.Humanoid.JumpPower = boosted and (55 * (hitter.buff.jumpMul or 1.6)) or 55
	end
end

local function applySpecial(m, hitter)
	local name = hitter.style.special or hitter.equippedAbility or hitter.style.ability or "power"
	local effect = SPECIAL_EFFECTS[name] or "power"
	local now = os.clock()

	if hitter.specialReadyAt and now < hitter.specialReadyAt then
		return
	end
	hitter.specialReadyAt = now + 10

	hitter.buff = { expires = now + 5 }

	if effect == "blink" then
		local ball = m.ball
		if ball.pos.Z < 0 then
			local target = Vector3.new(ball.pos.X, 0, ball.pos.Z + 2)
			local char = hitter.player and hitter.player.Character
			if char then
				pcall(function()
					char:PivotTo(CFrame.new(target + Vector3.new(0, 3, 0)))
				end)
			end
			hitter.pos = target
		end
		hitter.buff.reachMul = 1.3
	elseif effect == "reach" then
		hitter.buff.reachMul = 1.6
	elseif effect == "power" then
		hitter.buff.powerMul = 1.65
	elseif effect == "jump" then
		hitter.buff.jumpMul = 1.7
		applyJumpPower(hitter, true)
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

	notify(m.player, "Special: " .. name)
	setFeed(m, name:upper())
end

local function tryPlayerHit(m, action)
	local ball = m.ball
	if not m.active or m.over or m.servePhase or not ball.inPlay then
		return
	end

	local hitter = m.playerHitter
	local buff = hitter.buff or {}
	local char = m.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local rootPos = hrp.Position
	local ballPos = ball.pos

	local isBlock = (action == "block")
	local isSpike = (action == "spike")
	local isBump = (action == "bump")
	local isSet = (action == "set" or action == "jumpset")

	local nearNet = math.abs(rootPos.Z) < 4
	if isBlock or (nearNet and not ballOnSide(ballPos, hitter.side)) then
		hitter.blocking = true
		hitter.blockUntil = os.clock() + 0.9
		return
	end

	if (ballPos - rootPos).Magnitude > reachOf(hitter) then
		return
	end

	local side = hitter.side
	local team = teamOf(m, side)
	if not ballOnSide(ballPos, side) then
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
	elseif ballPos.Y > rootPos.Y + 4.5 and math.abs(rootPos.Z) < 12 then
		hitType = "spike"
	elseif ballPos.Y > rootPos.Y + 2.5 then
		hitType = "set"
	else
		hitType = "bump"
	end

	if hitType == "spike" then
		local look = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.LookVector or Vector3.new(0, 0, 1)
		local opp = otherSide(side)
		local s = sideSign(opp)
		local tx = Util.clamp(ballPos.X + look.X * 12, -12, 12)

		-- Timing window: perfect at apex, weak if the ball has dropped too low.
		local timing = "normal"
		if ballPos.Y < 4 then
			timing = "low"
		elseif ballPos.Y >= 7 and ballPos.Y <= 10 then
			timing = "perfect"
		end

		if timing == "low" then
			target = Vector3.new(Util.clamp(ballPos.X, -12, 12), 0.6, s * 1.5)
			time = 0.55
			opts.extraDown = 10
			setFeed(m, "TOO LOW!")
		elseif timing == "perfect" then
			target = Vector3.new(tx, 0.6, s * (3 + math.random() * 5))
			time = 0.26 / powerOf(hitter)
			opts.extraDown = 42
			opts.curve = buff.curve or 0
			setFeed(m, "PERFECT!")
			if remotes and remotes.Shake then
				remotes.Shake:FireClient(m.player, 0.6)
			end
		else
			target = Vector3.new(tx, 0.6, s * (3 + math.random() * 5))
			time = 0.32 / powerOf(hitter)
			opts.extraDown = 32
			opts.curve = buff.curve or 0
		end
	elseif hitType == "set" then
		local spiker = getSpiker(team)
		local lift = buff.setPrecise and 12.5 or 10
		target = spiker.pos + Vector3.new(0, lift, -sideSign(side) * 3)
		time = buff.setPrecise and 0.9 or 0.8
	else
		local setter = getSetter(team)
		local lift = buff.receivePrecise and 6 or 5
		target = setter.pos + Vector3.new(0, lift, 0)
		time = buff.receivePrecise and 0.75 or 0.85
	end

	doHit(m, hitter, target, time, opts)
end

local function tryPlayerDive(m)
	local hitter = m.playerHitter
	local char = m.player.Character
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
	target = Vector3.new(Util.clamp(target.X, -16, 16), hrp.Position.Y, Util.clamp(target.Z, -34, -2))
	pcall(function()
		char:PivotTo(CFrame.new(target))
	end)
	hitter.buff = hitter.buff or {}
	hitter.buff.reachMul = 1.4
	hitter.buff.expires = os.clock() + 0.6
end

local function makeBall(parent)
	local part = Instance.new("Part")
	part.Name = "Ball"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(Shared.BallRadius * 2, Shared.BallRadius * 2, Shared.BallRadius * 2)
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(255, 244, 214)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(0, Shared.CourtTop + Shared.BallRadius, -20)
	part.Parent = parent
	return part
end

local function startMatch(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	if matches[player] then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "Match_" .. player.Name
	folder.Parent = workspace

	local ballPart = makeBall(folder)

	local playerStyle = StylesConfig.getStyle(data.equipped or "hinto")

	local playerHitter = {
		kind = "player",
		side = "A",
		role = "receiver",
		style = playerStyle,
		stats = playerStyle,
		player = player,
		pos = Vector3.new(-6, 0, -16),
		buff = {},
		blocking = false,
		specialReadyAt = 0,
		equippedAbility = data.equippedAbility,
	}

	local teamColor = Color3.fromRGB(80, 200, 240)
	local oppColor = Color3.fromRGB(230, 90, 90)

	local aiTeammate = buildAiHitter(StylesConfig.getStyle("mikage"), "A", "setter", Vector3.new(0, 0, -6), teamColor)
		or buildAiHitter(StylesConfig.getStyle("hinto"), "A", "setter", Vector3.new(0, 0, -6), teamColor)
	local aiOpp1 = buildAiHitter(StylesConfig.getStyle("akari"), "B", "receiver", Vector3.new(-5, 0, 16), oppColor)
		or buildAiHitter(StylesConfig.getStyle("hinto"), "B", "receiver", Vector3.new(-5, 0, 16), oppColor)
	local aiOpp2 = buildAiHitter(StylesConfig.getStyle("mikage"), "B", "setter", Vector3.new(0, 0, 6), oppColor)
		or buildAiHitter(StylesConfig.getStyle("hinto"), "B", "setter", Vector3.new(0, 0, 6), oppColor)

	local m = {
		player = player,
		folder = folder,
		accum = 0,
		active = true,
		over = false,
		playerHitter = playerHitter,
		teamA = { side = "A", hitters = { playerHitter, aiTeammate }, touches = 0 },
		teamB = { side = "B", hitters = { aiOpp1, aiOpp2 }, touches = 0 },
		ball = {
			part = ballPart,
			pos = Vector3.new(0, Shared.CourtTop + Shared.BallRadius, -20),
			vel = Vector3.new(0, 0, 0),
			extraDown = 0,
			curve = 0,
			float = 0,
			floatPhase = 0,
			age = 0,
			lastTouchedBy = "B",
			lastHitBy = nil,
			inPlay = false,
			served = false,
			tossed = false,
		},
		score = { A = 0, B = 0 },
		servingSide = "A",
		serveIndex = { A = 1, B = 1 },
		servePhase = false,
		serveCharge = 0,
		serveCharging = false,
		serveHitter = nil,
		timeLeft = Shared.MatchDuration,
		result = nil,
		rewards = nil,
		feed = "",
		feedUntil = 0,
	}

	matches[player] = m

	local char = player.Character
	if char then
		pcall(function()
			char:PivotTo(CFrame.new(-6, Shared.CourtTop + 3, -16))
		end)
	end

	notify(player, "2v2 match started! LMB hit · Q set · Ctrl dive · F special.")
	beginServe(m, "A")
end

function MatchStateMachine.init(remoteFolder)
	remotes = remoteFolder

	remotes.Hit.OnServerEvent:Connect(function(player, action)
		local m = matches[player]
		if m then
			tryPlayerHit(m, action)
		end
	end)

	remotes.Serve.OnServerEvent:Connect(function(player)
		local m = matches[player]
		if m and m.servePhase and m.serveHitter == m.playerHitter then
			if not m.ball.tossed then
				tossBall(m, m.playerHitter)
				setFeed(m, "TOSS — click to serve")
			else
				local power = m.serveCharge
				serveBall(m, m.playerHitter, power)
			end
		end
	end)

	remotes.Special.OnServerEvent:Connect(function(player)
		local m = matches[player]
		if m then
			applySpecial(m, m.playerHitter)
		end
	end)

	remotes.Dive.OnServerEvent:Connect(function(player)
		local m = matches[player]
		if m then
			tryPlayerDive(m)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		local now = os.clock()

		for player, m in pairs(matches) do
			updatePlayerHitter(m)
			stepBuffs(m)
			stepServeCharge(m, dt)
			updateAi(m, dt)

			m.accum = m.accum + dt
			while m.accum >= BallPhysics.FIXED_DT do
				m.accum = m.accum - BallPhysics.FIXED_DT
				stepBall(m, BallPhysics.FIXED_DT)
			end

			if m.active and not m.over then
				m.timeLeft = m.timeLeft - dt
				if m.timeLeft <= 0 then
					local leader = m.score.A >= m.score.B and "A" or "B"
					finishMatch(m, leader)
				end
			end

			if m.feed and now > m.feedUntil then
				m.feed = ""
			end
		end

		stateTimer = stateTimer + dt
		if stateTimer >= 0.1 then
			stateTimer = 0
			for player, m in pairs(matches) do
				broadcastState(player, m)
			end
		end
	end)
end

function broadcastState(player, m)
	if not remotes then
		return
	end
	local hitter = m.playerHitter
	local now = os.clock()
	remotes.MatchState:FireClient(player, {
		mode = "2v2",
		active = m.active,
		over = m.over,
		scoreA = m.score.A,
		scoreB = m.score.B,
		timeLeft = math.max(0, math.floor(m.timeLeft)),
		servingSide = m.servingSide,
		servePhase = m.servePhase,
		yourServe = m.servePhase and m.serveHitter == m.playerHitter,
		tossed = m.ball.tossed,
		feed = (m.feed and now < m.feedUntil) and m.feed or "",
		specialReady = not hitter.specialReadyAt or now >= hitter.specialReadyAt,
		equippedAbility = hitter.style.special or hitter.equippedAbility or hitter.style.ability or "—",
		result = m.result,
		rewards = m.rewards,
	})
end

function MatchStateMachine.endMatch(player)
	local m = matches[player]
	if m then
		matches[player] = nil
		cleanup(m)
	end
end

MatchStateMachine.startMatch = startMatch

return MatchStateMachine
