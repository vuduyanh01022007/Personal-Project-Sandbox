--!strict
-- UTF-8 aware text helpers. Roblox strings are byte arrays, so string.sub can
-- split a multi-byte character (Vietnamese, CJK, emoji) and #text counts bytes
-- rather than characters. These helpers keep user-authored text intact.

local Text = {}

local function isValidUtf8(value: string): boolean
	local ok, length = pcall(utf8.len, value)
	return ok and length ~= nil
end

-- Strips ASCII control characters while leaving valid UTF-8 sequences alone.
function Text.stripControl(value: string): string
	return (string.gsub(value, "[%z\1-\31\127]", ""))
end

-- Truncates to `maxCharacters` UTF-8 code points without splitting a sequence.
function Text.truncateUtf8(value: string, maxCharacters: number): string
	if maxCharacters <= 0 then
		return ""
	end
	if not isValidUtf8(value) then
		-- Corrupt legacy data: drop non-ASCII bytes so we never persist a broken
		-- multi-byte sequence.
		return string.sub((string.gsub(value, "[\128-\255]", "")), 1, maxCharacters)
	end

	local length = utf8.len(value) or 0
	if length <= maxCharacters then
		return value
	end
	local nextOffset = utf8.offset(value, maxCharacters + 1)
	if not nextOffset then
		return value
	end
	return string.sub(value, 1, nextOffset - 1)
end

-- UTF-8 character count. Falls back to byte length for corrupt input.
function Text.length(value: string): number
	local ok, length = pcall(utf8.len, value)
	if ok and length ~= nil then
		return length
	end
	return #value
end

function Text.trim(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

-- Shared cleaner for guestbook-style free text.
function Text.clean(value: string, maxCharacters: number): string
	local cleaned = Text.stripControl(Text.truncateUtf8(value, maxCharacters))
	return Text.trim(cleaned)
end

return Text
