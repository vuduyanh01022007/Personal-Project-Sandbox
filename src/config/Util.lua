--!nolint
-- Number formatting and small shared helpers.

local Util = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx" }

function Util.formatNumber(value)
	local n = tonumber(value) or 0
	if n ~= n then
		return "0"
	end
	if n < 0 then
		return "-" .. Util.formatNumber(-n)
	end
	if n < 1000 then
		if n == math.floor(n) then
			return tostring(math.floor(n))
		end
		return string.format("%.1f", n)
	end

	local index = 0
	while n >= 1000 and index < #SUFFIXES - 1 do
		n = n / 1000
		index = index + 1
	end
	if n >= 999.95 and index < #SUFFIXES - 1 then
		n = n / 1000
		index = index + 1
	end

	if n >= 100 then
		return string.format("%d%s", math.floor(n + 0.5), SUFFIXES[index + 1])
	elseif n >= 10 then
		return string.format("%.1f%s", n, SUFFIXES[index + 1])
	end
	return string.format("%.2f%s", n, SUFFIXES[index + 1])
end

function Util.formatCash(value)
	return "$" .. Util.formatNumber(value)
end

function Util.round(value)
	return math.floor((tonumber(value) or 0) + 0.5)
end

function Util.clamp(value, min, max)
	if value < min then
		return min
	end
	if value > max then
		return max
	end
	return value
end

return Util
