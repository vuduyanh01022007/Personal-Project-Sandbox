--!strict
-- Shared server-side proximity checks. Every gameplay handler that can be
-- triggered by a remote should confirm the player is actually standing near the
-- station, plot, or shelter that the request belongs to.

local Proximity = {}

-- Returns the flat (XZ) distance between the player's character and a point.
-- Returns nil when the player has no live character.
function Proximity.distanceTo(player: Player, position: Vector3): number?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local offset = root.Position - position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude
end

-- True when the player is within `radius` studs of `position`. A missing
-- character counts as "not near" so exploits fired before spawning fail closed.
function Proximity.isNear(player: Player, position: Vector3, radius: number): boolean
	local distance = Proximity.distanceTo(player, position)
	return distance ~= nil and distance <= radius
end

-- Convenience for handlers that want to toast a reason when the check fails.
function Proximity.check(player: Player, position: Vector3, radius: number): boolean
	return Proximity.isNear(player, position, radius)
end

return Proximity
