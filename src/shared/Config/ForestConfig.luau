--!strict
-- Heartwood Forest bounds and the lantern safety rule. Shared by the server
-- safety loop and client HUD so both agree on where the forest starts and
-- how deep counts as "lost in the trees".

local ForestConfig = {}

ForestConfig.Center = Vector3.new(0, 0, 500)
ForestConfig.RegionRadius = 170
ForestConfig.DeepRadius = 68
ForestConfig.Arrival = Vector3.new(0, 3.2, 500)
ForestConfig.WarningSeconds = 60
ForestConfig.RescueCooldown = 8

function ForestConfig.distanceFromCenter(x: number, z: number): number
	local dx = x - ForestConfig.Center.X
	local dz = z - ForestConfig.Center.Z
	return math.sqrt(dx * dx + dz * dz)
end

function ForestConfig.isInside(x: number, z: number): boolean
	return ForestConfig.distanceFromCenter(x, z) <= ForestConfig.RegionRadius
end

function ForestConfig.isDeep(x: number, z: number): boolean
	return ForestConfig.distanceFromCenter(x, z) <= ForestConfig.DeepRadius
end

return ForestConfig
