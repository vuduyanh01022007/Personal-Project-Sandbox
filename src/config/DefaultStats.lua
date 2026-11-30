--!nolint
-- Base player stats (0-100). Phase 3 Styles will override these values.

local DefaultStats = {}

DefaultStats.BASE = {
	speed = 50,
	jump = 50,
	spike = 50,
	bump = 50,
	set = 50,
	dive = 50,
	block = 50,
	tilt = 50,
}

function DefaultStats.new()
	local stats = {}
	for key, value in pairs(DefaultStats.BASE) do
		stats[key] = value
	end
	return stats
end

-- Derived movement values from stats.
function DefaultStats.walkSpeed(stats)
	return 12 + stats.speed * 0.08 -- 50 -> 16, 100 -> 20
end

function DefaultStats.jumpPower(stats)
	return 30 + stats.jump * 0.4 -- 50 -> 50, 100 -> 70
end

return DefaultStats
