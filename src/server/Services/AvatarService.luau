--!strict
-- Every player is a plain R15 body: their own skin, clothes and face, with
-- every accessory removed (hats, hair, wheelchairs and the rest).
--
-- Characters are loaded by hand from the player's own HumanoidDescription with
-- every accessory field cleared, so nothing has to be torn off afterwards. A
-- sweep for stray Accessory instances runs once the appearance has loaded, in
-- case something else attaches one. The rig type is R15 because the place's
-- Avatar Type setting is R15.

local Players = game:GetService("Players")

local AvatarService = {}

local ACCESSORY_FIELDS = {
	"HatAccessory",
	"HairAccessory",
	"FaceAccessory",
	"NeckAccessory",
	"ShouldersAccessory",
	"FrontAccessory",
	"BackAccessory",
	"WaistAccessory",
}

local BODY_COLOR_FIELDS = {
	"HeadColor",
	"TorsoColor",
	"LeftArmColor",
	"RightArmColor",
	"LeftLegColor",
	"RightLegColor",
}

-- Used when a player's own description cannot be fetched, for example in a
-- Studio session that is not signed in.
local FALLBACK_SKIN = Color3.fromRGB(234, 184, 146)

-- Transient load failures are retried with a linear backoff.
local LOAD_ATTEMPTS = 3

local function buildDescription(userId: number): HumanoidDescription
	local ok, fetched = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(userId)
	end)

	local description: HumanoidDescription
	if ok and fetched then
		description = fetched
	else
		description = Instance.new("HumanoidDescription")
		for _, field in BODY_COLOR_FIELDS do
			(description :: any)[field] = FALLBACK_SKIN
		end
	end

	for _, field in ACCESSORY_FIELDS do
		(description :: any)[field] = ""
	end
	-- Accessories can also come as a list, including layered clothing.
	description:SetAccessories({}, true)
	return description
end

local function stripAccessories(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Accessory") then
			descendant:Destroy()
		end
	end
end

local spawnCharacter: (Player) -> ()

local function watchCharacter(player: Player, character: Model)
	stripAccessories(character)
	character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Accessory") then
			descendant:Destroy()
		end
	end)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			task.delay(Players.RespawnTime, function()
				if player.Parent then
					spawnCharacter(player)
				end
			end)
		end)
	end
end

local function hasUsableCharacter(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- A corpse does not count: the respawn path must be able to replace it.
	return humanoid ~= nil and humanoid.Health > 0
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

-- Public respawn entry point: loads this player's accessory-free character,
-- retrying transient failures. Safe to call when a usable character exists.
function AvatarService.Respawn(player: Player)
	spawnCharacter(player)
end

local function onPlayerAdded(player: Player)
	-- Weak keys: a respawned character must not be retained for the session.
	local seen: { [Model]: boolean } = setmetatable({}, { __mode = "k" })
	local function bind(character: Model)
		if seen[character] then
			return
		end
		seen[character] = true
		watchCharacter(player, character)
	end

	player.CharacterAdded:Connect(bind)
	-- A character that already exists needs the same watch, or it keeps its
	-- accessories and never schedules a respawn.
	if player.Character then
		bind(player.Character)
	end
	spawnCharacter(player)
end

function AvatarService.init()
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return AvatarService
