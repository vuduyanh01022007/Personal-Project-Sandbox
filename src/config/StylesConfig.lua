--!nolint
-- All 45 styles. Stats are 0-100 (Secret/Ultra/Evo may exceed 100).
-- `special` is the Style-specific mechanic (Secret/Ultra/Evo); otherwise the style
-- uses the player's equipped Ability.

local StylesConfig = {}

StylesConfig.Styles = {
	-- ===== Common (6) =====
	{ id = "hinto", name = "Hinto", rarity = "Common", role = "All-Rounder",
		spike = 50, block = 50, bump = 50, dive = 50, jump = 50, serve = 50, set = 50, speed = 50, tilt = 50,
		special = nil, color = Color3.fromRGB(120, 200, 255) },
	{ id = "hakochi", name = "Hakochi", rarity = "Common", role = "Blocker",
		spike = 40, block = 75, bump = 45, dive = 35, jump = 70, serve = 35, set = 40, speed = 35, tilt = 45,
		special = nil, color = Color3.fromRGB(96, 200, 150) },
	{ id = "tonkura", name = "Tonkura", rarity = "Common", role = "Spiker",
		spike = 70, block = 35, bump = 45, dive = 40, jump = 60, serve = 40, set = 40, speed = 45, tilt = 55,
		special = nil, color = Color3.fromRGB(255, 170, 90) },
	{ id = "kishoti", name = "Kishoti", rarity = "Common", role = "Libero",
		spike = 35, block = 65, bump = 70, dive = 65, jump = 40, serve = 45, set = 40, speed = 55, tilt = 45,
		special = nil, color = Color3.fromRGB(140, 180, 240) },
	{ id = "sagumi", name = "Sagumi", rarity = "Common", role = "Setter",
		spike = 55, block = 45, bump = 50, dive = 45, jump = 50, serve = 55, set = 70, speed = 55, tilt = 60,
		special = nil, color = Color3.fromRGB(170, 220, 130) },
	{ id = "yachikusai", name = "Yachikusai", rarity = "Common", role = "Server",
		spike = 45, block = 70, bump = 45, dive = 40, jump = 55, serve = 75, set = 40, speed = 45, tilt = 55,
		special = nil, color = Color3.fromRGB(255, 200, 120) },

	-- ===== Rare (4) =====
	{ id = "imaezi", name = "Imaezi", rarity = "Rare", role = "Spiker",
		spike = 78, block = 50, bump = 55, dive = 55, jump = 82, serve = 70, set = 50, speed = 60, tilt = 60,
		special = nil, color = Color3.fromRGB(96, 224, 132) },
	{ id = "ninyoku", name = "Ninyoku", rarity = "Rare", role = "Libero",
		spike = 40, block = 45, bump = 80, dive = 78, jump = 50, serve = 55, set = 55, speed = 75, tilt = 50,
		special = nil, color = Color3.fromRGB(120, 200, 180) },
	{ id = "tsuchiro", name = "Tsuchiro", rarity = "Rare", role = "Blocker",
		spike = 50, block = 85, bump = 60, dive = 45, jump = 75, serve = 50, set = 45, speed = 50, tilt = 50,
		special = nil, color = Color3.fromRGB(150, 170, 110) },
	{ id = "oyatsu", name = "Oyatsu", rarity = "Rare", role = "Setter",
		spike = 50, block = 45, bump = 60, dive = 55, jump = 55, serve = 60, set = 82, speed = 72, tilt = 65,
		special = nil, color = Color3.fromRGB(255, 180, 200) },

	-- ===== Legendary (7) =====
	{ id = "azmei", name = "Azmei", rarity = "Legendary", role = "Server",
		spike = 82, block = 55, bump = 60, dive = 55, jump = 78, serve = 92, set = 55, speed = 70, tilt = 65,
		special = nil, color = Color3.fromRGB(255, 192, 64) },
	{ id = "kozei", name = "Kozei", rarity = "Legendary", role = "Spiker",
		spike = 86, block = 75, bump = 60, dive = 55, jump = 85, serve = 80, set = 55, speed = 70, tilt = 60,
		special = nil, color = Color3.fromRGB(255, 160, 90) },
	{ id = "uchikai", name = "Uchikai", rarity = "Legendary", role = "Spiker",
		spike = 92, block = 50, bump = 55, dive = 55, jump = 88, serve = 75, set = 50, speed = 72, tilt = 65,
		special = nil, color = Color3.fromRGB(255, 120, 100) },
	{ id = "kyoshin", name = "Kyoshin", rarity = "Legendary", role = "Setter",
		spike = 55, block = 50, bump = 70, dive = 60, jump = 60, serve = 68, set = 92, speed = 80, tilt = 70,
		special = nil, color = Color3.fromRGB(160, 180, 255) },
	{ id = "sazuroku", name = "Sazuroku", rarity = "Legendary", role = "Libero",
		spike = 60, block = 60, bump = 88, dive = 85, jump = 60, serve = 65, set = 70, speed = 78, tilt = 55,
		special = nil, color = Color3.fromRGB(120, 200, 220) },
	{ id = "yokai", name = "Yokai", rarity = "Legendary", role = "Blocker",
		spike = 55, block = 94, bump = 55, dive = 50, jump = 88, serve = 55, set = 50, speed = 60, tilt = 50,
		special = nil, color = Color3.fromRGB(180, 140, 255) },
	{ id = "yomosuke", name = "Yomosuke", rarity = "Legendary", role = "All-Rounder",
		spike = 80, block = 70, bump = 75, dive = 70, jump = 78, serve = 78, set = 72, speed = 75, tilt = 65,
		special = nil, color = Color3.fromRGB(200, 220, 140) },

	-- ===== Godly (4) =====
	{ id = "bakuri", name = "Bakuri", rarity = "Godly", role = "Spiker",
		spike = 96, block = 82, bump = 60, dive = 60, jump = 98, serve = 85, set = 55, speed = 78, tilt = 70,
		special = nil, color = Color3.fromRGB(255, 84, 84) },
	{ id = "hirakumi", name = "Hirakumi", rarity = "Godly", role = "Blocker",
		spike = 60, block = 100, bump = 60, dive = 50, jump = 92, serve = 60, set = 52, speed = 50, tilt = 50,
		special = nil, color = Color3.fromRGB(255, 120, 140) },
	{ id = "kyamo", name = "Kyamo", rarity = "Godly", role = "Setter",
		spike = 62, block = 55, bump = 82, dive = 72, jump = 70, serve = 85, set = 100, speed = 84, tilt = 75,
		special = nil, color = Color3.fromRGB(180, 120, 255) },
	{ id = "okazu", name = "Okazu", rarity = "Godly", role = "Setter",
		spike = 70, block = 55, bump = 80, dive = 70, jump = 72, serve = 96, set = 96, speed = 82, tilt = 75,
		special = nil, color = Color3.fromRGB(255, 150, 60) },

	-- ===== Secret (20) =====
	{ id = "tshinto", name = "Timeskip Hinto", rarity = "Secret", role = "Spiker",
		spike = 100, block = 80, bump = 80, dive = 85, jump = 105, serve = 90, set = 80, speed = 100, tilt = 80,
		special = "Timeskip", color = Color3.fromRGB(180, 255, 220) },
	{ id = "tskyamo", name = "Timeskip Kyamo", rarity = "Secret", role = "Setter",
		spike = 65, block = 60, bump = 88, dive = 80, jump = 80, serve = 88, set = 110, speed = 90, tilt = 85,
		special = "Super Set", color = Color3.fromRGB(200, 140, 255) },
	{ id = "tsokazu", name = "Timeskip Okazu", rarity = "Secret", role = "Server",
		spike = 80, block = 60, bump = 82, dive = 75, jump = 80, serve = 110, set = 100, speed = 85, tilt = 85,
		special = "Rainbow Serve", color = Color3.fromRGB(255, 130, 70) },
	{ id = "twins", name = "The Twins", rarity = "Secret", role = "All-Rounder",
		spike = 90, block = 88, bump = 85, dive = 82, jump = 88, serve = 100, set = 100, speed = 88, tilt = 85,
		special = "Form Switch", color = Color3.fromRGB(255, 215, 0) },
	{ id = "sanju", name = "Sanju", rarity = "Secret", role = "Spiker",
		spike = 100, block = 70, bump = 78, dive = 78, jump = 90, serve = 85, set = 70, speed = 88, tilt = 110,
		special = "Tilt", color = Color3.fromRGB(160, 220, 255) },
	{ id = "jinko", name = "Jinko", rarity = "Secret", role = "Spiker",
		spike = 95, block = 62, bump = 75, dive = 78, jump = 92, serve = 100, set = 70, speed = 88, tilt = 100,
		special = "Curve", color = Color3.fromRGB(255, 190, 80) },
	{ id = "kazana", name = "Kazana", rarity = "Secret", role = "Spiker",
		spike = 100, block = 60, bump = 85, dive = 78, jump = 110, serve = 90, set = 65, speed = 85, tilt = 80,
		special = "Super Jump", color = Color3.fromRGB(255, 170, 80) },
	{ id = "kijo", name = "Kijo", rarity = "Secret", role = "Spiker",
		spike = 98, block = 60, bump = 75, dive = 78, jump = 90, serve = 88, set = 68, speed = 86, tilt = 105,
		special = "Super Tilt", color = Color3.fromRGB(255, 210, 90) },
	{ id = "hidari", name = "Hidari", rarity = "Secret", role = "Spiker",
		spike = 97, block = 65, bump = 78, dive = 75, jump = 90, serve = 85, set = 70, speed = 85, tilt = 88,
		special = "Front Row", color = Color3.fromRGB(255, 120, 110) },
	{ id = "kisuki", name = "Kisuki", rarity = "Secret", role = "Libero",
		spike = 55, block = 60, bump = 95, dive = 100, jump = 65, serve = 70, set = 78, speed = 92, tilt = 60,
		special = "Charged Dive", color = Color3.fromRGB(120, 220, 190) },
	{ id = "kumo", name = "Kumo", rarity = "Secret", role = "Libero",
		spike = 55, block = 55, bump = 100, dive = 90, jump = 70, serve = 72, set = 82, speed = 88, tilt = 60,
		special = "Moonball Bump", color = Color3.fromRGB(170, 200, 255) },
	{ id = "feiko", name = "Feiko", rarity = "Secret", role = "Setter",
		spike = 70, block = 55, bump = 80, dive = 75, jump = 78, serve = 80, set = 100, speed = 88, tilt = 80,
		special = "Dump Set", color = Color3.fromRGB(255, 160, 190) },
	{ id = "mikage", name = "Mikage", rarity = "Secret", role = "Blocker",
		spike = 70, block = 100, bump = 70, dive = 80, jump = 88, serve = 75, set = 70, speed = 82, tilt = 70,
		special = "Ghost Arms", color = Color3.fromRGB(200, 170, 255) },
	{ id = "ibara", name = "Ibara", rarity = "Secret", role = "Blocker",
		spike = 75, block = 98, bump = 70, dive = 70, jump = 85, serve = 75, set = 65, speed = 80, tilt = 65,
		special = "Vine Wall", color = Color3.fromRGB(90, 190, 120) },
	{ id = "mamori", name = "Mamori", rarity = "Secret", role = "Blocker",
		spike = 72, block = 100, bump = 72, dive = 72, jump = 86, serve = 75, set = 68, speed = 82, tilt = 68,
		special = "Parry", color = Color3.fromRGB(255, 132, 186) },
	{ id = "yogan", name = "Yogan", rarity = "Secret", role = "All-Rounder",
		spike = 98, block = 75, bump = 75, dive = 75, jump = 92, serve = 92, set = 75, speed = 85, tilt = 78,
		special = "Rage", color = Color3.fromRGB(255, 70, 70) },
	{ id = "taichou", name = "Taichou", rarity = "Secret", role = "All-Rounder",
		spike = 85, block = 80, bump = 92, dive = 82, jump = 82, serve = 95, set = 95, speed = 85, tilt = 82,
		special = "Captain", color = Color3.fromRGB(255, 220, 130) },
	{ id = "riku", name = "Riku", rarity = "Secret", role = "All-Rounder",
		spike = 88, block = 78, bump = 85, dive = 92, jump = 95, serve = 85, set = 80, speed = 95, tilt = 82,
		special = "Agility", color = Color3.fromRGB(150, 170, 220) },
	{ id = "roketto", name = "Roketto", rarity = "Secret", role = "Spiker",
		spike = 100, block = 70, bump = 75, dive = 80, jump = 100, serve = 100, set = 68, speed = 95, tilt = 85,
		special = "Rocket", color = Color3.fromRGB(90, 220, 240) },
	{ id = "shiro", name = "Shiro", rarity = "Secret", role = "All-Rounder",
		spike = 88, block = 82, bump = 90, dive = 85, jump = 85, serve = 90, set = 90, speed = 88, tilt = 88,
		special = "Precision", color = Color3.fromRGB(240, 240, 255) },

	-- ===== Ultra (3) =====
	{ id = "akari", name = "Akari", rarity = "Ultra", role = "All-Rounder",
		spike = 95, block = 80, bump = 88, dive = 90, jump = 100, serve = 92, set = 85, speed = 100, tilt = 90,
		special = "Dash", color = Color3.fromRGB(86, 162, 255) },
	{ id = "hakka", name = "Hakka", rarity = "Ultra", role = "Setter",
		spike = 75, block = 70, bump = 92, dive = 85, jump = 85, serve = 88, set = 110, speed = 95, tilt = 90,
		special = "Clone", color = Color3.fromRGB(90, 230, 210) },
	{ id = "ronin", name = "Ronin", rarity = "Ultra", role = "Spiker",
		spike = 115, block = 82, bump = 78, dive = 78, jump = 105, serve = 100, set = 70, speed = 92, tilt = 90,
		special = "Mastery", color = Color3.fromRGB(255, 90, 90) },

	-- ===== Evo (1) =====
	{ id = "encho", name = "Encho", rarity = "Evo", role = "All-Rounder",
		spike = 105, block = 100, bump = 90, dive = 90, jump = 105, serve = 95, set = 95, speed = 100, tilt = 92,
		special = "Stretch", color = Color3.fromRGB(120, 240, 255) },
}

StylesConfig.STAT_NAMES = { "Spike", "Block", "Bump", "Dive", "Jump", "Serve", "Set", "Speed", "Tilt" }

function StylesConfig.getStyle(id)
	for _, style in ipairs(StylesConfig.Styles) do
		if style.id == id then
			return style
		end
	end
	return StylesConfig.Styles[1]
end

function StylesConfig.stylesOfRarity(rarity)
	local list = {}
	for _, style in ipairs(StylesConfig.Styles) do
		if style.rarity == rarity then
			table.insert(list, style)
		end
	end
	return list
end

return StylesConfig
