-- Headless world-generation test.
--
-- Roblox Studio cannot be driven from this environment, so this harness stubs
-- the small slice of the Roblox API that CityBuilder and TreeModels touch and
-- then runs the real generator code (see wrap_modules.py). It verifies the
-- world is structurally sane: parts exist, positions are finite, towers have
-- height, and the spawn plaza is clear.
--
-- Run with ./tests/run.sh

-- Roblox stub ---------------------------------------------------------------

local V3 = {}
V3.__index = V3
function V3.new(x: number?, y: number?, z: number?)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3)
end
V3.__add = function(a, b)
	return V3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	return V3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__mul = function(a, b)
	if type(a) == "number" then
		return V3.new(a * b.X, a * b.Y, a * b.Z)
	end
	if type(b) == "number" then
		return V3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return V3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
V3.__tostring = function(a)
	return `({a.X}, {a.Y}, {a.Z})`
end
function V3:Dot(other)
	return self.X * other.X + self.Y * other.Y + self.Z * other.Z
end
function V3:getMagnitude()
	return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
end
V3.__index = function(self, key)
	if key == "Magnitude" then
		return self:getMagnitude()
	elseif key == "Unit" then
		local m = self:getMagnitude()
		if m == 0 then
			return V3.new(0, 0, 0)
		end
		return V3.new(self.X / m, self.Y / m, self.Z / m)
	end
	return V3[key]
end

local V2 = {}
V2.__index = V2
function V2.new(x: number?, y: number?)
	return setmetatable({ X = x or 0, Y = y or 0 }, V2)
end

local C3 = {}
function C3.fromRGB(r: number, g: number, b: number)
	return { R = r / 255, G = g / 255, B = b / 255 }
end
function C3.new(r: number, g: number, b: number)
	return { R = r, G = g, B = b }
end

-- CFrame: only the construction and composition the tree builders use.
local CF = {}
CF.__index = CF
local function newCFrame(position: any)
	return setmetatable({ Position = position or V3.new(0, 0, 0) }, CF)
end
CF.__mul = function(a, b)
	-- Composition is only used to offset/rotate parts; positions are all the
	-- structural checks need, so keep the first operand's position.
	return newCFrame(a.Position)
end
local CFrame = {
	new = function(position: any)
		return newCFrame(position)
	end,
	Angles = function()
		return newCFrame(V3.new(0, 0, 0))
	end,
	lookAt = function(at: any)
		return newCFrame(at)
	end,
	identity = newCFrame(V3.new(0, 0, 0)),
}

local enumRoot = setmetatable({}, {
	__index = function(root, category)
		local cat = setmetatable({}, {
			__index = function(c, item)
				local token = { EnumType = category, Name = item, Value = 0 }
				rawset(c, item, token)
				return token
			end,
		})
		rawset(root, category, cat)
		return cat
	end,
})

local instanceCount = 0
local allParts: { any } = {}

-- Forward declaration: InstanceStub's metamethods below close over this name.
local newInstance: (string) -> any

local InstanceStub = {}
InstanceStub.__index = function(self, key)
	if key == "ClassName" then
		return rawget(self, "_className")
	elseif key == "Children" then
		return rawget(self, "_children")
	elseif key == "SetAttribute" then
		return function(this, name, value)
			rawget(this, "_attributes")[name] = value
		end
	elseif key == "GetAttribute" then
		return function(this, name)
			return rawget(this, "_attributes")[name]
		end
	elseif key == "IsA" then
		return function(this, className)
			local actual = rawget(this, "_className")
			if actual == className then
				return true
			end
			if className == "BasePart" and (actual == "Part" or actual == "MeshPart") then
				return true
			end
			if className == "Instance" then
				return true
			end
			return false
		end
	elseif key == "Destroy" then
		return function(this)
			rawset(this, "_destroyed", true)
		end
	elseif key == "GetChildren" then
		return function(this)
			local copy = {}
			for _, child in rawget(this, "_children") do
				table.insert(copy, child)
			end
			return copy
		end
	elseif key == "GetDescendants" then
		return function(this)
			local out = {}
			local function walk(node)
				for _, child in rawget(node, "_children") do
					table.insert(out, child)
					walk(child)
				end
			end
			walk(this)
			return out
		end
	elseif key == "FindFirstChild" then
		return function(this, name)
			for _, child in rawget(this, "_children") do
				if rawget(child, "Name") == name then
					return child
				end
			end
			return nil
		end
	elseif key == "WaitForChild" then
		return function(this, name)
			-- CityBuilder resolves its require path through
			-- ReplicatedStorage:WaitForChild(...); the stub just needs to keep
			-- returning something chainable. The spec injects the real module
			-- through the `require` parameter instead.
			return newInstance(name or "Stub")
		end
	end
	return nil
end
InstanceStub.__newindex = function(self, key, value)
	if key == "Parent" then
		local old = rawget(self, "_parent")
		if old then
			local children = rawget(old, "_children")
			for i, child in children do
				if child == self then
					table.remove(children, i)
					break
				end
			end
		end
		rawset(self, "_parent", value)
		if value then
			table.insert(rawget(value, "_children"), self)
		end
		return
	end
	rawset(self, key, value)
end

local function newInstanceImpl(className: string)
	instanceCount += 1
	local obj = setmetatable({
		_className = className,
		_children = {},
		_attributes = {},
		Name = className,
		Anchored = false,
		CanCollide = true,
		CanQuery = true,
		CanTouch = true,
		Transparency = 0,
		Reflectance = 0,
		Massless = false,
		Size = V3.new(1, 1, 1),
		Position = V3.new(0, 0, 0),
		CFrame = { Position = V3.new(0, 0, 0) },
		Color = C3.new(1, 1, 1),
	}, InstanceStub)
	if className == "Part" or className == "MeshPart" or className == "SpawnLocation" then
		table.insert(allParts, obj)
	end
	return obj
end

newInstance = newInstanceImpl

local RandomStub = {}
RandomStub.__index = RandomStub
function RandomStub.new(seed: number)
	return setmetatable({ _state = seed or 0 }, RandomStub)
end
function RandomStub:NextNumber(min: number?, max: number?)
	local a = min or 0
	local b = max or 1
	self._state = (self._state * 1103515245 + 12345) % 2147483648
	local unit = self._state / 2147483648
	return a + (b - a) * unit
end
function RandomStub:NextInteger(min: number, max: number)
	return math.floor(self:NextNumber(min, max + 1))
end

local Instance = { new = newInstance }
local Random = { new = RandomStub.new }
local workspaceStub = newInstance("Workspace")
local gameStub = { GetService = function(_, name)
	return newInstance(name)
end }

-- Load and run the real generators -----------------------------------------

local wrapped = require("./WrappedModules")
local CityBuilder, TreeModels = wrapped.build({
	Instance = Instance,
	Vector3 = V3,
	Vector2 = V2,
	Color3 = C3,
	CFrame = CFrame,
	Enum = enumRoot,
	Random = Random,
	workspace = workspaceStub,
	game = gameStub,
})

local passed = 0
local failed = 0

local function check(name: string, condition: boolean, detail: string?)
	if condition then
		passed += 1
	else
		failed += 1
		print(`FAIL  {name}{if detail then ": " .. detail else ""}`)
	end
end

local world = newInstance("Folder")
world.Name = "World"
local before = instanceCount

CityBuilder.build(world)

local created = instanceCount - before
check("generator creates a substantial world", created > 200, `only {created} instances`)
check("generator does not hang or return early", created > 0)

-- Print the headline numbers so a vacuous pass is visible in the test output.
print(`  world: {created} instances, {#allParts} parts`)

local parts = allParts
check("world contains parts", #parts > 100, `{ #parts } parts`)

-- Structural checks ---------------------------------------------------------

local nonFinite = 0
local maxY = -math.huge
local minY = math.huge
local maxExtent = 0
local cityExtent = 0
for _, part in parts do
	local p = part.Position
	local finite = p.X == p.X and p.Y == p.Y and p.Z == p.Z
		and p.X ~= math.huge and p.X ~= -math.huge
		and p.Y ~= math.huge and p.Y ~= -math.huge
		and p.Z ~= math.huge and p.Z ~= -math.huge
	if not finite then
		nonFinite += 1
	end
	maxY = math.max(maxY, p.Y)
	minY = math.min(minY, p.Y)
	maxExtent = math.max(maxExtent, math.abs(p.X), math.abs(p.Z))
	-- The ground deliberately reaches far past the city; measure the city itself
	-- separately so a wide ground plane cannot mask a sprawling city.
	if part.Name ~= "Ground" then
		cityExtent = math.max(cityExtent, math.abs(p.X), math.abs(p.Z))
	end
end

check("no NaN or infinite positions", nonFinite == 0, `{nonFinite} bad parts`)
print(`  heights: minY {minY}, maxY {maxY}, city extent {cityExtent}, ground extent {maxExtent}`)
check("world has vertical scale", maxY > 150, `maxY {maxY}`)
check("city stays compact", cityExtent < 1600, `city extent {cityExtent}`)
check("nothing is buried far below ground", minY > -40, `minY {minY}`)
check("landmark reaches high above the city", maxY > 200, `maxY {maxY}`)

-- Spawn plaza must be clear so takeoff is not blocked.
local blockersNearSpawn = 0
for _, part in parts do
	local p = part.Position
	local flatDistance = math.sqrt(p.X * p.X + p.Z * p.Z)
	if flatDistance < 30 and p.Y > 4 and part:GetAttribute("Destructible") ~= false then
		local size = part.Size
		if math.max(size.X, size.Z) > 6 then
			blockersNearSpawn += 1
		end
	end
end
check("spawn plaza is clear of towers", blockersNearSpawn == 0, `{blockersNearSpawn} blockers`)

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

-- Destructible tagging: the whole point of the game.
local destructible = 0
for _, part in parts do
	if part:GetAttribute("Destructible") == true then
		destructible += 1
	end
end
check("most structures are tagged destructible", destructible > 100, `{destructible} destructible parts`)

-- Trees should have been planted.
local trees = 0
for _, child in world:GetDescendants() do
	if child:GetAttribute("TreeKind") then
		trees += 1
	end
end
check("street trees are planted", trees > 20, `{trees} trees`)
check("forest surrounds the city", trees > 400, `{trees} trees`)

-- Ground coverage: the player can fly off the city block, so the ground has to
-- extend well past it. Roblox caps a single part at 2048 studs, so this also
-- catches an untiled baseplate that physics would reject in Studio.
local groundTiles = 0
local oversizedGround = 0
local groundReach = 0
for _, part in parts do
	if part.Name == "Ground" then
		groundTiles += 1
		local size = part.Size
		groundReach = math.max(
			groundReach,
			math.abs(part.Position.X) + size.X * 0.5,
			math.abs(part.Position.Z) + size.Z * 0.5
		)
		if size.X > 2048 or size.Z > 2048 then
			oversizedGround += 1
		end
	end
end
check("ground is tiled, not one oversized part", groundTiles > 1, `{groundTiles} tiles`)
check("no ground tile exceeds the Roblox size cap", oversizedGround == 0, `{oversizedGround} oversized tiles`)
check("ground reaches well past the city", groundReach > 4000, `reach {groundReach}`)

-- Determinism: the same seed must produce the same world every server start.
local firstCount = created
local world2 = newInstance("Folder")
local secondBefore = instanceCount
CityBuilder.build(world2)
local secondCount = instanceCount - secondBefore
check("generation is deterministic in size", firstCount == secondCount, `{firstCount} vs {secondCount}`)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error(`{failed} world generation tests failed`, 0)
end
