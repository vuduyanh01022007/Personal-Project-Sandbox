--!strict
-- Input validation for values crossing the client-server boundary.
--
-- A typeof check alone accepts NaN and infinite components: comparisons like
-- `x > max` are false for NaN, so poisoned values slip past range checks and
-- reach geometry, tweens and broadcasts.
--
-- The check reads X, Y and Z as numbers, so it accepts a real Vector3 in
-- Roblox and a plain table in the luau test harness, while rejecting strings,
-- nil and numbers.

local Validation = {}

-- True when v carries finite numeric X, Y and Z components.
function Validation.isFiniteVector(v: any): boolean
	-- Indexing a string or number errors, so filter by container type first.
	-- Vector3 is its own Luau type in current Roblox; older builds and the test
	-- harness report userdata or a plain table.
	local kind = type(v)
	if kind ~= "vector" and kind ~= "userdata" and kind ~= "table" then
		return false
	end
	local x, y, z = (v :: any).X, (v :: any).Y, (v :: any).Z
	if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
		return false
	end
	-- NaN is the only value not equal to itself; infinities fail the bound.
	return x == x
		and y == y
		and z == z
		and x > -math.huge
		and x < math.huge
		and y > -math.huge
		and y < math.huge
		and z > -math.huge
		and z < math.huge
end

return Validation