--!strict
-- Procedural fallback vendor. The market normally uses Roblox avatars, but the
-- avatar service can fail (offline Studio, moderated account, asset outage).
-- A blocky stand-in keeps the stalls from looking abandoned and still matches
-- the low-poly art direction.

local VendorModels = {}

local SKIN = Color3.fromRGB(226, 190, 158)
local SKIN_DARK = Color3.fromRGB(196, 158, 126)
local TROUSERS = Color3.fromRGB(74, 92, 104)
local BOOTS = Color3.fromRGB(86, 64, 46)
local EYE = Color3.fromRGB(52, 48, 44)

local function makePart(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

local function addFace(head: Part)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face"
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 64
	gui.Parent = head

	local function dot(x: number)
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(x, 0.42)
		frame.Size = UDim2.fromScale(0.1, 0.14)
		frame.BackgroundColor3 = EYE
		frame.BorderSizePixel = 0
		frame.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = frame
	end

	dot(0.34)
	dot(0.66)

	local smile = Instance.new("Frame")
	smile.AnchorPoint = Vector2.new(0.5, 0)
	smile.Position = UDim2.fromScale(0.5, 0.6)
	smile.Size = UDim2.fromScale(0.28, 0.05)
	smile.BackgroundColor3 = EYE
	smile.BorderSizePixel = 0
	smile.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = smile

	local blush = Instance.new("Frame")
	blush.AnchorPoint = Vector2.new(0.5, 0.5)
	blush.Position = UDim2.fromScale(0.18, 0.6)
	blush.Size = UDim2.fromScale(0.12, 0.06)
	blush.BackgroundColor3 = Color3.fromRGB(224, 146, 132)
	blush.BackgroundTransparency = 0.35
	blush.BorderSizePixel = 0
	blush.Parent = gui
end

-- Builds a static, anchored vendor model facing -Z (use PivotTo/lookAt to aim).
function VendorModels.build(accent: Color3): Model
	local model = Instance.new("Model")
	model.Name = "VendorFallback"

	local torso = makePart(
		model,
		"Torso",
		Vector3.new(1.6, 1.7, 0.9),
		CFrame.new(0, 2.55, 0),
		Color3.fromRGB(214, 202, 180),
		Enum.Material.SmoothPlastic
	)
	model.PrimaryPart = torso

	-- Shirt panel and apron give the silhouette a shopkeeper read.
	makePart(
		model,
		"Vest",
		Vector3.new(1.64, 1.0, 0.94),
		CFrame.new(0, 2.72, 0),
		Color3.fromRGB(112, 90, 72),
		Enum.Material.Fabric
	)
	makePart(
		model,
		"Apron",
		Vector3.new(1.1, 1.35, 0.08),
		CFrame.new(0, 2.3, -0.49),
		accent,
		Enum.Material.Fabric
	)
	makePart(
		model,
		"ApronTrim",
		Vector3.new(1.16, 0.14, 0.1),
		CFrame.new(0, 2.92, -0.49),
		Color3.fromRGB(244, 235, 216),
		Enum.Material.Fabric
	)

	for side = -1, 1, 2 do
		makePart(
			model,
			"Arm",
			Vector3.new(0.5, 1.55, 0.55),
			CFrame.new(side * 1.08, 2.55, 0),
			SKIN,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			"Sleeve",
			Vector3.new(0.54, 0.55, 0.59),
			CFrame.new(side * 1.08, 3.08, 0),
			Color3.fromRGB(112, 90, 72),
			Enum.Material.Fabric
		)
		makePart(
			model,
			"Leg",
			Vector3.new(0.58, 1.55, 0.62),
			CFrame.new(side * 0.44, 0.95, 0),
			TROUSERS,
			Enum.Material.Fabric
		)
		makePart(
			model,
			"Boot",
			Vector3.new(0.62, 0.34, 0.82),
			CFrame.new(side * 0.44, 0.17, -0.08),
			BOOTS,
			Enum.Material.SmoothPlastic
		)
	end

	makePart(
		model,
		"Neck",
		Vector3.new(0.42, 0.22, 0.42),
		CFrame.new(0, 3.5, 0),
		SKIN_DARK,
		Enum.Material.SmoothPlastic
	)

	local head = makePart(
		model,
		"Head",
		Vector3.new(1.15, 1.15, 1.05),
		CFrame.new(0, 4.15, 0),
		SKIN,
		Enum.Material.SmoothPlastic
	)
	addFace(head)

	makePart(
		model,
		"Hair",
		Vector3.new(1.2, 0.34, 1.1),
		CFrame.new(0, 4.78, 0.03),
		Color3.fromRGB(86, 62, 44),
		Enum.Material.SmoothPlastic
	)
	makePart(
		model,
		"HatBrim",
		Vector3.new(1.5, 0.12, 1.5),
		CFrame.new(0, 4.94, 0),
		accent,
		Enum.Material.Fabric
	)
	makePart(
		model,
		"HatCrown",
		Vector3.new(0.9, 0.42, 0.9),
		CFrame.new(0, 5.18, 0),
		accent,
		Enum.Material.Fabric
	)

	model:SetAttribute("VendorFallback", true)
	return model
end

return VendorModels
