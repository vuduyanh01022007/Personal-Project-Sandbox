# Fix Code Review Findings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix all 20 findings from the 2026-12-08 CodeRabbit review of the Skyline flight/city project (6 major, 14 minor), keeping `./tests/run.sh` green.

**Architecture:** Server keeps authority (speed cap enforced on instantaneous velocity, flight grant/deny published over a new `FlightState` remote). Client controller reconciles against the grant, fixes input/landing edge cases, and owns a recovering `FlightBody` so two bodies never write the same joints. Tunables move into `src/shared/Config` per project convention; `CityBuilder` gains a `CityConfig` module that the headless test harness learns to inject.

**Tech Stack:** Roblox Luau (Rojo-synced), plain `luau` CLI test suite (`tests/run.sh`), CodeRabbit CLI for verification.

**Findings map (review IDs):**
- Major: speed cap (#1), grant-before-fly (#2), air-charge softlock (#3), dual FlightBody (#4), AvatarService load failure (#5)
- Minor: launch direction (#6), CanCollide probes (#7), notch shock settings (#8), stale ground sample (#9), stage-2 second front (#10), landmark cell/tower overlap (#11), landmark shaft gap (#12), un-published transitions (#13), spec infinity axes (#14), spec oversized ground (#15), text entry (#16)
- Style/config: #17–#20 (CityBuilder, FlightController, FlightService, FlightBody tunables → Config)

**Verification notes:** Only `src/shared/Utils`, `src/shared/Config/BodyPoses`, and `CityBuilder`/`TreeModels` are covered by `./tests/run.sh`. Client controllers, FlightService, and AvatarService are verified by a green test suite (no regressions) plus a final CodeRabbit re-review; Studio playtesting is listed where behavior can only be confirmed in-game.

---

### Task 1: Add new tunables to FlightConfig (prerequisite for tasks 3–6)

**Files:**
- Modify: `src/shared/Config/FlightConfig.luau`

- [ ] **Step 1: Add server-guard and grant-timeout settings** after `FlightConfig.HardSpeedCap = 1100`:

```lua
-- Server movement guard (FlightService): samples every GuardInterval and
-- accepts displacement up to HardSpeedCap * SpeedTolerance * elapsed + GuardSlack.
FlightConfig.GuardInterval = 0.12
FlightConfig.SpeedTolerance = 1.12
FlightConfig.GuardSlack = 12
-- Seconds the client waits for a server flight grant before giving up.
FlightConfig.FlightGrantTimeout = 5
```

- [ ] **Step 2: Add movement/landing tunables.** After `FlightConfig.GroundChargeDriftSpeed = 0`:

```lua
-- S only moves the body back below this speed (studs/s); above it, S brakes.
FlightConfig.BackwardSpeedLimit = 8
```

In the Landing section, after `FlightConfig.LandSpeed = 24`:

```lua
-- Touchdown needs a descent faster than this (studs/s), or the humanoid in
-- the Landed state.
FlightConfig.LandDescentSpeed = 6
```

In the Ground launch section, after `FlightConfig.GroundLaunchPitch = math.rad(18)`:

```lua
-- A ground charge sinks the hips through a height spring toward the crouch:
-- gain per second, clamped to this many studs/s.
FlightConfig.CrouchSpringGain = 12
FlightConfig.CrouchSpringMax = 20
```

- [ ] **Step 3: Add notch shock-front settings** inside `FlightConfig.Vfx`, before `NotchShake = 0.25,`:

```lua
	-- Breaking the charge notch sends a smaller, shorter-lived wave than a boom.
	NotchShockSpeed = 160,
	NotchShockLifetime = 0.2,
```

- [ ] **Step 4: Run tests** — the runner extracts numeric `FlightConfig.X = n` lines into `ConfigNumbers.luau`; confirm nothing breaks.

Run: `./tests/run.sh`
Expected: all specs pass (values are additive; no consumer reads them yet).

- [ ] **Step 5: Commit**

```bash
git add src/shared/Config/FlightConfig.luau
git commit -m "feat: add guard, landing, crouch, and notch tunables to FlightConfig"
```

---

### Task 2: Publish flight transitions and enforce the velocity cap on the server (findings #1, #13, #17)

**Files:**
- Modify: `src/shared/Net.luau` (EVENTS table)
- Modify: `src/server/Services/FlightService.luau`

- [ ] **Step 1: Add the FlightState event** in `src/shared/Net.luau`, inside `EVENTS`, after the `Toast = "Toast",` line:

```lua
	-- Server -> all clients: accepted flight-state transitions, so everyone
	-- reconciles against the server's authority.
	FlightState = "FlightState",
```

- [ ] **Step 2: Remove the local tolerance constant** in `FlightService.luau`. Delete the line:

```lua
local SPEED_TOLERANCE = 1.12
```

- [ ] **Step 3: Publish accepted transitions** at the end of `setFlying`, after the `local root = getRoot(player)` block (keep the block, append after it):

```lua
	-- Everyone reconciles against this; duplicates are already suppressed
	-- because onFlightRequest returns early when state is unchanged.
	Net.fireAll(Net.Events.FlightState, player.UserId, flying)
```

- [ ] **Step 4: Publish explicit denials** in `onFlightRequest`. Replace:

```lua
	if wanted then
		local humanoid = getHumanoid(player)
		if humanoid then
			local state = humanoid:GetState()
			if state == Enum.HumanoidStateType.Dead then
				return
			end
		end
	end
```

with:

```lua
	if wanted then
		local humanoid = getHumanoid(player)
		if not isAlive(player) or (humanoid and humanoid:GetState() == Enum.HumanoidStateType.Dead) then
			-- Deny explicitly so a waiting client can clear its pending state.
			Net.fireClient(player, Net.Events.FlightState, player.UserId, false)
			return
		end
	end
```

- [ ] **Step 5: Enforce the instantaneous speed cap and read config** in `guardMovement`. Replace:

```lua
		local now = os.clock()
		local elapsed = now - record.LastCheck
		if elapsed < 0.12 then
			continue
		end

		local travelled = (root.Position - record.LastPosition).Magnitude
		local allowed = FlightConfig.HardSpeedCap * SPEED_TOLERANCE * elapsed + 12
```

with:

```lua
		-- Instantaneous speed cap. The displacement check below catches
		-- teleports, but without this a client could hold a speed just above
		-- the cap and pass every averaged sample forever.
		local velocity = root.AssemblyLinearVelocity
		if velocity.Magnitude > FlightConfig.HardSpeedCap then
			root.AssemblyLinearVelocity = velocity.Unit * FlightConfig.HardSpeedCap
		end

		local now = os.clock()
		local elapsed = now - record.LastCheck
		if elapsed < FlightConfig.GuardInterval then
			continue
		end

		local travelled = (root.Position - record.LastPosition).Magnitude
		local allowed = FlightConfig.HardSpeedCap * FlightConfig.SpeedTolerance * elapsed + FlightConfig.GuardSlack
```

- [ ] **Step 6: Run tests** (no regressions; these files are not covered by the suite but must not break the build).

Run: `./tests/run.sh`
Expected: all specs pass.

- [ ] **Step 7: Commit**

```bash
git add src/shared/Net.luau src/server/Services/FlightService.luau
git commit -m "feat: enforce server velocity cap and publish flight transitions"
```

---

### Task 3: Client waits for the server grant before flying (finding #2)

**Files:**
- Modify: `src/client/Controllers/FlightController.luau`

- [ ] **Step 1: Add pending-flight state.** After the line `local launchingFromGround = false`, add:

```lua
-- Flight only begins when the server grants it; movement stays grounded
-- while the request is pending.
local flightPending = false
local pendingSince = 0
-- Set by releaseCharge so the pitched launch direction survives the release
-- frame; camera steering resumes on the next frame.
local steerLock = false
-- A FlightBody recovering from a landing. Kept so it can be destroyed before
-- a new attach instead of both writing the same joints.
local recoveringBody: FlightBody.Handle? = nil
```

- [ ] **Step 2: Add `requestFlight`** directly above `toggleFlight`:

```lua
-- The server owns flight permission: send the request and stay grounded
-- until the FlightState grant arrives.
local function requestFlight()
	if flying or flightPending then
		return
	end
	if not humanoid or not root then
		return
	end
	if humanoid.Health <= 0 then
		return
	end
	flightPending = true
	pendingSince = os.clock()
	Net.fireServer(Net.Events.FlightRequest, true)
end
```

- [ ] **Step 3: Rework `toggleFlight`.** Replace:

```lua
local function toggleFlight()
	if flying then
		stopFlight(false)
	else
		startFlight(false)
	end
end
```

with:

```lua
local function toggleFlight()
	if flying then
		stopFlight(false)
	elseif flightPending then
		-- Cancel before the server grants anything.
		flightPending = false
	else
		requestFlight()
	end
end
```

- [ ] **Step 4: Reconcile grants in `FlightController.start`.** Inside `FlightController.start`, after the `Net.on(Net.Events.Toast, ...)` block (still inside `start`), add:

```lua
	Net.on(Net.Events.FlightState, function(userId: number, isFlying: boolean)
		if userId ~= player.UserId or not flightPending then
			return
		end
		flightPending = false
		if isFlying then
			startFlight(false)
		end
	end)
```

- [ ] **Step 5: Add the grant timeout** in the `RenderStepped` handler inside `FlightController.start`. Replace:

```lua
	RunService.RenderStepped:Connect(function(dt)
		boomCooldown = math.max(0, boomCooldown - dt)
		updateGroundCharge(dt)
		updateFlight(dt)
		restoreCamera(dt)
	end)
```

with:

```lua
	RunService.RenderStepped:Connect(function(dt)
		boomCooldown = math.max(0, boomCooldown - dt)
		if flightPending and os.clock() - pendingSince > FlightConfig.FlightGrantTimeout then
			flightPending = false
		end
		updateGroundCharge(dt)
		updateFlight(dt)
		restoreCamera(dt)
	end)
```

- [ ] **Step 6: Clear pending state on respawn** in `bindCharacter`. After the line `stopFlight(false)`, add:

```lua
	if recoveringBody then
		recoveringBody.destroy()
		recoveringBody = nil
	end
	flightPending = false
	steerLock = false
```

- [ ] **Step 7: Run tests.**

Run: `./tests/run.sh`
Expected: all specs pass.

- [ ] **Step 8: Studio verification (manual, optional now).** Play → press F: character only takes off after the server publishes `FlightState`. Kill the server grant (e.g., temporarily deny) → no takeoff, HUD prompt stays.

- [ ] **Step 9: Commit**

```bash
git add src/client/Controllers/FlightController.luau
git commit -m "feat: client flight starts only on server grant"
```

---

### Task 4: Fix FlightController input, landing, and direction bugs (findings #3, #6, #7, #16, #18)

**Files:**
- Modify: `src/client/Controllers/FlightController.luau`

- [ ] **Step 1: Make both ground probes collision-aware.** In `probeGround`, after `params.IgnoreWater = true`, add:

```lua
	params.RespectCanCollide = true
```

In `shouldLand`, after its `params.IgnoreWater = true`, add:

```lua
	params.RespectCanCollide = true
```

- [ ] **Step 2: Use the config descent threshold** in `shouldLand`. Replace:

```lua
	return root.AssemblyLinearVelocity.Y < -6
		or (humanoid ~= nil and humanoid:GetState() == Enum.HumanoidStateType.Landed)
```

with:

```lua
	return root.AssemblyLinearVelocity.Y < -FlightConfig.LandDescentSpeed
		or (humanoid ~= nil and humanoid:GetState() == Enum.HumanoidStateType.Landed)
```

- [ ] **Step 3: Replace the backward-speed local** with config. Delete:

```lua
local BACKWARD_SPEED_LIMIT = 8
```

and in `stepLateral` replace `speed < BACKWARD_SPEED_LIMIT` with `speed < FlightConfig.BackwardSpeedLimit`.

- [ ] **Step 4: Use config in the ground-charge crouch spring** in `updateFlight`. Replace:

```lua
		velocity = Vector3.new(0, math.clamp((targetY - root.Position.Y) * 12, -20, 20), 0)
```

with:

```lua
		velocity = Vector3.new(
			0,
			math.clamp(
				(targetY - root.Position.Y) * FlightConfig.CrouchSpringGain,
				-FlightConfig.CrouchSpringMax,
				FlightConfig.CrouchSpringMax
			),
			0
		)
```

- [ ] **Step 5: Keep touchdown detection alive during air charges.** In `updateFlight`, replace the final block:

```lua
	-- A charge in place should not count as landing, or a ground charge would
	-- cancel itself before it can fill.
	if state ~= "Charge" and flightTime > FlightConfig.LandGrace and shouldLand() then
		stopFlight(true)
	end
```

with:

```lua
	-- A charge planted on the ground should not count as landing, or a ground
	-- charge would cancel itself before it can fill. A charge in the air is
	-- free to land: it meets the normal touchdown conditions like any flight.
	local chargingInPlace = state == "Charge" and launchingFromGround
	if not chargingInPlace and flightTime > FlightConfig.LandGrace and shouldLand() then
		stopFlight(true)
	end
```

- [ ] **Step 6: Suspend flight input during text entry and preserve the pitched launch direction.** In `updateFlight`, replace:

```lua
	local lookDirection = camera.CFrame.LookVector
	local keys = readKeys()
	updateState(dt, lookDirection, keys)
	stepSpeed(dt, keys)
	stepLateral(dt, keys, lookDirection)

	-- Flying, dashing, and charging follow the camera. Hovering keeps the last
	-- direction so the character glides to a stop along its path.
	if state ~= "Hover" then
		travelDirection = lookDirection
	end

	local ground = probeGround(root, humanoid)
```

with:

```lua
	-- Probe the ground before effects so a launch or boom on this frame uses
	-- the current sample instead of last frame's.
	local ground = probeGround(root, humanoid)

	local lookDirection = camera.CFrame.LookVector
	-- While a text box has focus, flight input is suspended: typing W in chat
	-- must not accelerate the character. A charge in progress is cancelled
	-- without launching.
	local keys: Keys
	if UserInputService:GetFocusedTextBox() ~= nil then
		if state == "Charge" then
			charge = 0
			setState("Hover")
		end
		keys = { forward = false, back = false, left = false, right = false, charge = false }
	else
		keys = readKeys()
	end

	updateState(dt, lookDirection, keys, ground)
	stepSpeed(dt, keys, ground)
	stepLateral(dt, keys, lookDirection)

	-- Flying, dashing, and charging follow the camera. Hovering keeps the last
	-- direction so the character glides to a stop along its path. The frame
	-- that released a charge keeps the pitched launch direction instead.
	if state ~= "Hover" and not steerLock then
		travelDirection = lookDirection
	end
	steerLock = false
```

Note: the old `local ground = probeGround(root, humanoid)` line is removed here; every later use of `ground` in `updateFlight` now refers to the sample taken at the top.

- [ ] **Step 7: Thread the ground sample and steer lock through the state machine.** Change the `updateState` signature and its release call. Replace:

```lua
local function updateState(dt: number, lookDirection: Vector3, keys: Keys)
```

with:

```lua
local function updateState(dt: number, lookDirection: Vector3, keys: Keys, ground: Ground)
```

and inside it replace `releaseCharge(lookDirection)` with `releaseCharge(lookDirection, ground)`.

- [ ] **Step 8: Update `releaseCharge`** to accept and forward the ground sample and lock steering. Replace its signature line:

```lua
local function releaseCharge(direction: Vector3)
```

with:

```lua
local function releaseCharge(direction: Vector3, ground: Ground)
```

Then replace the effect call inside it:

```lua
	if vfx then
		vfx.launch(direction, outcome.speed, grounded, releasedCharge)
	end
```

with:

```lua
	if vfx then
		vfx.launch(direction, outcome.speed, grounded, releasedCharge, ground)
	end
	-- Keep the direction releaseCharge chose (pitched for a ground launch)
	-- for this frame; camera steering resumes on the next one.
	steerLock = true
```

- [ ] **Step 9: Thread the ground sample through `stepSpeed` / `fireSonicBoom`.** Replace:

```lua
local function fireSonicBoom()
	boomFovTime = FlightConfig.BoomFovDuration
	boomFovPunch = if boomStage == 2 then FlightConfig.BoomFovPunchTwo else FlightConfig.BoomFovPunch
	if vfx then
		vfx.sonicBoom(travelDirection, boomStage)
	end
end

local function stepSpeed(dt: number, keys: Keys)
```

with:

```lua
local function fireSonicBoom(ground: Ground)
	boomFovTime = FlightConfig.BoomFovDuration
	boomFovPunch = if boomStage == 2 then FlightConfig.BoomFovPunchTwo else FlightConfig.BoomFovPunch
	if vfx then
		vfx.sonicBoom(travelDirection, boomStage, ground)
	end
end

local function stepSpeed(dt: number, keys: Keys, ground: Ground)
```

and inside `stepSpeed` replace `fireSonicBoom()` with `fireSonicBoom(ground)`.

- [ ] **Step 10: Keep FlightBody ownership through landing recovery** (finding #4). In `startFlight`, at the very top (before `if flying then`), add:

```lua
	if recoveringBody then
		-- The recovering body still writes the same joints; end it before a
		-- new one attaches.
		recoveringBody.destroy()
		recoveringBody = nil
	end
```

And in `startFlight`'s reset block (where `takeoffAssistActive` and friends are reset), add `steerLock = false` next to `boomPending = false`.

In `stopFlight`, replace:

```lua
	if body then
		if landed then
			body.land(impactSpeed)
		else
			body.destroy()
		end
		body = nil
	end
```

with:

```lua
	if body then
		if landed then
			body.land(impactSpeed)
			-- The body owns its own recovery; keep the handle so a new flight
			-- can destroy it before attaching another one.
			recoveringBody = body
		else
			body.destroy()
		end
		body = nil
	end
```

- [ ] **Step 11: Run tests.**

Run: `./tests/run.sh`
Expected: all specs pass.

- [ ] **Step 12: Commit**

```bash
git add src/client/Controllers/FlightController.luau
git commit -m "fix: landing probes, text input, air-charge landing, launch direction, body ownership"
```

---

### Task 5: FlightVfx fixes — notch wave, ground sample, stage-two front (findings #8, #9, #10)

**Files:**
- Modify: `src/client/Controllers/FlightVfx.luau`

- [ ] **Step 1: Extend the Config type.** In the `Config` type in `FlightVfx.luau`, after `NotchShake: number,` add:

```lua
	NotchShockSpeed: number,
	NotchShockLifetime: number,
```

- [ ] **Step 2: Add the GroundSample type and update Handle signatures.** After the `Signals` type, add:

```lua
-- A ground reading taken at the moment an effect fires, so delayed callbacks
-- keep the event's sample instead of a stale or resampled one.
export type GroundSample = {
	altitude: number,
	position: Vector3?,
	color: Color3,
}
```

In the `Handle` type, replace:

```lua
	launch: (direction: Vector3, speed: number, grounded: boolean, charge: number) -> (),
	sonicBoom: (direction: Vector3, stage: number) -> (),
```

with:

```lua
	launch: (direction: Vector3, speed: number, grounded: boolean, charge: number, ground: GroundSample?) -> (),
	sonicBoom: (direction: Vector3, stage: number, ground: GroundSample?) -> (),
```

- [ ] **Step 3: Parameterize `shockFront`.** Replace the signature and the two usage lines inside it. Signature:

```lua
local function shockFront(config: Config, follow: BasePart, direction: Vector3, color: Color3)
```

becomes:

```lua
local function shockFront(
	config: Config,
	follow: BasePart,
	direction: Vector3,
	color: Color3,
	lifetime: number?,
	waveSpeed: number?
)
```

Directly after the `local start = os.clock()` line, add:

```lua
	local span = lifetime or config.ShockLifetime
	local wave = waveSpeed or config.SoundSpeed
```

Then replace `if age >= config.ShockLifetime or not follow.Parent then` with `if age >= span or not follow.Parent then`, replace `local progress = age / config.ShockLifetime` with `local progress = age / span`, and replace `local radius = 4 + config.SoundSpeed * age` with `local radius = 4 + wave * age`.

- [ ] **Step 4: Give the notch its own wave** in `notchBreak`. Replace:

```lua
			shockFront(config, rootPart, direction, config.Vapour)
			startShake(config.NotchShake, 0.2)
```

with:

```lua
			shockFront(config, rootPart, direction, config.Vapour, config.NotchShockLifetime, config.NotchShockSpeed)
			startShake(config.NotchShake, 0.2)
```

- [ ] **Step 5: Add the ground-pick helper.** Inside `FlightVfx.attach`, after the `dustColor` function, add:

```lua
	-- Prefer the event's own ground sample; fall back to the last frame's.
	local function groundOf(ground: GroundSample?, signals: Signals?)
		if ground then
			return ground.altitude, ground.position, ground.color
		end
		if signals then
			return signals.altitude, signals.groundPosition, signals.groundColor
		end
		return nil, nil, nil
	end
```

- [ ] **Step 6: Use the passed ground sample in `launch`.** Replace the opening of `launch`:

```lua
		launch = function(direction: Vector3, speed: number, grounded: boolean, charge: number)
			if not alive then
				return
			end
			local signals = latest
			local position = rootPart.Position
			local nearGround = signals ~= nil and signals.altitude < config.GroundDustHeight
			local color = if signals and nearGround then dustColor(signals) else config.Vapour
```

with:

```lua
		launch = function(
			direction: Vector3,
			speed: number,
			grounded: boolean,
			charge: number,
			sample: GroundSample?
		)
			if not alive then
				return
			end
			local altitude, gpos, gcolor = groundOf(sample, latest)
			local position = rootPart.Position
			local nearGround = altitude ~= nil and altitude < config.GroundDustHeight
			local color = if nearGround and gcolor then gcolor:Lerp(config.DustGrey, config.DustGreyMix) else config.Vapour
```

and replace the ground-effects block at the end of `launch`:

```lua
			local ground = signals and signals.groundPosition
			if grounded and signals and ground then
				dustRing(config, ground, dustColor(signals), math.floor(10 + 40 * charge), NumberRange.new(18, 38), 2)
				debris(config, ground, signals.groundColor, math.floor(config.MaxDebris * charge + 0.5), 55)
				startShake(0.25 * charge, 0.25)
			end
```

with:

```lua
			if grounded and altitude and gpos and gcolor then
				dustRing(config, gpos, gcolor:Lerp(config.DustGrey, config.DustGreyMix), math.floor(10 + 40 * charge), NumberRange.new(18, 38), 2)
				debris(config, gpos, gcolor, math.floor(config.MaxDebris * charge + 0.5), 55)
				startShake(0.25 * charge, 0.25)
			end
```

- [ ] **Step 7: Fix `sonicBoom`** — signature, stage-two front survival, and captured ground sample. Replace:

```lua
		sonicBoom = function(direction: Vector3, stage: number)
			if not alive then
				return
			end
			local position = rootPart.Position
			shockFront(config, rootPart, direction, config.Vapour)
			if stage >= 2 then
				task.delay(0.12, function()
					if alive then
						shockFront(config, rootPart, direction, config.Vapour)
					end
				end)
			end
```

with:

```lua
		sonicBoom = function(direction: Vector3, stage: number, sample: GroundSample?)
			if not alive then
				return
			end
			local position = rootPart.Position
			shockFront(config, rootPart, direction, config.Vapour)
			if stage >= 2 then
				task.delay(0.12, function()
					-- The second front belongs to the one-shot effect: flight
					-- teardown must not cancel it, it only needs the body.
					if rootPart.Parent then
						shockFront(config, rootPart, direction, config.Vapour)
					end
				end)
			end
```

Then replace the ground-dust block inside `sonicBoom`:

```lua
			-- The pressure wave reaches the ground after travelling down at
			-- sound speed.
			local signals = latest
			local ground = signals and signals.groundPosition
			if signals and ground and signals.altitude < config.BoomGroundHeight then
				local color = dustColor(signals)
				task.delay(math.max(signals.altitude, 0) / config.SoundSpeed, function()
					dustRing(config, ground, color, 30, NumberRange.new(30, 50), 4)
				end)
			end
```

with:

```lua
			-- The pressure wave reaches the ground after travelling down at
			-- sound speed. The event's own ground sample is kept for the delay.
			local altitude, gpos, gcolor = groundOf(sample, latest)
			if altitude and gpos and gcolor and altitude < config.BoomGroundHeight then
				local color = gcolor:Lerp(config.DustGrey, config.DustGreyMix)
				task.delay(math.max(altitude, 0) / config.SoundSpeed, function()
					dustRing(config, gpos, color, 30, NumberRange.new(30, 50), 4)
				end)
			end
```

- [ ] **Step 8: Run tests.**

Run: `./tests/run.sh`
Expected: all specs pass.

- [ ] **Step 9: Commit**

```bash
git add src/client/Controllers/FlightVfx.luau
git commit -m "fix: notch shockwave, event-time ground samples, stage-two front survival"
```

---

### Task 6: Move landing pose tuning into BodyPoses (finding #20 / style #14)

**Files:**
- Modify: `src/shared/Config/BodyPoses.luau`
- Modify: `src/client/Controllers/FlightBody.luau`

- [ ] **Step 1: Add the landing constants** in `BodyPoses.Reaction`, after `LandArmAbduct = 25,`:

```lua
	-- Landing pose shaping: shoulder and elbow flex in degrees, hip abduction
	-- in degrees, and how neck and ankle follow the knee flexion. The impact
	-- impulse drives the knees with this gain.
	LandArmFlex = 20,
	LandElbowFlex = 30,
	LandHipAbduct = 4,
	LandNeckShare = 0.15,
	LandAnkleShare = 0.3,
	LandKneeImpulseGain = 8,
```

- [ ] **Step 2: Use them in `FlightBody.land`.** Replace the pose table:

```lua
			landingPose = {
				Waist = { flex = knee * R.LandWaistShare, abduct = 0, twist = 0 },
				Neck = { flex = -knee * 0.15, abduct = 0, twist = 0 },
				RightShoulder = { flex = 20, abduct = R.LandArmAbduct, twist = 0 },
				LeftShoulder = { flex = 20, abduct = R.LandArmAbduct, twist = 0 },
				RightElbow = { flex = 30, abduct = 0, twist = 0 },
				LeftElbow = { flex = 30, abduct = 0, twist = 0 },
				RightHip = { flex = hip, abduct = 4, twist = 0 },
				LeftHip = { flex = hip, abduct = 4, twist = 0 },
				RightKnee = { flex = knee, abduct = 0, twist = 0 },
				LeftKnee = { flex = knee, abduct = 0, twist = 0 },
				RightAnkle = { flex = -knee * 0.3, abduct = 0, twist = 0 },
				LeftAnkle = { flex = -knee * 0.3, abduct = 0, twist = 0 },
				["Right Shoulder"] = { flex = 20, abduct = 0, twist = 0 },
				["Left Shoulder"] = { flex = 20, abduct = 0, twist = 0 },
				["Right Hip"] = { flex = hip, abduct = 0, twist = 0 },
				["Left Hip"] = { flex = hip, abduct = 0, twist = 0 },
			}
```

with:

```lua
			landingPose = {
				Waist = { flex = knee * R.LandWaistShare, abduct = 0, twist = 0 },
				Neck = { flex = -knee * R.LandNeckShare, abduct = 0, twist = 0 },
				RightShoulder = { flex = R.LandArmFlex, abduct = R.LandArmAbduct, twist = 0 },
				LeftShoulder = { flex = R.LandArmFlex, abduct = R.LandArmAbduct, twist = 0 },
				RightElbow = { flex = R.LandElbowFlex, abduct = 0, twist = 0 },
				LeftElbow = { flex = R.LandElbowFlex, abduct = 0, twist = 0 },
				RightHip = { flex = hip, abduct = R.LandHipAbduct, twist = 0 },
				LeftHip = { flex = hip, abduct = R.LandHipAbduct, twist = 0 },
				RightKnee = { flex = knee, abduct = 0, twist = 0 },
				LeftKnee = { flex = knee, abduct = 0, twist = 0 },
				RightAnkle = { flex = -knee * R.LandAnkleShare, abduct = 0, twist = 0 },
				LeftAnkle = { flex = -knee * R.LandAnkleShare, abduct = 0, twist = 0 },
				["Right Shoulder"] = { flex = R.LandArmFlex, abduct = 0, twist = 0 },
				["Left Shoulder"] = { flex = R.LandArmFlex, abduct = 0, twist = 0 },
				["Right Hip"] = { flex = hip, abduct = 0, twist = 0 },
				["Left Hip"] = { flex = hip, abduct = 0, twist = 0 },
			}
```

and replace the impulse loop:

```lua
			for _, joint in joints do
				if joint.kind == "Knee" then
					joint.flex.velocity += knee * 8
				end
			end
```

with:

```lua
			for _, joint in joints do
				if joint.kind == "Knee" then
					joint.flex.velocity += knee * R.LandKneeImpulseGain
				end
			end
```

- [ ] **Step 3: Run tests** (BodyPoses is copied into the test dir; the new fields must not break the copy or any spec).

Run: `./tests/run.sh`
Expected: all specs pass.

- [ ] **Step 4: Commit**

```bash
git add src/shared/Config/BodyPoses.luau src/client/Controllers/FlightBody.luau
git commit -m "refactor: move landing pose tuning into BodyPoses"
```

---

### Task 7: Recover from character load failures in AvatarService (finding #5)

**Files:**
- Modify: `src/server/Services/AvatarService.luau`

- [ ] **Step 1: Add the attempt limit** after `FALLBACK_SKIN`:

```lua
-- Transient load failures are retried with a linear backoff.
local LOAD_ATTEMPTS = 3
```

- [ ] **Step 2: Protect and retry the load.** Replace:

```lua
spawnCharacter = function(player: Player)
	local description = buildDescription(player.UserId)
	player:LoadCharacterWithHumanoidDescriptionAsync(description)
end
```

with:

```lua
local function hasUsableCharacter(player: Player): boolean
	local character = player.Character
	return character ~= nil and character:FindFirstChildOfClass("Humanoid") ~= nil
end

spawnCharacter = function(player: Player)
	task.spawn(function()
		local description = buildDescription(player.UserId)
		for attempt = 1, LOAD_ATTEMPTS do
			if not player.Parent then
				return
			end
			if hasUsableCharacter(player) then
				return
			end
			local ok = pcall(function()
				player:LoadCharacterWithHumanoidDescriptionAsync(description)
			end)
			if ok and hasUsableCharacter(player) then
				return
			end
			task.wait(attempt)
		end
		warn(`[AvatarService] character load failed for {player.Name} after {LOAD_ATTEMPTS} attempts`)
	end)
end
```

- [ ] **Step 3: Run tests.**

Run: `./tests/run.sh`
Expected: all specs pass.

- [ ] **Step 4: Commit**

```bash
git add src/server/Services/AvatarService.luau
git commit -m "fix: retry transient character load failures in AvatarService"
```

---

### Task 8: Harden the world-generation spec (findings #14, #15)

**Files:**
- Modify: `tests/WorldGeneration.spec.luau`

- [ ] **Step 1: Check all three axes for NaN and infinity.** Replace:

```lua
	for _, part in parts do
		local p = part.Position
		if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z then
			nonFinite += 1
		end
		if p.Y == math.huge or p.Y == -math.huge then
			nonFinite += 1
		end
```

with:

```lua
	for _, part in parts do
		local p = part.Position
		local finite = p.X == p.X and p.Y == p.Y and p.Z == p.Z
			and p.X ~= math.huge and p.X ~= -math.huge
			and p.Y ~= math.huge and p.Y ~= -math.huge
			and p.Z ~= math.huge and p.Z ~= -math.huge
		if not finite then
			nonFinite += 1
		end
```

- [ ] **Step 2: Count oversized ground tiles separately.** In the ground loop, replace:

```lua
		if size.X > 2048 or size.Z > 2048 then
			nonFinite += 1
		end
	end
end
check("ground is tiled, not one oversized part", groundTiles > 1, `{groundTiles} tiles`)
check("ground reaches well past the city", groundReach > 4000, `reach {groundReach}`)
```

with:

```lua
		if size.X > 2048 or size.Z > 2048 then
			oversizedGround += 1
		end
	end
end
check("ground is tiled, not one oversized part", groundTiles > 1, `{groundTiles} tiles`)
check("no ground tile exceeds the Roblox size cap", oversizedGround == 0, `{oversizedGround} oversized tiles`)
check("ground reaches well past the city", groundReach > 4000, `reach {groundReach}`)
```

and declare the counter next to `local groundTiles = 0`:

```lua
local oversizedGround = 0
```

- [ ] **Step 3: Run tests.**

Run: `./tests/run.sh`
Expected: `WorldGeneration.spec` passes — the current generator produces finite, correctly sized tiles, so the hardened checks pass on real output (these are regression guards, not failing tests).

- [ ] **Step 4: Commit**

```bash
git add tests/WorldGeneration.spec.luau
git commit -m "test: check infinity on all axes and count oversized ground tiles separately"
```

---

### Task 9: Extract CityConfig and fix the landmark (findings #11, #12, #17 / style #17) — TDD

**Files:**
- Modify: `tests/WorldGeneration.spec.luau` (new failing checks first)
- Create: `src/shared/Config/CityConfig.luau`
- Modify: `src/server/Services/CityBuilder.luau`
- Modify: `tests/wrap_modules.py`
- Modify: `tests/run.sh`

- [ ] **Step 1: Write the failing checks.** In `tests/WorldGeneration.spec.luau`, after the "spawn plaza is clear of towers" check block, add:

```lua
-- The landmark owns cell (0, -2): no towers or trees may grow in it, and its
-- shaft must stand on its base (base top is at Y 10).
local landmarkParts: { [any]: boolean } = {}
local shaftMinY = math.huge
for _, child in world:GetDescendants() do
	if child.Name == "Landmark" then
		for _, part in child:GetDescendants() do
			landmarkParts[part] = true
			if part:GetAttribute("StructureKind") == "Shaft" then
				shaftMinY = math.min(shaftMinY, part.Position.Y - part.Size.Y * 0.5)
			end
		end
	end
end

local CELL = 130 -- BlockSize 96 + StreetWidth 34
local cellHalf = CELL * 0.5
local landmarkCenterZ = -CELL * 2
local landmarkIntruders = 0
for _, part in parts do
	if not landmarkParts[part] then
		local p = part.Position
		if p.Y > 12
			and math.abs(p.X) < cellHalf + part.Size.X * 0.5
			and math.abs(p.Z - landmarkCenterZ) < cellHalf + part.Size.Z * 0.5 then
			landmarkIntruders += 1
		end
	end
end
check("landmark cell is free of towers and trees", landmarkIntruders == 0, `{landmarkIntruders} intruding parts`)
check("landmark shaft connects to its base", shaftMinY <= 11, `shaft bottom at Y {shaftMinY}`)
```

Note: tower shafts also carry `StructureKind = "Shaft"`, so the shaft-bottom check only scans parts inside the `Landmark` model — that is why it is collected in the same loop.

- [ ] **Step 2: Run tests to verify they fail.**

Run: `./tests/run.sh`
Expected: FAIL — `landmark cell is free of towers and trees: N intruding parts` and `landmark shaft connects to its base: shaft bottom at Y 50`.

- [ ] **Step 3: Create `src/shared/Config/CityConfig.luau`:**

```lua
--!strict
-- World layout tuning for the procedural skyline. Everything that shapes the
-- generated city lives here so tuning never requires editing the generator.

local CityConfig = {}

CityConfig.BlockSize = 96
CityConfig.StreetWidth = 34
-- Cells from the centre in each direction.
CityConfig.GridExtent = 4
-- Fixed seed: every server generates an identical city.
CityConfig.Seed = 20261207
-- Street trees are planted on this share of corners.
CityConfig.TreeChance = 0.45
-- Some blocks also get a shorter companion tower at this probability.
CityConfig.CompanionChance = 0.34

return CityConfig
```

Rojo maps `src/shared` wholesale, so the new file syncs automatically; no `default.project.json` change is needed.

- [ ] **Step 4: Update the test harness to inject CityConfig.** In `tests/wrap_modules.py`, replace the CityBuilder branch:

```python
    if "CityBuilder" in specs:
        # CityBuilder requires TreeModels through ReplicatedStorage; the extra
        # `require` parameter shadows that lookup.
        pieces.append(
            wrap("CityBuilderModule", specs["CityBuilder"], roblox_globals, "require")
        )
```

with:

```python
    if "CityConfig" in specs:
        pieces.append(wrap("CityConfigModule", specs["CityConfig"], roblox_globals))

    if "CityBuilder" in specs:
        # CityBuilder requires TreeModels and CityConfig through
        # ReplicatedStorage; the extra `require` parameter shadows those
        # lookups and dispatches on the child's Name.
        pieces.append(
            wrap("CityBuilderModule", specs["CityBuilder"], roblox_globals, "require")
        )
```

and replace the `build` glue:

```python
pieces.append(
    """
function M.build(g)
    local TreeModels = M.TreeModelsModule(
        g.Instance, g.Vector3, g.Vector2, g.Color3, g.CFrame, g.Enum, g.Random, g.workspace, g.game
    )
    local CityBuilder = M.CityBuilderModule(
        g.Instance, g.Vector3, g.Vector2, g.Color3, g.CFrame, g.Enum, g.Random, g.workspace, g.game,
        function()
            return TreeModels
        end
    )
    return CityBuilder, TreeModels
end

return M
"""
)
```

with:

```python
pieces.append(
    """
function M.build(g)
    local TreeModels = M.TreeModelsModule(
        g.Instance, g.Vector3, g.Vector2, g.Color3, g.CFrame, g.Enum, g.Random, g.workspace, g.game
    )
    local CityConfig = M.CityConfigModule(
        g.Instance, g.Vector3, g.Vector2, g.Color3, g.CFrame, g.Enum, g.Random, g.workspace, g.game
    )
    local CityBuilder = M.CityBuilderModule(
        g.Instance, g.Vector3, g.Vector2, g.Color3, g.CFrame, g.Enum, g.Random, g.workspace, g.game,
        function(child)
            if child and child.Name == "CityConfig" then
                return CityConfig
            end
            return TreeModels
        end
    )
    return CityBuilder, TreeModels
end

return M
"""
)
```

Note: pass the nine globals explicitly before the dispatcher. A mid-list
`table.unpack(args)` before another argument is truncated to its first result
in Lua, which would leave `game` nil inside the wrapped module.

The instance stub's `WaitForChild(name)` returns an object whose `Name` is `name`, so the dispatcher can tell the two require chains apart.

- [ ] **Step 5: Register CityConfig in `tests/run.sh`.** Replace:

```sh
python3 wrap_modules.py WrappedModules.luau \
	TreeModels=../src/shared/Models/TreeModels.luau \
	CityBuilder=../src/server/Services/CityBuilder.luau
```

with:

```sh
python3 wrap_modules.py WrappedModules.luau \
	TreeModels=../src/shared/Models/TreeModels.luau \
	CityConfig=../src/shared/Config/CityConfig.luau \
	CityBuilder=../src/server/Services/CityBuilder.luau
```

- [ ] **Step 6: Update CityBuilder.** Replace the tuning locals:

```lua
local BLOCK = 96
local STREET = 34
local CELL = BLOCK + STREET
local GRID = 4 -- cells from the centre in each direction
local SEED = 20261207
```

with:

```lua
local CityConfig = require(Shared:WaitForChild("Config"):WaitForChild("CityConfig"))

local BLOCK = CityConfig.BlockSize
local CELL = BLOCK + CityConfig.StreetWidth
local GRID = CityConfig.GridExtent -- cells from the centre in each direction
local SEED = CityConfig.Seed
```

- [ ] **Step 7: Exclude the landmark cell from the tower loop.** In `CityBuilder.build`, replace:

```lua
			local centre = Vector3.new(gx * CELL, 0, gz * CELL)
			local isPlaza = gx == 0 and gz == 0

			buildSidewalk(cityFolder, centre, BLOCK + 10, BLOCK + 10)

			if isPlaza then
				-- Leave the spawn plaza open so the player can take off cleanly.
				continue
			end
```

with:

```lua
			local centre = Vector3.new(gx * CELL, 0, gz * CELL)
			local isPlaza = gx == 0 and gz == 0
			local isLandmarkCell = gx == 0 and gz == -2

			buildSidewalk(cityFolder, centre, BLOCK + 10, BLOCK + 10)

			if isPlaza or isLandmarkCell then
				-- Leave the spawn plaza open so the player can take off cleanly,
				-- and keep the landmark's cell clear around its base.
				continue
			end
```

- [ ] **Step 8: Exclude the landmark cell from street trees.** In `scatterTrees`, replace:

```lua
		for gz = -GRID, GRID do
			if gx == 0 and gz == 0 then
				continue
			end
```

with:

```lua
		for gz = -GRID, GRID do
			if (gx == 0 and gz == 0) or (gx == 0 and gz == -2) then
				continue
			end
```

- [ ] **Step 9: Use the config probabilities.** In `scatterTrees`, replace `if rng:NextNumber() < 0.45 then` with `if rng:NextNumber() < CityConfig.TreeChance then`. In `CityBuilder.build`, replace `if rng:NextNumber() < 0.34 then` with `if rng:NextNumber() < CityConfig.CompanionChance then`.

- [ ] **Step 10: Connect the shaft to its base.** In `buildLandmark`, replace the first shaft section:

```lua
	local sections = {
		{ size = Vector3.new(26, 90, 26), y = 95 },
```

with:

```lua
	-- The first section runs from the base top (Y 10) up to the second
	-- section's start (Y 140); the rest keep their alignment.
	local sections = {
		{ size = Vector3.new(26, 130, 26), y = 75 },
```

(The other two sections — `{ size = Vector3.new(18, 70, 18), y = 175 }` spanning 140..210 and `{ size = Vector3.new(11, 50, 11), y = 235 }` spanning 210..260 — already align and stay unchanged.)

- [ ] **Step 11: Run tests to verify they pass.**

Run: `./tests/run.sh`
Expected: all specs pass, including `landmark cell is free of towers and trees` and `landmark shaft connects to its base: shaft bottom at Y 10`. Determinism still holds (same seed, both runs consume RNG identically).

- [ ] **Step 12: Commit**

```bash
git add tests/WorldGeneration.spec.luau src/shared/Config/CityConfig.luau src/server/Services/CityBuilder.luau tests/wrap_modules.py tests/run.sh
git commit -m "fix: clear landmark cell, connect shaft, extract CityConfig"
```

---

### Task 10: Full verification

- [ ] **Step 1: Run the whole suite.**

Run: `./tests/run.sh`
Expected: every spec passes.

- [ ] **Step 2: Re-run CodeRabbit on the fixes.**

Run: `coderabbit review --agent -t committed --base-commit $(git rev-list --max-parents=0 HEAD)`
Expected: the six major findings no longer appear. Remaining minor findings (if any) are triaged, not auto-fixed.

- [ ] **Step 3: Studio smoke test (manual).** With `rojo serve` and the Rojo plugin connected:
  1. Press F on the ground — takeoff happens only after the grant; landing recovers normally; pressing F during recovery does not fight joints.
  2. Charge in the air (Space mid-flight) and hold — touchdown lands normally after `LandGrace`.
  3. Ground-launch with the camera pitched up — the dash keeps its upward pitch on the release frame.
  4. Hold a speed just above `HardSpeedCap` while flying — the server caps velocity and the displacement guard still catches teleports.
  5. Fly over a non-collidable `RoofUnit` — no landing snap onto it.
  6. Focus a text box and type W — no flight input; a held charge cancels without launching.
  7. Fire a stage-two boom and immediately end flight — the second shockwave still plays.
  8. Inspect the city: no towers or trees intersect the landmark; the shaft meets its base.

---

## Self-review notes

- Coverage: findings #1–#20 all map to tasks 1–9 (#1→T2, #2→T2/T3, #3→T4, #4→T3/T4, #5→T7, #6→T4, #7→T4, #8→T1/T5, #9→T4/T5, #10→T5, #11→T9, #12→T9, #13→T2, #14→T8, #15→T8, #16→T4, #17→T1/T2/T9, #18→T1/T4, #19→T1/T2, #20→T6).
- Type consistency: `Ground` (FlightController) matches `FlightVfx.GroundSample` field-for-field (`altitude`, `position`, `color`); `releaseCharge`/`updateState`/`stepSpeed`/`fireSonicBoom` signatures updated together in T4; `recoveringBody`, `flightPending`, `steerLock` declared once in T3 Step 1 and used in T3/T4.
- TDD applies where the suite can observe behavior (T9). T1–T8 changes in server/client scripts are verified by regression + Studio smoke test + CodeRabbit re-review, since the luau CLI harness only wraps `CityBuilder`/`TreeModels`/shared math.