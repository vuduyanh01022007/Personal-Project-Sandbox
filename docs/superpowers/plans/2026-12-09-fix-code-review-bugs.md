# Code Review Bug Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the 17 bugs found by the CodeRabbit review of `feat/flight-rework` (client-trust holes in flight/destruction, flight grant races, reset fragility, small leaks).

**Architecture:** All fixes stay inside the existing architecture: the server keeps authority (validation, network ownership, evidence gates), the client keeps intent. One new pure module (`Validation`) is unit-tested in the plain-Luau harness; everything else is Roblox runtime code verified by `./tests/run.sh` staying green plus a Studio manual checklist at the end.

**Tech Stack:** Roblox Luau, Rojo (`src/` → Studio), plain `luau` CLI test harness (`tests/run.sh`).

**Branch:** `feat/flight-rework`. Run `git checkout feat/flight-rework && git pull` before starting.

**Context the executor needs:**
- `./tests/run.sh` runs plain-Luau specs in `tests/`. It copies shared modules next to the specs and cleans them up (`GENERATED` list in `tests/run.sh`).
- `src/shared/Net.luau` is the only remote plumbing. Server callbacks get `(player, ...)`, client callbacks get `(...)`.
- `src/server/init.server.luau` requires services in order: `AvatarService`, `FlightService`, `CityBuilder`, `DestructionService`. `DestructionService` may require `AvatarService` (no cycle).
- `FlightConfig.luau` numeric lines matching `FlightConfig.Name = <number>` are auto-extracted into tests by `tests/run.sh`; keep new config lines in that exact form.

---

### Task 1: Validation module (finite-vector check) — TDD

Fixes bug 12 (NaN/infinite Vector3s pass `typeof` checks). Pure module, unit-testable.

**Files:**
- Create: `src/shared/Utils/Validation.luau`
- Create: `tests/Validation.spec.luau`
- Modify: `tests/run.sh` (copy list + cleanup list)

- [ ] **Step 1: Write the failing test**

Create `tests/Validation.spec.luau`:

```lua
-- Plain Luau test for Validation. Run with ./tests/run.sh

local Validation = require("./Validation")

local passed = 0
local failed = 0

local function check(name: string, condition: boolean)
	if condition then
		passed += 1
	else
		failed += 1
		print(`FAIL  {name}`)
	end
end

check("finite vector passes", Validation.isFiniteVector(Vector3.new(1, 2, 3)))
check("zero vector passes", Validation.isFiniteVector(Vector3.zero))
check("nan rejected", not Validation.isFiniteVector(Vector3.new(0 / 0, 0, 0)))
check("nan in y rejected", not Validation.isFiniteVector(Vector3.new(0, 0 / 0, 0)))
check("infinity rejected", not Validation.isFiniteVector(Vector3.new(math.huge, 0, 0)))
check("negative infinity rejected", not Validation.isFiniteVector(Vector3.new(0, -math.huge, 0)))
check("string rejected", not Validation.isFiniteVector("1,2,3"))
check("number rejected", not Validation.isFiniteVector(5))
check("nil rejected", not Validation.isFiniteVector(nil))

print(("Validation: %d passed, %d failed"):format(passed, failed))
if failed > 0 then
	error("Validation spec failed")
end
```

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh`
Expected: FAIL — `require("./Validation")` cannot resolve the module.

- [ ] **Step 3: Write the module**

Create `src/shared/Utils/Validation.luau`:

```lua
--!strict
-- Input validation for values crossing the client-server boundary.
--
-- A typeof check alone accepts NaN and infinite components: comparisons like
-- `x > max` are false for NaN, so poisoned values slip past range checks and
-- reach geometry, tweens and broadcasts.

local Validation = {}

-- True when v is a Vector3 whose components are all finite.
function Validation.isFiniteVector(v: any): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	-- NaN is the only value not equal to itself; infinities fail the bound.
	return v.X == v.X
		and v.Y == v.Y
		and v.Z == v.Z
		and v.X > -math.huge
		and v.X < math.huge
		and v.Y > -math.huge
		and v.Y < math.huge
		and v.Z > -math.huge
		and v.Z < math.huge
end

return Validation
```

- [ ] **Step 4: Wire the test into the runner**

In `tests/run.sh`, add `Validation` to the copy step and the cleanup list:

```sh
GENERATED="FlightMath.luau BodyMath.luau BodyPoses.luau Validation.luau ConfigNumbers.luau WrappedModules.luau"
```

and after the `cp ../src/shared/Config/BodyPoses.luau BodyPoses.luau` line:

```sh
cp ../src/shared/Utils/Validation.luau Validation.luau
```

- [ ] **Step 5: Run test to verify it passes**

Run: `./tests/run.sh`
Expected: all specs pass, including `Validation: 9 passed, 0 failed`.

- [ ] **Step 6: Commit**

```bash
git add src/shared/Utils/Validation.luau tests/Validation.spec.luau tests/run.sh
git commit -m "feat: add finite-vector validation for remote inputs"
```

---

### Task 2: Net — AsteroidAccepted event

Supports bug 10 (client must not spend the asteroid cooldown before the server accepts).

**Files:**
- Modify: `src/shared/Net.luau` (EVENTS table)

- [ ] **Step 1: Add the event**

In `src/shared/Net.luau`, inside the `EVENTS` table, after the `SonicBoom = "SonicBoom",` line:

```lua
	-- Server -> the caster: an asteroid request was accepted and is falling.
	AsteroidAccepted = "AsteroidAccepted",
```

- [ ] **Step 2: Verify**

Run: `./tests/run.sh`
Expected: PASS (no test touches Net, but confirm nothing broke).

- [ ] **Step 3: Commit**

```bash
git add src/shared/Net.luau
git commit -m "feat: add AsteroidAccepted remote event"
```

---

### Task 3: AvatarService — weak `seen` table + exported Respawn

Fixes bug 15 (`seen` retains every respawned character) and exposes the load path for the reset fix in Task 7.

**Files:**
- Modify: `src/server/Services/AvatarService.luau`

- [ ] **Step 1: Make `seen` weak-keyed**

In `onPlayerAdded`, replace:

```lua
	local seen: { [Model]: boolean } = {}
```

with:

```lua
	-- Weak keys: a respawned character must not be retained for the session.
	local seen: { [Model]: boolean } = setmetatable({}, { __mode = "k" })
```

- [ ] **Step 2: Export the respawn path**

After the `spawnCharacter = function(player: Player) ... end` block (before `local function onPlayerAdded`), add:

```lua
-- Public respawn entry point: loads this player's accessory-free character,
-- retrying transient failures. Safe to call when a usable character exists.
function AvatarService.Respawn(player: Player)
	spawnCharacter(player)
end
```

- [ ] **Step 3: Commit**

```bash
git add src/server/Services/AvatarService.luau
git commit -m "fix: stop retaining respawned characters; export AvatarService.Respawn"
```

---

### Task 4: FlightService — server authority, boom evidence, request ids

Fixes bugs 1 (speed cap bypassable), 2 partly (boom evidence), 3 partly (descent evidence), 5 server side (grant matching), and the lost-grant resync.

**Files:**
- Modify: `src/server/Services/FlightService.luau`
- Modify: `src/shared/Config/FlightConfig.luau`

- [ ] **Step 1: Add the descent threshold config**

In `src/shared/Config/FlightConfig.luau`, directly after the `FlightConfig.GuardSlack = 12` line:

```lua
-- A server-observed descent faster than this stamps the record for ground
-- crash evidence (DestructionService).
FlightConfig.GuardDescentSpeed = 10
```

- [ ] **Step 2: Extend the record and add a constructor**

In `src/server/Services/FlightService.luau`, replace the `FlightRecord` type:

```lua
type FlightRecord = {
	Flying: boolean,
	Boosting: boolean,
	LastPosition: Vector3,
	LastCheck: number,
	-- Fastest speed observed while boosting; consumed as boom evidence.
	PeakSpeed: number,
	-- Time of the last server-observed fast descent, for ground crash evidence.
	LastDescentAt: number,
}
```

and add after it:

```lua
local function newRecord(): FlightRecord
	return {
		Flying = false,
		Boosting = false,
		LastPosition = Vector3.zero,
		LastCheck = os.clock(),
		PeakSpeed = 0,
		LastDescentAt = 0,
	}
end
```

Then replace every inline record literal with `newRecord()`:
- in `onFlightRequest` (the `record = { ... }` block),
- in `onCharacterAdded` (first line),
- in `onPlayerAdded` (first line).

- [ ] **Step 3: Publish flight state per listener, tagging the requester**

Replace `setFlying`'s broadcast comment and `Net.fireAll` line, and give `setFlying` a request-id parameter. The new tail of the function and signature:

```lua
local function setFlying(player: Player, flying: boolean, requestId: number?)
```

Replace:

```lua
	-- Everyone reconciles against this; duplicates are already suppressed
	-- because onFlightRequest returns early when state is unchanged.
	Net.fireAll(Net.Events.FlightState, player.UserId, flying)
```

with:

```lua
	-- The requester gets the grant tagged with its request id so a stale or
	-- superseded grant can never start someone else's flight. Everyone else
	-- reconciles against the untagged copy.
	for _, other in Players:GetPlayers() do
		if other == player then
			Net.fireClient(other, Net.Events.FlightState, player.UserId, flying, requestId)
		else
			Net.fireClient(other, Net.Events.FlightState, player.UserId, flying)
		end
	end
```

Also, inside `setFlying`, in the `local root = getRoot(player)` block, after `record.LastCheck = os.clock()`, add:

```lua
		-- Server authority while flying: with the server owning the assembly a
		-- modified client's simulation cannot outrun the cap between samples.
		root:SetNetworkOwner(if flying then nil else player)
```

- [ ] **Step 4: Thread the request id and republish redundant requests**

Change the handler signature and body:

```lua
local function onFlightRequest(player: Player, wanted: any, requestId: any)
	if type(wanted) ~= "boolean" then
		return
	end
	if not isAlive(player) then
		return
	end
	local taggedId = if typeof(requestId) == "number" then requestId else nil

	local record = records[player]
	if not record then
		record = newRecord()
		records[player] = record
	end

	if wanted == record.Flying then
		-- A redundant request may be a client resyncing after a lost grant:
		-- republish the current state tagged with its id.
		if taggedId then
			Net.fireClient(player, Net.Events.FlightState, player.UserId, wanted, taggedId)
		end
		return
	end
```

In the two denial branches (`isAlive`/root checks), replace:

```lua
			Net.fireClient(player, Net.Events.FlightState, player.UserId, false)
```

with:

```lua
			Net.fireClient(player, Net.Events.FlightState, player.UserId, false, taggedId)
```

and the final line:

```lua
	setFlying(player, wanted, taggedId)
```

- [ ] **Step 5: Reset ownership on death and respawn**

In `onCharacterAdded`'s `humanoid.Died` handler, after `record.Boosting = false`, add:

```lua
			local root = getRoot(player)
			if root then
				root:SetNetworkOwner(player)
			end
```

In `onCharacterAdded`, at the end where `record.LastPosition` is set, also add:

```lua
		root:SetNetworkOwner(player)
```

- [ ] **Step 6: Track peak boost speed and descents in the guard**

In `guardMovement`, move `local now = os.clock()` up so it runs before the velocity read, then after `local velocity = root.AssemblyLinearVelocity` add:

```lua
		if record.Boosting then
			record.PeakSpeed = math.max(record.PeakSpeed, velocity.Magnitude)
		end
		if velocity.Y < -FlightConfig.GuardDescentSpeed then
			record.LastDescentAt = now
		end
```

(Delete the later duplicate `local now = os.clock()` line; keep the rest of the guard unchanged.)

- [ ] **Step 7: Reset peak speed when a boost starts**

In `onBoostRequest`, replace the body's last line:

```lua
	record.Boosting = wanted
```

with:

```lua
	record.Boosting = wanted
	if wanted then
		-- Peak speed measures the boost itself, not whatever came before.
		local root = getRoot(player)
		record.PeakSpeed = if root then root.AssemblyLinearVelocity.Magnitude else 0
	end
```

- [ ] **Step 8: Add the evidence APIs**

After `FlightService.isBoosting`, add:

```lua
-- True once per boost that actually reached the sound barrier; the evidence
-- is consumed so one boost cannot authorize repeated boom reports.
function FlightService.consumeBoomEvidence(player: Player): boolean
	local record = records[player]
	if not record or not record.Flying or not record.Boosting then
		return false
	end
	if record.PeakSpeed < FlightConfig.SonicBoomSpeed then
		return false
	end
	record.PeakSpeed = 0
	return true
end

-- True when the server itself observed a fast descent within `within` seconds.
function FlightService.hadRecentDescent(player: Player, within: number): boolean
	local record = records[player]
	return record ~= nil and os.clock() - record.LastDescentAt <= within
end
```

- [ ] **Step 9: Verify**

Run: `./tests/run.sh`
Expected: PASS (no spec covers FlightService; confirm no syntax break via the harness and `luau-analyze` if available).

- [ ] **Step 10: Commit**

```bash
git add src/server/Services/FlightService.luau src/shared/Config/FlightConfig.luau
git commit -m "fix: server-authoritative flight, boom and descent evidence, tagged grants"
```

---

### Task 5: DestructionService — validate inputs, confirm contact and ground

Fixes bug 12 usage sites, bug 4 (unconfirmed building contact), bug 13 (ground fallback beyond the tile).

**Files:**
- Modify: `src/server/Services/DestructionService.luau`

- [ ] **Step 1: Require the Validation module**

After the `local DestructionConfig = require(...)` line:

```lua
local Validation = require(Shared:WaitForChild("Utils"):WaitForChild("Validation"))
```

- [ ] **Step 2: Add a shared ground-footprint helper**

After the `buildingFor` function, add:

```lua
-- True when a point lies over the given ground part's footprint, with a small
-- margin. The ground plane is one tile; effects must not spawn off its edge.
local function overGround(part: BasePart, position: Vector3, margin: number): boolean
	local relative = part.CFrame:PointToObjectSpace(position)
	local half = part.Size * 0.5
	return math.abs(relative.X) <= half.X + margin
		and math.abs(relative.Z) <= half.Z + margin
end
```

- [ ] **Step 3: Validate vectors in every remote handler**

Replace the `typeof` guards with finiteness checks:

- `onTakeoffBlastRequest`:

```lua
	if not Validation.isFiniteVector(position) or not Validation.isFiniteVector(direction) then
		return
	end
```

- `onAsteroidRequest`:

```lua
	if not Validation.isFiniteVector(target) then
		return
	end
```

- `onGroundCrashRequest`:

```lua
	if not Validation.isFiniteVector(position) or not Validation.isFiniteVector(velocity) then
		return
	end
```

- `onSonicBoom`:

```lua
	if not Validation.isFiniteVector(position) or not Validation.isFiniteVector(direction) then
		return
	end
```

- [ ] **Step 4: Confirm contact in the building touch handler**

In `onTouched`, after the `local root = ...` check block (before the cooldown check), add:

```lua
	-- The touch must come from the character at this part, not a stale or
	-- displaced collision elsewhere in the assembly.
	local relative = part.CFrame:PointToObjectSpace(root.Position)
	local half = part.Size * 0.5
	if math.abs(relative.X) > half.X + 6
		or math.abs(relative.Y) > half.Y + 6
		or math.abs(relative.Z) > half.Z + 6
	then
		return
	end
```

- [ ] **Step 5: Keep ground effects on the tile**

In `onGroundTouched`, after the `local root = ...` check block, add:

```lua
	if not overGround(part, root.Position, 4) then
		return
	end
```

In `onGroundCrashRequest`, after the existing `(root.Position - position).Magnitude > 20` check, add:

```lua
	if not overGround(source, position, 8) then
		return
	end
```

In the Heartbeat fallback inside `DestructionService.init`, after `if root.Position.Y > groundTop + 4 then continue end`, add:

```lua
			if not overGround(source, root.Position, 8) then
				continue
			end
```

- [ ] **Step 6: Verify**

Run: `./tests/run.sh`
Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add src/server/Services/DestructionService.luau
git commit -m "fix: validate remote vectors, confirm contact, keep ground effects on the tile"
```

---

### Task 6: DestructionService — gate booms on server evidence; track craters

Fixes bug 2 (boom reports authorize destruction) and bug 14 (`activeCraters` leak).

**Files:**
- Modify: `src/server/Services/DestructionService.luau`

- [ ] **Step 1: Require boom evidence before advancing the streak**

In `onSonicBoom`, after the position-error check and before the cooldown block, add:

```lua
	-- The report only times the effect. A boom is real only when the server
	-- saw a boost cross the sound barrier, and each boost authorizes once.
	if not FlightService.consumeBoomEvidence(player) then
		return
	end
```

- [ ] **Step 2: Gate the client ground-crash report on observed descent**

In `onGroundCrashRequest`, after the velocity threshold checks and before the cooldown block, add:

```lua
	-- The reported impact must match a descent the server itself observed.
	if not FlightService.hadRecentDescent(player, 1.5) then
		return
	end
```

- [ ] **Step 3: Prune dead craters everywhere they are tracked**

After the `activeCraters` declaration, add:

```lua
local function trackCrater(part: BasePart)
	table.insert(activeCraters, part)
	for index = #activeCraters, 1, -1 do
		if not activeCraters[index].Parent then
			table.remove(activeCraters, index)
		end
	end
end
```

Replace `table.insert(activeCraters, scorch)` in `scorchSurface` and `table.insert(activeCraters, crater)` in `asteroidImpact` and `groundExplosion` with `trackCrater(scorch)` / `trackCrater(crater)`, and delete the now-redundant inline prune loop in `groundExplosion`:

```lua
	for index = #activeCraters, 1, -1 do
		if not activeCraters[index].Parent then
			table.remove(activeCraters, index)
		end
	end
```

- [ ] **Step 4: Verify**

Run: `./tests/run.sh`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/server/Services/DestructionService.luau
git commit -m "fix: boom reports need server evidence; craters pruned on expiry"
```

---

### Task 7: DestructionService — resilient city-reset respawn

Fixes bug 6 (one failed respawn aborts the reset) and bug 7 (respawn bypasses AvatarService).

**Files:**
- Modify: `src/server/Services/DestructionService.luau`

- [ ] **Step 1: Require AvatarService**

After `local FlightService = require(script.Parent.FlightService)`:

```lua
local AvatarService = require(script.Parent.AvatarService)
```

- [ ] **Step 2: Rewrite `teleportHome` to report success and load via AvatarService**

Replace the whole `teleportHome` function:

```lua
-- Returns true when the player was moved to the plaza. A dead or missing
-- character respawns through AvatarService so the accessory-free description
-- loads and one load per player is enforced there.
local function teleportHome(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		AvatarService.Respawn(player)
		local deadline = os.clock() + 15
		while os.clock() < deadline do
			character = player.Character
			humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if character and humanoid and humanoid.Health > 0 then
				break
			end
			task.wait(0.1)
		end
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	root.CFrame = CFrame.new(DestructionConfig.ResetSpawn)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	if humanoid and humanoid.Health > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.Landed)
	end
	return true
end
```

- [ ] **Step 3: Isolate failures in the reset loop**

In `resetCity`, replace:

```lua
	for _, other in Players:GetPlayers() do
		teleportHome(other)
	end

	Net.fireAll(Net.Events.Toast, "City rebuilt. Back to the plaza.", "info")
```

with:

```lua
	local returned = 0
	local failed = 0
	for _, other in Players:GetPlayers() do
		local ok, moved = pcall(teleportHome, other)
		if ok and moved then
			returned += 1
		else
			failed += 1
			warn(`[Skyline] Reset could not return {other.Name} to the plaza.`)
		end
	end

	if failed == 0 then
		Net.fireAll(Net.Events.Toast, "City rebuilt. Back to the plaza.", "info")
	else
		Net.fireAll(
			Net.Events.Toast,
			`City rebuilt. {returned} at the plaza, {failed} still respawning.`,
			"info"
		)
	end
```

- [ ] **Step 4: Verify**

Run: `./tests/run.sh`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/server/Services/DestructionService.luau
git commit -m "fix: city reset respawns via AvatarService and isolates failures"
```

---

### Task 8: FlightController — grant matching, character bind order, tap jump

Fixes bug 5 (client side), bug 8 (CharacterAdded ordering), bug 11 (tap jump in mid-air).

**Files:**
- Modify: `src/client/Controllers/FlightController.luau`

- [ ] **Step 1: Track request ids**

Next to the `local flightPending = false` declaration, add:

```lua
-- Monotonic id per flight request; the server tags its grant with it so a
-- stale grant can never consume a newer request's pending state.
local flightRequestSeq = 0
local pendingRequestId = 0
```

In `requestFlight`, replace:

```lua
	flightPending = true
	pendingFromGround = fromGround == true
	pendingJump = jump == true
	pendingSince = os.clock()
	Net.fireServer(Net.Events.FlightRequest, true)
```

with:

```lua
	flightPending = true
	pendingFromGround = fromGround == true
	pendingJump = jump == true
	pendingSince = os.clock()
	flightRequestSeq += 1
	pendingRequestId = flightRequestSeq
	Net.fireServer(Net.Events.FlightRequest, true, pendingRequestId)
```

In `cancelPendingFlight`, replace:

```lua
	Net.fireServer(Net.Events.FlightRequest, false)
```

with:

```lua
	Net.fireServer(Net.Events.FlightRequest, false, pendingRequestId)
```

- [ ] **Step 2: Only consume a tagged grant**

Replace the `FlightState` handler at the end of `FlightController.start`:

```lua
	Net.on(Net.Events.FlightState, function(userId: number, isFlying: boolean, requestId: number?)
		if userId ~= player.UserId then
			return
		end
		-- Untagged grants are the reconciliation copies meant for other
		-- clients; a grant for a different request is stale.
		if typeof(requestId) ~= "number" or requestId ~= pendingRequestId then
			return
		end
		if not isFlying then
			flightPending = false
			pendingFromGround = false
			pendingJump = false
			return
		end
		if flightPending and not flying then
			flightPending = false
			local fromGround = pendingFromGround
			local jump = pendingJump
			pendingFromGround = false
			pendingJump = false
			if fromGround then
				launchingFromGround = true
				startFlight(true)
				charge = FlightConfig.MinCharge
				setState("Charge")
			else
				startFlight(false, jump)
			end
		end
	end)
```

(The old `elseif not flying then Net.fireServer(... false)` branch is gone: cancellation already releases the server state, and the server republishes redundant requests.)

- [ ] **Step 3: Subscribe before the initial bind can yield**

In `FlightController.start`, replace:

```lua
	if player.Character then
		bindCharacter(player.Character)
	end
	player.CharacterAdded:Connect(bindCharacter)
```

with:

```lua
	-- Subscribe first: bindCharacter yields on WaitForChild, and a respawn
	-- during that wait must not be missed.
	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
```

And in `bindCharacter`, after the two `WaitForChild` guard blocks, add:

```lua
	-- A replacement may have spawned during the waits above.
	if character ~= (player.Character :: Model) then
		return
	end
```

- [ ] **Step 4: No tap jump after walking off a ledge**

In `onChargeKey`, replace the `End` branch body:

```lua
	elseif inputState == Enum.UserInputState.End then
		if groundHolding and not flying then
			groundHolding = false
			jumpInPlace()
		end
		groundHolding = false
		return Enum.ContextActionResult.Sink
```

with:

```lua
	elseif inputState == Enum.UserInputState.End then
		if groundHolding and not flying then
			groundHolding = false
			-- Pressed on a ledge but released after walking off: no jump.
			if humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
				jumpInPlace()
			end
		end
		groundHolding = false
		return Enum.ContextActionResult.Sink
```

- [ ] **Step 5: Verify**

Run: `./tests/run.sh`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add src/client/Controllers/FlightController.luau
git commit -m "fix: match flight grants by id, bind character safely, no mid-air tap jump"
```

---

### Task 9: FlightController — commit the boom cooldown only when the boom fires

Fixes bug 9.

**Files:**
- Modify: `src/client/Controllers/FlightController.luau`

- [ ] **Step 1: Remove the early spend**

In `releaseCharge`, delete:

```lua
	if outcome.boom then
		boomCooldown = FlightConfig.SonicBoomCooldown
	end
```

- [ ] **Step 2: Spend it at the crossing**

In `fireSonicBoom`, as the first line, add:

```lua
	-- The cooldown is spent only once the dash actually crossed the barrier,
	-- so a dash abandoned before the crossing costs nothing.
	boomCooldown = FlightConfig.SonicBoomCooldown
```

Note: the HUD shows "SONIC BOOM READY" during a pending dash that hasn't crossed yet — accepted; the charge bar still communicates the state.

- [ ] **Step 3: Verify and commit**

Run: `./tests/run.sh` → PASS.

```bash
git add src/client/Controllers/FlightController.luau
git commit -m "fix: boom cooldown commits at the barrier crossing, not at charge release"
```

---

### Task 10: Asteroid cast — cooldown only after the server accepts

Fixes bug 10 (client side + server ack).

**Files:**
- Modify: `src/client/Controllers/FlightController.luau`
- Modify: `src/server/Services/DestructionService.luau`

- [ ] **Step 1: Server acknowledges an accepted cast**

In `onAsteroidRequest`, replace the last line:

```lua
	spawnAsteroid(target, root.Position)
```

with:

```lua
	spawnAsteroid(target, root.Position)
	Net.fireClient(player, Net.Events.AsteroidAccepted)
```

- [ ] **Step 2: Client keeps a short pending debounce instead of the full cooldown**

Next to `local asteroidCooldown = 0`, add:

```lua
-- Short debounce while an asteroid request is in flight; the full cooldown
-- starts only when the server accepts.
local asteroidPending = false
```

In `requestAsteroid`, replace:

```lua
	if asteroidCooldown > 0 or not root then
		return
	end
	asteroidCooldown = DestructionConfig.AsteroidCooldown
```

with:

```lua
	if asteroidCooldown > 0 or asteroidPending or not root then
		return
	end
	asteroidPending = true
	task.delay(2, function()
		asteroidPending = false
	end)
```

- [ ] **Step 3: Start the full cooldown on acceptance**

In `FlightController.start`, next to the other `Net.on` handlers, add:

```lua
	Net.on(Net.Events.AsteroidAccepted, function()
		asteroidPending = false
		asteroidCooldown = DestructionConfig.AsteroidCooldown
	end)
```

- [ ] **Step 4: Clear pending state on reset**

In the `CityReset` handler, add after `asteroidCooldown = 0`:

```lua
		asteroidPending = false
```

- [ ] **Step 5: Verify and commit**

Run: `./tests/run.sh` → PASS.

```bash
git add src/client/Controllers/FlightController.luau src/server/Services/DestructionService.luau
git commit -m "fix: asteroid cooldown starts on server acceptance"
```

---

### Task 11: FlightController — visible toast messages while grounded

Fixes bug 17.

**Files:**
- Modify: `src/client/Controllers/FlightController.luau`

- [ ] **Step 1: Add a toast label to the HUD**

Add a module-level declaration next to the other HUD locals (`local promptLabel: TextLabel? = nil`):

```lua
local toastLabel: TextLabel? = nil
```

In `buildHud`, after the `prompt` block (before `hud = gui`), add:

```lua
	-- Standalone message line: toasts stay visible outside flight, above the
	-- flight card and where the takeoff prompt used to sit.
	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, -140)
	toast.Size = UDim2.fromOffset(460, 22)
	toast.BackgroundTransparency = 1
	toast.Font = Enum.Font.GothamMedium
	toast.TextSize = 14
	toast.TextColor3 = WHITE
	toast.TextStrokeTransparency = 0.6
	toast.Text = ""
	toast.Parent = gui
```

And after `promptLabel = prompt`:

```lua
	toastLabel = toast
```

- [ ] **Step 2: Show every toast**

Replace the `Toast` handler in `FlightController.start`:

```lua
	Net.on(Net.Events.Toast, function(message: string, tone: string)
		if toastLabel and toastLabel.Parent then
			toastLabel.Text = message
			task.delay(3, function()
				if toastLabel and toastLabel.Text == message then
					toastLabel.Text = ""
				end
			end)
		end
		if tone == "error" then
			local gui = hud
			if gui then
				local card = gui:FindFirstChild("FlightCard")
				if card and card:IsA("Frame") then
					local stroke = card:FindFirstChildOfClass("UIStroke")
					if stroke then
						stroke.Color = Color3.fromRGB(255, 110, 100)
						task.delay(0.6, function()
							if stroke.Parent then
								stroke.Color = CYAN
							end
						end)
					end
				end
			end
		end
	end)
```

- [ ] **Step 3: Verify and commit**

Run: `./tests/run.sh` → PASS.

```bash
git add src/client/Controllers/FlightController.luau
git commit -m "feat: show toast messages on a grounded-visible HUD line"
```

---

### Task 12: FlightVfx — bound the wind-streak catch-up

Fixes bug 16.

**Files:**
- Modify: `src/client/Controllers/FlightVfx.luau`

- [ ] **Step 1: Make spawnStreak report success**

In `spawnStreak`, inside the pool loop change the activation `return` to `return true`, and add after the loop:

```lua
	return false
```

- [ ] **Step 2: Cap the catch-up loop**

In `updateStreaks`, replace:

```lua
		streakBudget += config.StreakRate * (0.15 + 0.85 * intensity) * dt
		while streakBudget >= 1 do
			streakBudget -= 1
			spawnStreak(signals)
		end
```

with:

```lua
		streakBudget += config.StreakRate * (0.15 + 0.85 * intensity) * dt
		-- A long frame can bank more credits than the pool has slots; the
		-- excess is dropped instead of scanning a full pool every frame.
		local wanted = math.floor(streakBudget)
		streakBudget -= wanted
		for _ = 1, wanted do
			if not spawnStreak(signals) then
				break
			end
		end
```

- [ ] **Step 3: Verify and commit**

Run: `./tests/run.sh` → PASS.

```bash
git add src/client/Controllers/FlightVfx.luau
git commit -m "fix: wind streak catch-up never exceeds the pool"
```

---

### Task 13: Studio manual verification

No unit harness covers Roblox runtime behavior. Sync with `rojo serve`, press Connect + Play, and verify:

- [ ] **Speed cap:** fly with default client; HUD speed stays under the cap; teleporting/flinging via a modified client rolls back with the "sky has limits" toast.
- [ ] **Flight feel with server ownership:** takeoff, steering, charge, dash and boom still respond acceptably (this is the trade-off of Task 4 — if latency feels bad, revisit; do not silently revert).
- [ ] **Grants:** press F, cancel with F before the grant, press F again — flight starts exactly once with the right mode (ground charge vs normal vs jump).
- [ ] **Boom gating:** fire a notch dash (no boom) — no destruction; fire a real boom — destruction and streak advance as before; spamming the SonicBoom remote from a debug script does nothing.
- [ ] **Ground crash:** dive into the ground inside the city — crater appears; fly off the tile edge and dive — no crater in empty space.
- [ ] **Tap jump:** press Space on a ledge, walk off, release — no mid-air jump; tap on solid ground — normal jump.
- [ ] **Asteroid:** cast V with 3 rocks already falling — request debounces and retries after rejection; accepted cast shows the 12s cooldown; rejected cast is retryable.
- [ ] **Reset:** die, then press R — the dead player respawns accessory-free at the plaza; other players are unaffected by that failure; toast reports accurate counts.
- [ ] **Toast:** press R during the reset cooldown while grounded — "The city is still settling." is visible.

Final gate: `./tests/run.sh` green, `git status` clean, every task committed.

---

## Out of scope (deliberately)

- Animation improvements from the earlier review (bank into turns, hover idle, asteroid cast pose, asymmetric poses) — separate design cycle.
- The plan-doc review finding about cancel/timeout leaving the server flying — already fixed in code (`cancelPendingFlight` sends `FlightRequest(false)`).