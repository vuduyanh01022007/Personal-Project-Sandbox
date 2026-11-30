--!nolint
-- The volleyball match engine: 2v2 (player + AI teammate vs two AI),
-- server-authoritative ball, three-touch rules, rally scoring and specials.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local CourtBuilder = require(script.Parent.CourtBuilder)
local DataService = require(script.Parent.DataService)
local MetaService = require(script.Parent.MetaService)

local MatchService = {}

local remotes
local matches = {}
local stateTimer = 0

local SIDE_SIGN = { A = -1, B = 1 }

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
	part.CanCollide = props.collide == true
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

local function otherSide(side)
	return side == "A" and "B" or "A"
end

local function sideSign(side)
	return SIDE_SIGN[side] or 1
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

local function buildAiHitter(style, side, role, homePos, parent)
	local model = Instance.new("Model")
	model.Name = style.name .. " (AI)"

	local body = makePart({
		name = "Body",
		size = Vector3.new(2.2, 5.4, 1.2),
		cframe = CFrame.new(homePos + Vector3.new(0, 2.7, 0)),
		color = style.color,
	}, model)

	local head = makePart({
		name = "Head",
		size = Vector3.new(1.7, 1.7, 1.7),
		cframe = CFrame.new(homePos + Vector3.new(0, 6.3, 0)),
		color = style.color,
		shape = Enum.PartType.Ball,
	}, model)

	local tag = Instance.new("BillboardGui")
	tag.Name = "Tag"
	tag.Size = UDim2.fromOffset(180, 26)
	tag.StudsOffset = Vector3.new(0, 4.4, 0)
	tag.MaxDistance = 120
	tag.Parent = model
	local tagLabel = Instance.new("TextLabel")
	tagLabel.Size = UDim2.fromScale(1, 1)
	tagLabel.BackgroundTransparency = 1
	tagLabel.Text = style.name
	tagLabel.Font = Enum.Font.GothamBold
	tagLabel.TextSize = 15
	tagLabel.TextColor3 = style.color
	tagLabel.TextStrokeTransparency = 0.3
	tagLabel.Parent = tag

	model.Parent = parent

	return {
		kind = "ai",
		side = side,
		role = role,
		style = style,
		stats = style,
		model = model,
		body = body,
		head = head,
		pos = homePos,
		homePos = homePos,
		buff = {},
		cooldown = 0,
		blocking = false,
		specialReadyAt = 0,
	}
end

local function moveAi(ai, targetPos)
	local desired = Vector3.new(Util.clamp(targetPos.X, -14, 14), ai.pos.Y, targetPos.Z)
	local current = ai.pos
	local step = (desired - current)
	if step.Magnitude > 0.05 then
		local speed = 14 + (ai.style.speed or 65) / 10
		local move = step.Unit * math.min(step.Magnitude, speed * 0.1)
		ai.pos = current + move
	end
	ai.body.CFrame = CFrame.new(ai.pos + Vector3.new(0, 2.7, 0))
	ai.head.CFrame = CFrame.new(ai.pos + Vector3.new(0, 6.3, 0))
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

local function hitterPos(hitter)
	return hitter.pos
end

local function spikeTarget(ai, side)
	local opp = otherSide(side)
	local s = sideSign(opp)
	local tx = Util.clamp(ai.pos.X + (math.random() - 0.5) * 12, -12, 12)
	local tz = s * (4 + math.random() * 11)
	return Vector3.new(tx, 0.6, tz)
end

local function doHit(m, hitter, target, time)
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
	ball.vel = arcVelocity(ball.pos, target, time)

	if hitter.buff and hitter.buff.setPrecise and (target.Y > 5) then
		-- precise set: aim higher and steadier
		ball.vel = arcVelocity(ball.pos, target + Vector3.new(0, 2, 0), time + 0.1)
	end
end

local function doBlock(m, hitter, target)
	local ball = m.ball
	ball.vel = arcVelocity(ball.pos, target, 0.4)
	ball.lastTouchedBy = hitter.side
	ball.lastHitBy = hitter
	teamOf(m, hitter.side).touches = 0
end

local function pointFor(m, side)
	m.score[side] = m.score[side] + 1
	m.teamA.touches = 0
	m.teamB.touches = 0
	m.ball.inPlay = false

	if m.score[side] >= Config.TargetScore and (m.score[side] - m.score[otherSide(side)]) >= Config.WinBy then
		finishMatch(m, side)
		return
	end

	m.servingSide = side
	beginServe(m, side)
end

local function pointAgainst(m, side)
	pointFor(m, otherSide(side))
end

local function beginServe(m, side)
	m.servePhase = true
	m.ball.inPlay = false
	m.serveCharge = 0
	m.serveCharging = true

	local team = teamOf(m, side)
	local index = m.serveIndex[side]
	local hitter = team.hitters[index]
	m.serveHitter = hitter

	m.ball.pos = Vector3.new(hitter.pos.X, Config.BallRadius, sideSign(side) * (Config.CourtLength / 2 - 3))
	m.ball.vel = Vector3.new(0, 0, 0)
	m.ball.part.CFrame = CFrame.new(m.ball.pos)

	if hitter.kind == "ai" then
		task.delay(1.4, function()
			if m.servePhase and m.serveHitter == hitter then
				serve(m, hitter)
			end
		end)
	else
		notify(m.player, "Your serve — click to serve!")
		setFeed(m, "YOUR SERVE")
	end
end

local function serve(m, hitter)
	if not m.servePhase then
		return
	end
	m.servePhase = false
	m.serveCharging = false
	m.ball.inPlay = true
	m.ball.served = true

	local side = hitter.side
	local opp = otherSide(side)
	local s = sideSign(opp)
	local charge = Util.clamp(m.serveCharge, 0, 1)

	local tx = Util.clamp(hitter.pos.X + (math.random() - 0.5) * 8, -12, 12)
	local tz = s * (6 + charge * 18)
	local target = Vector3.new(tx, 0.6, tz)
	local time = 1.0 - charge * 0.4

	m.ball.vel = arcVelocity(m.ball.pos, target, time)
	m.ball.lastTouchedBy = side
	m.ball.lastHitBy = hitter
	m.teamA.touches = 0
	m.teamB.touches = 0

	if hitter.kind == "ai" then
		setFeed(m, hitter.style.name .. " serves")
	else
		setFeed(m, "You serve")
	end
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

	-- Rewards (A is the player's side).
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

	-- Return the player to the spawn area.
	local char = m.player.Character
	if char then
		pcall(function()
			char:PivotTo(CFrame.new(0, 3, -24))
		end)
	end
end

local function notify(player, text)
	if remotes and player and player.Parent then
		remotes.Notify:FireClient(player, text, "info")
	end
end

local function setFeed(m, text)
	m.feed = text
	m.feedUntil = os.clock() + 2
end

local function ballOnSide(pos, side)
	return (pos.Z < 0 and side == "A") or (pos.Z >= 0 and side == "B")
end

local function doAiHit(m, ai, side)
	local team = teamOf(m, side)
	local touches = team.touches
	local target
	local time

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
	end

	doHit(m, ai, target, time)
	ai.cooldown = 0.4
end

local function updateAi(m, dt)
	for _, team in ipairs({ m.teamA, m.teamB }) do
		for _, ai in ipairs(team.hitters) do
			if ai.kind == "ai" then
				ai.cooldown = ai.cooldown - dt
			end
		end
	end

	for _, side in ipairs({ "A", "B" }) do
		local team = teamOf(m, side)
		if m.ball.inPlay and not m.servePhase and ballOnSide(m.ball.pos, side) and team.touches < 3 then
			local best = nil
			for _, ai in ipairs(team.hitters) do
				if ai.kind == "ai" and ai.cooldown <= 0 then
					if best == nil or (ai.pos - m.ball.pos).Magnitude < (best.pos - m.ball.pos).Magnitude then
						best = ai
					end
				end
			end

			if best then
				local targetPos = Vector3.new(m.ball.pos.X, 0, m.ball.pos.Z - sideSign(side) * 3)
				moveAi(best, targetPos)

				if (best.pos - m.ball.pos).Magnitude < reachOf(best) then
					doAiHit(m, best, side)
				end
			end
		else
			for _, ai in ipairs(team.hitters) do
				if ai.kind == "ai" then
					moveAi(ai, ai.homePos)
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
		return
	end

	ball.vel = ball.vel - Vector3.new(0, Config.Gravity * dt, 0)
	local newPos = ball.pos + ball.vel * dt

	local crossed = (ball.pos.Z < 0 and newPos.Z >= 0) or (ball.pos.Z >= 0 and newPos.Z < 0)
	if crossed then
		if newPos.Y < Config.NetHeight - 0.3 then
			pointAgainst(m, ball.lastTouchedBy)
			return
		end
		local receiving = newPos.Z >= 0 and "B" or "A"

		-- Block resolution: a defender jumping at the net can reject the ball.
		local blocker = nil
		for _, h in ipairs(teamOf(m, receiving).hitters) do
			if h.blocking and os.clock() < (h.blockUntil or 0) then
				local pos = h.pos
				if math.abs(pos.X - newPos.X) < Config.BlockReachX and math.abs(pos.Z) < Config.BlockReachZ and newPos.Y < Config.NetHeight + 3 then
					blocker = h
				end
			end
		end
		if blocker then
			local opp = otherSide(receiving)
			local target = Vector3.new(Util.clamp(newPos.X, -12, 12), 0.6, sideSign(opp) * (3 + math.random() * 6))
			doBlock(m, blocker, target)
			setFeed(m, "BLOCK!")
			return
		end

		teamOf(m, receiving).touches = 0
	end

	ball.pos = newPos

	if ball.pos.Y <= Config.BallRadius then
		local landedSide = ball.pos.Z < 0 and "A" or "B"
		if ball.served and ball.lastTouchedBy == otherSide(landedSide) then
			setFeed(m, "ACE!")
		end
		pointFor(m, otherSide(landedSide))
		return
	end

	if math.abs(ball.pos.X) > Config.CourtWidth / 2 + 2 or math.abs(ball.pos.Z) > Config.CourtLength / 2 + 2 then
		pointAgainst(m, ball.lastTouchedBy)
		return
	end

	ball.part.CFrame = CFrame.new(ball.pos)
end

local function stepServeCharge(m, dt)
	if not m.servePhase or not m.serveCharging then
		return
	end
	local speed = 1.2
	m.serveCharge = m.serveCharge + dt * speed
	if m.serveCharge >= 1 then
		m.serveCharge = 1
		m.serveCharging = false
	end
end

local function stepBuffs(m, dt)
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
		local humanoid = char.Humanoid
		if boosted then
			humanoid.JumpPower = 55 * (hitter.buff.jumpMul or 1.6)
		else
			humanoid.JumpPower = 55
		end
	end
end

local function applySpecial(m, hitter)
	local style = hitter.style
	local name = style.special or style.ability or "power"
	local effect = SPECIAL_EFFECTS[name] or "power"
	local now = os.clock()

	if hitter.specialReadyAt and now < hitter.specialReadyAt then
		return
	end
	hitter.specialReadyAt = now + 10

	hitter.buff = { expires = now + 4 }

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
		hitter.buff.powerMul = 1.6
	elseif effect == "jump" then
		hitter.buff.jumpMul = 1.7
		applyJumpPower(hitter, true)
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
		hitter.buff.jumpMul = 1.25
		applyJumpPower(hitter, true)
	elseif effect == "extra" then
		hitter.buff.extraTouch = true
	end

	notify(m.player, "Special: " .. name)
	setFeed(m, name:upper())
end

local function tryPlayerHit(m, action, aimX, aimZ)
	local ball = m.ball
	if not m.active or m.over then
		return
	end

	-- Serving is handled by the serve remote.
	if m.servePhase then
		return
	end
	if not ball.inPlay then
		return
	end

	local hitter = m.playerHitter
	local char = m.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local rootPos = hrp.Position
	local ballPos = ball.pos

	-- Block attempt: near the net while the ball is on the opponent side.
	local nearNet = math.abs(rootPos.Z) < 4
	if nearNet and not ballOnSide(ballPos, hitter.side) then
		hitter.blocking = true
		hitter.blockUntil = os.clock() + 0.9
		return
	end

	if (ballPos - rootPos).Magnitude > reachOf(hitter) then
		return
	end

	local side = hitter.side
	local team = teamOf(m, side)

	-- If the ball is on the opponent side, don't allow a normal hit.
	if not ballOnSide(ballPos, side) then
		return
	end

	local target
	local time
	local isSet = (action == "set")
	local isSpike = false

	if not isSet then
		if ballPos.Y > rootPos.Y + 4.5 and math.abs(rootPos.Z) < 12 then
			isSpike = true
		elseif ballPos.Y > rootPos.Y + 2.5 then
			isSet = true
		end
	end

	if isSpike then
		local look = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.LookVector or Vector3.new(0, 0, 1)
		local opp = otherSide(side)
		local s = sideSign(opp)
		local tx = Util.clamp(ballPos.X + look.X * 12 + (aimX or 0), -12, 12)
		local tz = s * (3 + math.abs(aimZ or 0) * 0 + 4)
		target = Vector3.new(tx, 0.6, tz)
		time = 0.32 / powerOf(hitter)
	elseif isSet then
		local spiker = getSpiker(team)
		target = spiker.pos + Vector3.new(0, 10, -sideSign(side) * 3)
		time = 0.8
	else
		-- bump
		local setter = getSetter(team)
		target = setter.pos + Vector3.new(0, 5, 0)
		time = 0.85
		if hitter.buff and hitter.buff.receivePrecise then
			target = setter.pos + Vector3.new(0, 6, 0)
			time = 0.75
		end
	end

	doHit(m, hitter, target, time)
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
	target = Vector3.new(Util.clamp(target.X, -16, 16), hrp.Position.Y, Util.clamp(target.Z, -34, 34))
	pcall(function()
		char:PivotTo(CFrame.new(target))
	end)
	hitter.buff = hitter.buff or {}
	hitter.buff.reachMul = 1.4
	hitter.buff.expires = os.clock() + 0.6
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

	local ballPart = makePart({
		name = "Ball",
		size = Vector3.new(Config.BallRadius * 2, Config.BallRadius * 2, Config.BallRadius * 2),
		cframe = CFrame.new(0, Config.BallRadius, -20),
		color = Color3.fromRGB(255, 244, 214),
		material = Enum.Material.SmoothPlastic,
		shape = Enum.PartType.Ball,
		collide = false,
	}, folder)

	local equippedId = data.equipped or "hinto"
	local playerStyle = Config.getStyle(equippedId)

	-- AI teammate: a setter.
	local teammateStyle = Config.getStyle("kyamo")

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
	}

	local aiTeammate = buildAiHitter(teammateStyle, "A", "setter", Vector3.new(0, 0, -6), folder)
	local aiOpp1 = buildAiHitter(Config.getStyle("akari"), "B", "receiver", Vector3.new(-5, 0, 16), folder)
	local aiOpp2 = buildAiHitter(Config.getStyle("kyamo"), "B", "setter", Vector3.new(0, 0, 6), folder)

	local m = {
		player = player,
		folder = folder,
		active = true,
		over = false,
		playerHitter = playerHitter,
		teamA = { side = "A", hitters = { playerHitter, aiTeammate }, touches = 0 },
		teamB = { side = "B", hitters = { aiOpp1, aiOpp2 }, touches = 0 },
		ball = { part = ballPart, pos = Vector3.new(0, Config.BallRadius, -20), vel = Vector3.new(0, 0, 0), lastTouchedBy = "B", lastHitBy = nil, inPlay = false, served = false },
		score = { A = 0, B = 0 },
		servingSide = "A",
		serveIndex = { A = 1, B = 1 },
		servePhase = false,
		serveCharge = 0,
		serveCharging = false,
		serveHitter = nil,
		result = nil,
		rewards = nil,
		feed = "",
		feedUntil = 0,
	}

	matches[player] = m

	-- Teleport player to their home position.
	local char = player.Character
	if char then
		pcall(function()
			char:PivotTo(CFrame.new(-6, 3, -16))
		end)
	end

	notify(player, "Match started! Click to hit, E to set, F for special.")
	beginServe(m, "A")
end

function MatchService.init(remoteFolder)
	remotes = remoteFolder

	remotes.StartMatch.OnServerEvent:Connect(function(player)
		startMatch(player)
	end)

	remotes.Hit.OnServerEvent:Connect(function(player, action, aimX, aimZ)
		local m = matches[player]
		if m then
			tryPlayerHit(m, action, aimX, aimZ)
		end
	end)

	remotes.Serve.OnServerEvent:Connect(function(player)
		local m = matches[player]
		if m and m.servePhase and m.serveHitter == m.playerHitter then
			serve(m, m.playerHitter)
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
		local now = os.clock()
		for player, m in pairs(matches) do
			updatePlayerHitter(m)
			stepBuffs(m, dt)
			stepServeCharge(m, dt)
			updateAi(m, dt)
			stepBall(m, dt)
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
	local specialReady = not hitter.specialReadyAt or now >= hitter.specialReadyAt

	remotes.MatchState:FireClient(player, {
		active = m.active,
		over = m.over,
		scoreA = m.score.A,
		scoreB = m.score.B,
		touchesA = m.teamA.touches,
		touchesB = m.teamB.touches,
		servingSide = m.servingSide,
		servePhase = m.servePhase,
		serveCharge = m.serveCharge,
		yourServe = m.servePhase and m.serveHitter == hitter,
		feed = m.feed or "",
		specialReady = specialReady,
		result = m.result,
		rewards = m.rewards,
	})
end

function MatchService.endMatchFor(player)
	local m = matches[player]
	if m then
		matches[player] = nil
		m.folder:Destroy()
	end
end

return MatchService
