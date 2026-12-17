--!strict
-- Cozy minimalist interface, built entirely from Luau (no rbxm required).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Config = Shared:WaitForChild("Config")
local ItemsConfig = require(Config:WaitForChild("ItemsConfig"))
local FurnitureConfig = require(Config:WaitForChild("FurnitureConfig"))
local ShelterConfig = require(Config:WaitForChild("ShelterConfig"))
local ExplorationConfig = require(Config:WaitForChild("ExplorationConfig"))
local TravelConfig = require(Config:WaitForChild("TravelConfig"))
local ToolsConfig = require(Config:WaitForChild("ToolsConfig"))
local LandConfig = require(Config:WaitForChild("LandConfig"))
local AtmosphereConfig = require(Config:WaitForChild("AtmosphereConfig"))
local EconomyConfig = require(Config:WaitForChild("EconomyConfig"))
local OnboardingConfig = require(Config:WaitForChild("OnboardingConfig"))
local PerspectiveController = require(script.Parent.PerspectiveController)
local SettingsController = require(script.Parent.SettingsController)
local SoundController = require(script.Parent.SoundController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Palette = {
	CREAM = Color3.fromRGB(247, 241, 228),
	PANEL = Color3.fromRGB(255, 252, 245),
	SAND = Color3.fromRGB(232, 220, 199),
	SAGE = Color3.fromRGB(121, 150, 112),
	SAGE_DARK = Color3.fromRGB(82, 107, 76),
	CHARCOAL = Color3.fromRGB(58, 56, 50),
	MUTED = Color3.fromRGB(132, 124, 110),
	GOLD = Color3.fromRGB(195, 158, 72),
	BRICK = Color3.fromRGB(147, 82, 71),
	DEEP_SAGE = Color3.fromRGB(74, 102, 71),
	MUTATION = Color3.fromRGB(176, 108, 214),
	SKY_BLUE = Color3.fromRGB(126, 186, 235),
}

type Marquee = {
	Clip: Frame,
	Track: Frame,
	First: TextLabel,
	Second: TextLabel,
	Token: number,
	Width: number,
	Text: string,
}

type PanelKind = Types.PanelKind | "Guide" | "Phone" | "Achievements"

type SatchelFilter = "All" | "Seeds" | "Crops" | "Materials" | "Finds" | "Tools"

type SliderRefs = {
	Track: TextButton,
	Fill: Frame,
	Thumb: Frame,
	Value: TextLabel,
	Minus: TextButton,
	Plus: TextButton,
}

type PhoneAppRef = {
	Subtitle: TextLabel,
	Dot: Frame,
}

type MenuFxRefs = {
	Root: Frame,
	Curtain: Frame,
	Icon: CanvasGroup,
	IconScale: UIScale,
}

type UiRefs = {
	screenGui: ScreenGui,
	coinsValue: TextLabel,
	displayedCoins: NumberValue,
	comfortValue: TextLabel,
	satchelPanel: Frame,
	slots: ScrollingFrame,
	selectedLabel: TextLabel,
	buildBar: Frame,
	buildSlots: ScrollingFrame,
	buildCapacityLabel: TextLabel,
	rotateButton: TextButton,
	moveButton: TextButton,
	pickupButton: TextButton,
	comfortPreview: Frame,
	comfortPreviewLabel: TextLabel,
	modal: Frame,
	backdrop: TextButton,
	menuFx: MenuFxRefs,
	shopPanel: Frame,
	sellPanel: Frame,
	shelterPanel: Frame,
	shopList: ScrollingFrame,
	sellList: ScrollingFrame,
	shelterList: ScrollingFrame,
	shelterFurnitureTab: TextButton,
	shelterUpgradeTab: TextButton,
	sellAllButton: TextButton,
	toasts: Frame,
	journalPanel: Frame,
	journalList: ScrollingFrame,
	journalCompletion: TextLabel,
	journalMountainTab: TextButton,
	journalCoastTab: TextButton,
	journalFishTab: TextButton,
	travelButton: TextButton,
	travelPanel: Frame,
	travelList: ScrollingFrame,
	workshopPanel: Frame,
	workshopList: ScrollingFrame,
	landPanel: Frame,
	landList: ScrollingFrame,
	merchantPanel: Frame,
	merchantList: ScrollingFrame,
	merchantSubtitle: TextLabel?,
	menuButton: TextButton,
	menuBadge: Frame,
	socialPanel: Frame,
	socialList: ScrollingFrame,
	settingsPanel: Frame,
	settingsList: ScrollingFrame,
	settingsAdminStatus: TextLabel,
	ferryPill: TextButton,
	ferryLabel: TextLabel,
	sellProtectChip: TextButton,
	phonePanel: Frame,
	phoneScroll: ScrollingFrame,
	achievementsPanel: Frame,
	achievementsList: ScrollingFrame,
	achievementsSummary: TextLabel,
	achievementsDismiss: TextButton,
	guidePanel: Frame,
	weatherLabel: TextLabel,
	weatherDetail: TextLabel,
	serenityValue: TextLabel,
	serenityFill: Frame,
	serenityHint: TextLabel,
	nowPlaying: Frame,
	musicDisc: Frame,
	musicTitle: Marquee,
	musicArtist: Marquee,
}

type PhoneFxKit = {
	Tweens: { [string]: Tween },
	build: (Frame) -> MenuFxRefs,
	reset: (UiRefs) -> (),
	cancelTweens: () -> (),
	tween: (string, Instance, TweenInfo, { [string]: any }) -> Tween,
	fadeBackdrop: (UiRefs, number, number, Enum.EasingDirection) -> (),
	tweenPanelScale: (GuiObject, number, number, Enum.EasingStyle, Enum.EasingDirection, boolean) -> (),
	resetPanelPose: (GuiObject) -> (),
	open: (UiRefs, Frame, number) -> (),
	close: (UiRefs, Frame, number) -> (),
}

-- The Phone hand-off (icon -> slide-in panel -> collapse -> black curtain drop)
-- shares one helper table so the top-level chunk stays below Luau's 200-local
-- register limit.
local PhoneFx: PhoneFxKit = { Tweens = {} } :: any

local HOTBAR_KEYS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
	[Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.KeypadFour] = 4,
	[Enum.KeyCode.KeypadFive] = 5,
	[Enum.KeyCode.KeypadSix] = 6,
	[Enum.KeyCode.KeypadSeven] = 7,
	[Enum.KeyCode.KeypadEight] = 8,
	[Enum.KeyCode.KeypadNine] = 9,
}

-- Settings panel rows. Keys must match the server's persisted settings names.
local SETTING_ROWS = {
	{ Key = "MusicEnabled", Label = "Music", Description = "Chill jazz soundtrack." },
	{
		Key = "SoundEnabled",
		Label = "Sound Effects & Ambience",
		Description = "Rain, wind, birds, thunder.",
	},
	{
		Key = "WeatherEffectsEnabled",
		Label = "Weather Effects",
		Description = "Rain streaks and POV mist.",
	},
	{
		Key = "OceanWavesEnabled",
		Label = "Ocean Waves",
		Description = "Animated shoreline foam and breakers.",
	},
	{ Key = "FirstPerson", Label = "First-Person View", Description = "Same as the P hotkey." },
	{
		Key = "ProtectUpgradeMaterials",
		Label = "Protect Upgrade Materials",
		Description = "Sell All keeps tool, land, and shelter materials.",
	},
}

local function defaultShelterState(): Types.ShelterState
	local def = ShelterConfig.Tiers[1]
	-- Interior bounds and floor height arrive with the server's shelter
	-- snapshot. Seeding zeros keeps this default valid before the first sync;
	-- BuildController treats a zero-size/disabled interior as "no interior grid".
	return {
		Tier = 1,
		TierName = def.Name,
		MaxTier = ShelterConfig.MaxTier,
		GridCellsX = def.GridCellsX,
		GridCellsZ = def.GridCellsZ,
		MaxFurniture = def.MaxFurniture,
		PlacedCount = 0,
		ComfortScore = 0,
		PlacedItems = {},
		InteriorMinX = 0,
		InteriorMaxX = 0,
		InteriorMinZ = 0,
		InteriorMaxZ = 0,
		InteriorFloorY = 0,
		HasInterior = false,
	}
end

local snapshot: Types.ClientSnapshot = {
	Coins = 0,
	Inventory = {},
	Plots = {},
	Shelter = defaultShelterState(),
	Journal = {},
	Tools = { WateringCan = 1, FishingRod = 1, ForageBasket = 1, Axe = 1 },
	UnlockedZones = {},
	Settings = { Privacy = "Everyone" },
	Guestbook = {},
	LockedItems = {},
	Onboarding = { Steps = {}, Claimed = {}, Dismissed = false },
}

local refs: UiRefs? = nil
local selectedItemId: string? = nil
local hotbarItems: { Types.ItemDef } = {}
local sellQuantities: { [string]: number } = {}
local lastEquippedId: string? = nil
local modalOpen = false
local started = false
local buildMode = false
local buildItems: { Types.ItemDef } = {}
local selectedBuildItemId: string? = nil
local buildToggleHandler: (() -> ())? = nil
local buildRotateHandler: (() -> ())? = nil
local buildPickupHandler: (() -> ())? = nil
local buildMoveHandler: (() -> ())? = nil
local buildActionRotation = 0
local buildPickupActiveUi = false
local buildMoveActiveUi = false
local responsiveScales: { UIScale } = {}
local animatingScales: { [UIScale]: boolean } = {}
local scaleTokens: { [UIScale]: number } = {}
local scaleTweens: { [UIScale]: Tween } = {}
local panelPositionTweens: { [GuiObject]: Tween } = {}
local responsiveScaleFactor = 1
local lastHotbarScrollSelection: string? = nil
local hideHudMenu: (() -> ())? = nil
local shelterTab: "Furniture" | "Upgrade" = "Furniture"
local journalTab: Types.JournalTab = "Mountain"
local journalUnread = false
local currentPanel: PanelKind? = nil
local modalToken = 0
-- Brief guard after an instant Phone action (Build/Camera) so the same tap
-- cannot fall through to BuildController's world TouchTap handler.
local instantActionGuardUntil = 0
local phoneAppRefs: { [string]: PhoneAppRef } = {}
local refreshPhoneAppsHook: (() -> ())? = nil
local resizeNowPlayingHook: (() -> ())? = nil
local syncToastPosition: () -> () = function() end
-- BoatController registers an opener for the Boat & Sea Chart panel. It lives
-- outside this file so the phone UI stays decoupled from boat gameplay.
local boatPanelHandler: (() -> ())? = nil
-- Listeners notified whenever the main modal layer opens or closes. Prompt
-- and boat layers subscribe so they hide/close immediately instead of waiting
-- for their next polling tick (and never draw over an open modal).
local modalChangeListeners: { (boolean) -> () } = {}
local function notifyModalChanged(open: boolean)
	for _, listener in modalChangeListeners do
		pcall(listener, open)
	end
end
local toolsState: any = nil
local zonesState: any = nil
local merchantState: any = nil
local merchantTab = "Demand"
local socialState: Types.SocialState? = nil
local socialTab: "Neighbors" | "Guestbook" | "Privacy" = "Neighbors"
-- Keep an in-progress guestbook note across panel rebuilds.
local guestbookDraft = ""
local guestbookDraftHost: number? = nil
local previousVisitingUserId: number? = nil
local serenityState: Types.SerenityState? = nil
local atmosphereState: Types.AtmosphereState? = nil
local atmosphereReceivedAt = os.clock()
local atmosphereClockAtReceive = AtmosphereConfig.StartClock
local musicDiscRotation = 0
local adminActive = false
local settingsButtons: { [string]: TextButton } = {}
local settingsSliders: { [string]: SliderRefs } = {}
local settingsQualityButtons: { [string]: TextButton } = {}
local satchelFilter: SatchelFilter = "All"
local satchelFilterButtons: { [string]: TextButton } = {}
local refreshOnboardingHook: (() -> ())? = nil
local lastMatureCount = -1

local UIController = {}

local function apply(instance: Instance, properties: { [string]: any })
	for key, value in properties do
		(instance :: any)[key] = value
	end
end

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function addPadding(parent: GuiObject, left: number, top: number, right: number, bottom: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, left)
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.Parent = parent
end

-- Procedural category icons ---------------------------------------------------
-- Roblox's default fonts have no dependable emoji and this experience ships no
-- image assets, so every pictogram below is composed from plain Frames inside a
-- unit square (0..1 coordinates, each part anchored at its own centre). Specs
-- are data, so one drawing can be reused at any size: Phone app badges, Travel
-- destination bubbles, satchel filter pills, and Journal tabs.

type IconPart = {
	X: number,
	Y: number,
	W: number,
	H: number,
	-- UICorner radius as a fraction of the part's shorter side (0..0.5).
	Round: number?,
	Rotation: number?,
	-- When set the part is drawn as an outline (UIStroke) instead of a fill.
	Stroke: number?,
	-- Optional lighten (>0) / darken (<0) amount for item pictograms, 0..1.
	Shade: number?,
}

type IconSpec = {
	Parts: { IconPart },
	Tilt: number?,
}

type IconHandle = {
	Root: Frame,
	Parts: { Frame },
	Strokes: { UIStroke },
}

type IconKit = {
	Icons: { [string]: IconSpec },
	Fallback: IconSpec,
	TravelKeys: { [string]: boolean },
	TravelById: { [string]: string },
	SatchelHandles: { [string]: IconHandle },
	SatchelLabels: { [string]: TextLabel },
	JournalHandles: { [string]: IconHandle },
	ItemCategoryIcons: { [string]: string },
	resolveTravel: (string, string) -> string,
	resolveItemKey: (any) -> string,
	draw: (GuiObject, string, number, Color3) -> IconHandle,
	setColor: (IconHandle, Color3) -> (),
}

local IconKit: IconKit = {} :: any
IconKit.Icons = {
	-- Phone apps
	build = {
		Tilt = -16,
		Parts = {
			{ X = 0.5, Y = 0.63, W = 0.11, H = 0.46, Round = 0.5 },
			{ X = 0.48, Y = 0.33, W = 0.46, H = 0.17, Round = 0.35 },
			{ X = 0.7, Y = 0.39, W = 0.16, H = 0.07, Round = 0.5, Rotation = 28 },
		},
	},
	journal = {
		Parts = {
			{ X = 0.31, Y = 0.5, W = 0.34, H = 0.44, Round = 0.16, Rotation = -8 },
			{ X = 0.69, Y = 0.5, W = 0.34, H = 0.44, Round = 0.16, Rotation = 8 },
			{ X = 0.5, Y = 0.52, W = 0.06, H = 0.4, Round = 0.5 },
		},
	},
	travel = {
		Parts = {
			{ X = 0.5, Y = 0.5, W = 0.78, H = 0.78, Round = 0.5, Stroke = 1.5 },
			{ X = 0.5, Y = 0.5, W = 0.12, H = 0.5, Round = 0.5, Rotation = 40 },
			{ X = 0.5, Y = 0.5, W = 0.14, H = 0.14, Round = 0.5 },
		},
	},
	workshop = {
		Parts = {
			{ X = 0.5, Y = 0.5, W = 0.56, H = 0.56, Round = 0.5, Stroke = 1.5 },
			{ X = 0.5, Y = 0.5, W = 0.18, H = 0.18, Round = 0.5 },
			{ X = 0.5, Y = 0.14, W = 0.14, H = 0.18, Round = 0.2 },
			{ X = 0.5, Y = 0.86, W = 0.14, H = 0.18, Round = 0.2 },
			{ X = 0.14, Y = 0.5, W = 0.18, H = 0.14, Round = 0.2 },
			{ X = 0.86, Y = 0.5, W = 0.18, H = 0.14, Round = 0.2 },
		},
	},
	social = {
		Parts = {
			{ X = 0.44, Y = 0.4, W = 0.5, H = 0.34, Round = 0.3, Stroke = 1.5 },
			{ X = 0.26, Y = 0.63, W = 0.12, H = 0.12, Round = 0.2, Rotation = 45 },
			{ X = 0.61, Y = 0.63, W = 0.46, H = 0.3, Round = 0.3 },
			{ X = 0.8, Y = 0.79, W = 0.1, H = 0.1, Round = 0.2, Rotation = 45 },
		},
	},
	land = {
		Parts = {
			{ X = 0.5, Y = 0.32, W = 0.5, H = 0.14, Round = 0.5 },
			{ X = 0.5, Y = 0.68, W = 0.5, H = 0.14, Round = 0.5 },
			{ X = 0.5, Y = 0.5, W = 0.42, H = 0.44, Round = 0.05, Stroke = 1.5 },
			{ X = 0.5, Y = 0.42, W = 0.24, H = 0.07, Round = 0.5 },
			{ X = 0.5, Y = 0.54, W = 0.24, H = 0.07, Round = 0.5 },
			{ X = 0.6, Y = 0.64, W = 0.1, H = 0.1, Round = 0.5 },
		},
	},
	achievements = {
		Parts = {
			{ X = 0.5, Y = 0.42, W = 0.42, H = 0.34, Round = 0.2 },
			{ X = 0.24, Y = 0.36, W = 0.16, H = 0.2, Round = 0.5, Stroke = 1.5 },
			{ X = 0.76, Y = 0.36, W = 0.16, H = 0.2, Round = 0.5, Stroke = 1.5 },
			{ X = 0.5, Y = 0.64, W = 0.09, H = 0.16 },
			{ X = 0.5, Y = 0.76, W = 0.32, H = 0.08, Round = 0.4 },
		},
	},
	settings = {
		Parts = {
			{ X = 0.5, Y = 0.3, W = 0.66, H = 0.08, Round = 0.5 },
			{ X = 0.36, Y = 0.3, W = 0.16, H = 0.16, Round = 0.5 },
			{ X = 0.5, Y = 0.5, W = 0.66, H = 0.08, Round = 0.5 },
			{ X = 0.64, Y = 0.5, W = 0.16, H = 0.16, Round = 0.5 },
			{ X = 0.5, Y = 0.7, W = 0.66, H = 0.08, Round = 0.5 },
			{ X = 0.42, Y = 0.7, W = 0.16, H = 0.16, Round = 0.5 },
		},
	},
	camera = {
		Parts = {
			{ X = 0.5, Y = 0.55, W = 0.78, H = 0.5, Round = 0.2, Stroke = 1.5 },
			{ X = 0.5, Y = 0.28, W = 0.26, H = 0.14, Round = 0.15 },
			{ X = 0.5, Y = 0.55, W = 0.3, H = 0.3, Round = 0.5, Stroke = 1.5 },
			{ X = 0.5, Y = 0.55, W = 0.12, H = 0.12, Round = 0.5 },
			{ X = 0.74, Y = 0.42, W = 0.08, H = 0.08, Round = 0.5 },
		},
	},
	guide = {
		Parts = {
			{ X = 0.5, Y = 0.5, W = 0.72, H = 0.72, Round = 0.5, Stroke = 2 },
			{ X = 0.5, Y = 0.5, W = 0.16, H = 0.16, Round = 0.5 },
			{ X = 0.5, Y = 0.27, W = 0.1, H = 0.16, Round = 0.3 },
			{ X = 0.5, Y = 0.73, W = 0.1, H = 0.16, Round = 0.3 },
			{ X = 0.27, Y = 0.5, W = 0.16, H = 0.1, Round = 0.3 },
			{ X = 0.73, Y = 0.5, W = 0.16, H = 0.1, Round = 0.3 },
		},
	},
	-- Travel destinations
	sprout = {
		Parts = {
			{ X = 0.5, Y = 0.58, W = 0.11, H = 0.5, Round = 0.5 },
			{ X = 0.31, Y = 0.38, W = 0.32, H = 0.15, Round = 0.5, Rotation = -32 },
			{ X = 0.69, Y = 0.3, W = 0.32, H = 0.15, Round = 0.5, Rotation = 32 },
			{ X = 0.5, Y = 0.88, W = 0.52, H = 0.08, Round = 0.5 },
		},
},
	pine = {
		Parts = {
			{ X = 0.5, Y = 0.7, W = 0.62, H = 0.12, Round = 0.5 },
			{ X = 0.5, Y = 0.56, W = 0.5, H = 0.12, Round = 0.5 },
			{ X = 0.5, Y = 0.42, W = 0.38, H = 0.12, Round = 0.5 },
			{ X = 0.5, Y = 0.28, W = 0.26, H = 0.12, Round = 0.5 },
			{ X = 0.5, Y = 0.85, W = 0.1, H = 0.2, Round = 0.2 },
		},
	},
	cottage = {
		Parts = {
			{ X = 0.5, Y = 0.68, W = 0.54, H = 0.36, Round = 0.06 },
			{ X = 0.5, Y = 0.4, W = 0.5, H = 0.5, Round = 0.04, Rotation = 45 },
			{ X = 0.5, Y = 0.74, W = 0.16, H = 0.2, Round = 0.25, Stroke = 1.5 },
			{ X = 0.68, Y = 0.24, W = 0.1, H = 0.18, Round = 0.1 },
		},
	},
	market = {
		Parts = {
			{ X = 0.5, Y = 0.3, W = 0.66, H = 0.16, Round = 0.25 },
			{ X = 0.32, Y = 0.58, W = 0.08, H = 0.36, Round = 0.3 },
			{ X = 0.68, Y = 0.58, W = 0.08, H = 0.36, Round = 0.3 },
			{ X = 0.5, Y = 0.78, W = 0.56, H = 0.09, Round = 0.5 },
			{ X = 0.3, Y = 0.4, W = 0.12, H = 0.12, Round = 0.5 },
			{ X = 0.7, Y = 0.4, W = 0.12, H = 0.12, Round = 0.5 },
		},
	},
	mountain = {
		Parts = {
			{ X = 0.34, Y = 0.66, W = 0.5, H = 0.5, Round = 0.03, Rotation = 45 },
			{ X = 0.6, Y = 0.66, W = 0.62, H = 0.62, Round = 0.03, Rotation = 45 },
		},
	},
	wave = {
		Parts = {
			{ X = 0.25, Y = 0.42, W = 0.3, H = 0.12, Round = 0.5, Rotation = -18 },
			{ X = 0.5, Y = 0.42, W = 0.3, H = 0.12, Round = 0.5, Rotation = 18 },
			{ X = 0.75, Y = 0.42, W = 0.3, H = 0.12, Round = 0.5, Rotation = -18 },
			{ X = 0.3, Y = 0.68, W = 0.3, H = 0.12, Round = 0.5, Rotation = -18 },
			{ X = 0.55, Y = 0.68, W = 0.3, H = 0.12, Round = 0.5, Rotation = 18 },
			{ X = 0.8, Y = 0.68, W = 0.3, H = 0.12, Round = 0.5, Rotation = -18 },
		},
	},
	ferry = {
		Parts = {
			{ X = 0.5, Y = 0.72, W = 0.66, H = 0.16, Round = 0.4 },
			{ X = 0.44, Y = 0.56, W = 0.3, H = 0.2, Round = 0.15 },
			{ X = 0.66, Y = 0.47, W = 0.09, H = 0.18, Round = 0.15 },
			{ X = 0.72, Y = 0.31, W = 0.08, H = 0.08, Round = 0.5 },
			{ X = 0.8, Y = 0.21, W = 0.06, H = 0.06, Round = 0.5 },
		},
	},
	-- Satchel filters
	all = {
		Parts = {
			{ X = 0.32, Y = 0.32, W = 0.26, H = 0.26, Round = 0.15 },
			{ X = 0.68, Y = 0.32, W = 0.26, H = 0.26, Round = 0.15 },
			{ X = 0.32, Y = 0.68, W = 0.26, H = 0.26, Round = 0.15 },
			{ X = 0.68, Y = 0.68, W = 0.26, H = 0.26, Round = 0.15 },
		},
	},
	materials = {
		-- A strapped crate: outline box with crossed slats.
		Parts = {
			{ X = 0.5, Y = 0.5, W = 0.68, H = 0.68, Round = 0.12, Stroke = 1.5 },
			{ X = 0.5, Y = 0.5, W = 0.12, H = 0.62, Round = 0.2, Rotation = 45 },
			{ X = 0.5, Y = 0.5, W = 0.12, H = 0.62, Round = 0.2, Rotation = -45 },
		},
	},
	crops = {
		Parts = {
			{ X = 0.5, Y = 0.38, W = 0.38, H = 0.38, Round = 0.5, Stroke = 1.5 },
			{ X = 0.5, Y = 0.64, W = 0.62, H = 0.3, Round = 0.15 },
		},
	},
	finds = {
		Parts = {
			{ X = 0.42, Y = 0.42, W = 0.42, H = 0.42, Round = 0.5, Stroke = 1.5 },
			{ X = 0.68, Y = 0.68, W = 0.11, H = 0.3, Round = 0.5, Rotation = -45 },
		},
	},
	tools = {
		Parts = {
			{ X = 0.5, Y = 0.36, W = 0.09, H = 0.42, Round = 0.5 },
			{ X = 0.5, Y = 0.16, W = 0.2, H = 0.08, Round = 0.2 },
			{ X = 0.5, Y = 0.68, W = 0.24, H = 0.32, Round = 0.4 },
		},
	},
	-- Journal tabs
	fish = {
		Parts = {
			{ X = 0.56, Y = 0.5, W = 0.54, H = 0.36, Round = 0.5, Stroke = 1.5 },
			{ X = 0.2, Y = 0.36, W = 0.16, H = 0.07, Round = 0.5, Rotation = -35 },
			{ X = 0.2, Y = 0.64, W = 0.16, H = 0.07, Round = 0.5, Rotation = 35 },
			{ X = 0.68, Y = 0.44, W = 0.07, H = 0.07, Round = 0.5 },
		},
	},
}

IconKit.Icons.boat = {
	Parts = {
		{ X = 0.5, Y = 0.64, W = 0.7, H = 0.24, Round = 0.35 },
		{ X = 0.5, Y = 0.48, W = 0.1, H = 0.42, Round = 0.3 },
		{ X = 0.64, Y = 0.42, W = 0.3, H = 0.24, Round = 0.12 },
	},
}

IconKit.Fallback = {
	Parts = {
		{ X = 0.5, Y = 0.5, W = 0.4, H = 0.4, Round = 0.5 },
	},
}

IconKit.TravelKeys = {
	sprout = true,
	cottage = true,
	market = true,
	mountain = true,
	wave = true,
	ferry = true,
	pine = true,
}

IconKit.TravelById = {
	farm = "sprout",
	homestead = "cottage",
	shelter = "cottage",
	market = "market",
	mountain = "mountain",
	coast = "wave",
	ferry = "ferry",
	forest = "pine",
}

IconKit.SatchelHandles = {}
IconKit.JournalHandles = {}

function IconKit.resolveTravel(icon: string, id: string): string
	local normalized = string.lower(icon)
	if IconKit.TravelKeys[normalized] then
		return normalized
	end
	return IconKit.TravelById[id] or "mountain"
end

function IconKit.draw(parent: GuiObject, key: string, size: number, color: Color3): IconHandle
	local spec = IconKit.Icons[key] or IconKit.Fallback

	local root = Instance.new("Frame")
	root.Name = `Icon_{key}`
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(size, size)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Rotation = spec.Tilt or 0
	root.Parent = parent

	local parts: { Frame } = {}
	local strokes: { UIStroke } = {}
	for _, part in spec.Parts do
		local shape = Instance.new("Frame")
		shape.Name = "Shape"
		shape.AnchorPoint = Vector2.new(0.5, 0.5)
		shape.Position = UDim2.fromScale(part.X, part.Y)
		shape.Size = UDim2.fromScale(part.W, part.H)
		shape.Rotation = part.Rotation or 0
		local partColor = color
		if part.Shade and part.Shade ~= 0 then
			local target = if part.Shade > 0 then Color3.new(1, 1, 1) else Palette.CHARCOAL
			partColor = color:Lerp(target, math.clamp(math.abs(part.Shade), 0, 1))
		end
		shape.BackgroundColor3 = partColor
		shape.BackgroundTransparency = if part.Stroke then 1 else 0
		shape.BorderSizePixel = 0
		if part.Round then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(part.Round, 0)
			corner.Parent = shape
		end
		if part.Stroke then
			table.insert(strokes, addStroke(shape, partColor, part.Stroke))
		end
		shape.Parent = root
		table.insert(parts, shape)
	end

	return { Root = root, Parts = parts, Strokes = strokes }
end

function IconKit.setColor(handle: IconHandle, color: Color3)
	for _, part in handle.Parts do
		part.BackgroundColor3 = color
	end
	for _, stroke in handle.Strokes do
		stroke.Color = color
	end
end

IconKit.Icons.seeds = IconKit.Icons.sprout

-- Item pictograms -------------------------------------------------------------
-- Every carried item draws a tailored procedural icon inside its satchel,
-- shop, selling, build and journal bubble instead of a single-letter glyph.
IconKit.Icons.crop_turnip = {
	Parts = {
		{ X = 0.5, Y = 0.7, W = 0.46, H = 0.44, Round = 0.45 },
		{ X = 0.34, Y = 0.31, W = 0.14, H = 0.32, Round = 0.5, Rotation = -32, Shade = -0.25 },
		{ X = 0.54, Y = 0.24, W = 0.14, H = 0.36, Round = 0.5, Rotation = 6, Shade = -0.15 },
		{ X = 0.72, Y = 0.34, W = 0.14, H = 0.28, Round = 0.5, Rotation = 38, Shade = -0.25 },
		{ X = 0.5, Y = 0.92, W = 0.1, H = 0.14, Round = 0.5, Shade = -0.3 },
		{ X = 0.4, Y = 0.63, W = 0.12, H = 0.08, Round = 0.5, Shade = 0.3 },
	},
}
IconKit.Icons.crop_mint = {
	Parts = {
		{ X = 0.5, Y = 0.58, W = 0.08, H = 0.7, Round = 0.5, Shade = -0.2 },
		{ X = 0.3, Y = 0.36, W = 0.36, H = 0.2, Round = 0.5, Rotation = -32 },
		{ X = 0.7, Y = 0.3, W = 0.36, H = 0.2, Round = 0.5, Rotation = -32, Shade = 0.18 },
		{ X = 0.3, Y = 0.62, W = 0.34, H = 0.18, Round = 0.5, Rotation = 30, Shade = -0.15 },
		{ X = 0.7, Y = 0.58, W = 0.34, H = 0.18, Round = 0.5, Rotation = -30, Shade = 0.12 },
		{ X = 0.5, Y = 0.19, W = 0.16, H = 0.26, Round = 0.5, Rotation = 4 },
	},
}
IconKit.Icons.crop_lavender = {
	Parts = {
		{ X = 0.52, Y = 0.64, W = 0.07, H = 0.56, Round = 0.5, Rotation = 8, Shade = -0.25 },
		{ X = 0.4, Y = 0.35, W = 0.16, H = 0.2, Round = 0.5, Rotation = -22 },
		{ X = 0.58, Y = 0.27, W = 0.16, H = 0.2, Round = 0.5, Rotation = 10, Shade = 0.15 },
		{ X = 0.64, Y = 0.44, W = 0.16, H = 0.2, Round = 0.5, Rotation = 28, Shade = -0.12 },
		{ X = 0.4, Y = 0.54, W = 0.14, H = 0.18, Round = 0.5, Rotation = -35, Shade = -0.08 },
		{ X = 0.6, Y = 0.86, W = 0.2, H = 0.08, Round = 0.5, Rotation = -22, Shade = -0.3 },
	},
}
IconKit.Icons.crop_tea = {
	Parts = {
		{ X = 0.5, Y = 0.52, W = 0.12, H = 0.56, Round = 0.5, Rotation = -8, Shade = -0.25 },
		{ X = 0.31, Y = 0.38, W = 0.4, H = 0.24, Round = 0.5, Rotation = -30 },
		{ X = 0.69, Y = 0.34, W = 0.4, H = 0.24, Round = 0.5, Rotation = 26, Shade = 0.18 },
		{ X = 0.33, Y = 0.68, W = 0.38, H = 0.22, Round = 0.5, Rotation = 32, Shade = 0.1 },
		{ X = 0.68, Y = 0.65, W = 0.36, H = 0.2, Round = 0.5, Rotation = -30, Shade = -0.15 },
		{ X = 0.5, Y = 0.86, W = 0.08, H = 0.2, Round = 0.5, Rotation = 28, Shade = -0.25 },
	},
}
IconKit.Icons.crop_moon_orchid = {
	Parts = {
		{ X = 0.5, Y = 0.2, W = 0.22, H = 0.34, Round = 0.5 },
		{ X = 0.24, Y = 0.4, W = 0.3, H = 0.2, Round = 0.5, Rotation = -38, Shade = 0.14 },
		{ X = 0.76, Y = 0.4, W = 0.3, H = 0.2, Round = 0.5, Rotation = 38, Shade = 0.14 },
		{ X = 0.3, Y = 0.7, W = 0.32, H = 0.2, Round = 0.5, Rotation = 32, Shade = -0.12 },
		{ X = 0.7, Y = 0.7, W = 0.32, H = 0.2, Round = 0.5, Rotation = -32, Shade = -0.12 },
		{ X = 0.5, Y = 0.52, W = 0.18, H = 0.18, Round = 0.5, Shade = 0.35 },
		{ X = 0.53, Y = 0.86, W = 0.07, H = 0.24, Round = 0.5, Rotation = 24, Shade = -0.3 },
	},
}
-- Tools
IconKit.Icons.tool_wateringcan = {
	Parts = {
		{ X = 0.42, Y = 0.62, W = 0.44, H = 0.36, Round = 0.22 },
		{ X = 0.68, Y = 0.52, W = 0.16, H = 0.46, Round = 0.5, Rotation = 36, Shade = 0.18 },
		{ X = 0.42, Y = 0.34, W = 0.34, H = 0.3, Round = 0.5, Stroke = 2, Shade = 0.1 },
		{ X = 0.42, Y = 0.73, W = 0.34, H = 0.06, Round = 0.5, Shade = -0.2 },
	},
}
IconKit.Icons.tool_fishingrod = {
	Parts = {
		{ X = 0.42, Y = 0.52, W = 0.08, H = 0.84, Round = 0.5, Rotation = 24 },
		{ X = 0.36, Y = 0.76, W = 0.2, H = 0.2, Round = 0.5, Shade = -0.2 },
		{ X = 0.72, Y = 0.56, W = 0.035, H = 0.52, Shade = -0.2 },
		{ X = 0.72, Y = 0.86, W = 0.14, H = 0.14, Round = 0.5, Stroke = 2, Shade = 0.22 },
	},
}
IconKit.Icons.tool_basket = {
	Parts = {
		{ X = 0.5, Y = 0.62, W = 0.58, H = 0.38, Round = 0.2 },
		{ X = 0.5, Y = 0.38, W = 0.44, H = 0.4, Round = 0.5, Stroke = 2, Shade = -0.15 },
		{ X = 0.5, Y = 0.61, W = 0.56, H = 0.08, Round = 0.5, Shade = -0.22 },
		{ X = 0.5, Y = 0.76, W = 0.56, H = 0.07, Round = 0.5, Shade = -0.22 },
		{ X = 0.5, Y = 0.57, W = 0.08, H = 0.36, Round = 0.3, Shade = -0.18 },
	},
}
IconKit.Icons.tool_axe = {
	Parts = {
		{ X = 0.38, Y = 0.56, W = 0.1, H = 0.76, Round = 0.45, Rotation = 26 },
		{ X = 0.34, Y = 0.82, W = 0.18, H = 0.14, Round = 0.5, Rotation = 26, Shade = -0.25 },
		{ X = 0.62, Y = 0.33, W = 0.34, H = 0.28, Round = 0.15, Rotation = -20, Shade = -0.12 },
		{ X = 0.76, Y = 0.25, W = 0.14, H = 0.34, Round = 0.35, Rotation = -20, Shade = 0.28 },
		{ X = 0.51, Y = 0.38, W = 0.14, H = 0.18, Round = 0.2, Rotation = -20, Shade = -0.25 },
	},
}
-- Materials
IconKit.Icons.mat_wood = {
	Parts = {
		{ X = 0.44, Y = 0.34, W = 0.62, H = 0.22, Round = 0.5, Shade = 0.1 },
		{ X = 0.56, Y = 0.58, W = 0.62, H = 0.22, Round = 0.5, Shade = -0.1 },
		{ X = 0.46, Y = 0.82, W = 0.62, H = 0.22, Round = 0.5, Shade = 0.05 },
		{ X = 0.19, Y = 0.34, W = 0.14, H = 0.12, Round = 0.5, Shade = -0.3 },
		{ X = 0.31, Y = 0.58, W = 0.14, H = 0.12, Round = 0.5, Shade = 0.3 },
		{ X = 0.21, Y = 0.82, W = 0.14, H = 0.12, Round = 0.5, Shade = -0.3 },
	},
}
IconKit.Icons.mat_hardwood = {
	Parts = {
		{ X = 0.5, Y = 0.5, W = 0.72, H = 0.44, Round = 0.12, Rotation = -16 },
		{ X = 0.47, Y = 0.47, W = 0.58, H = 0.06, Round = 0.5, Rotation = -16, Shade = 0.28 },
		{ X = 0.53, Y = 0.55, W = 0.5, H = 0.05, Round = 0.5, Rotation = -16, Shade = -0.22 },
		{ X = 0.58, Y = 0.34, W = 0.08, H = 0.08, Round = 0.5, Rotation = -16, Shade = -0.3 },
		{ X = 0.38, Y = 0.68, W = 0.08, H = 0.08, Round = 0.5, Rotation = -16, Shade = -0.3 },
	},
}
IconKit.Icons.mat_fiber = {
	Parts = {
		{ X = 0.36, Y = 0.52, W = 0.11, H = 0.74, Round = 0.5, Rotation = -12, Shade = -0.12 },
		{ X = 0.5, Y = 0.48, W = 0.11, H = 0.8, Round = 0.5, Shade = 0.18 },
		{ X = 0.65, Y = 0.52, W = 0.11, H = 0.74, Round = 0.5, Rotation = 14, Shade = -0.1 },
		{ X = 0.5, Y = 0.62, W = 0.48, H = 0.12, Round = 0.5, Shade = -0.32 },
		{ X = 0.5, Y = 0.2, W = 0.16, H = 0.18, Round = 0.5, Shade = 0.25 },
	},
}
IconKit.Icons.mat_resin = {
	Parts = {
		{ X = 0.5, Y = 0.6, W = 0.48, H = 0.48, Round = 0.5 },
		{ X = 0.5, Y = 0.31, W = 0.26, H = 0.3, Round = 0.5, Shade = 0.08 },
		{ X = 0.39, Y = 0.55, W = 0.12, H = 0.18, Round = 0.5, Rotation = 24, Shade = 0.45 },
	},
}
IconKit.Icons.mat_stone = {
	Parts = {
		{ X = 0.42, Y = 0.6, W = 0.54, H = 0.44, Round = 0.5 },
		{ X = 0.68, Y = 0.38, W = 0.32, H = 0.28, Round = 0.5, Shade = 0.18 },
		{ X = 0.32, Y = 0.74, W = 0.3, H = 0.22, Round = 0.5, Shade = -0.18 },
	},
}
IconKit.Icons.mat_ironwood = {
	Parts = {
		{ X = 0.5, Y = 0.5, W = 0.68, H = 0.6, Round = 0.5, Rotation = 45 },
		{ X = 0.5, Y = 0.5, W = 0.54, H = 0.46, Round = 0.5, Rotation = 45, Shade = 0.24 },
		{ X = 0.44, Y = 0.56, W = 0.3, H = 0.28, Round = 0.5, Rotation = 45, Shade = -0.22 },
		{ X = 0.62, Y = 0.38, W = 0.12, H = 0.12, Round = 0.5, Shade = 0.4 },
		{ X = 0.34, Y = 0.66, W = 0.1, H = 0.1, Round = 0.5, Shade = 0.1 },
	},
}
IconKit.Icons.tool_lantern = {
	Parts = {
		{ X = 0.5, Y = 0.16, W = 0.3, H = 0.12, Round = 0.5, Stroke = 2 },
		{ X = 0.5, Y = 0.28, W = 0.46, H = 0.12, Round = 0.25, Shade = -0.22 },
		{ X = 0.5, Y = 0.57, W = 0.4, H = 0.44, Round = 0.16, Shade = 0.12 },
		{ X = 0.5, Y = 0.56, W = 0.22, H = 0.28, Round = 0.5, Shade = 0.45 },
		{ X = 0.5, Y = 0.85, W = 0.5, H = 0.12, Round = 0.25, Shade = -0.22 },
	},
}
-- Forage & rare finds
IconKit.Icons.forage_pine_cone = {
	Parts = {
		{ X = 0.5, Y = 0.54, W = 0.44, H = 0.68, Round = 0.5 },
		{ X = 0.5, Y = 0.26, W = 0.2, H = 0.26, Round = 0.5, Shade = -0.25 },
		{ X = 0.4, Y = 0.42, W = 0.15, H = 0.1, Round = 0.5, Shade = 0.25 },
		{ X = 0.62, Y = 0.44, W = 0.15, H = 0.1, Round = 0.5, Shade = 0.25 },
		{ X = 0.4, Y = 0.6, W = 0.15, H = 0.1, Round = 0.5, Shade = 0.2 },
		{ X = 0.62, Y = 0.62, W = 0.15, H = 0.1, Round = 0.5, Shade = 0.2 },
		{ X = 0.5, Y = 0.76, W = 0.15, H = 0.1, Round = 0.5, Shade = 0.18 },
	},
}
IconKit.Icons.forage_chanterelle = {
	Parts = {
		{ X = 0.5, Y = 0.4, W = 0.64, H = 0.34, Round = 0.45 },
		{ X = 0.5, Y = 0.72, W = 0.22, H = 0.4, Round = 0.3, Shade = 0.18 },
		{ X = 0.5, Y = 0.24, W = 0.42, H = 0.16, Round = 0.5, Shade = 0.2 },
		{ X = 0.34, Y = 0.39, W = 0.1, H = 0.08, Round = 0.5, Shade = -0.25 },
		{ X = 0.65, Y = 0.37, W = 0.08, H = 0.08, Round = 0.5, Shade = -0.25 },
	},
}
IconKit.Icons.forage_ginseng = {
	Parts = {
		{ X = 0.5, Y = 0.62, W = 0.26, H = 0.48, Round = 0.4 },
		{ X = 0.32, Y = 0.78, W = 0.14, H = 0.3, Round = 0.5, Rotation = 38, Shade = -0.12 },
		{ X = 0.68, Y = 0.78, W = 0.14, H = 0.3, Round = 0.5, Rotation = -38, Shade = -0.12 },
		{ X = 0.38, Y = 0.3, W = 0.32, H = 0.18, Round = 0.5, Rotation = -30, Shade = -0.2 },
		{ X = 0.62, Y = 0.28, W = 0.32, H = 0.18, Round = 0.5, Rotation = 30, Shade = -0.12 },
		{ X = 0.5, Y = 0.34, W = 0.08, H = 0.24, Round = 0.5, Shade = -0.28 },
	},
}
IconKit.Icons.forage_driftwood = {
	Parts = {
		{ X = 0.46, Y = 0.52, W = 0.76, H = 0.2, Round = 0.5, Rotation = -18 },
		{ X = 0.24, Y = 0.64, W = 0.3, H = 0.16, Round = 0.5, Rotation = 18, Shade = -0.16 },
		{ X = 0.7, Y = 0.42, W = 0.28, H = 0.16, Round = 0.5, Rotation = -42, Shade = 0.18 },
		{ X = 0.56, Y = 0.58, W = 0.14, H = 0.22, Round = 0.5, Rotation = 34, Shade = -0.22 },
	},
}
IconKit.Icons.forage_sea_glass = {
	Parts = {
		{ X = 0.5, Y = 0.52, W = 0.46, H = 0.56, Round = 0.18, Rotation = 32 },
		{ X = 0.44, Y = 0.44, W = 0.18, H = 0.3, Round = 0.2, Rotation = 32, Shade = 0.4 },
		{ X = 0.58, Y = 0.66, W = 0.14, H = 0.2, Round = 0.2, Rotation = 32, Shade = -0.18 },
	},
}
IconKit.Icons.forage_moon_shell = {
	Parts = {
		{ X = 0.48, Y = 0.55, W = 0.64, H = 0.64, Round = 0.5 },
		{ X = 0.56, Y = 0.46, W = 0.34, H = 0.34, Round = 0.5, Stroke = 2, Shade = 0.2 },
		{ X = 0.58, Y = 0.48, W = 0.12, H = 0.12, Round = 0.5, Shade = -0.22 },
		{ X = 0.24, Y = 0.72, W = 0.26, H = 0.18, Round = 0.5, Rotation = -28, Shade = -0.12 },
	},
}
IconKit.Icons.rare_heartwood_bloom = {
	Parts = {
		{ X = 0.5, Y = 0.22, W = 0.22, H = 0.32, Round = 0.5 },
		{ X = 0.26, Y = 0.42, W = 0.3, H = 0.2, Round = 0.5, Rotation = -38, Shade = 0.18 },
		{ X = 0.74, Y = 0.42, W = 0.3, H = 0.2, Round = 0.5, Rotation = 38, Shade = 0.18 },
		{ X = 0.3, Y = 0.7, W = 0.32, H = 0.2, Round = 0.5, Rotation = 30, Shade = -0.1 },
		{ X = 0.7, Y = 0.7, W = 0.32, H = 0.2, Round = 0.5, Rotation = -30, Shade = -0.1 },
		{ X = 0.5, Y = 0.52, W = 0.24, H = 0.24, Round = 0.5, Shade = 0.45 },
		{ X = 0.5, Y = 0.9, W = 0.08, H = 0.2, Round = 0.5, Shade = -0.28 },
	},
}
IconKit.Icons.rare_quartz_crystal = {
	Parts = {
		{ X = 0.5, Y = 0.42, W = 0.26, H = 0.6, Round = 0.14 },
		{ X = 0.29, Y = 0.6, W = 0.2, H = 0.46, Round = 0.14, Rotation = -20, Shade = 0.18 },
		{ X = 0.71, Y = 0.62, W = 0.2, H = 0.42, Round = 0.14, Rotation = 20, Shade = -0.16 },
		{ X = 0.45, Y = 0.33, W = 0.06, H = 0.36, Round = 0.2, Shade = 0.4 },
	},
}
IconKit.Icons.rare_amber_pearl = {
	Parts = {
		{ X = 0.5, Y = 0.52, W = 0.56, H = 0.56, Round = 0.5 },
		{ X = 0.5, Y = 0.52, W = 0.68, H = 0.68, Round = 0.5, Stroke = 1.8, Shade = 0.25 },
		{ X = 0.38, Y = 0.38, W = 0.16, H = 0.12, Round = 0.5, Rotation = -28, Shade = 0.55 },
		{ X = 0.5, Y = 0.86, W = 0.44, H = 0.1, Round = 0.5, Shade = -0.25 },
	},
}
IconKit.Icons.fish = {
	Parts = {
		{ X = 0.44, Y = 0.52, W = 0.56, H = 0.4, Round = 0.5 },
		{ X = 0.79, Y = 0.36, W = 0.22, H = 0.16, Round = 0.5, Rotation = 34, Shade = -0.15 },
		{ X = 0.79, Y = 0.66, W = 0.22, H = 0.16, Round = 0.5, Rotation = -34, Shade = -0.15 },
		{ X = 0.48, Y = 0.31, W = 0.2, H = 0.18, Round = 0.5, Rotation = -22, Shade = -0.2 },
		{ X = 0.25, Y = 0.46, W = 0.08, H = 0.08, Round = 0.5, Shade = 0.5 },
		{ X = 0.42, Y = 0.62, W = 0.28, H = 0.06, Round = 0.5, Shade = 0.25 },
	},
}
-- Furniture
IconKit.Icons.furn_campfire = {
	Parts = {
		{ X = 0.3, Y = 0.82, W = 0.58, H = 0.16, Round = 0.5, Rotation = 16, Shade = -0.25 },
		{ X = 0.7, Y = 0.82, W = 0.58, H = 0.16, Round = 0.5, Rotation = -16, Shade = -0.25 },
		{ X = 0.5, Y = 0.56, W = 0.34, H = 0.44, Round = 0.5 },
		{ X = 0.5, Y = 0.32, W = 0.22, H = 0.34, Round = 0.5 },
		{ X = 0.5, Y = 0.62, W = 0.16, H = 0.24, Round = 0.5, Shade = 0.45 },
	},
}
IconKit.Icons.furn_lantern = {
	Parts = {
		{ X = 0.5, Y = 0.54, W = 0.52, H = 0.52, Round = 0.42 },
		{ X = 0.5, Y = 0.54, W = 0.26, H = 0.28, Round = 0.5, Shade = 0.5 },
		{ X = 0.5, Y = 0.22, W = 0.34, H = 0.1, Round = 0.3, Shade = -0.25 },
		{ X = 0.5, Y = 0.86, W = 0.3, H = 0.1, Round = 0.3, Shade = -0.25 },
		{ X = 0.5, Y = 0.9, W = 0.06, H = 0.16, Round = 0.5, Shade = -0.2 },
	},
}
IconKit.Icons.furn_chair = {
	Parts = {
		{ X = 0.34, Y = 0.38, W = 0.18, H = 0.68, Round = 0.25 },
		{ X = 0.62, Y = 0.32, W = 0.12, H = 0.44, Round = 0.25, Shade = -0.12 },
		{ X = 0.52, Y = 0.66, W = 0.52, H = 0.18, Round = 0.2, Shade = 0.12 },
		{ X = 0.32, Y = 0.86, W = 0.12, H = 0.2, Round = 0.3, Shade = -0.25 },
		{ X = 0.74, Y = 0.86, W = 0.12, H = 0.2, Round = 0.3, Shade = -0.25 },
	},
}
IconKit.Icons.furn_tea_table = {
	Parts = {
		{ X = 0.5, Y = 0.42, W = 0.72, H = 0.18, Round = 0.3 },
		{ X = 0.3, Y = 0.7, W = 0.12, H = 0.44, Round = 0.3, Shade = -0.2 },
		{ X = 0.7, Y = 0.7, W = 0.12, H = 0.44, Round = 0.3, Shade = -0.2 },
		{ X = 0.5, Y = 0.62, W = 0.5, H = 0.08, Round = 0.5, Shade = -0.15 },
		{ X = 0.5, Y = 0.29, W = 0.18, H = 0.12, Round = 0.4, Shade = 0.3 },
	},
}
IconKit.Icons.furn_rug = {
	Parts = {
		{ X = 0.5, Y = 0.5, W = 0.8, H = 0.56, Round = 0.14, Rotation = -6 },
		{ X = 0.5, Y = 0.5, W = 0.64, H = 0.4, Round = 0.1, Stroke = 1.6, Rotation = -6, Shade = 0.15 },
		{ X = 0.3, Y = 0.5, W = 0.06, H = 0.46, Round = 0.5, Rotation = -6, Shade = -0.2 },
		{ X = 0.7, Y = 0.5, W = 0.06, H = 0.46, Round = 0.5, Rotation = -6, Shade = -0.2 },
	},
}
IconKit.Icons.furn_herb_rack = {
	Parts = {
		{ X = 0.5, Y = 0.26, W = 0.76, H = 0.12, Round = 0.3 },
		{ X = 0.18, Y = 0.56, W = 0.1, H = 0.62, Round = 0.3, Shade = -0.2 },
		{ X = 0.82, Y = 0.56, W = 0.1, H = 0.62, Round = 0.3, Shade = -0.2 },
		{ X = 0.38, Y = 0.54, W = 0.16, H = 0.36, Round = 0.45, Shade = -0.12 },
		{ X = 0.62, Y = 0.56, W = 0.16, H = 0.34, Round = 0.45, Shade = 0.18 },
	},
}
IconKit.Icons.furn_wind_chime = {
	Parts = {
		{ X = 0.5, Y = 0.2, W = 0.46, H = 0.16, Round = 0.5 },
		{ X = 0.34, Y = 0.5, W = 0.1, H = 0.5, Round = 0.4, Shade = 0.15 },
		{ X = 0.5, Y = 0.58, W = 0.1, H = 0.62, Round = 0.4, Shade = -0.12 },
		{ X = 0.66, Y = 0.46, W = 0.1, H = 0.42, Round = 0.4, Shade = 0.2 },
		{ X = 0.5, Y = 0.86, W = 0.28, H = 0.08, Round = 0.5, Shade = -0.2 },
	},
}
IconKit.Icons.furn_koi_pond = {
	Parts = {
		{ X = 0.5, Y = 0.56, W = 0.8, H = 0.52, Round = 0.5 },
		{ X = 0.5, Y = 0.56, W = 0.64, H = 0.36, Round = 0.5, Stroke = 1.8, Shade = 0.25 },
		{ X = 0.4, Y = 0.56, W = 0.24, H = 0.14, Round = 0.5, Rotation = -16, Shade = 0.35 },
		{ X = 0.68, Y = 0.66, W = 0.1, H = 0.12, Round = 0.5, Shade = -0.2 },
		{ X = 0.72, Y = 0.42, W = 0.1, H = 0.1, Round = 0.5, Shade = 0.2 },
	},
}
IconKit.Icons.furn_bed = {
	Parts = {
		{ X = 0.5, Y = 0.7, W = 0.78, H = 0.3, Round = 0.2 },
		{ X = 0.24, Y = 0.42, W = 0.16, H = 0.54, Round = 0.3 },
		{ X = 0.34, Y = 0.6, W = 0.28, H = 0.16, Round = 0.45, Shade = 0.35 },
		{ X = 0.48, Y = 0.62, W = 0.44, H = 0.26, Round = 0.22, Shade = 0.12 },
		{ X = 0.84, Y = 0.79, W = 0.1, H = 0.2, Round = 0.3, Shade = -0.25 },
		{ X = 0.2, Y = 0.84, W = 0.1, H = 0.12, Round = 0.3, Shade = -0.25 },
	},
}
IconKit.Icons.furn_cupboard = {
	Parts = {
		{ X = 0.5, Y = 0.52, W = 0.6, H = 0.72, Round = 0.12 },
		{ X = 0.5, Y = 0.52, W = 0.34, H = 0.52, Round = 0.06, Stroke = 1.6, Shade = 0.22 },
		{ X = 0.5, Y = 0.5, W = 0.05, H = 0.56, Round = 0.5, Shade = -0.28 },
		{ X = 0.43, Y = 0.52, W = 0.07, H = 0.07, Round = 0.5, Shade = 0.35 },
		{ X = 0.57, Y = 0.52, W = 0.07, H = 0.07, Round = 0.5, Shade = 0.35 },
		{ X = 0.5, Y = 0.91, W = 0.68, H = 0.08, Round = 0.3, Shade = -0.25 },
	},
}
IconKit.Icons.furn_painting = {
	Parts = {
		{ X = 0.5, Y = 0.5, W = 0.72, H = 0.68, Round = 0.1 },
		{ X = 0.5, Y = 0.5, W = 0.54, H = 0.5, Round = 0.06, Shade = 0.45 },
		{ X = 0.38, Y = 0.62, W = 0.32, H = 0.3, Round = 0.08, Rotation = 45, Shade = -0.25 },
		{ X = 0.62, Y = 0.66, W = 0.26, H = 0.24, Round = 0.08, Rotation = 45, Shade = 0.25 },
		{ X = 0.66, Y = 0.36, W = 0.1, H = 0.1, Round = 0.5, Shade = 0.15 },
	},
}
IconKit.Icons.furn_dining_table = {
	Parts = {
		{ X = 0.5, Y = 0.4, W = 0.82, H = 0.2, Round = 0.25 },
		{ X = 0.24, Y = 0.68, W = 0.12, H = 0.48, Round = 0.3, Shade = -0.2 },
		{ X = 0.76, Y = 0.68, W = 0.12, H = 0.48, Round = 0.3, Shade = -0.2 },
		{ X = 0.5, Y = 0.58, W = 0.66, H = 0.08, Round = 0.5, Shade = -0.15 },
		{ X = 0.5, Y = 0.28, W = 0.2, H = 0.12, Round = 0.4, Shade = 0.3 },
	},
}

IconKit.SatchelLabels = {}
IconKit.ItemCategoryIcons = {
	Seed = "crop_turnip",
	Crop = "crop_turnip",
	Tool = "tool_basket",
	Material = "mat_wood",
	Forage = "forage_pine_cone",
	Fish = "fish",
	RareFind = "rare_heartwood_bloom",
	Furniture = "furn_chair",
}

function IconKit.resolveItemKey(item: any): string
	if typeof(item) ~= "table" then
		return "sprout"
	end
	local id = if typeof(item.Id) == "string" then item.Id else ""
	local category = if typeof(item.Category) == "string" then item.Category else ""
	if category == "Seed" or category == "Crop" then
		local base = string.gsub(id, "^seed_", "")
		base = string.gsub(base, "^crop_", "")
		base = string.gsub(base, "_mutated$", "")
		local key = `crop_{base}`
		if IconKit.Icons[key] then
			return key
		end
	elseif category == "Tool" then
		local kind = item.ToolKind
		if kind == "WateringCan" then
			return "tool_wateringcan"
		elseif kind == "FishingRod" then
			return "tool_fishingrod"
		elseif kind == "ForageBasket" then
			return "tool_basket"
		elseif kind == "Axe" then
			return "tool_axe"
		elseif kind == "Lantern" then
			return "tool_lantern"
		end
	end
	if IconKit.Icons[id] then
		return id
	end
	return IconKit.ItemCategoryIcons[category] or "sprout"
end

local function makeLabel(parent: Instance, properties: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.Gotham
	label.TextColor3 = Palette.CHARCOAL
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	apply(label, properties)
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, properties: { [string]: any }): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.BackgroundColor3 = Palette.SAGE
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Palette.CREAM
	button.TextSize = 14
	button.Text = ""
	apply(button, properties)
	button.Parent = parent
	button.Activated:Connect(function()
		SoundController.play("UiClick")
	end)
	return button
end

local function addHover(button: TextButton, normal: Color3, hover: Color3)
	-- One UIScale per button, reused (never stacked) for hover/press feedback.
	local scale: UIScale? = nil
	for _, child in button:GetChildren() do
		if child:IsA("UIScale") then
			scale = child
			break
		end
	end
	if not scale then
		local created = Instance.new("UIScale")
		created.Name = "HoverScale"
		created.Scale = 1
		created.Parent = button
		scale = created
	end
	local hoverScale = scale :: UIScale
	local hovered = false
	local function tweenScale(target: number, duration: number)
		TweenService:Create(
			hoverScale,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = target }
		):Play()
	end

	button.MouseEnter:Connect(function()
		hovered = true
		tweenScale(1.03, 0.12)
		TweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = hover }):Play()
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		tweenScale(1, 0.12)
		TweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = normal }):Play()
	end)
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			tweenScale(0.97, 0.06)
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			tweenScale(if hovered then 1.03 else 1, 0.1)
		end
	end)
end

-- Responsive scaling is applied per modal panel (see makePanel) rather than to
-- the whole ScreenGui, so HUD chips, the satchel and touch targets keep their
-- readable/tappable size on small screens while the 500-620x500-560 panels fit.
local function addResponsiveScale(guiObject: GuiObject): UIScale
	for _, child in guiObject:GetChildren() do
		if child:IsA("UIScale") and child.Name == "ResponsiveScale" then
			return child
		end
	end
	local scale = Instance.new("UIScale")
	scale.Name = "ResponsiveScale"
	scale.Scale = responsiveScaleFactor
	scale.Parent = guiObject
	table.insert(responsiveScales, scale)
	return scale
end

local function updateResponsiveScale()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	local inset = GuiService:GetGuiInset()
	-- Design box: widest panel (620) and tallest panel (600) plus margins.
	-- Subtract the top bar inset because the main ScreenGui ignores it
	-- (IgnoreGuiInset=false), so panels fit the visible safe area.
	local scale = math.min(1, (viewport.X - 24) / 660, (viewport.Y - inset.Y - 24) / 600)
	scale = math.clamp(scale, 0.5, 1)
	responsiveScaleFactor = scale
	for _, responsiveScale in responsiveScales do
		if not animatingScales[responsiveScale] then
			responsiveScale.Scale = scale
		end
	end
end

local function prettyPhaseName(value: string): string
	return (value:gsub("(%u)(%u%l)", "%1 %2"):gsub("(%l)(%u)", "%1 %2"))
end

local function boundedTextWidth(text: string, font: Enum.Font, textSize: number, maxWidth: number): number
	if text == "" then
		return 0
	end
	local natural = TextService:GetTextSize(text, textSize, font, Vector2.new(100000, 1000)).X
	return math.clamp(math.min(natural, maxWidth), 1, maxWidth)
end

local function maxOverlayTextWidth(cap: number): number
	local camera = workspace.CurrentCamera
	local viewportX = if camera then camera.ViewportSize.X else 1280
	return math.clamp(viewportX - 96, 180, cap)
end

local function clearGuiChildren(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function formatNumber(value: number): string
	local digits = tostring(math.max(0, math.floor(value)))
	local grouped = ""
	local count = 0
	for index = #digits, 1, -1 do
		grouped = string.sub(digits, index, index) .. grouped
		count += 1
		if count % 3 == 0 and index > 1 then
			grouped = "," .. grouped
		end
	end
	return grouped
end

local function formatGrowth(seconds: number): string
	if seconds < 60 then
		return `{seconds}s`
	end
	local minutes = math.floor(seconds / 60)
	local rest = seconds % 60
	if rest == 0 then
		return `{minutes}m`
	end
	return `{minutes}m {rest}s`
end

local function formatClock(clock: number): string
	local wrapped = clock % 24
	local hours = math.floor(wrapped)
	local minutes = math.floor((wrapped - hours) * 60)
	local suffix = if hours < 12 then "AM" else "PM"
	local display = hours % 12
	if display == 0 then
		display = 12
	end
	return string.format("%d:%02d %s", display, minutes, suffix)
end

local function formatAgo(createdAt: number): string
	local delta = math.max(0, os.time() - createdAt)
	if delta < 60 then
		return "just now"
	elseif delta < 3600 then
		return `{math.floor(delta / 60)}m ago`
	elseif delta < 86400 then
		return `{math.floor(delta / 3600)}h ago`
	end
	return `{math.floor(delta / 86400)}d ago`
end

local function getRefs(): UiRefs
	local current = refs
	if not current then
		error("[UIController] UI has not started", 2)
	end
	return current
end

-- The MENU button is a toggle into the Phone window, never a dropdown. Its
-- label stays MENU (so a closing animation can never strand it on CLOSE), and
-- only its tint reflects whether the phone is currently open.
local function updateMenuButton()
	local ui = refs
	if not ui then
		return
	end
	local phoneOpen = modalOpen and currentPanel == "Phone"
	ui.menuButton.Text = "MENU"
	ui.menuButton.BackgroundColor3 = if phoneOpen then Palette.SAGE_DARK else Palette.SAGE
end

-- The locked fence is shared world geometry, so ownership is hidden locally
-- instead of deleting it for every player on the server.
local function applyClaimedFences()
	local folder = workspace:FindFirstChild("ExpansionZones")
	if not folder then
		return
	end
	for _, zoneModel in folder:GetChildren() do
		if snapshot.UnlockedZones[zoneModel.Name] then
			local barrier = zoneModel:FindFirstChild("LockedBarrier")
			if barrier then
				barrier:Destroy()
			end
		end
	end
end

local function updateAtmosphereHud()
	local ui = refs
	local state = atmosphereState
	if not ui or not state then
		return
	end
	local elapsed = os.clock() - atmosphereReceivedAt
	local clock = (atmosphereClockAtReceive + elapsed * (24 / AtmosphereConfig.DayLengthSeconds)) % 24
	local phase = AtmosphereConfig.phaseAt(clock)
	local night = AtmosphereConfig.isNightAt(clock)
	ui.weatherLabel.Text = formatClock(clock)
	ui.weatherDetail.Text = `{prettyPhaseName(state.WeatherName)} · {prettyPhaseName(phase)}`
	ui.weatherDetail.TextColor3 = if night then Color3.fromRGB(127, 158, 196) else Palette.MUTED
end

local function updateSerenityHud(next: Types.SerenityState?)
	if next then
		serenityState = next
	end
	local ui = refs
	local state = serenityState
	if not ui or not state then
		return
	end
	local max = math.max(1, state.MaxCharge)
	local fraction = math.clamp(state.Charge / max, 0, 1)
	ui.serenityValue.Text = `{math.floor(state.Charge)}%`
	ui.serenityFill.Size = UDim2.new(fraction, 0, 1, 0)
	ui.serenityHint.Text = if state.Tier > 0
		then `{state.TierName} · +{math.round((state.GrowthMultiplier - 1) * 100)}% growth`
		else if state.Resting then "Resting..." else "Rest at your shelter"
	ui.serenityHint.TextColor3 = if state.Tier > 0 then Palette.SAGE else Palette.MUTED
end

local function setCoins(value: number, animate: boolean)
	local ui = getRefs()
	local target = math.max(0, math.floor(value))
	if animate and ui.displayedCoins.Value ~= target then
		TweenService:Create(
			ui.displayedCoins,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Value = target }
		):Play()
	else
		ui.displayedCoins.Value = target
	end
end

local function showToast(message: string, tone: Types.ToastTone?)
	local ui = getRefs()
	syncToastPosition()

	local colors: { [Types.ToastTone]: Color3 } = {
		info = Palette.CHARCOAL,
		success = Palette.DEEP_SAGE,
		error = Palette.BRICK,
	}
	local resolvedTone: Types.ToastTone = if tone == "success" or tone == "error" then tone else "info"

	-- Cap toast width to the viewport and wrap instead of running off screen.
	local maxTextWidth = maxOverlayTextWidth(520)
	local textWidth = boundedTextWidth(message, Enum.Font.GothamMedium, 14, maxTextWidth)

	local frame = Instance.new("Frame")
	frame.AutomaticSize = Enum.AutomaticSize.XY
	frame.BackgroundColor3 = colors[resolvedTone]
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(0, 0)
	addCorner(frame, 10)
	addPadding(frame, 14, 8, 14, 8)
	local frameConstraint = Instance.new("UISizeConstraint")
	frameConstraint.MaxSize = Vector2.new(textWidth + 28, 10000)
	frameConstraint.Parent = frame

	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamMedium
	label.Size = UDim2.fromOffset(textWidth, 0)
	label.Text = message
	label.TextWrapped = true
	label.TextColor3 = Palette.CREAM
	label.TextSize = 14
	label.TextTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = frame

	frame.Parent = ui.toasts

	local fadeIn = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(frame, fadeIn, { BackgroundTransparency = 0.06 }):Play()
	TweenService:Create(label, fadeIn, { TextTransparency = 0 }):Play()

	task.delay(2.6, function()
		if not frame.Parent then
			return
		end
		local fadeOut = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local backgroundTween = TweenService:Create(frame, fadeOut, { BackgroundTransparency = 1 })
		TweenService:Create(label, fadeOut, { TextTransparency = 1 }):Play()
		backgroundTween.Completed:Once(function()
			frame:Destroy()
		end)
		backgroundTween:Play()
	end)
end

local function showDiscoveryBanner(payload: { [string]: any })
	local ui = getRefs()
	local rarity = payload.Rarity
	local rarityColor = if typeof(rarity) == "string"
		then ExplorationConfig.getRarityColor(rarity :: Types.RarityTier)
		else Palette.GOLD
	local title = Instance.new("Frame")
	title.Name = "DiscoveryBanner"
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 104)
	title.AutomaticSize = Enum.AutomaticSize.XY
	title.BackgroundColor3 = Color3.fromRGB(248, 238, 214)
	title.BackgroundTransparency = 1
	title.BorderSizePixel = 0
	title.ZIndex = 70
	addCorner(title, 14)
	addStroke(title, rarityColor, 2)
	addPadding(title, 18, 10, 18, 10)

	local bannerText = `New Discovery: {payload.DisplayName or "Unknown"} ({rarity or "Common"})`
	local bannerTextWidth = boundedTextWidth(bannerText, Enum.Font.GothamBold, 14, maxOverlayTextWidth(560))
	local bannerConstraint = Instance.new("UISizeConstraint")
	bannerConstraint.MaxSize = Vector2.new(bannerTextWidth + 36, 10000)
	bannerConstraint.Parent = title

	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.Size = UDim2.fromOffset(bannerTextWidth, 0)
	label.Text = bannerText
	label.TextWrapped = true
	label.TextColor3 = Palette.CHARCOAL
	label.TextSize = 14
	label.TextTransparency = 1
	label.Parent = title

	title.Parent = ui.screenGui
	local fadeIn = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(title, fadeIn, { BackgroundTransparency = 0.04 }):Play()
	TweenService:Create(label, fadeIn, { TextTransparency = 0 }):Play()

	task.delay(3.2, function()
		if not title.Parent then
			return
		end
		local fadeOut = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(title, fadeOut, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, fadeOut, { TextTransparency = 1 }):Play()
		task.delay(0.32, function()
			title:Destroy()
		end)
	end)
end

local function getJournalCompletion(): (number, number)
	local discovered = 0
	local total = 0
	for _, item in ItemsConfig.getAllJournalItems() do
		total += 1
		local entry = snapshot.Journal[item.Id]
		if entry and entry.Count > 0 then
			discovered += 1
		end
	end
	return discovered, total
end

local function onboardingProgress(): { Completed: number, Claimed: number, Claimable: boolean }
	local state = snapshot.Onboarding
	local completed = 0
	local claimed = 0
	local claimable = false
	for _, step in OnboardingConfig.Steps do
		if state.Steps[step.Id] == true then
			completed += 1
			if state.Claimed[step.Id] ~= true then
				claimable = true
			end
		end
		if state.Claimed[step.Id] == true then
			claimed += 1
		end
	end
	return { Completed = completed, Claimed = claimed, Claimable = claimable }
end

local function updateMenuBadge()
	local ui = refs
	if not ui then
		return
	end
	local progress = onboardingProgress()
	ui.menuBadge.Visible = journalUnread or progress.Claimable
end

local function updateJournalHud()
	local ui = refs
	if not ui then
		return
	end
	updateMenuBadge()
	local refresh = refreshPhoneAppsHook
	if refresh then
		refresh()
	end
end

local function addRarityPill(parent: GuiObject, item: Types.ItemDef, position: UDim2, size: UDim2): TextLabel?
	if not item.Rarity then
		return nil
	end
	local color = ExplorationConfig.getRarityColor(item.Rarity)
	local pill = makeLabel(parent, {
		Size = size,
		Position = position,
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
		Text = string.upper(item.Rarity),
		TextColor3 = Palette.CREAM,
		TextSize = 9,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	addCorner(pill, 7)
	return pill
end

local function itemOwned(itemId: string?): boolean
	if not itemId then
		return false
	end
	return (snapshot.Inventory[itemId] or 0) > 0
end

local function hotbarItemName(item: Types.ItemDef): string
	if item.Category == "Seed" then
		local crop = ItemsConfig.getCropBySeed(item.Id)
		if crop then
			return crop.DisplayName
		end
	elseif item.Category == "Crop" and item.SeedId then
		local crop = ItemsConfig.getCropBySeed(item.SeedId)
		if crop then
			if item.IsMutated then
				return `Mutated {crop.DisplayName}`
			end
			return crop.DisplayName
		end
	elseif item.Category == "Tool" and item.ToolKind == "WateringCan" then
		return "Watering Can"
	end
	return item.DisplayName
end

local function hotbarCategoryLabel(item: Types.ItemDef): (string, Color3)
	if item.Category == "Seed" then
		return "SEED", Palette.SAGE_DARK
	elseif item.Category == "Crop" then
		if item.IsMutated then
			return "MUTATED", Palette.MUTATION
		end
		return "HARVEST", Palette.GOLD:Lerp(Palette.CHARCOAL, 0.28)
	elseif item.Category == "Forage" then
		return "FORAGE", Color3.fromRGB(96, 132, 86)
	elseif item.Category == "Fish" then
		return "FISH", Color3.fromRGB(74, 148, 156)
	elseif item.Category == "RareFind" then
		return "RARE", Color3.fromRGB(190, 140, 70)
	elseif item.Category == "Material" then
		return "MATERIAL", Color3.fromRGB(146, 106, 62)
	elseif item.Category == "Furniture" then
		return "BUILD", Palette.SAGE_DARK
	end
	return "TOOL", Color3.fromRGB(76, 116, 128)
end

local function hotbarSlotTint(item: Types.ItemDef): Color3
	if item.Category == "Seed" then
		return Color3.fromRGB(232, 241, 224)
	elseif item.Category == "Crop" then
		if item.IsMutated then
			return Color3.fromRGB(244, 232, 250)
		end
		return Color3.fromRGB(248, 236, 212)
	elseif item.Category == "Forage" then
		return Color3.fromRGB(232, 241, 224)
	elseif item.Category == "Fish" then
		return Color3.fromRGB(226, 240, 241)
	elseif item.Category == "RareFind" then
		return Color3.fromRGB(250, 240, 216)
	elseif item.Category == "Material" then
		return Color3.fromRGB(245, 236, 219)
	elseif item.Category == "Furniture" then
		return Color3.fromRGB(237, 235, 224)
	end
	return Color3.fromRGB(230, 239, 241)
end

local function isSelectable(item: Types.ItemDef): boolean
	return item.Category == "Seed" or item.Category == "Tool"
end

local function matchesSatchelFilter(item: Types.ItemDef): boolean
	if satchelFilter == "Seeds" then
		return item.Category == "Seed"
	elseif satchelFilter == "Crops" then
		return item.Category == "Crop"
	elseif satchelFilter == "Materials" then
		return item.Category == "Material"
	elseif satchelFilter == "Finds" then
		return item.Category == "Forage" or item.Category == "Fish" or item.Category == "RareFind"
	elseif satchelFilter == "Tools" then
		return item.Category == "Tool"
	end
	return true
end

-- Only seeds and tools are held in hand. Materials, forage, fish, and rare
-- finds still fill satchel slots but can never become the equipped selection.
local function canSelectHotbar(item: Types.ItemDef): boolean
	return item.Category == "Seed" or item.Category == "Tool"
end

local function ensureSelection()
	-- Keep any selected item, including held harvested crops. Only fall back to
	-- a seed/tool when the previous selection was used up or no longer exists.
	if selectedItemId and itemOwned(selectedItemId) then
		local current = ItemsConfig.get(selectedItemId)
		if current and current.Category ~= "Furniture" then
			return
		end
	end

	selectedItemId = nil
	for _, item in ItemsConfig.getSorted() do
		if isSelectable(item) and itemOwned(item.Id) then
			selectedItemId = item.Id
			return
		end
	end
end

local function syncHeldItem()
	if selectedItemId == lastEquippedId then
		return
	end
	lastEquippedId = selectedItemId
	Net.fireServer(Net.Events.EquipItem, selectedItemId)
end

local function makeIconBubble(parent: Instance, item: Types.ItemDef, size: number, position: UDim2): Frame
	local isSeed = item.Category == "Seed"
	local isSquare = isSeed or item.Category == "Furniture"

	local bubble = Instance.new("Frame")
	bubble.Size = UDim2.fromOffset(size, size)
	bubble.Position = position
	bubble.BackgroundColor3 = item.AccentColor:Lerp(Color3.new(1, 1, 1), 0.76)
	bubble.BorderSizePixel = 0
	-- Seeds use a rounded packet; furniture a rounded tile; crops/tools a circle.
	addCorner(bubble, if isSquare then 8 else math.floor(size / 2))
	addStroke(bubble, item.AccentColor:Lerp(Palette.CREAM, 0.35), 1)
	bubble.Parent = parent

	if isSeed then
		local band = Instance.new("Frame")
		band.Name = "SeedPacketBand"
		band.Size = UDim2.new(0.62, 0, 0, 3)
		band.Position = UDim2.new(0.5, 0, 1, -7)
		band.AnchorPoint = Vector2.new(0.5, 0)
		band.BackgroundColor3 = item.AccentColor
		band.BorderSizePixel = 0
		addCorner(band, 2)
		band.Parent = bubble
	end

	if item.IsMutated then
		local aura = Instance.new("Frame")
		aura.Name = "MutationAura"
		aura.Size = UDim2.new(1, 0, 0, 3)
		aura.Position = UDim2.new(0.5, 0, 0, 3)
		aura.AnchorPoint = Vector2.new(0.5, 0)
		aura.BackgroundColor3 = Palette.MUTATION
		aura.BorderSizePixel = 0
		addCorner(aura, 2)
		aura.Parent = bubble
	end

	local icon = IconKit.draw(
		bubble,
		IconKit.resolveItemKey(item),
		math.floor(size * 0.64),
		item.AccentColor:Lerp(Palette.CHARCOAL, 0.3)
	)
	icon.Root.Position = UDim2.fromScale(0.5, 0.5)
	return bubble
end

local function barSlotsContentWidth(count: number): number
	if count <= 0 then
		return 360
	end
	return count * 70 + (count - 1) * 8
end

-- Satchel/build slots live in horizontal ScrollingFrames (unscaled, so touch
-- targets stay full size). Cap their width to the viewport minus margins;
-- the panels are AutomaticSize.X, so this also caps the panel itself.
local function updateBarWidths()
	local ui = refs
	if not ui then
		return
	end
	local camera = workspace.CurrentCamera
	local viewportX = if camera then camera.ViewportSize.X else 1280
	local maxSlotsWidth = math.max(240, viewportX - 64)
	ui.slots.Size = UDim2.fromOffset(math.min(barSlotsContentWidth(#hotbarItems), maxSlotsWidth), 82)
	ui.buildSlots.Size = UDim2.fromOffset(math.min(barSlotsContentWidth(#buildItems), maxSlotsWidth), 82)
end

local function refreshSatchelFilterStyles()
	for name, button in satchelFilterButtons do
		local active = name == satchelFilter
		button.BackgroundColor3 = if active then Palette.SAGE else Palette.SAND
		local tint = if active then Palette.CREAM else Palette.MUTED
		local label = IconKit.SatchelLabels[name]
		if label then
			label.TextColor3 = tint
		end
		local icon = IconKit.SatchelHandles[name]
		if icon then
			IconKit.setColor(icon, tint)
		end
	end
end

local function refreshHotbar()
	local ui = getRefs()
	ensureSelection()
	local previousCanvasX = ui.slots.CanvasPosition.X

	for _, child in ui.slots:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local owned: { Types.ItemDef } = {}
	for _, item in ItemsConfig.getSorted() do
		-- Furniture lives in the Build Mode bar. The satchel filter decides
		-- which of the remaining carried items are visible.
		if item.Category ~= "Furniture" and itemOwned(item.Id) and matchesSatchelFilter(item) then
			table.insert(owned, item)
		end
	end
	hotbarItems = owned

	if #owned == 0 then
		local emptyText = if satchelFilter == "Finds"
			then "No finds yet. Forage the trail or cast a line."
			elseif satchelFilter == "Materials" then "No materials yet. Chop trees in the forest."
			elseif satchelFilter == "All" then "Your satchel is empty. Visit the Seed Shop."
			else `Nothing in {satchelFilter} right now.`
		makeLabel(ui.slots, {
			Size = UDim2.fromOffset(360, 82),
			Text = emptyText,
			TextColor3 = Palette.MUTED,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	else
		for index, item in owned do
			local capturedItem = item
			local count = snapshot.Inventory[item.Id] or 0
			local selected = item.Id == selectedItemId

			local tint = hotbarSlotTint(item)
			local slot = makeButton(ui.slots, {
				Name = item.Id,
				Size = UDim2.fromOffset(70, 82),
				BackgroundColor3 = if selected then tint:Lerp(Palette.SAGE, 0.2) else tint,
				Text = "",
				AutoButtonColor = false,
			})
			slot:SetAttribute("HotbarSlot", true)
			addCorner(slot, 12)
			addStroke(slot, if selected then Palette.SAGE else Palette.SAND, if selected then 2 else 1)

			makeIconBubble(slot, item, 36, UDim2.fromOffset(17, 7))

			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 14),
				Position = UDim2.fromOffset(4, 48),
				Text = hotbarItemName(item),
				TextColor3 = if selected then Palette.SAGE_DARK else Palette.CHARCOAL,
				TextSize = 10,
				Font = Enum.Font.GothamMedium,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			local badge = Instance.new("Frame")
			badge.Size = UDim2.fromOffset(24, 18)
			badge.Position = UDim2.new(1, -6, 0, 6)
			badge.AnchorPoint = Vector2.new(1, 0)
			badge.BackgroundColor3 = Palette.CHARCOAL
			badge.BackgroundTransparency = 0.08
			badge.BorderSizePixel = 0
			addCorner(badge, 9)
			badge.Parent = slot

			makeLabel(badge, {
				Size = UDim2.fromScale(1, 1),
				Text = tostring(count),
				TextColor3 = Palette.CREAM,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})

			local categoryText, categoryColor = hotbarCategoryLabel(item)
			local keyHint = if index <= 9 then `{index} · {categoryText}` else categoryText
			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 11),
				Position = UDim2.fromOffset(4, 66),
				Text = keyHint,
				TextColor3 = categoryColor,
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
			})

			slot.Activated:Connect(function()
				if not canSelectHotbar(capturedItem) then
					return
				end
				selectedItemId = capturedItem.Id
				refreshHotbar()
			end)
		end
	end

	updateBarWidths()
	refreshSatchelFilterStyles()
	local resizeNow = resizeNowPlayingHook
	if resizeNow then
		task.defer(resizeNow)
	end

	-- Keep the user's scroll place across rebuilds, but reveal the newly
	-- selected slot when selection changes (e.g. number keys past the edge).
	local selectionChanged = selectedItemId ~= lastHotbarScrollSelection
	lastHotbarScrollSelection = selectedItemId
	local targetCanvasX = previousCanvasX
	if selectionChanged and selectedItemId then
		for index, item in hotbarItems do
			if item.Id == selectedItemId then
				local left = (index - 1) * 78
				local right = left + 70
				local viewWidth = ui.slots.Size.X.Offset
				if left < previousCanvasX then
					targetCanvasX = left
				elseif right > previousCanvasX + viewWidth then
					targetCanvasX = right - viewWidth
				end
				break
			end
		end
	end
	task.defer(function()
		if ui.slots.Parent then
			ui.slots.CanvasPosition = Vector2.new(math.max(0, targetCanvasX), 0)
		end
	end)

	local selected = if selectedItemId then ItemsConfig.get(selectedItemId) else nil
	ui.selectedLabel.Text = if selected then `Selected  ·  {selected.DisplayName}` else "Select an item"
	syncHeldItem()
end

local function selectHotbarIndex(index: number)
	local item = hotbarItems[index]
	if not item or not canSelectHotbar(item) then
		return
	end

	selectedItemId = item.Id
	refreshHotbar()
end

local function refreshBuildBar()
	local ui = getRefs()
	local previousCanvasX = ui.buildSlots.CanvasPosition.X
	for _, child in ui.buildSlots:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local owned: { Types.ItemDef } = {}
	for _, item in ItemsConfig.getByCategory("Furniture") do
		if itemOwned(item.Id) then
			table.insert(owned, item)
		end
	end
	buildItems = owned

	if selectedBuildItemId and not itemOwned(selectedBuildItemId) then
		selectedBuildItemId = nil
	end
	if not selectedBuildItemId and #owned > 0 then
		selectedBuildItemId = owned[1].Id
	end

	if #owned == 0 then
		makeLabel(ui.buildSlots, {
			Size = UDim2.fromOffset(360, 82),
			Text = "No furniture yet · Craft pieces at the Carpentry Stand.",
			TextColor3 = Palette.MUTED,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	else
		for index, item in owned do
			local capturedItem = item
			local count = snapshot.Inventory[item.Id] or 0
			local selected = item.Id == selectedBuildItemId
			local tint = hotbarSlotTint(item)

			local slot = makeButton(ui.buildSlots, {
				Name = item.Id,
				Size = UDim2.fromOffset(70, 82),
				BackgroundColor3 = if selected then tint:Lerp(Palette.SAGE, 0.2) else tint,
				Text = "",
				AutoButtonColor = false,
			})
			addCorner(slot, 12)
			addStroke(slot, if selected then Palette.SAGE else Palette.SAND, if selected then 2 else 1)

			makeIconBubble(slot, item, 36, UDim2.fromOffset(17, 7))

			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 14),
				Position = UDim2.fromOffset(4, 48),
				Text = item.DisplayName,
				TextColor3 = if selected then Palette.SAGE_DARK else Palette.CHARCOAL,
				TextSize = 10,
				Font = Enum.Font.GothamMedium,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			local badge = Instance.new("Frame")
			badge.Size = UDim2.fromOffset(24, 18)
			badge.Position = UDim2.new(1, -6, 0, 6)
			badge.AnchorPoint = Vector2.new(1, 0)
			badge.BackgroundColor3 = Palette.CHARCOAL
			badge.BackgroundTransparency = 0.08
			badge.BorderSizePixel = 0
			addCorner(badge, 9)
			badge.Parent = slot
			makeLabel(badge, {
				Size = UDim2.fromScale(1, 1),
				Text = tostring(count),
				TextColor3 = Palette.CREAM,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})

			local keyHint = if index <= 9 then `{index} · BUILD` else "BUILD"
			makeLabel(slot, {
				Size = UDim2.new(1, -8, 0, 11),
				Position = UDim2.fromOffset(4, 66),
				Text = keyHint,
				TextColor3 = Palette.SAGE_DARK,
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
			})

			slot.Activated:Connect(function()
				selectedBuildItemId = capturedItem.Id
				refreshBuildBar()
			end)
		end
	end

	updateBarWidths()
	task.defer(function()
		if ui.buildSlots.Parent then
			ui.buildSlots.CanvasPosition = Vector2.new(math.max(0, previousCanvasX), 0)
		end
	end)

	local state = snapshot.Shelter
	ui.buildCapacityLabel.Text = `Placed: {state.PlacedCount} / {state.MaxFurniture} · Yard + House`
end

local function refreshBuildActionButtons()
	local ui = refs
	if not ui then
		return
	end
	local pickup = buildPickupActiveUi
	local move = buildMoveActiveUi
	local busy = pickup or move
	ui.rotateButton.Text = `ROTATE {buildActionRotation * 90}° [R]`
	ui.rotateButton.BackgroundColor3 = if busy then Palette.SAND else Palette.SAGE
	ui.rotateButton.TextColor3 = if busy then Palette.MUTED else Palette.CREAM
	ui.moveButton.Text = if move then "MOVING [G]" else "MOVE [G]"
	ui.moveButton.BackgroundColor3 = if move then Palette.SKY_BLUE else Palette.SAND
	ui.moveButton.TextColor3 = if move then Palette.CREAM else Palette.CHARCOAL
	ui.pickupButton.Text = if pickup then "PLACING [X]" else if move then "CANCEL [X]" else "PICK UP [X]"
	ui.pickupButton.BackgroundColor3 = if pickup then Palette.BRICK else Palette.SAND
	ui.pickupButton.TextColor3 = if pickup then Palette.CREAM else Palette.CHARCOAL
end

local function selectBuildIndex(index: number)
	local item = buildItems[index]
	if not item then
		return
	end
	selectedBuildItemId = item.Id
	refreshBuildBar()
end

local function makePanel(parent: Frame, title: string, subtitle: string, listHeight: number): (Frame, ScrollingFrame)
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(520, 560)
	panel.BackgroundColor3 = Palette.PANEL
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Active = true
	panel.ZIndex = 2
	addCorner(panel, 20)
	addStroke(panel, Palette.SAND, 2)
	panel.Parent = parent
	addResponsiveScale(panel)

	makeLabel(panel, {
		Size = UDim2.new(1, -100, 0, 30),
		Position = UDim2.fromOffset(22, 18),
		Text = title,
		Font = Enum.Font.GothamBold,
		TextSize = 25,
		TextColor3 = Palette.CHARCOAL,
	})

	makeLabel(panel, {
		Name = "Subtitle",
		Size = UDim2.new(1, -100, 0, 18),
		Position = UDim2.fromOffset(24, 50),
		Text = subtitle,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = Palette.MUTED,
	})

	local close = makeButton(panel, {
		Size = UDim2.fromOffset(32, 32),
		Position = UDim2.new(1, -20, 0, 18),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Palette.SAND,
		Text = "X",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 13,
		ZIndex = 3,
	})
	addCorner(close, 16)
	close.Activated:Connect(function()
		UIController.closePanel()
	end)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(20, 88)
	list.Size = UDim2.new(1, -40, 0, listHeight)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = Palette.SAGE
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	return panel, list
end

local function makeRow(parent: ScrollingFrame, height: number, order: number): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, height)
	row.BackgroundColor3 = Color3.fromRGB(244, 237, 224)
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	addCorner(row, 12)
	addStroke(row, Color3.fromRGB(235, 225, 208), 1)
	row.Parent = parent
	return row
end

local function makeSmallButton(parent: Frame, text: string, position: UDim2, size: UDim2): TextButton
	local button = makeButton(parent, {
		Position = position,
		AnchorPoint = Vector2.new(1, 0),
		Size = size,
		BackgroundColor3 = Palette.SAGE,
		Text = text,
		TextColor3 = Palette.CREAM,
		TextSize = 12,
	})
	addCorner(button, 9)
	addHover(button, Palette.SAGE, Palette.SAGE_DARK)
	return button
end

local function makeSellControl(
	parent: Frame,
	text: string,
	position: UDim2,
	size: UDim2,
	background: Color3,
	textColor: Color3,
	hover: Color3
): TextButton
	local button = makeButton(parent, {
		Position = position,
		Size = size,
		BackgroundColor3 = background,
		Text = text,
		TextColor3 = textColor,
		TextSize = 11,
	})
	addCorner(button, 8)
	addHover(button, background, hover)
	return button
end

local function refreshShop()
	local ui = getRefs()
	clearGuiChildren(ui.shopList)

	local seeds = {}
	for _, item in ItemsConfig.getByCategory("Seed") do
		if not item.MerchantOnly then
			table.insert(seeds, item)
		end
	end
	if #seeds == 0 then
		makeLabel(ui.shopList, {
			Size = UDim2.new(1, -12, 0, 60),
			Text = "The seed shelves are empty today.",
			TextColor3 = Palette.MUTED,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		return
	end

	for index, seed in seeds do
		local currentSeed = seed
		local crop = ItemsConfig.getCropBySeed(seed.Id)
		if crop then
			local row = makeRow(ui.shopList, 82, index)
			makeIconBubble(row, seed, 44, UDim2.fromOffset(12, 19))

			makeLabel(row, {
				Size = UDim2.new(1, -330, 0, 22),
				Position = UDim2.fromOffset(68, 8),
				Text = crop.DisplayName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = Palette.CHARCOAL,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			makeLabel(row, {
				Size = UDim2.new(1, -220, 0, 16),
				Position = UDim2.fromOffset(68, 31),
				Text = `{formatGrowth(crop.GrowthTimeSeconds)} grow  ·  {crop.WaterSpeedMultiplier}x watered`,
				TextColor3 = Palette.MUTED,
				TextSize = 11,
			})

			makeLabel(row, {
				Size = UDim2.new(1, -220, 0, 16),
				Position = UDim2.fromOffset(68, 50),
				Text = `Owned: {snapshot.Inventory[seed.Id] or 0}`,
				TextColor3 = Palette.SAGE_DARK,
				TextSize = 11,
				Font = Enum.Font.GothamMedium,
			})

			local price = seed.BuyPrice or 0
			makeLabel(row, {
				Size = UDim2.fromOffset(112, 14),
				Position = UDim2.new(1, -12, 0, 6),
				AnchorPoint = Vector2.new(1, 0),
				Text = `{price}c each`,
				TextColor3 = Palette.GOLD,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Right,
			})

			local buyOne = makeSmallButton(row, "x1", UDim2.new(1, -70, 0, 42), UDim2.fromOffset(42, 30))
			buyOne.Activated:Connect(function()
				Net.fireServer(Net.Events.BuySeed, currentSeed.Id, 1)
			end)

			local buyFive = makeSmallButton(row, "x5", UDim2.new(1, -12, 0, 42), UDim2.fromOffset(42, 30))
			buyFive.Activated:Connect(function()
				Net.fireServer(Net.Events.BuySeed, currentSeed.Id, 5)
			end)
		end
	end
end

local SELLABLE_CATEGORIES: { [Types.ItemCategory]: boolean } = {
	Crop = true,
	Forage = true,
	Fish = true,
	RareFind = true,
}

local function isSellableItem(item: Types.ItemDef): boolean
	return item.SellPrice ~= nil and SELLABLE_CATEGORIES[item.Category] == true
end

local function getSellSummary(): (number, number)
	local total = 0
	local count = 0
	for _, item in ItemsConfig.getSorted() do
		local owned = snapshot.Inventory[item.Id] or 0
		if owned > 0 and isSellableItem(item) and item.SellPrice then
			total += item.SellPrice * owned
			count += owned
		end
	end
	return total, count
end

-- Computed from the live configs (never hardcoded) so the Selling Stand can
-- tag rows the server protects when ProtectUpgradeMaterials is on.
local upgradeMaterialCache: { [string]: boolean }? = nil
local function isUpgradeMaterial(itemId: string): boolean
	local cached = upgradeMaterialCache
	if cached then
		return cached[itemId] == true
	end
	local set: { [string]: boolean } = {}
	for _, tiers in ToolsConfig.Tiers do
		for _, def in tiers do
			if def.Tier > 1 then
				for id in def.Materials do
					set[id] = true
				end
			end
		end
	end
	for _, zone in LandConfig.Zones do
		for id in zone.Materials do
			set[id] = true
		end
	end
	for _, tierDef in ShelterConfig.Tiers do
		local cost = tierDef.UpgradeCost
		if cost then
			for id in cost.Items do
				set[id] = true
			end
		end
	end
	-- Crafting materials for furniture are protected too: Sell All should not
	-- quietly consume wood or resin the player is saving for a build.
	for _, furnitureDef in FurnitureConfig.getAll() do
		local craftCost = furnitureDef.CraftCost
		if craftCost then
			for id in craftCost do
				set[id] = true
			end
		end
	end
	upgradeMaterialCache = set
	return set[itemId] == true
end

local function maturePlotCount(): number
	local count = 0
	for _, plot in snapshot.Plots do
		if plot.Stage == "Mature" then
			count += 1
		end
	end
	return count
end

local function formatCountdown(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", math.floor(total / 60), total % 60)
end

local function refreshSell()
	local ui = getRefs()
	local scrollPosition = ui.sellList.CanvasPosition
	clearGuiChildren(ui.sellList)
	local protectMaterials = SettingsController.getBoolean("ProtectUpgradeMaterials")
	local protectedCount = 0

	local sellable = ItemsConfig.getSorted()
	local shown = 0
	for _, cropItem in sellable do
		local currentCrop = cropItem
		local owned = math.max(0, math.floor(snapshot.Inventory[cropItem.Id] or 0))
		if owned > 0 and isSellableItem(cropItem) then
			shown += 1
			local locked = snapshot.LockedItems[cropItem.Id] == true
			local protectedMaterial = protectMaterials and isUpgradeMaterial(cropItem.Id)
			if locked or protectedMaterial then
				protectedCount += owned
			end
			local unitPrice = cropItem.SellPrice or 0
			local quantity = math.clamp(math.floor(sellQuantities[cropItem.Id] or 1), 1, owned)
			sellQuantities[cropItem.Id] = quantity

			local row = makeRow(ui.sellList, 96, shown)
			local rarityColor = if cropItem.Rarity then ExplorationConfig.getRarityColor(cropItem.Rarity) else nil
			if rarityColor then
				row.BackgroundColor3 = rarityColor:Lerp(Color3.new(1, 1, 1), 0.86)
			end
			if cropItem.IsMutated then
				row.BackgroundColor3 = Color3.fromRGB(244, 233, 250)
			end
			if locked then
				row.BackgroundColor3 = row.BackgroundColor3:Lerp(Palette.GOLD, 0.16)
			end
			makeIconBubble(row, cropItem, 40, UDim2.fromOffset(12, 18))

			makeLabel(row, {
				Size = UDim2.new(1, -190, 0, 20),
				Position = UDim2.fromOffset(64, 8),
				Text = cropItem.DisplayName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = if cropItem.IsMutated
					then Palette.MUTATION
					elseif rarityColor then rarityColor
					else Palette.CHARCOAL,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})

			local categoryText = if cropItem.IsMutated
				then "Mutated Harvest"
				elseif cropItem.Category == "Crop" then "Harvest"
				elseif cropItem.Category == "Forage" then "Forage"
				elseif cropItem.Category == "Fish" then "Fish"
				elseif cropItem.Category == "RareFind" then "Rare Find"
				else cropItem.Category
			local rarityText = if cropItem.Rarity then `{cropItem.Rarity} ` else ""
			local protectionText = if locked
				then "  ·  LOCKED"
				elseif protectedMaterial then "  ·  UPGRADE MATERIAL"
				else ""

			makeLabel(row, {
				Size = UDim2.new(1, -80, 0, 16),
				Position = UDim2.fromOffset(64, 31),
				Text = `{rarityText}{categoryText}  ·  Unit value {unitPrice}c  ·  You have {owned}{protectionText}`,
				TextColor3 = if cropItem.IsMutated then Palette.MUTATION elseif rarityColor then rarityColor else Palette.MUTED,
				TextSize = 11,
			})

			local sellOne = makeSellControl(
				row,
				"Sell 1",
				UDim2.fromOffset(64, 55),
				UDim2.fromOffset(50, 28),
				Palette.GOLD,
				Palette.CREAM,
				Color3.fromRGB(168, 133, 55)
			)
			sellOne.Activated:Connect(function()
				Net.fireServer(Net.Events.SellCrop, currentCrop.Id, 1)
			end)

			local minus = makeSellControl(
				row,
				"-",
				UDim2.fromOffset(122, 55),
				UDim2.fromOffset(26, 28),
				Palette.SAND,
				Palette.CHARCOAL,
				Color3.fromRGB(214, 201, 180)
			)

			local quantityBox = Instance.new("TextBox")
			apply(quantityBox, {
				Name = "Quantity",
				Size = UDim2.fromOffset(40, 28),
				Position = UDim2.fromOffset(150, 55),
				BackgroundColor3 = Color3.fromRGB(255, 252, 245),
				BorderSizePixel = 0,
				Font = Enum.Font.GothamBold,
				Text = tostring(quantity),
				TextColor3 = Palette.CHARCOAL,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
				ClearTextOnFocus = true,
				PlaceholderText = "Qty",
				PlaceholderColor3 = Palette.MUTED,
			})
			addCorner(quantityBox, 8)
			addStroke(quantityBox, Palette.SAND, 1)
			quantityBox.Parent = row

			local plus = makeSellControl(
				row,
				"+",
				UDim2.fromOffset(194, 55),
				UDim2.fromOffset(26, 28),
				Palette.SAND,
				Palette.CHARCOAL,
				Color3.fromRGB(214, 201, 180)
			)

			local sellQuantity = makeSellControl(
				row,
				`Sell {quantity}`,
				UDim2.fromOffset(224, 55),
				UDim2.fromOffset(68, 28),
				Palette.GOLD,
				Palette.CREAM,
				Color3.fromRGB(168, 133, 55)
			)

			local sellAll = makeSellControl(
				row,
				"Sell All",
				UDim2.fromOffset(296, 55),
				UDim2.fromOffset(64, 28),
				Palette.SAND,
				Palette.CHARCOAL,
				Color3.fromRGB(214, 201, 180)
			)

			local totalLabel = makeLabel(row, {
				Name = "TotalValue",
				Size = UDim2.fromOffset(110, 20),
				Position = UDim2.new(1, -12, 0, 8),
				AnchorPoint = Vector2.new(1, 0),
				Text = `= {quantity * unitPrice}c`,
				TextColor3 = Palette.GOLD:Lerp(Palette.CHARCOAL, 0.2),
				TextSize = 12,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextYAlignment = Enum.TextYAlignment.Center,
			})

			local lockButton = makeButton(row, {
				Name = "LockButton",
				Position = UDim2.new(1, -12, 0, 55),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(28, 28),
				BackgroundColor3 = if locked then Palette.GOLD else Palette.SAND,
				Text = "L",
				TextColor3 = if locked then Palette.CREAM else Palette.CHARCOAL,
				TextSize = 11,
				ZIndex = 4,
			})
			addCorner(lockButton, 14)
			lockButton.Activated:Connect(function()
				Net.fireServer(Net.Events.LockItem, currentCrop.Id)
			end)

			local function refreshQuantityControls()
				quantity = math.clamp(quantity, 1, owned)
				sellQuantities[currentCrop.Id] = quantity
				quantityBox.Text = tostring(quantity)
				sellQuantity.Text = `Sell {quantity}`
				totalLabel.Text = `= {quantity * unitPrice}c`
				minus.TextColor3 = if quantity > 1 then Palette.CHARCOAL else Palette.MUTED
				plus.TextColor3 = if quantity < owned then Palette.CHARCOAL else Palette.MUTED
			end

			local function commitQuantity()
				local parsed = tonumber(quantityBox.Text)
				local target = quantity
				if parsed and parsed == parsed and parsed ~= math.huge and parsed ~= -math.huge then
					target = parsed
				end
				quantity = math.clamp(math.floor(target), 1, owned)
				refreshQuantityControls()
			end

			quantityBox.FocusLost:Connect(function()
				commitQuantity()
			end)

			minus.Activated:Connect(function()
				if quantity > 1 then
					quantity -= 1
					refreshQuantityControls()
				end
			end)

			plus.Activated:Connect(function()
				if quantity < owned then
					quantity += 1
					refreshQuantityControls()
				end
			end)

			sellQuantity.Activated:Connect(function()
				commitQuantity()
				Net.fireServer(Net.Events.SellCrop, currentCrop.Id, quantity)
			end)

			sellAll.Activated:Connect(function()
				Net.fireServer(Net.Events.SellCrop, currentCrop.Id, owned)
			end)

			refreshQuantityControls()
		end
	end

	if shown == 0 then
		makeLabel(ui.sellList, {
			Size = UDim2.new(1, -12, 0, 70),
			Text = "Nothing to sell yet.\nHarvest a crop, forage the trail, or catch a fish.",
			TextColor3 = Palette.MUTED,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
		})
	end

	local total, count = getSellSummary()
	ui.sellAllButton.Text = if count > 0 then `Sell All Goods  ·  {total}c` else "Sell All Goods"
	ui.sellAllButton.BackgroundColor3 = if count > 0 then Palette.GOLD else Color3.fromRGB(201, 190, 172)
	local protectOn = SettingsController.getBoolean("ProtectUpgradeMaterials")
	local protectState = if protectOn then "ON" else "OFF"
	ui.sellProtectChip.Text = if protectedCount > 0
		then `PROTECT UPGRADES: {protectState} · {protectedCount}`
		else `PROTECT UPGRADES: {protectState}`
	ui.sellProtectChip.BackgroundColor3 = if protectOn then Palette.SAGE else Palette.SAND
	ui.sellProtectChip.TextColor3 = if protectOn then Palette.CREAM else Palette.MUTED
	task.defer(function()
		ui.sellList.CanvasPosition = scrollPosition
	end)
end

local function styleShelterTabs(ui: UiRefs)
	local furnitureActive = shelterTab == "Furniture"
	ui.shelterFurnitureTab.BackgroundColor3 = if furnitureActive then Palette.SAGE else Palette.SAND
	ui.shelterFurnitureTab.TextColor3 = if furnitureActive then Palette.CREAM else Palette.CHARCOAL
	ui.shelterUpgradeTab.BackgroundColor3 = if not furnitureActive then Palette.SAGE else Palette.SAND
	ui.shelterUpgradeTab.TextColor3 = if not furnitureActive then Palette.CREAM else Palette.CHARCOAL
end

local function recipeItemSummary(recipe: Types.ShelterRecipe): string
	local parts: { string } = {}
	for itemId, quantity in recipe.Items do
		local item = ItemsConfig.get(itemId)
		table.insert(parts, `{quantity}x {if item then item.DisplayName else itemId}`)
	end
	if #parts == 0 then
		return ""
	end
	return ` + {table.concat(parts, ", ")}`
end

local function craftCostSummary(cost: { [string]: number }): (string, boolean)
	local function hexColor(color: Color3): string
		return string.format(
			"#%02X%02X%02X",
			math.round(math.clamp(color.R, 0, 1) * 255),
			math.round(math.clamp(color.G, 0, 1) * 255),
			math.round(math.clamp(color.B, 0, 1) * 255)
		)
	end

	local ids: { string } = {}
	for itemId in cost do
		table.insert(ids, itemId)
	end
	table.sort(ids, function(a: string, b: string): boolean
		local itemA = ItemsConfig.get(a)
		local itemB = ItemsConfig.get(b)
		local orderA = if itemA then itemA.Order else math.huge
		local orderB = if itemB then itemB.Order else math.huge
		if orderA ~= orderB then
			return orderA < orderB
		end
		return a < b
	end)

	local segments: { string } = {}
	local affordable = true
	for _, itemId in ids do
		local needed = cost[itemId]
		local item = ItemsConfig.get(itemId)
		local have = snapshot.Inventory[itemId] or 0
		local owned = have >= needed
		if not owned then
			affordable = false
		end
		local tint = if owned then Palette.SAGE_DARK else Palette.BRICK
		table.insert(
			segments,
			string.format(
				'<font color="%s">%d/%d %s</font>',
				hexColor(tint),
				have,
				needed,
				if item then item.DisplayName else itemId
			)
		)
	end
	return table.concat(segments, "  ·  "), affordable
end

local function refreshShelter()
	local ui = getRefs()
	clearGuiChildren(ui.shelterList)
	styleShelterTabs(ui)

	if shelterTab == "Furniture" then
		for index, def in FurnitureConfig.getAll() do
			local item = ItemsConfig.get(def.ItemId)
			-- Ferryman exclusives are sold only at the pier; never show a Craft
			-- button the server will always reject.
			if item and not def.MerchantOnly and not item.MerchantOnly then
				local craftCost = def.CraftCost
				local hasRecipe = craftCost ~= nil and next(craftCost) ~= nil
				local rowHeight = if hasRecipe then 112 else 88
				local row = makeRow(ui.shelterList, rowHeight, index)
				makeIconBubble(row, item, 42, UDim2.fromOffset(12, 18))

				makeLabel(row, {
					Size = UDim2.new(1, -210, 0, 20),
					Position = UDim2.fromOffset(64, 8),
					Text = def.DisplayName,
					Font = Enum.Font.GothamBold,
					TextSize = 15,
					TextColor3 = Palette.CHARCOAL,
					TextTruncate = Enum.TextTruncate.AtEnd,
				})

				makeLabel(row, {
					Size = UDim2.new(1, -170, 0, 16),
					Position = UDim2.fromOffset(64, 31),
					Text = `{def.Footprint.X}x{def.Footprint.Y} grid  ·  Comfort {def.ComfortScore}`,
					TextColor3 = Palette.MUTED,
					TextSize = 11,
				})

				makeLabel(row, {
					Size = UDim2.new(1, -170, 0, 16),
					Position = UDim2.fromOffset(64, 51),
					Text = `Owned: {snapshot.Inventory[def.ItemId] or 0}`,
					TextColor3 = Palette.SAGE_DARK,
					TextSize = 11,
					Font = Enum.Font.GothamMedium,
				})

				local canAffordCoins = snapshot.Coins >= def.Price
				local canAfford = canAffordCoins
				if hasRecipe then
					local summary, materialsOwned = craftCostSummary(craftCost :: { [string]: number })
					canAfford = canAffordCoins and materialsOwned
					makeLabel(row, {
						Size = UDim2.new(1, -150, 0, 32),
						Position = UDim2.fromOffset(64, 68),
						Text = summary,
						RichText = true,
						TextWrapped = true,
						TextColor3 = Palette.MUTED,
						TextSize = 10,
						TextYAlignment = Enum.TextYAlignment.Top,
					})
				end

				makeLabel(row, {
					Size = UDim2.fromOffset(86, 16),
					Position = UDim2.new(1, -12, 0, 8),
					AnchorPoint = Vector2.new(1, 0),
					Text = `Fee {def.Price}c`,
					TextColor3 = if canAffordCoins then Palette.GOLD else Palette.BRICK,
					TextSize = 12,
					Font = Enum.Font.GothamBold,
					TextXAlignment = Enum.TextXAlignment.Right,
				})

				local craftColor = if canAfford then Palette.SAGE else Color3.fromRGB(214, 203, 184)
				local craft = makeButton(row, {
					Position = UDim2.new(1, -12, 0, 42),
					AnchorPoint = Vector2.new(1, 0),
					Size = UDim2.fromOffset(70, 30),
					BackgroundColor3 = craftColor,
					Text = "Craft",
					TextColor3 = if canAfford then Palette.CREAM else Palette.MUTED,
					TextSize = 12,
				})
				addCorner(craft, 9)
				addHover(craft, craftColor, if canAfford then Palette.SAGE_DARK else craftColor)
				craft.Activated:Connect(function()
					Net.fireServer(Net.Events.BuyFurniture, def.ItemId)
				end)
			end
		end
		return
	end

	local state = snapshot.Shelter
	local current = ShelterConfig.get(state.Tier)
	if not current then
		makeLabel(ui.shelterList, {
			Size = UDim2.new(1, -12, 0, 80),
			Text = "Shelter information is still loading.",
			TextColor3 = Palette.MUTED,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		return
	end

	local currentCard = makeRow(ui.shelterList, 150, 1)
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 10),
		Text = "CURRENT HOME",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
	})
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 24),
		Position = UDim2.fromOffset(12, 28),
		Text = current.Name,
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextColor3 = Palette.CHARCOAL,
	})
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 32),
		Position = UDim2.fromOffset(12, 57),
		Text = current.Description,
		TextColor3 = Palette.MUTED,
		TextSize = 11,
		TextWrapped = true,
	})
	makeLabel(currentCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 100),
		Text = `{current.GridCellsX}x{current.GridCellsZ} grid  ·  Furniture {state.PlacedCount}/{current.MaxFurniture}  ·  Comfort {state.ComfortScore}`,
		TextColor3 = Palette.SAGE_DARK,
		TextSize = 11,
		Font = Enum.Font.GothamMedium,
	})

	local nextTier = ShelterConfig.getNext(current.Tier)
	if not nextTier then
		local maxCard = makeRow(ui.shelterList, 64, 2)
		makeLabel(maxCard, {
			Size = UDim2.new(1, -24, 0, 64),
			Position = UDim2.fromOffset(12, 0),
			Text = "Max Tier Reached · Your coastal home is complete.",
			TextColor3 = Palette.SAGE_DARK,
			TextSize = 14,
			Font = Enum.Font.GothamBold,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		return
	end

	local recipe = nextTier.UpgradeCost
	local costText = if recipe then `{recipe.Coins} Coins` else "Cost not set"
	local extras = if recipe then recipeItemSummary(recipe) else ""

	local nextCard = makeRow(ui.shelterList, 188, 2)
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 10),
		Text = "NEXT HOME",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 24),
		Position = UDim2.fromOffset(12, 28),
		Text = nextTier.Name,
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextColor3 = Palette.CHARCOAL,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 32),
		Position = UDim2.fromOffset(12, 57),
		Text = nextTier.Description,
		TextColor3 = Palette.MUTED,
		TextSize = 11,
		TextWrapped = true,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 100),
		Text = `{nextTier.GridCellsX}x{nextTier.GridCellsZ} grid  ·  Furniture cap {nextTier.MaxFurniture}`,
		TextColor3 = Palette.SAGE_DARK,
		TextSize = 11,
		Font = Enum.Font.GothamMedium,
	})
	makeLabel(nextCard, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(12, 120),
		Text = `Upgrade cost: {costText}{extras}`,
		TextColor3 = Palette.GOLD:Lerp(Palette.CHARCOAL, 0.2),
		TextSize = 12,
		Font = Enum.Font.GothamBold,
	})

	local upgrade = makeButton(nextCard, {
		Size = UDim2.new(1, -24, 0, 38),
		Position = UDim2.fromOffset(12, 144),
		BackgroundColor3 = Palette.SAGE,
		Text = "Upgrade Shelter",
		TextColor3 = Palette.CREAM,
		TextSize = 14,
	})
	addCorner(upgrade, 10)
	addHover(upgrade, Palette.SAGE, Palette.SAGE_DARK)
	upgrade.Activated:Connect(function()
		Net.fireServer(Net.Events.UpgradeShelter)
	end)
end

local function styleJournalTabs(ui: UiRefs)
	local tabs: { { Tab: Types.JournalTab, Button: TextButton } } = {
		{ Tab = "Mountain", Button = ui.journalMountainTab },
		{ Tab = "Coast", Button = ui.journalCoastTab },
		{ Tab = "Fish", Button = ui.journalFishTab },
	}
	for _, entry in tabs do
		local active = journalTab == entry.Tab
		entry.Button.BackgroundColor3 = if active then Palette.SAGE else Palette.SAND
		entry.Button.TextColor3 = if active then Palette.CREAM else Palette.CHARCOAL
		local icon = IconKit.JournalHandles[entry.Tab]
		if icon then
			IconKit.setColor(icon, if active then Palette.CREAM else Palette.CHARCOAL)
		end
	end
end

local function refreshJournal()
	local ui = getRefs()
	clearGuiChildren(ui.journalList)
	styleJournalTabs(ui)

	local items = ItemsConfig.getJournalItems(journalTab)
	for index, item in items do
		local entry = snapshot.Journal[item.Id]
		local discovered = entry ~= nil and entry.Count > 0
		local rarityColor = ExplorationConfig.getRarityColor(item.Rarity)

		local card = Instance.new("Frame")
		card.Name = `JournalCard_{item.Id}`
		card.Size = UDim2.fromOffset(230, 96)
		card.LayoutOrder = index
		card.BackgroundColor3 = if discovered
			then rarityColor:Lerp(Color3.new(1, 1, 1), 0.88)
			else Color3.fromRGB(238, 234, 225)
		card.BorderSizePixel = 0
		addCorner(card, 12)
		addStroke(card, if discovered then rarityColor else Color3.fromRGB(220, 212, 198), if discovered then 2 else 1)
		card.Parent = ui.journalList

		if discovered then
			makeIconBubble(card, item, 34, UDim2.fromOffset(10, 10))
		else
			local bubble = Instance.new("Frame")
			bubble.Size = UDim2.fromOffset(34, 34)
			bubble.Position = UDim2.fromOffset(10, 10)
			bubble.BackgroundColor3 = Color3.fromRGB(218, 212, 200)
			bubble.BorderSizePixel = 0
			addCorner(bubble, 8)
			bubble.Parent = card
			makeLabel(bubble, {
				Size = UDim2.fromScale(1, 1),
				Text = "?",
				TextColor3 = Palette.MUTED,
				TextSize = 16,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})
		end

		makeLabel(card, {
			Size = UDim2.new(1, -56, 0, 18),
			Position = UDim2.fromOffset(52, 8),
			Text = if discovered then item.DisplayName else "???",
			TextColor3 = if discovered then Palette.CHARCOAL else Palette.MUTED,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})

		if discovered then
			addRarityPill(card, item, UDim2.fromOffset(52, 29), UDim2.fromOffset(64, 14))
			makeLabel(card, {
				Size = UDim2.fromOffset(100, 14),
				Position = UDim2.fromOffset(122, 29),
				Text = `{item.SellPrice or 0}c`,
				TextColor3 = Palette.GOLD,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
			})
			makeLabel(card, {
				Size = UDim2.new(1, -56, 0, 14),
				Position = UDim2.fromOffset(52, 50),
				Text = `Found x{entry and entry.Count or 0}`,
				TextColor3 = Palette.MUTED,
				TextSize = 10,
			})
			makeLabel(card, {
				Size = UDim2.new(1, -56, 0, 24),
				Position = UDim2.fromOffset(52, 66),
				Text = item.Description,
				TextColor3 = Palette.MUTED,
				TextSize = 9,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
			})
		else
			local hintTab: Types.JournalTab = item.JournalTab or "Mountain"
			local hint = ExplorationConfig.BiomeHints[hintTab]
			makeLabel(card, {
				Size = UDim2.new(1, -56, 0, 48),
				Position = UDim2.fromOffset(52, 30),
				Text = hint,
				TextColor3 = Palette.MUTED,
				TextSize = 10,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
			})
		end
	end

	local discovered, total = getJournalCompletion()
	ui.journalCompletion.Text = `{discovered} / {total} discovered`
end

local function refreshTravel()
	local ui = getRefs()
	clearGuiChildren(ui.travelList)

	for _, destination in TravelConfig.Destinations do
		local accent = destination.AccentColor
		local row = makeRow(ui.travelList, 84, destination.Order)
		row.Name = `TravelCard_{destination.Id}`

		local bubble = Instance.new("Frame")
		bubble.Size = UDim2.fromOffset(52, 52)
		bubble.Position = UDim2.fromOffset(14, 16)
		bubble.BackgroundColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.78)
		bubble.BorderSizePixel = 0
		addCorner(bubble, 26)
		addStroke(bubble, accent:Lerp(Palette.CREAM, 0.3), 1)
		bubble.Parent = row

		IconKit.draw(bubble, IconKit.resolveTravel(destination.Icon, destination.Id), 30, accent:Lerp(Palette.CHARCOAL, 0.25))

		makeLabel(row, {
			Size = UDim2.new(1, -210, 0, 22),
			Position = UDim2.fromOffset(80, 14),
			Text = destination.DisplayName,
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = Palette.CHARCOAL,
		})

		makeLabel(row, {
			Size = UDim2.new(1, -210, 0, 18),
			Position = UDim2.fromOffset(80, 37),
			Text = destination.Subtitle,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = Palette.MUTED,
		})

		local ready = maturePlotCount()
		if destination.Id == "homestead" and ready > 0 then
			local pill = makeLabel(row, {
				Size = UDim2.fromOffset(84, 18),
				Position = UDim2.fromOffset(80, 58),
				Text = `{ready} Ready`,
				BackgroundColor3 = Palette.SAGE,
				BackgroundTransparency = 0,
				TextColor3 = Palette.CREAM,
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})
			addCorner(pill, 7)
		end

		local go = makeButton(row, {
			Position = UDim2.new(1, -16, 0, 25),
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.fromOffset(104, 34),
			BackgroundColor3 = accent,
			Text = "TRAVEL",
			TextColor3 = Palette.CREAM,
			TextSize = 12,
			ZIndex = 4,
		})
		addCorner(go, 9)
		addHover(go, accent, accent:Lerp(Palette.CHARCOAL, 0.2))
		go.Activated:Connect(function()
			UIController.closePanel()
			Net.fireServer(Net.Events.TeleportRequest, destination.Id)
		end)
	end
end

local function ownedCount(itemId: string): number
	return snapshot.Inventory[itemId] or 0
end

local function materialLine(materials: { [string]: number }): string
	local parts = {}
	for itemId, needed in materials do
		local item = ItemsConfig.get(itemId)
		local name = if item then item.DisplayName else itemId
		parts[#parts + 1] = `{name} {ownedCount(itemId)}/{needed}`
	end
	return table.concat(parts, "  ·  ")
end

local function refreshWorkshop()
	local ui = getRefs()
	clearGuiChildren(ui.workshopList)

	for order, rawLine in ToolsConfig.lines() do
		local line = rawLine :: any
		local current = toolsState and toolsState.Tiers and toolsState.Tiers[line] or 1
		local tierDef = ToolsConfig.getTier(line, current)
		local nextDef = ToolsConfig.nextTier(line, current)
		local row = makeRow(ui.workshopList, 132, order)

		makeLabel(row, {
			Size = UDim2.new(1, -120, 0, 20),
			Position = UDim2.fromOffset(16, 12),
			Text = ToolsConfig.LineNames[line] or line,
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = Palette.CHARCOAL,
		})
		makeLabel(row, {
			Size = UDim2.new(1, -120, 0, 18),
			Position = UDim2.fromOffset(16, 36),
			Text = if tierDef then tierDef.Name else "",
			Font = Enum.Font.Gotham,
			TextSize = 13,
			TextColor3 = Palette.SAGE,
		})

		local statText = ""
		if tierDef then
			if line == "WateringCan" then
				statText = `{tierDef.WaterSpeedMultiplier}x speed · radius {tierDef.WaterRadius}`
			elseif line == "FishingRod" then
				statText = `{tierDef.LuckMultiplier}x luck · +{math.round((tierDef.SweetSpotBonus or 0) * 100)}% sweet spot`
			elseif line == "Axe" then
				statText = `{tierDef.ChopPower or 1}x chop power · trees up to {tierDef.MaxTreeScale or 1.75}x size`
			else
				statText = `{tierDef.LuckMultiplier}x luck · {math.round((tierDef.DoubleDropChance or 0) * 100)}% double drop`
			end
		end
		makeLabel(row, {
			Size = UDim2.new(1, -120, 0, 18),
			Position = UDim2.fromOffset(16, 58),
			Text = statText,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = Palette.MUTED,
		})

		if nextDef then
			makeLabel(row, {
				Size = UDim2.new(1, -120, 0, 18),
				Position = UDim2.fromOffset(16, 78),
				Text = `Next: {nextDef.Name} · {nextDef.Cost} Coins`,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				TextColor3 = Palette.GOLD,
			})
			makeLabel(row, {
				Size = UDim2.new(1, -130, 0, 18),
				Position = UDim2.fromOffset(16, 98),
				Text = materialLine(nextDef.Materials),
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = Palette.MUTED,
			})

			local reserve = EconomyConfig.MinimumCoins
			local canAfford = snapshot.Coins - nextDef.Cost >= reserve
			local hasMats = true
			for itemId, needed in nextDef.Materials do
				if ownedCount(itemId) < needed then
					hasMats = false
				end
			end
			local button = makeButton(row, {
				Position = UDim2.new(1, -16, 0, 48),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(92, 36),
				BackgroundColor3 = if canAfford and hasMats then Palette.SAGE else Palette.SAND,
				Text = "UPGRADE",
				TextColor3 = if canAfford and hasMats then Palette.CREAM else Palette.MUTED,
				TextSize = 11,
				ZIndex = 4,
			})
			addCorner(button, 9)
			addHover(button, if canAfford and hasMats then Palette.SAGE else Palette.SAND, if canAfford and hasMats then Palette.SAGE:Lerp(Palette.CHARCOAL, 0.18) else Palette.SAND)
			button.Activated:Connect(function()
				if canAfford and hasMats then
					Net.fireServer(Net.Events.ToolUpgradeRequest, line)
				else
					showToast("You need more Coins or materials for that upgrade.", "error")
				end
			end)
		else
			local badge = makeLabel(row, {
				Size = UDim2.fromOffset(90, 26),
				Position = UDim2.new(1, -16, 0, 48),
				AnchorPoint = Vector2.new(1, 0),
				Text = "MAXED",
				Font = Enum.Font.GothamBold,
				TextSize = 11,
				TextColor3 = Palette.CREAM,
				BackgroundColor3 = Palette.GOLD,
			})
			addCorner(badge, 9)
		end
	end
end

local function refreshLand()
	local ui = getRefs()
	clearGuiChildren(ui.landList)

	for order, zoneId in LandConfig.ZoneOrder do
		local zone = LandConfig.getZone(zoneId)
		if zone then
		local unlocked = zonesState and zonesState.Unlocked and zonesState.Unlocked[zone.Id] == true
		local row = makeRow(ui.landList, 136, order)
		makeLabel(row, {
			Size = UDim2.new(1, -120, 0, 20),
			Position = UDim2.fromOffset(16, 12),
			Text = zone.DisplayName,
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = Palette.CHARCOAL,
		})
		makeLabel(row, {
			Size = UDim2.new(1, -120, 0, 18),
			Position = UDim2.fromOffset(16, 36),
			Text = `+{zone.PlotCount} plots · {zone.Subtitle}`,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = Palette.MUTED,
		})
		local materials = materialLine(zone.Materials)
		makeLabel(row, {
			Size = UDim2.new(1, -130, 0, 18),
			Position = UDim2.fromOffset(16, 58),
			Text = `{zone.Cost} Coins  ·  {materials}`,
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextColor3 = Palette.GOLD,
		})
		makeLabel(row, {
			Size = UDim2.new(1, -130, 0, 18),
			Position = UDim2.fromOffset(16, 80),
			Text = if zone.GrowthMultiplier > 1 then `Grows {zone.GrowthMultiplier}x faster by the sea.` else "Sheltered terrace above the home farm.",
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextColor3 = Palette.MUTED,
		})

		local hasMats = true
		for itemId, needed in zone.Materials do
			if ownedCount(itemId) < needed then
				hasMats = false
			end
		end
		local canClaim = snapshot.Coins - zone.Cost >= EconomyConfig.MinimumCoins and hasMats
		local button = makeButton(row, {
			Position = UDim2.new(1, -16, 0, 52),
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.fromOffset(104, 36),
			BackgroundColor3 = if unlocked then Palette.GOLD elseif canClaim then Palette.SAGE else Palette.SAND,
			Text = if unlocked then "OWNED" else "CLAIM LAND",
			TextColor3 = if unlocked or canClaim then Palette.CREAM else Palette.MUTED,
			TextSize = 10,
			ZIndex = 4,
		})
		addCorner(button, 9)
		if not unlocked then
			button.Activated:Connect(function()
				if canClaim then
					Net.fireServer(Net.Events.LandUnlockRequest, zone.Id)
				else
					showToast("You need more Coins or materials to claim this land.", "error")
				end
			end)
		end
		end
	end
end

-- Only the subtitle changes between full merchant rebuilds, so the 1 Hz tick
-- can refresh the departure countdown without destroying the buttons.
local function updateMerchantSubtitle()
	local ui = refs
	if not ui then
		return
	end
	local label = ui.merchantSubtitle
	if not label then
		return
	end
	local docked = merchantState and merchantState.Docked == true
	local remaining = if merchantState and merchantState.DepartAt and merchantState.DepartAt > 0
		then math.max(0, merchantState.DepartAt - os.time())
		else 0
	local visitLabel = if merchantState and typeof(merchantState.VisitLabel) == "string" and merchantState.VisitLabel ~= ""
		then merchantState.VisitLabel
		else "High demand today"
	label.Text = if docked
		then `Departing in {formatGrowth(remaining)} · {visitLabel}`
		else "The ferry is away. The minute roulette may bring him back."
	label.TextColor3 = if docked then Palette.SAGE else Palette.MUTED
end

local function refreshMerchant()
	local ui = getRefs()
	clearGuiChildren(ui.merchantList)
	updateMerchantSubtitle()
	local docked = merchantState and merchantState.Docked == true

	local rowIndex = 0
	local tabRow = makeRow(ui.merchantList, 48, rowIndex)
	rowIndex += 1
	local demandTab = makeButton(tabRow, {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(150, 32),
		BackgroundColor3 = Palette.SAGE,
		Text = "HIGH DEMAND",
		TextColor3 = Palette.CREAM,
		TextSize = 12,
	})
	local rareTab = makeButton(tabRow, {
		Position = UDim2.fromOffset(170, 8),
		Size = UDim2.fromOffset(140, 32),
		BackgroundColor3 = Palette.SAGE,
		Text = "RARE GOODS",
		TextColor3 = Palette.CREAM,
		TextSize = 12,
	})
	demandTab.BackgroundColor3 = if merchantTab == "Demand" then Palette.SAGE else Palette.SAND
	demandTab.TextColor3 = if merchantTab == "Demand" then Palette.CREAM else Palette.MUTED
	rareTab.BackgroundColor3 = if merchantTab == "Rare" then Palette.SAGE else Palette.SAND
	rareTab.TextColor3 = if merchantTab == "Rare" then Palette.CREAM else Palette.MUTED
	demandTab.Activated:Connect(function()
		merchantTab = "Demand"
		refreshMerchant()
	end)
	rareTab.Activated:Connect(function()
		merchantTab = "Rare"
		refreshMerchant()
	end)

	if not docked then
		local away = makeRow(ui.merchantList, 80, rowIndex)
		makeLabel(away, {
			Size = UDim2.new(1, -32, 0, 40),
			Position = UDim2.fromOffset(16, 20),
			Text = "The Ferryman is away. A minute roulette may bring him back — listen for the toast.",
			Font = Enum.Font.Gotham,
			TextSize = 13,
			TextColor3 = Palette.MUTED,
			TextWrapped = true,
		})
		return
	end

	if merchantTab == "Demand" then
		local list = if merchantState and merchantState.Featured then merchantState.Featured else {}
		if #list == 0 then
			local empty = makeRow(ui.merchantList, 60, rowIndex)
			makeLabel(empty, {
				Size = UDim2.new(1, -32, 0, 30),
				Position = UDim2.fromOffset(16, 15),
				Text = "No featured goods this visit.",
				Font = Enum.Font.Gotham,
				TextSize = 13,
				TextColor3 = Palette.MUTED,
			})
		end
		for _, offer in list do
			local row = makeRow(ui.merchantList, 76, rowIndex)
			rowIndex += 1
			makeLabel(row, {
				Size = UDim2.new(1, -210, 0, 20),
				Position = UDim2.fromOffset(16, 12),
				Text = offer.DisplayName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = Palette.CHARCOAL,
			})
			makeLabel(row, {
				Size = UDim2.new(1, -210, 0, 18),
				Position = UDim2.fromOffset(16, 36),
				Text = `You have {ownedCount(offer.ItemId)} · base {offer.BasePrice} Coins`,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = Palette.MUTED,
			})
			local pill = makeLabel(row, {
				Size = UDim2.fromOffset(78, 22),
				Position = UDim2.fromOffset(16, 54),
				Text = `{offer.Multiplier}x`,
				Font = Enum.Font.GothamBold,
				TextSize = 11,
				TextColor3 = Palette.CREAM,
				BackgroundColor3 = Palette.GOLD,
			})
			addCorner(pill, 8)
			makeLabel(row, {
				Size = UDim2.fromOffset(90, 22),
				Position = UDim2.fromOffset(100, 54),
				Text = `{offer.Price} ea`,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				TextColor3 = Palette.CHARCOAL,
			})
			local sell = makeButton(row, {
				Position = UDim2.new(1, -16, 0, 20),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(84, 34),
				BackgroundColor3 = Palette.SAGE,
				Text = "SELL 1",
				TextColor3 = Palette.CREAM,
				TextSize = 11,
				ZIndex = 4,
			})
			addCorner(sell, 9)
			addHover(sell, Palette.SAGE, Palette.SAGE:Lerp(Palette.CHARCOAL, 0.18))
			sell.Activated:Connect(function()
				Net.fireServer(Net.Events.MerchantSell, offer.ItemId, 1)
			end)
		end
		local sellAllRow = makeRow(ui.merchantList, 54, rowIndex)
		rowIndex += 1
		local sellAll = makeButton(sellAllRow, {
			Position = UDim2.fromOffset(12, 8),
			Size = UDim2.new(1, -24, 0, 38),
			BackgroundColor3 = Palette.GOLD,
			Text = "SELL ALL FEATURED GOODS",
			TextColor3 = Palette.CREAM,
			TextSize = 12,
			ZIndex = 4,
		})
		sellAll.Activated:Connect(function()
			Net.fireServer(Net.Events.MerchantSellAll)
		end)
	else
		local list = if merchantState and merchantState.Rare then merchantState.Rare else {}
		for _, offer in list do
			local row = makeRow(ui.merchantList, 96, rowIndex)
			rowIndex += 1
			local item = ItemsConfig.get(offer.ItemId)
			makeLabel(row, {
				Size = UDim2.new(1, -210, 0, 20),
				Position = UDim2.fromOffset(16, 12),
				Text = offer.DisplayName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = Palette.CHARCOAL,
			})
			makeLabel(row, {
				Size = UDim2.new(1, -210, 0, 28),
				Position = UDim2.fromOffset(16, 34),
				Text = if item then item.Description else "Ferryman exclusive",
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = Palette.MUTED,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
			})
			local rarity = offer.Rarity or (item and item.Rarity)
			if rarity then
				local rarityPill = makeLabel(row, {
					Size = UDim2.fromOffset(78, 18),
					Position = UDim2.new(1, -16, 0, 8),
					AnchorPoint = Vector2.new(1, 0),
					Text = string.upper(rarity),
					Font = Enum.Font.GothamBold,
					TextSize = 9,
					TextColor3 = Palette.CREAM,
					BackgroundColor3 = ExplorationConfig.getRarityColor(rarity),
					BackgroundTransparency = 0,
					TextXAlignment = Enum.TextXAlignment.Center,
					TextYAlignment = Enum.TextYAlignment.Center,
					ZIndex = 4,
				})
				addCorner(rarityPill, 7)
			end
			makeLabel(row, {
				Size = UDim2.fromOffset(170, 18),
				Position = UDim2.fromOffset(16, 66),
				Text = `{offer.Price} Coins · {offer.Remaining}/{offer.StockLimit} left`,
				Font = Enum.Font.GothamBold,
				TextSize = 11,
				TextColor3 = Palette.GOLD,
			})
			local buy = makeButton(row, {
				Position = UDim2.new(1, -16, 0, 31),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(84, 34),
				BackgroundColor3 = if offer.Remaining > 0 then Palette.SAGE else Palette.SAND,
				Text = if offer.Remaining > 0 then "BUY" else "SOLD",
				TextColor3 = if offer.Remaining > 0 then Palette.CREAM else Palette.MUTED,
				TextSize = 11,
				ZIndex = 4,
			})
			addCorner(buy, 9)
			buy.Activated:Connect(function()
				Net.fireServer(Net.Events.MerchantBuy, offer.ItemId)
			end)
		end
	end
end

local function refreshSocial()
	local ui = getRefs()
	clearGuiChildren(ui.socialList)

	local state: Types.SocialState = socialState or {
		Neighbors = {},
		Privacy = snapshot.Settings.Privacy,
		VisitingUserId = nil,
		VisitingName = nil,
		GuestbookOwnerUserId = player.UserId,
		GuestbookOwnerName = player.DisplayName,
		Guestbook = {},
		BlockedPlayers = {},
		CanSign = false,
		IsOwnGuestbook = true,
	}

	local rowIndex = 0
	local tabRow = makeRow(ui.socialList, 48, rowIndex)
	rowIndex += 1

	local function styleTab(button: TextButton, active: boolean)
		button.BackgroundColor3 = if active then Palette.SAGE else Palette.SAND
		button.TextColor3 = if active then Palette.CREAM else Palette.MUTED
	end

	local neighborsTab = makeButton(tabRow, {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(112, 32),
		Text = "NEIGHBORS",
		TextSize = 11,
	})
	local guestbookTab = makeButton(tabRow, {
		Position = UDim2.fromOffset(132, 8),
		Size = UDim2.fromOffset(120, 32),
		Text = "GUESTBOOK",
		TextSize = 11,
	})
	local privacyTab = makeButton(tabRow, {
		Position = UDim2.fromOffset(260, 8),
		Size = UDim2.fromOffset(100, 32),
		Text = "PRIVACY",
		TextSize = 11,
	})
	styleTab(neighborsTab, socialTab == "Neighbors")
	styleTab(guestbookTab, socialTab == "Guestbook")
	styleTab(privacyTab, socialTab == "Privacy")
	neighborsTab.Activated:Connect(function()
		socialTab = "Neighbors"
		refreshSocial()
	end)
	guestbookTab.Activated:Connect(function()
		socialTab = "Guestbook"
		refreshSocial()
	end)
	privacyTab.Activated:Connect(function()
		socialTab = "Privacy"
		refreshSocial()
	end)

	if state.VisitingUserId and state.VisitingName then
		local banner = makeRow(ui.socialList, 48, rowIndex)
		rowIndex += 1
		makeLabel(banner, {
			Size = UDim2.new(1, -170, 0, 30),
			Position = UDim2.fromOffset(16, 9),
			Text = `Visiting {state.VisitingName}'s shelter`,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Palette.SAGE_DARK,
		})
		local leave = makeButton(banner, {
			Position = UDim2.new(1, -16, 0, 7),
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.fromOffset(120, 32),
			BackgroundColor3 = Palette.BRICK,
			Text = "RETURN HOME",
			TextSize = 10,
			ZIndex = 4,
		})
		addCorner(leave, 9)
		leave.Activated:Connect(function()
			Net.fireServer(Net.Events.LeaveVisit)
		end)
	end

	if socialTab == "Neighbors" then
		if #state.Neighbors == 0 then
			local empty = makeRow(ui.socialList, 70, rowIndex)
			makeLabel(empty, {
				Size = UDim2.new(1, -32, 0, 40),
				Position = UDim2.fromOffset(16, 15),
				Text = "No other homesteaders are in the cove right now. Invite a friend to join you!",
				Font = Enum.Font.Gotham,
				TextSize = 13,
				TextColor3 = Palette.MUTED,
				TextWrapped = true,
			})
			return
		end

		for _, neighbor in state.Neighbors do
			local row = makeRow(ui.socialList, 86, rowIndex)
			rowIndex += 1
			makeLabel(row, {
				Size = UDim2.new(1, -180, 0, 20),
				Position = UDim2.fromOffset(16, 10),
				Text = neighbor.DisplayName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				TextColor3 = Palette.CHARCOAL,
			})
			local serenity = if neighbor.SerenityTier > 0
				then ` · {neighbor.SerenityTierName}`
				else " · Restless"
			makeLabel(row, {
				Size = UDim2.new(1, -180, 0, 18),
				Position = UDim2.fromOffset(16, 33),
				Text = `Comfort {neighbor.Comfort}{serenity} · {neighbor.Privacy}`,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = Palette.MUTED,
			})
			local hosting = if neighbor.VisitingName then ` · hosting {neighbor.VisitingName}` else ""
			makeLabel(row, {
				Size = UDim2.new(1, -180, 0, 18),
				Position = UDim2.fromOffset(16, 54),
				Text = if neighbor.CanVisit then `Open to visitors{hosting}` else `Visits closed{hosting}`,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = if neighbor.CanVisit then Palette.SAGE else Palette.MUTED,
			})

			local visitingHere = state.VisitingUserId == neighbor.UserId
			local buttonText = if visitingHere then "LEAVE" elseif neighbor.CanVisit then "VISIT" else "PRIVATE"
			local visit = makeButton(row, {
				Position = UDim2.new(1, -16, 0, 24),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(108, 36),
				BackgroundColor3 = if visitingHere then Palette.BRICK elseif neighbor.CanVisit then Palette.SAGE else Palette.SAND,
				Text = buttonText,
				TextColor3 = if visitingHere or neighbor.CanVisit then Palette.CREAM else Palette.MUTED,
				TextSize = 10,
				ZIndex = 4,
			})
			addCorner(visit, 9)
			visit.Activated:Connect(function()
				if visitingHere then
					Net.fireServer(Net.Events.LeaveVisit)
				elseif neighbor.CanVisit then
					Net.fireServer(Net.Events.VisitRequest, neighbor.UserId)
				end
			end)
		end
	elseif socialTab == "Guestbook" then
		local header = makeRow(ui.socialList, 44, rowIndex)
		rowIndex += 1
		makeLabel(header, {
			Size = UDim2.new(1, -32, 0, 28),
			Position = UDim2.fromOffset(16, 8),
			Text = if state.IsOwnGuestbook
				then "Your guestbook · notes from visitors"
				else `{state.GuestbookOwnerName or "Neighbor"}'s guestbook`,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Palette.CHARCOAL,
		})

		if state.CanSign then
			local inputRow = makeRow(ui.socialList, 70, rowIndex)
			rowIndex += 1
			local input = Instance.new("TextBox")
			input.Size = UDim2.new(1, -150, 0, 48)
			input.Position = UDim2.fromOffset(14, 11)
			input.BackgroundColor3 = Palette.CREAM
			input.BorderSizePixel = 0
			input.Font = Enum.Font.Gotham
			if guestbookDraftHost ~= state.GuestbookOwnerUserId then
				guestbookDraft = ""
				guestbookDraftHost = state.GuestbookOwnerUserId
			end
			input.Text = guestbookDraft
			input:GetPropertyChangedSignal("Text"):Connect(function()
				guestbookDraft = input.Text
			end)
			input.PlaceholderText = "Leave a warm note..."
			input.PlaceholderColor3 = Palette.MUTED
			input.TextColor3 = Palette.CHARCOAL
			input.TextSize = 13
			input.TextWrapped = true
			input.TextXAlignment = Enum.TextXAlignment.Left
			input.TextYAlignment = Enum.TextYAlignment.Top
			input.ClearTextOnFocus = false
			addCorner(input, 10)
			addStroke(input, Palette.SAND, 1)
			input.Parent = inputRow

			local sign = makeButton(inputRow, {
				Position = UDim2.new(1, -16, 0, 18),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(110, 34),
				BackgroundColor3 = Palette.SAGE,
				Text = "SIGN",
				TextSize = 11,
				ZIndex = 4,
			})
			addCorner(sign, 9)
			sign.Activated:Connect(function()
				Net.fireServer(Net.Events.GuestbookSign, input.Text)
			end)
		elseif state.IsOwnGuestbook then
			local hint = makeRow(ui.socialList, 44, rowIndex)
			rowIndex += 1
			makeLabel(hint, {
				Size = UDim2.new(1, -32, 0, 26),
				Position = UDim2.fromOffset(16, 8),
				Text = "Visitors can sign this book when they come to call.",
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = Palette.MUTED,
			})
		end

		local entries: { Types.GuestbookEntry } = {}
		for _, entry in state.Guestbook do
			table.insert(entries, entry)
		end
		table.sort(entries, function(a: Types.GuestbookEntry, b: Types.GuestbookEntry): boolean
			return a.CreatedAt > b.CreatedAt
		end)

		if #entries == 0 then
			local empty = makeRow(ui.socialList, 60, rowIndex)
			makeLabel(empty, {
				Size = UDim2.new(1, -32, 0, 36),
				Position = UDim2.fromOffset(16, 12),
				Text = "The pages are still blank. A kind note would be lovely.",
				Font = Enum.Font.Gotham,
				TextSize = 12,
				TextColor3 = Palette.MUTED,
				TextWrapped = true,
			})
			return
		end

		for _, entry in entries do
			local row = makeRow(ui.socialList, 82, rowIndex)
			rowIndex += 1
			makeLabel(row, {
				Size = UDim2.new(1, -150, 0, 18),
				Position = UDim2.fromOffset(16, 8),
				Text = entry.AuthorName,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				TextColor3 = Palette.SAGE_DARK,
			})
			makeLabel(row, {
				Size = UDim2.fromOffset(100, 18),
				Position = UDim2.new(1, -16, 0, 8),
				AnchorPoint = Vector2.new(1, 0),
				Text = formatAgo(entry.CreatedAt),
				Font = Enum.Font.Gotham,
				TextSize = 10,
				TextColor3 = Palette.MUTED,
				TextXAlignment = Enum.TextXAlignment.Right,
			})
			local ownBook = state.IsOwnGuestbook
			makeLabel(row, {
				Size = UDim2.new(1, if ownBook then -140 else -32, 0, 48),
				Position = UDim2.fromOffset(16, 28),
				Text = entry.Message,
				Font = Enum.Font.Gotham,
				TextSize = 12,
				TextColor3 = Palette.CHARCOAL,
				TextWrapped = true,
			})
			if ownBook and entry.AuthorUserId ~= 0 then
				local remove = makeButton(row, {
					Position = UDim2.new(1, -14, 0, 28),
					AnchorPoint = Vector2.new(1, 0),
					Size = UDim2.fromOffset(104, 20),
					BackgroundColor3 = Palette.BRICK,
					Text = "REMOVE",
					TextSize = 9,
					TextColor3 = Palette.CREAM,
					ZIndex = 4,
				})
				addCorner(remove, 7)
				remove.Activated:Connect(function()
					Net.fireServer(Net.Events.GuestbookDelete, entry.Id)
				end)

				local blocked = false
				local neighbors = state.Neighbors
				if neighbors then
					for _, neighbor in neighbors do
						if neighbor.UserId == entry.AuthorUserId then
							blocked = neighbor.BlockedByMe == true
							break
						end
					end
				end
				local block = makeButton(row, {
					Position = UDim2.new(1, -14, 0, 50),
					AnchorPoint = Vector2.new(1, 0),
					Size = UDim2.fromOffset(104, 20),
					BackgroundColor3 = if blocked then Palette.SAND else Palette.CHARCOAL,
					Text = if blocked then "UNBLOCK" else "BLOCK",
					TextSize = 9,
					TextColor3 = if blocked then Palette.CHARCOAL else Palette.CREAM,
					ZIndex = 4,
				})
				addCorner(block, 7)
				block.Activated:Connect(function()
					Net.fireServer(Net.Events.GuestbookBlock, entry.AuthorUserId)
				end)
			end
		end
	else
		local current = makeRow(ui.socialList, 58, rowIndex)
		rowIndex += 1
		makeLabel(current, {
			Size = UDim2.new(1, -32, 0, 32),
			Position = UDim2.fromOffset(16, 12),
			Text = `Who may visit your shelter? Currently: {state.Privacy}`,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Palette.CHARCOAL,
		})

		local options = {
			{ Id = "Everyone", Label = "EVERYONE", Detail = "Any homesteader in the cove may drop by." },
			{ Id = "Friends", Label = "FRIENDS", Detail = "Only Roblox friends can visit." },
			{ Id = "Nobody", Label = "NOBODY", Detail = "Your gate is closed. Neighbours see a private sign." },
		}
		for _, option in options do
			local row = makeRow(ui.socialList, 74, rowIndex)
			rowIndex += 1
			local selected = state.Privacy == option.Id
			local button = makeButton(row, {
				Position = UDim2.fromOffset(14, 14),
				Size = UDim2.fromOffset(120, 34),
				BackgroundColor3 = if selected then Palette.SAGE else Palette.SAND,
				Text = option.Label,
				TextColor3 = if selected then Palette.CREAM else Palette.MUTED,
				TextSize = 10,
				ZIndex = 4,
			})
			addCorner(button, 9)
			button.Activated:Connect(function()
				Net.fireServer(Net.Events.SetPrivacy, option.Id)
			end)
			makeLabel(row, {
				Size = UDim2.new(1, -160, 0, 40),
				Position = UDim2.fromOffset(146, 12),
				Text = option.Detail,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = Palette.MUTED,
				TextWrapped = true,
			})
		end

		local blocked = state.BlockedPlayers or {}
		local heading = makeRow(ui.socialList, 40, rowIndex)
		rowIndex += 1
		makeLabel(heading, {
			Size = UDim2.new(1, -32, 0, 26),
			Position = UDim2.fromOffset(16, 8),
			Text = if #blocked > 0
				then `BLOCKED PLAYERS ({#blocked})`
				else "BLOCKED PLAYERS",
			Font = Enum.Font.GothamBold,
			TextSize = 10,
			TextColor3 = Palette.MUTED,
		})
		if #blocked == 0 then
			local empty = makeRow(ui.socialList, 48, rowIndex)
			rowIndex += 1
			makeLabel(empty, {
				Size = UDim2.new(1, -32, 0, 32),
				Position = UDim2.fromOffset(16, 8),
				Text = "No one is blocked. Block a guestbook author to stop visits and notes.",
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = Palette.MUTED,
				TextWrapped = true,
			})
		else
			for index = 1, #blocked do
				local playerInfo = blocked[index]
				local row = makeRow(ui.socialList, 54, rowIndex)
				rowIndex += 1
				makeLabel(row, {
					Size = UDim2.new(1, -150, 0, 30),
					Position = UDim2.fromOffset(16, 12),
					Text = playerInfo.DisplayName,
					Font = Enum.Font.GothamBold,
					TextSize = 12,
					TextColor3 = Palette.CHARCOAL,
				})
				local unblock = makeButton(row, {
					Position = UDim2.new(1, -14, 0, 13),
					AnchorPoint = Vector2.new(1, 0),
					Size = UDim2.fromOffset(110, 28),
					BackgroundColor3 = Palette.SAND,
					Text = "UNBLOCK",
					TextSize = 9,
					TextColor3 = Palette.CHARCOAL,
					ZIndex = 4,
				})
				addCorner(unblock, 7)
				unblock.Activated:Connect(function()
					Net.fireServer(Net.Events.GuestbookBlock, playerInfo.UserId)
				end)
			end
		end
	end
end

local function buildHotbar(screenGui: ScreenGui): (Frame, ScrollingFrame, TextLabel)
	local panel = Instance.new("Frame")
	panel.Name = "Satchel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -18)
	-- Fixed height matches the header + filter row + slot row and stays clear
	-- of the screen edge; X grows with the hotbar.
	panel.Size = UDim2.new(0, 0, 0, 160)
	panel.AutomaticSize = Enum.AutomaticSize.X
	panel.BackgroundColor3 = Palette.CREAM
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	panel.ZIndex = 5
	addCorner(panel, 16)
	addStroke(panel, Palette.SAND, 1)
	addPadding(panel, 10, 10, 10, 10)
	panel.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = panel

	local header = Instance.new("Frame")
	header.Size = UDim2.fromOffset(390, 18)
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.LayoutOrder = 1
	header.Parent = panel

	makeLabel(header, {
		Size = UDim2.fromOffset(120, 18),
		Text = "SATCHEL",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
	})

	local selectedLabel = makeLabel(header, {
		Size = UDim2.new(1, -130, 0, 18),
		Position = UDim2.fromOffset(130, 0),
		Text = "Select a seed or tool",
		TextSize = 10,
		TextColor3 = Palette.SAGE_DARK,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local filterRow = Instance.new("Frame")
	filterRow.Name = "SatchelFilters"
	filterRow.Size = UDim2.fromOffset(390, 22)
	filterRow.BackgroundTransparency = 1
	filterRow.BorderSizePixel = 0
	filterRow.LayoutOrder = 2
	filterRow.Parent = panel

	local filterLayout = Instance.new("UIListLayout")
	filterLayout.FillDirection = Enum.FillDirection.Horizontal
	filterLayout.Padding = UDim.new(0, 6)
	filterLayout.SortOrder = Enum.SortOrder.LayoutOrder
	filterLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	filterLayout.Parent = filterRow

	local filterDefs: { { Id: SatchelFilter, Label: string, Width: number, Icon: string } } = {
		{ Id = "All", Label = "ALL", Width = 54, Icon = "all" },
		{ Id = "Seeds", Label = "SEEDS", Width = 59, Icon = "seeds" },
		{ Id = "Crops", Label = "CROPS", Width = 59, Icon = "crops" },
		{ Id = "Materials", Label = "MATS", Width = 59, Icon = "materials" },
		{ Id = "Finds", Label = "FINDS", Width = 59, Icon = "finds" },
		{ Id = "Tools", Label = "TOOLS", Width = 59, Icon = "tools" },
	}
	for _, filter in filterDefs do
		local captured: SatchelFilter = filter.Id
		local button = makeButton(filterRow, {
			Name = filter.Id,
			Size = UDim2.fromOffset(filter.Width, 24),
			BackgroundColor3 = Palette.SAND,
			Text = "",
			AutoButtonColor = false,
		})
		addCorner(button, 9)
		local icon = IconKit.draw(button, filter.Icon, 13, Palette.MUTED)
		icon.Root.AnchorPoint = Vector2.new(0, 0.5)
		icon.Root.Position = UDim2.new(0, 7, 0.5, 0)
		IconKit.SatchelHandles[captured] = icon
		local label = makeLabel(button, {
			Name = "Label",
			Size = UDim2.new(1, -26, 1, 0),
			Position = UDim2.fromOffset(24, 0),
			BackgroundTransparency = 1,
			Text = filter.Label,
			TextColor3 = Palette.MUTED,
			TextSize = 9,
			Font = Enum.Font.GothamBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
		})
		IconKit.SatchelLabels[captured] = label
		satchelFilterButtons[captured] = button
		button.Activated:Connect(function()
			satchelFilter = captured
			refreshHotbar()
		end)
	end

	-- Horizontal ScrollingFrame: updateBarWidths caps its width to the viewport
	-- and it shrink-wraps content below that, so a few slots look unchanged
	-- while many slots scroll instead of growing past the screen edges.
	local slots = Instance.new("ScrollingFrame")
	slots.Name = "Slots"
	slots.Size = UDim2.fromOffset(390, 82)
	slots.BackgroundTransparency = 1
	slots.BorderSizePixel = 0
	slots.LayoutOrder = 3
	slots.CanvasSize = UDim2.new(0, 0, 0, 0)
	slots.AutomaticCanvasSize = Enum.AutomaticSize.X
	slots.ScrollingDirection = Enum.ScrollingDirection.X
	slots.ScrollBarThickness = 6
	slots.ScrollBarImageColor3 = Palette.SAGE
	slots.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	slots.Active = true
	slots.Parent = panel

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.Padding = UDim.new(0, 8)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotLayout.Parent = slots

	return panel, slots, selectedLabel
end

local function buildBuildBar(screenGui: ScreenGui): (Frame, ScrollingFrame, TextLabel, TextButton, TextButton, TextButton)
	local panel = Instance.new("Frame")
	panel.Name = "BuildBar"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -18)
	panel.Size = UDim2.new(0, 0, 0, 172)
	panel.AutomaticSize = Enum.AutomaticSize.X
	panel.BackgroundColor3 = Palette.CREAM
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 5
	addCorner(panel, 16)
	addStroke(panel, Palette.SAND, 1)
	addPadding(panel, 10, 10, 10, 10)
	panel.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = panel

	local header = Instance.new("Frame")
	header.Size = UDim2.fromOffset(420, 18)
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.LayoutOrder = 1
	header.Parent = panel

	makeLabel(header, {
		Size = UDim2.fromOffset(160, 18),
		Text = "BUILD MODE",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
	})

	local capacity = makeLabel(header, {
		Size = UDim2.new(1, -170, 0, 18),
		Position = UDim2.fromOffset(170, 0),
		Text = "Placed: 0 / 8",
		TextSize = 10,
		TextColor3 = Palette.SAGE_DARK,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local slots = Instance.new("ScrollingFrame")
	slots.Name = "BuildSlots"
	slots.Size = UDim2.fromOffset(420, 82)
	slots.BackgroundTransparency = 1
	slots.BorderSizePixel = 0
	slots.LayoutOrder = 2
	slots.CanvasSize = UDim2.new(0, 0, 0, 0)
	slots.AutomaticCanvasSize = Enum.AutomaticSize.X
	slots.ScrollingDirection = Enum.ScrollingDirection.X
	slots.ScrollBarThickness = 6
	slots.ScrollBarImageColor3 = Palette.SAGE
	slots.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	slots.Active = true
	slots.Parent = panel

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.Padding = UDim.new(0, 8)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotLayout.Parent = slots

	-- Touch/gamepad affordances mirroring the R/X/B keyboard actions. The
	-- handlers are registered by BuildController (avoids a require cycle).
	local actions = Instance.new("Frame")
	actions.Name = "BuildActions"
	actions.Size = UDim2.fromOffset(420, 36)
	actions.BackgroundTransparency = 1
	actions.BorderSizePixel = 0
	actions.LayoutOrder = 3
	actions.Parent = panel

	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.Padding = UDim.new(0, 8)
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionLayout.Parent = actions

	local rotateButton = makeButton(actions, {
		Name = "RotateButton",
		Size = UDim2.fromOffset(100, 36),
		LayoutOrder = 1,
		BackgroundColor3 = Palette.SAGE,
		Text = "ROTATE 0° [R]",
		TextColor3 = Palette.CREAM,
		TextSize = 10,
	})
	addCorner(rotateButton, 10)
	addHover(rotateButton, Palette.SAGE, Palette.SAGE_DARK)
	rotateButton.Activated:Connect(function()
		local handler = buildRotateHandler
		if handler then
			handler()
		end
	end)

	local moveButton = makeButton(actions, {
		Name = "MoveButton",
		Size = UDim2.fromOffset(94, 36),
		LayoutOrder = 2,
		BackgroundColor3 = Palette.SAND,
		Text = "MOVE [G]",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 10,
	})
	addCorner(moveButton, 10)
	addHover(moveButton, Palette.SAND, Color3.fromRGB(214, 201, 180))
	moveButton.Activated:Connect(function()
		local handler = buildMoveHandler
		if handler then
			handler()
		end
	end)

	local pickupButton = makeButton(actions, {
		Name = "PickupButton",
		Size = UDim2.fromOffset(104, 36),
		LayoutOrder = 3,
		BackgroundColor3 = Palette.SAND,
		Text = "PICK UP [X]",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 10,
	})
	addCorner(pickupButton, 10)
	addHover(pickupButton, Palette.SAND, Color3.fromRGB(214, 201, 180))
	pickupButton.Activated:Connect(function()
		local handler = buildPickupHandler
		if handler then
			handler()
		end
	end)

	local doneButton = makeButton(actions, {
		Name = "DoneButton",
		Size = UDim2.fromOffset(92, 36),
		LayoutOrder = 4,
		BackgroundColor3 = Palette.SAND,
		Text = "DONE [B]",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 10,
	})
	addCorner(doneButton, 10)
	addStroke(doneButton, Palette.SAND, 1)
	doneButton.Activated:Connect(function()
		local handler = buildToggleHandler
		if handler then
			handler()
		end
	end)

	return panel, slots, capacity, rotateButton, moveButton, pickupButton
end

local function buildHud(screenGui: ScreenGui): (
	TextLabel,
	NumberValue,
	TextLabel,
	TextButton,
	TextLabel,
	TextLabel,
	TextLabel,
	Frame,
	TextLabel,
	TextButton,
	Frame
)
	local hud = Instance.new("Frame")
	hud.Name = "CoinHud"
	hud.AnchorPoint = Vector2.new(1, 0)
	hud.Position = UDim2.new(1, -22, 0, 20)
	hud.Size = UDim2.fromOffset(176, 60)
	hud.BackgroundColor3 = Palette.CREAM
	hud.BackgroundTransparency = 0.02
	hud.BorderSizePixel = 0
	hud.ZIndex = 5
	addCorner(hud, 30)
	addStroke(hud, Palette.SAND, 1)
	hud.Parent = screenGui

	local bubble = Instance.new("Frame")
	bubble.Size = UDim2.fromOffset(38, 38)
	bubble.Position = UDim2.fromOffset(11, 11)
	bubble.BackgroundColor3 = Palette.GOLD
	bubble.BorderSizePixel = 0
	addCorner(bubble, 19)
	bubble.Parent = hud

	makeLabel(bubble, {
		Size = UDim2.fromScale(1, 1),
		Text = "C",
		TextColor3 = Palette.CREAM,
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})

	makeLabel(hud, {
		Size = UDim2.fromOffset(100, 12),
		Position = UDim2.fromOffset(60, 11),
		Text = "COINS",
		TextSize = 9,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.MUTED,
	})

	local valueLabel = makeLabel(hud, {
		Size = UDim2.new(1, -66, 0, 26),
		Position = UDim2.fromOffset(60, 24),
		Text = "0",
		TextSize = 21,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.CHARCOAL,
	})

	local displayed = Instance.new("NumberValue")
	displayed.Name = "DisplayedCoins"
	displayed.Value = 0
	displayed.Parent = hud
	displayed:GetPropertyChangedSignal("Value"):Connect(function()
		valueLabel.Text = formatNumber(displayed.Value)
	end)

	local comfort = Instance.new("Frame")
	comfort.Name = "ComfortHud"
	comfort.AnchorPoint = Vector2.new(1, 0)
	comfort.Position = UDim2.new(1, -22, 0, 88)
	comfort.Size = UDim2.fromOffset(176, 40)
	comfort.BackgroundColor3 = Palette.CREAM
	comfort.BackgroundTransparency = 0.02
	comfort.BorderSizePixel = 0
	comfort.ZIndex = 5
	addCorner(comfort, 20)
	addStroke(comfort, Palette.SAND, 1)
	comfort.Parent = screenGui

	local comfortBubble = Instance.new("Frame")
	comfortBubble.Size = UDim2.fromOffset(26, 26)
	comfortBubble.Position = UDim2.fromOffset(8, 7)
	comfortBubble.BackgroundColor3 = Palette.SAGE
	comfortBubble.BorderSizePixel = 0
	addCorner(comfortBubble, 13)
	comfortBubble.Parent = comfort
	makeLabel(comfortBubble, {
		Size = UDim2.fromScale(1, 1),
		Text = "C",
		TextColor3 = Palette.CREAM,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})

	makeLabel(comfort, {
		Size = UDim2.fromOffset(100, 10),
		Position = UDim2.fromOffset(44, 5),
		Text = "COMFORT",
		TextSize = 8,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.MUTED,
	})
	local comfortValue = makeLabel(comfort, {
		Size = UDim2.new(1, -50, 0, 22),
		Position = UDim2.fromOffset(44, 15),
		Text = "0",
		TextSize = 15,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.CHARCOAL,
	})

	local weatherChip = Instance.new("Frame")
	weatherChip.Name = "WeatherHud"
	weatherChip.Position = UDim2.fromOffset(22, 20)
	weatherChip.Size = UDim2.fromOffset(188, 62)
	weatherChip.BackgroundColor3 = Palette.CREAM
	weatherChip.BackgroundTransparency = 0.02
	weatherChip.BorderSizePixel = 0
	weatherChip.ZIndex = 5
	addCorner(weatherChip, 18)
	addStroke(weatherChip, Palette.SAND, 1)
	weatherChip.Parent = screenGui

	local weatherDot = Instance.new("Frame")
	weatherDot.Size = UDim2.fromOffset(26, 26)
	weatherDot.Position = UDim2.fromOffset(10, 8)
	weatherDot.BackgroundColor3 = Palette.GOLD
	weatherDot.BorderSizePixel = 0
	addCorner(weatherDot, 13)
	weatherDot.Parent = weatherChip
	makeLabel(weatherDot, {
		Size = UDim2.fromScale(1, 1),
		Text = "S",
		TextColor3 = Palette.CREAM,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})

	local weatherLabel = makeLabel(weatherChip, {
		Size = UDim2.fromOffset(130, 24),
		Position = UDim2.fromOffset(44, 6),
		Text = "8:00 AM",
		TextSize = 17,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.CHARCOAL,
	})
	local weatherDetail = makeLabel(weatherChip, {
		Size = UDim2.new(1, -52, 0, 18),
		Position = UDim2.fromOffset(44, 30),
		Text = "Clear · Morning",
		TextSize = 11,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Palette.MUTED,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	-- The MENU button opens the centered Phone window (see buildPhonePanel);
	-- there is no top-right dropdown any more.
	local menuButton = makeButton(screenGui, {
		Name = "HudMenuButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -22, 0, 202),
		Size = UDim2.fromOffset(176, 38),
		BackgroundColor3 = Palette.SAGE,
		Text = "MENU",
		TextColor3 = Palette.CREAM,
		TextSize = 12,
		ZIndex = 5,
	})
	addCorner(menuButton, 12)
	addStroke(menuButton, Palette.SAGE_DARK, 1)

	local guideButton = makeButton(screenGui, {
		Name = "GuideButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -242, 0, 202),
		Size = UDim2.fromOffset(38, 38),
		BackgroundColor3 = Palette.CREAM,
		Text = "?",
		TextColor3 = Palette.SAGE_DARK,
		TextSize = 16,
		ZIndex = 5,
	})
	addCorner(guideButton, 19)
	addStroke(guideButton, Palette.SAND, 1)
	guideButton.Activated:Connect(function()
		local ui = refs
		if modalOpen and ui and ui.guidePanel.Visible then
			UIController.closePanel()
		else
			UIController.openPanel("Guide")
		end
	end)

	local menuBadge = Instance.new("Frame")
	menuBadge.Name = "MenuBadge"
	menuBadge.AnchorPoint = Vector2.new(1, 0)
	menuBadge.Position = UDim2.new(1, -4, 0, -4)
	menuBadge.Size = UDim2.fromOffset(12, 12)
	menuBadge.BackgroundColor3 = Palette.GOLD
	menuBadge.BorderSizePixel = 0
	menuBadge.Visible = false
	menuBadge.ZIndex = 6
	addCorner(menuBadge, 6)
	menuBadge.Parent = menuButton

	menuButton.Activated:Connect(function()
		if modalOpen and currentPanel == "Phone" then
			UIController.closePanel()
		else
			UIController.openPanel("Phone")
		end
	end)

	-- Compact quick-travel pill: the ready-crop badge used to live in the
	-- dropdown, so it now sits just under the MENU row. updateReadyCrops()
	-- keeps this same field (travelButton) in sync.
	local travelButton = makeButton(screenGui, {
		Name = "QuickTravelButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -22, 0, 246),
		Size = UDim2.fromOffset(176, 32),
		BackgroundColor3 = Palette.CREAM,
		Text = "TRAVEL [T]",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 11,
		ZIndex = 5,
	})
	addCorner(travelButton, 10)
	addStroke(travelButton, Palette.SAND, 1)
	travelButton.Activated:Connect(function()
		local ui = getRefs()
		if modalOpen and ui.travelPanel.Visible then
			UIController.closePanel()
		else
			UIController.openPanel("Travel")
		end
	end)

	local serenity = Instance.new("Frame")
	serenity.Name = "SerenityHud"
	serenity.AnchorPoint = Vector2.new(1, 0)
	-- Keep passive status visible; the action buttons live in the menu below.
	serenity.Position = UDim2.new(1, -22, 0, 136)
	serenity.Size = UDim2.fromOffset(176, 58)
	serenity.BackgroundColor3 = Palette.CREAM
	serenity.BackgroundTransparency = 0.02
	serenity.BorderSizePixel = 0
	serenity.ZIndex = 5
	addCorner(serenity, 16)
	addStroke(serenity, Palette.SAND, 1)
	serenity.Parent = screenGui

	makeLabel(serenity, {
		Size = UDim2.fromOffset(100, 12),
		Position = UDim2.fromOffset(12, 7),
		Text = "SERENITY",
		TextSize = 9,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.MUTED,
	})
	local serenityValue = makeLabel(serenity, {
		Size = UDim2.fromOffset(80, 18),
		Position = UDim2.new(1, -12, 0, 4),
		AnchorPoint = Vector2.new(1, 0),
		Text = "0%",
		TextSize = 15,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.CHARCOAL,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local serenityTrack = Instance.new("Frame")
	serenityTrack.Size = UDim2.new(1, -24, 0, 8)
	serenityTrack.Position = UDim2.fromOffset(12, 26)
	serenityTrack.BackgroundColor3 = Palette.SAND
	serenityTrack.BorderSizePixel = 0
	addCorner(serenityTrack, 4)
	serenityTrack.ClipsDescendants = true
	serenityTrack.Parent = serenity

	local serenityFill = Instance.new("Frame")
	serenityFill.Name = "Fill"
	serenityFill.Size = UDim2.new(0, 0, 1, 0)
	serenityFill.BackgroundColor3 = Palette.SAGE
	serenityFill.BorderSizePixel = 0
	addCorner(serenityFill, 4)
	serenityFill.Parent = serenityTrack

	local serenityHint = makeLabel(serenity, {
		Size = UDim2.new(1, -24, 0, 14),
		Position = UDim2.fromOffset(12, 38),
		Text = "Rest at your shelter",
		TextSize = 10,
		Font = Enum.Font.GothamMedium,
		TextColor3 = Palette.MUTED,
	})

	return valueLabel,
		displayed,
		comfortValue,
		travelButton,
		weatherLabel,
		weatherDetail,
		serenityValue,
		serenityFill,
		serenityHint,
		menuButton,
		menuBadge
end

local function makeMarquee(
	parent: Instance,
	y: number,
	height: number,
	textSize: number,
	font: Enum.Font,
	color: Color3,
	width: number
): Marquee
	local clip = Instance.new("Frame")
	clip.Name = "Marquee"
	clip.Position = UDim2.fromOffset(0, y)
	clip.Size = UDim2.fromOffset(width, height)
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.ClipsDescendants = true
	clip.Parent = parent

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Size = UDim2.fromOffset(width, height)
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.Parent = clip

	local function makeCopy(x: number): TextLabel
		return makeLabel(track, {
			Size = UDim2.fromOffset(width, height),
			Position = UDim2.fromOffset(x, 0),
			Text = "",
			TextSize = textSize,
			Font = font,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
		})
	end

	return {
		Clip = clip,
		Track = track,
		First = makeCopy(0),
		Second = makeCopy(width),
		Token = 0,
		Width = width,
		Text = "",
	}
end

local function setMarquee(row: Marquee, text: string)
	row.Token += 1
	row.Text = text
	local token = row.Token
	local height = row.Clip.Size.Y.Offset
	local gap = 28
	local textWidth = TextService:GetTextSize(
		text,
		row.First.TextSize,
		row.First.Font,
		Vector2.new(100000, 1000)
	).X

	row.First.Text = text
	row.Second.Text = text
	row.Track.Position = UDim2.fromOffset(0, 0)

	row.Track.Size = UDim2.fromOffset(row.Width, height)

	if textWidth <= row.Width then
		row.First.Size = UDim2.fromOffset(row.Width, height)
		row.Second.Size = UDim2.fromOffset(row.Width, height)
		row.Second.Visible = false
		return
	end

	-- Two copies scroll past each other, so a long title reads as a calm
	-- ticker instead of a truncated label or a wide overlay.
	local span = textWidth + gap
	row.First.Size = UDim2.fromOffset(span, height)
	row.Second.Size = UDim2.fromOffset(span, height)
	row.Second.Position = UDim2.fromOffset(span, 0)
	row.Second.Visible = true
	row.Track.Size = UDim2.fromOffset(span * 2, height)

	task.spawn(function()
		task.wait(1.6)
		while token == row.Token do
			row.Track.Position = UDim2.fromOffset(0, 0)
			local duration = span / 34
			TweenService:Create(
				row.Track,
				TweenInfo.new(duration, Enum.EasingStyle.Linear),
				{ Position = UDim2.fromOffset(-span, 0) }
			):Play()
			task.wait(duration + 0.15)
			if token ~= row.Token then
				break
			end
			task.wait(1.0)
		end
	end)
end

local function buildNowPlaying(screenGui: ScreenGui): (Frame, Frame, Marquee, Marquee)
	local container = Instance.new("Frame")
	container.Name = "NowPlaying"
	container.AnchorPoint = Vector2.new(1, 1)
	container.Position = UDim2.new(1, -20, 1, -20)
	container.Size = UDim2.fromOffset(224, 56)
	container.BackgroundColor3 = Palette.CREAM
	container.BackgroundTransparency = 0.08
	container.BorderSizePixel = 0
	container.Visible = false
	container.ZIndex = 5
	addCorner(container, 18)
	addStroke(container, Palette.SAND, 1)
	container.Parent = screenGui

	local disc = Instance.new("Frame")
	disc.Name = "Disc"
	disc.Position = UDim2.fromOffset(7, 7)
	disc.Size = UDim2.fromOffset(42, 42)
	disc.BackgroundColor3 = Color3.fromRGB(34, 36, 34)
	disc.BorderSizePixel = 0
	disc.ZIndex = 6
	addCorner(disc, 21)
	addStroke(disc, Color3.fromRGB(96, 101, 93), 1)
	disc.Parent = container

	for _, size in { 34, 26, 19 } do
		local groove = Instance.new("Frame")
		groove.Size = UDim2.fromOffset(size, size)
		groove.AnchorPoint = Vector2.new(0.5, 0.5)
		groove.Position = UDim2.fromScale(0.5, 0.5)
		groove.BackgroundTransparency = 1
		groove.BorderSizePixel = 0
		groove.ZIndex = 7
		addCorner(groove, size / 2)
		addStroke(groove, Color3.fromRGB(78, 84, 77), 1)
		groove.Parent = disc
	end

	local center = Instance.new("Frame")
	center.Size = UDim2.fromOffset(13, 13)
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.BackgroundColor3 = Palette.CREAM
	center.BorderSizePixel = 0
	center.ZIndex = 8
	addCorner(center, 7)
	center.Parent = disc
	makeLabel(center, {
		Size = UDim2.fromScale(1, 1),
		Text = "♪",
		TextSize = 8,
		Font = Enum.Font.GothamBold,
		TextColor3 = Palette.SAGE_DARK,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})

	local marker = Instance.new("Frame")
	marker.Size = UDim2.fromOffset(4, 4)
	marker.Position = UDim2.fromOffset(19, 2)
	marker.BackgroundColor3 = Palette.GOLD
	marker.BorderSizePixel = 0
	marker.ZIndex = 8
	addCorner(marker, 2)
	marker.Parent = disc

	local info = Instance.new("Frame")
	info.Position = UDim2.fromOffset(58, 6)
	info.Size = UDim2.new(1, -66, 0, 44)
	info.BackgroundTransparency = 1
	info.BorderSizePixel = 0
	info.Parent = container

	local title = makeMarquee(info, 2, 20, 12, Enum.Font.GothamBold, Palette.CHARCOAL, 150)
	local artist = makeMarquee(info, 23, 14, 9, Enum.Font.Gotham, Palette.MUTED, 150)

	return container, disc, title, artist
end

-- Keep the chip clear of the centred satchel. On a narrow viewport it shrinks
-- instead of covering the last hotbar slot; the text rows restart their ticker
-- at the new width so nothing is clipped mid-glyph.
local function resizeNowPlaying(ui: UiRefs, viewportWidth: number)
	local activeBar: Frame? = nil
	if ui.satchelPanel.Visible then
		activeBar = ui.satchelPanel
	elseif ui.buildBar.Visible then
		activeBar = ui.buildBar
	end
	local barRight = 0
	if activeBar then
		barRight = activeBar.AbsolutePosition.X + activeBar.AbsoluteSize.X
	end
	local available = viewportWidth - barRight - 42
	if available < 150 then
		ui.nowPlaying.Visible = false
		return
	end
	ui.nowPlaying.Visible = true
	local width = math.clamp(math.floor(available), 150, 236)
	if math.abs(width - ui.nowPlaying.AbsoluteSize.X) < 2 then
		return
	end
	ui.nowPlaying.Size = UDim2.fromOffset(width, 56)
	local textWidth = math.max(60, width - 66)
	for _, row in { ui.musicTitle, ui.musicArtist } do
		row.Clip.Size = UDim2.fromOffset(textWidth, row.Clip.Size.Y.Offset)
		if row.Text ~= "" then
			setMarquee(row, row.Text)
		end
	end
end

local function buildToastContainer(screenGui: ScreenGui): Frame
	local container = Instance.new("Frame")
	container.Name = "Toasts"
	container.AnchorPoint = Vector2.new(0.5, 1)
	-- Sit above the fishing cast prompt (bottom -176, height 42, so its top
	-- edge is 218 from the bottom) instead of overlapping it.
	container.Position = UDim2.new(0.5, 0, 1, -238)
	container.Size = UDim2.new(0, 600, 0, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.ZIndex = 60
	container.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Parent = container

	return container
end

-- Toasts sit above the active bottom stack: above the fishing timing panel
-- when it is open, above the Build bar in Build Mode, otherwise above the
-- cast prompt.
syncToastPosition = function()
	local ui = refs
	if not ui then
		return
	end
	local timingVisible = Players.LocalPlayer:GetAttribute("FishingTimingVisible") == true
	if timingVisible then
		ui.toasts.Position = UDim2.new(0.5, 0, 1, -504)
	elseif buildMode then
		ui.toasts.Position = UDim2.new(0.5, 0, 1, -202)
	else
		ui.toasts.Position = UDim2.new(0.5, 0, 1, -238)
	end
end

resizeNowPlayingHook = function()
	local ui = refs
	local camera = workspace.CurrentCamera
	if ui and camera then
		resizeNowPlaying(ui, camera.ViewportSize.X)
	end
end

-- Settings panel state is updated in place so an open panel keeps its scroll
-- position and the passcode box keeps focus while toggles change.
local function refreshSettings()
	for key, button in settingsButtons do
		local enabled = SettingsController.getBoolean(key)
		button.Text = if enabled then "ON" else "OFF"
		button.BackgroundColor3 = if enabled then Palette.SAGE else Palette.SAND
		button.TextColor3 = if enabled then Palette.CREAM else Palette.MUTED
	end
	for key, slider in settingsSliders do
		local value = math.clamp(SettingsController.getNumber(key), 0, 1)
		slider.Fill.Size = UDim2.fromScale(value, 1)
		slider.Thumb.Position = UDim2.fromScale(value, 0.5)
		slider.Value.Text = `{math.round(value * 100)}%`
	end
	local quality = SettingsController.getString("GraphicsQuality")
	for name, button in settingsQualityButtons do
		local active = name == quality
		button.BackgroundColor3 = if active then Palette.SAGE else Palette.SAND
		button.TextColor3 = if active then Palette.CREAM else Palette.MUTED
	end
	local ui = refs
	if not ui then
		return
	end
	if adminActive then
		ui.settingsAdminStatus.Text = "Admin active — unlimited Coins and faster walking"
		ui.settingsAdminStatus.TextColor3 = Palette.SAGE
	else
		ui.settingsAdminStatus.Text = "Locked"
		ui.settingsAdminStatus.TextColor3 = Palette.MUTED
	end
end

local function syncAdminFromAttribute()
	local localPlayer = Players.LocalPlayer
	local value = localPlayer and localPlayer:GetAttribute("AdminMode")
	if typeof(value) == "boolean" then
		adminActive = value
	end
end

local function addGuideLine(parent: Instance, keyText: string, description: string, order: number)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 24)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.Parent = parent

	local keyLabel = makeLabel(row, {
		Size = UDim2.fromOffset(58, 20),
		Position = UDim2.fromOffset(0, 2),
		Text = keyText,
		BackgroundColor3 = Palette.SAND,
		BackgroundTransparency = 0,
		TextColor3 = Palette.CHARCOAL,
		TextSize = 10,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	addCorner(keyLabel, 7)

	makeLabel(row, {
		Size = UDim2.new(1, -68, 0, 20),
		Position = UDim2.fromOffset(66, 2),
		Text = description,
		TextColor3 = Palette.CHARCOAL,
		TextSize = 11,
		Font = Enum.Font.Gotham,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
end

local function addGuideTip(parent: Instance, title: string, body: string, order: number)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 58)
	card.BackgroundColor3 = Color3.fromRGB(244, 237, 224)
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	addCorner(card, 10)
	card.Parent = parent

	makeLabel(card, {
		Size = UDim2.new(1, -16, 0, 16),
		Position = UDim2.fromOffset(8, 5),
		Text = title,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = Palette.SAGE_DARK,
	})
	makeLabel(card, {
		Size = UDim2.new(1, -16, 0, 34),
		Position = UDim2.fromOffset(8, 20),
		Text = body,
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
end

local function fillGuide(list: ScrollingFrame)
	local touch = UserInputService.TouchEnabled
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -8, 0, 664)
	card.BackgroundTransparency = 1
	card.BorderSizePixel = 0
	card.LayoutOrder = 1
	card.Parent = list

	local left = Instance.new("Frame")
	left.Size = UDim2.new(0.5, -8, 1, 0)
	left.BackgroundTransparency = 1
	left.BorderSizePixel = 0
	left.Parent = card
	local leftLayout = Instance.new("UIListLayout")
	leftLayout.Padding = UDim.new(0, 2)
	leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leftLayout.Parent = left

	local right = Instance.new("Frame")
	right.Position = UDim2.new(0.5, 8, 0, 0)
	right.Size = UDim2.new(0.5, -8, 1, 0)
	right.BackgroundTransparency = 1
	right.BorderSizePixel = 0
	right.Parent = card
	local rightLayout = Instance.new("UIListLayout")
	rightLayout.Padding = UDim.new(0, 5)
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Parent = right

	makeLabel(left, {
		Size = UDim2.new(1, 0, 0, 24),
		Text = if touch then "TOUCH CONTROLS" else "CONTROLS",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Palette.CHARCOAL,
		LayoutOrder = 0,
	})

	local lines: { { Key: string, Text: string } }
	if touch then
		lines = {
			{ Key = "TAP", Text = "Satchel slot, plot, or button" },
			{ Key = "DRAG", Text = "Scroll the satchel or lists" },
			{ Key = "BUILD", Text = "Rotate · Move · Pick up · Done" },
			{ Key = "MENU", Text = "Phone apps: Build, Journal, Boat, Achievements" },
			{ Key = "TAP", Text = "Ferryman pill to sail to the pier" },
			{ Key = "?", Text = "Open this guide any time" },
		}
	else
		lines = {
			{ Key = "1–9", Text = "Select a satchel slot" },
			{ Key = "E", Text = "Tend · plant · water · harvest" },
			{ Key = "B", Text = "Build Mode on / off" },
			{ Key = "R", Text = "Rotate the ghost" },
			{ Key = "G", Text = "Move placed furniture" },
			{ Key = "X", Text = "Pick up · cancel move" },
			{ Key = "J", Text = "Discovery Journal" },
			{ Key = "T", Text = "Fast Travel" },
			{ Key = "U", Text = "Workshop" },
			{ Key = "V", Text = "Social & guestbook" },
			{ Key = "MENU", Text = "Phone apps & Achievements" },
			{ Key = "P", Text = "First / third person" },
			{ Key = "M", Text = "Music on / off" },
			{ Key = "C", Text = "Boat dock / dock your boat" },
			{ Key = "H", Text = "This guide" },
		}
	end
	for index, line in lines do
		addGuideLine(left, line.Key, line.Text, index)
	end

	makeLabel(right, {
		Size = UDim2.new(1, 0, 0, 24),
		Text = "COVE TIPS",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Palette.CHARCOAL,
		LayoutOrder = 0,
	})
	addGuideTip(right, "Mutations", "Mutated harvests sell for 2.5× (or more). A violet glow marks them.", 1)
	addGuideTip(right, "Coin reserve", "Keep 75 coins in reserve; travel and many upgrades check it.", 2)
	addGuideTip(right, "Serenity", "Rest at your shelter. Comfort raises the tier and the buffs.", 3)
	addGuideTip(right, "Ferryman", "A minute roulette may dock him for 5, 7.5, or 10 minutes — shorter visits carry rarer cargo.", 4)
	addGuideTip(right, "Brass can", "Tier 3 waters a 13-stud radius around the aimed plot.", 5)
	addGuideTip(right, "Quality", "Lite halves rain, mist, and world motion. Settings has the switch.", 6)
	addGuideTip(right, "Forest", "Fast travel to Heartwood Forest. Chop trees with the Axe and open Wild Material Caches.", 7)
	addGuideTip(right, "Crafting", "Craft furniture at the Carpentry Stand with coins plus forest materials.", 8)
	addGuideTip(right, "Indoor building", "In Build Mode, aim at your house floor to place furniture indoors.", 9)
	addGuideTip(right, "Cove Bike", "A Cove Bike waits at the farm. Ride it, then press E on it to park.", 10)
	addGuideTip(right, "Boats", "Wade only a little past the shallows. Rent a boat at the Pier Dock (C or MENU > Boat) to fish the reef, open sea, and deep trench.", 11)
end

-- Phone apps -----------------------------------------------------------------
-- The Phone replaces the old top-right dropdown: one centered, scrollable
-- portrait window whose tiles open the existing panels (or run an instant
-- action such as Build / Camera). Achievements lives here too, so the old
-- floating Starter Checklist card never reappears over the HUD.

type PhoneAppSpec = {
	Id: string,
	Name: string,
	Icon: string,
	Accent: Color3,
	KeyHint: string,
	Subtitle: string,
	Action: () -> (),
}

local function closePhonePanel()
	if modalOpen and currentPanel == "Phone" then
		UIController.closePanel()
	end
end

local function addPhoneApp(scroll: ScrollingFrame, order: number, spec: PhoneAppSpec)
	local tileColor = spec.Accent:Lerp(Palette.CREAM, 0.86)
	local tile = makeButton(scroll, {
		Name = `PhoneApp_{spec.Id}`,
		Size = UDim2.fromOffset(184, 120),
		BackgroundColor3 = tileColor,
		Text = "",
		LayoutOrder = order,
		ZIndex = 3,
	})
	addCorner(tile, 16)
	addStroke(tile, spec.Accent:Lerp(Palette.CREAM, 0.55), 1)
	addHover(tile, tileColor, spec.Accent:Lerp(Palette.CREAM, 0.68))

	local badge = Instance.new("Frame")
	badge.Name = "Icon"
	badge.Size = UDim2.fromOffset(36, 36)
	badge.Position = UDim2.fromOffset(12, 12)
	badge.BackgroundColor3 = spec.Accent
	badge.BorderSizePixel = 0
	badge.ZIndex = 4
	addCorner(badge, 11)
	badge.Parent = tile
	IconKit.draw(badge, spec.Icon, 22, Palette.CREAM)

	makeLabel(tile, {
		Size = UDim2.new(1, -64, 0, 18),
		Position = UDim2.fromOffset(56, 13),
		Text = spec.Name,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = Palette.CHARCOAL,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
	})

	local dot = Instance.new("Frame")
	dot.Name = "UnreadDot"
	dot.AnchorPoint = Vector2.new(1, 0)
	dot.Position = UDim2.new(1, -10, 0, 12)
	dot.Size = UDim2.fromOffset(10, 10)
	dot.BackgroundColor3 = Palette.GOLD
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.ZIndex = 5
	addCorner(dot, 5)
	dot.Parent = tile

	local subtitle = makeLabel(tile, {
		Size = UDim2.new(1, -24, 0, 34),
		Position = UDim2.fromOffset(12, 54),
		Text = spec.Subtitle,
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 4,
	})

	if spec.KeyHint ~= "" then
		makeLabel(tile, {
			Name = "KeyHint",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -10, 1, -7),
			Size = UDim2.fromOffset(40, 14),
			Text = spec.KeyHint,
			Font = Enum.Font.GothamBold,
			TextSize = 9,
			TextColor3 = spec.Accent:Lerp(Palette.CHARCOAL, 0.35),
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 4,
		})
	end

	tile.Activated:Connect(spec.Action)
	phoneAppRefs[spec.Id] = { Subtitle = subtitle, Dot = dot }
end

local function buildPhonePanel(modal: Frame): (Frame, ScrollingFrame)
	local panel, screen = makePanel(modal, "SALTPINE", "Your cove companion", 494)
	panel.Name = "PhonePanel"
	panel.Size = UDim2.fromOffset(440, 600)
	panel.BackgroundColor3 = Palette.CREAM
	panel.ZIndex = 2

	-- A speaker notch and a warm inner screen make the modal read as a little
	-- device instead of another flat panel.
	local notch = Instance.new("Frame")
	notch.Name = "Notch"
	notch.AnchorPoint = Vector2.new(0.5, 0)
	notch.Position = UDim2.new(0.5, 0, 0, 12)
	notch.Size = UDim2.fromOffset(76, 6)
	notch.BackgroundColor3 = Palette.CHARCOAL
	notch.BackgroundTransparency = 0.25
	notch.BorderSizePixel = 0
	notch.ZIndex = 3
	addCorner(notch, 3)
	notch.Parent = panel

	screen.Name = "PhoneScreen"
	screen.Position = UDim2.fromOffset(16, 88)
	screen.Size = UDim2.new(1, -32, 1, -106)
	screen.BackgroundColor3 = Palette.PANEL
	screen.BackgroundTransparency = 0
	screen.BorderSizePixel = 0
	screen.ZIndex = 2
	addCorner(screen, 16)
	addStroke(screen, Color3.fromRGB(235, 225, 208), 1)
	addPadding(screen, 10, 10, 10, 10)
	screen.CanvasSize = UDim2.new(0, 0, 0, 0)
	screen.AutomaticCanvasSize = Enum.AutomaticSize.Y
	screen.ScrollingDirection = Enum.ScrollingDirection.Y
	screen.ScrollBarThickness = 6
	screen.ScrollBarImageColor3 = Palette.SAGE
	screen.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	screen.Active = true

	local listLayout = screen:FindFirstChildOfClass("UIListLayout")
	if listLayout then
		listLayout:Destroy()
	end
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(184, 120)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = screen

	-- Build is an instant action: close the Phone first, then toggle once. The
	-- old dropdown closed after the handler, which let the Starter Checklist
	-- card pop back into the same corner and made Build feel like it dropped.
	addPhoneApp(screen, 1, {
		Id = "Build",
		Name = "Build",
		Icon = "build",
		Accent = Palette.SAGE_DARK,
		KeyHint = "[B]",
		Subtitle = "Place & move furniture",
		Action = function()
			instantActionGuardUntil = os.clock() + 0.25
			closePhonePanel()
			local handler = buildToggleHandler
			if handler then
				handler()
			end
		end,
	})
	addPhoneApp(screen, 2, {
		Id = "Journal",
		Name = "Journal",
		Icon = "journal",
		Accent = Palette.GOLD,
		KeyHint = "[J]",
		Subtitle = "Discoveries",
		Action = function()
			UIController.openPanel("Journal")
		end,
	})
	addPhoneApp(screen, 3, {
		Id = "Travel",
		Name = "Travel",
		Icon = "travel",
		Accent = Palette.SAGE,
		KeyHint = "[T]",
		Subtitle = "Fast travel across the cove",
		Action = function()
			UIController.openPanel("Travel")
		end,
	})
	addPhoneApp(screen, 4, {
		Id = "Workshop",
		Name = "Workshop",
		Icon = "workshop",
		Accent = Palette.DEEP_SAGE,
		KeyHint = "[U]",
		Subtitle = "Upgrade your tools",
		Action = function()
			UIController.openPanel("Workshop")
		end,
	})
	addPhoneApp(screen, 5, {
		Id = "Social",
		Name = "Social",
		Icon = "social",
		Accent = Palette.SKY_BLUE,
		KeyHint = "[V]",
		Subtitle = "Neighbors & guestbook",
		Action = function()
			UIController.openPanel("Social")
		end,
	})
	addPhoneApp(screen, 6, {
		Id = "Land",
		Name = "Land Deeds",
		Icon = "land",
		Accent = Color3.fromRGB(190, 140, 70),
		KeyHint = "",
		Subtitle = "Claim plots beyond the farm",
		Action = function()
			UIController.openPanel("Land")
		end,
	})
	addPhoneApp(screen, 7, {
		Id = "Achievements",
		Name = "Achievements",
		Icon = "achievements",
		Accent = Palette.GOLD,
		KeyHint = "",
		Subtitle = "Starter checklist",
		Action = function()
			UIController.openPanel("Achievements")
		end,
	})
	addPhoneApp(screen, 8, {
		Id = "Settings",
		Name = "Settings",
		Icon = "settings",
		Accent = Palette.MUTED,
		KeyHint = "",
		Subtitle = "Audio, visuals & admin pass",
		Action = function()
			UIController.openPanel("Settings")
		end,
	})
	addPhoneApp(screen, 9, {
		Id = "Camera",
		Name = "Camera",
		Icon = "camera",
		Accent = Color3.fromRGB(76, 116, 128),
		KeyHint = "[P]",
		Subtitle = "Third person · tap to switch",
		Action = function()
			instantActionGuardUntil = os.clock() + 0.25
			closePhonePanel()
			PerspectiveController.toggle()
		end,
	})
	addPhoneApp(screen, 10, {
		Id = "Guide",
		Name = "Controls & Guide",
		Icon = "guide",
		Accent = Palette.SAGE_DARK,
		KeyHint = "[H]",
		Subtitle = "Every keybind & cove tip",
		Action = function()
			UIController.openPanel("Guide")
		end,
	})
	addPhoneApp(screen, 11, {
		Id = "Boat",
		Name = "Boat & Chart",
		Icon = "boat",
		Accent = Palette.SKY_BLUE,
		KeyHint = "[C]",
		Subtitle = "Rent a boat & view sea chart",
		Action = function()
			instantActionGuardUntil = os.clock() + 0.25
			closePhonePanel()
			local handler = boatPanelHandler
			if handler then
				handler()
			end
		end,
	})

	return panel, screen
end

local function refreshPhoneApps()
	local journal = phoneAppRefs.Journal
	if journal then
		local discovered, total = getJournalCompletion()
		journal.Subtitle.Text = `{discovered}/{total} discoveries`
		journal.Dot.Visible = journalUnread
	end
	local travel = phoneAppRefs.Travel
	if travel then
		local ready = maturePlotCount()
		travel.Subtitle.Text = if ready > 0 then `{ready} Ready · fast travel` else "Fast travel across the cove"
	end
	local social = phoneAppRefs.Social
	if social then
		local visiting = socialState and socialState.VisitingName
		social.Subtitle.Text = if visiting then `Visiting {visiting}` else "Neighbors & guestbook"
	end
	local achievements = phoneAppRefs.Achievements
	if achievements then
		local progress = onboardingProgress()
		achievements.Subtitle.Text = `{progress.Completed}/5 done · {progress.Claimed} claimed`
		achievements.Dot.Visible = progress.Claimable
	end
	local build = phoneAppRefs.Build
	if build then
		build.Subtitle.Text = if buildMode then "Building · tap to finish" else "Place & move furniture"
	end
	local camera = phoneAppRefs.Camera
	if camera then
		camera.Subtitle.Text = if PerspectiveController.isFirstPerson()
			then "First person · tap to switch"
			else "Third person · tap to switch"
	end
end

local function buildUi(): UiRefs
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SaltpineCoveUI"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.DisplayOrder = 20
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local coinsValue,
		displayedCoins,
		comfortValue,
		travelButton,
		weatherLabel,
		weatherDetail,
		serenityValue,
		serenityFill,
		serenityHint,
		menuButton,
		menuBadge = buildHud(screenGui)

	local satchelPanel, slots, selectedLabel = buildHotbar(screenGui)
	local buildBar, buildSlots, buildCapacityLabel, rotateButton, moveButton, pickupButton = buildBuildBar(screenGui)
	local toastContainer = buildToastContainer(screenGui)
	local nowPlaying, musicDisc, musicTitle, musicArtist = buildNowPlaying(screenGui)

	-- Modals live on their own ScreenGui above every gameplay HUD/prompt layer
	-- so world prompts, toasts, boat hints, or the forest card can never stack
	-- on top of an open panel. Full-screen fades (TravelTransition 120, Lost
	-- 110) intentionally stay above.
	local modalGui = Instance.new("ScreenGui")
	modalGui.Name = "SaltpineModalUI"
	modalGui.ResetOnSpawn = false
	modalGui.IgnoreGuiInset = false
	modalGui.DisplayOrder = 76
	modalGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	modalGui.Parent = playerGui

	local modal = Instance.new("Frame")
	modal.Name = "ModalLayer"
	modal.Size = UDim2.fromScale(1, 1)
	modal.BackgroundTransparency = 1
	modal.BorderSizePixel = 0
	modal.Visible = false
	modal.ZIndex = 1
	modal.Parent = modalGui

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(25, 27, 24)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.ZIndex = 1
	backdrop.Parent = modal
	backdrop.Activated:Connect(function()
		UIController.closePanel()
	end)

	local menuFx = PhoneFx.build(modal)

	local phonePanel, phoneScroll = buildPhonePanel(modal)
	refreshPhoneAppsHook = refreshPhoneApps
	hideHudMenu = updateMenuButton

	local shopPanel, shopList = makePanel(modal, "Seeds & Starts", "Plant something and let the cove do the rest.", 450)
	local sellPanel, sellList = makePanel(modal, "Selling Stand", "Harvests, finds, and fair prices.", 384)
	local shelterPanel, shelterList = makePanel(modal, "Carpentry & Shelter", "Craft pieces for your yard and the inside of your home.", 386)
	shelterList.Position = UDim2.fromOffset(20, 126)
	shelterList.Size = UDim2.new(1, -40, 0, 386)

	local journalPanel, journalList = makePanel(modal, "Discovery Journal", "Every find tells a story.", 360)
	journalList.Position = UDim2.fromOffset(20, 126)
	journalList.Size = UDim2.new(1, -40, 0, 360)
	local journalListLayout = journalList:FindFirstChildOfClass("UIListLayout")
	if journalListLayout then
		journalListLayout:Destroy()
	end
	local journalGrid = Instance.new("UIGridLayout")
	journalGrid.CellSize = UDim2.fromOffset(230, 96)
	journalGrid.CellPadding = UDim2.fromOffset(8, 8)
	journalGrid.SortOrder = Enum.SortOrder.LayoutOrder
	journalGrid.Parent = journalList

	local journalCompletion = makeLabel(journalPanel, {
		Size = UDim2.fromOffset(220, 18),
		Position = UDim2.new(1, -20, 0, 58),
		AnchorPoint = Vector2.new(1, 0),
		Text = `0 / {#ItemsConfig.getAllJournalItems()} discovered`,
		TextColor3 = Palette.MUTED,
		TextSize = 12,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local journalMountainTab = makeButton(journalPanel, {
		Size = UDim2.fromOffset(110, 30),
		Position = UDim2.fromOffset(20, 84),
		BackgroundColor3 = Palette.SAGE,
		Text = "Mountain",
		TextColor3 = Palette.CREAM,
		TextSize = 12,
		ZIndex = 3,
	})
	addCorner(journalMountainTab, 8)
	addPadding(journalMountainTab, 18, 0, 6, 0)
	journalMountainTab.TextXAlignment = Enum.TextXAlignment.Left
	local mountainTabIcon = IconKit.draw(journalMountainTab, "mountain", 16, Palette.CREAM)
	mountainTabIcon.Root.AnchorPoint = Vector2.new(0, 0.5)
	mountainTabIcon.Root.Position = UDim2.new(0, 7, 0.5, 0)
	IconKit.JournalHandles.Mountain = mountainTabIcon
	journalMountainTab.Activated:Connect(function()
		journalTab = "Mountain"
		refreshJournal()
	end)

	local journalCoastTab = makeButton(journalPanel, {
		Size = UDim2.fromOffset(110, 30),
		Position = UDim2.fromOffset(138, 84),
		BackgroundColor3 = Palette.SAND,
		Text = "Coast",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 12,
		ZIndex = 3,
	})
	addCorner(journalCoastTab, 8)
	addPadding(journalCoastTab, 18, 0, 6, 0)
	journalCoastTab.TextXAlignment = Enum.TextXAlignment.Left
	local coastTabIcon = IconKit.draw(journalCoastTab, "wave", 16, Palette.CHARCOAL)
	coastTabIcon.Root.AnchorPoint = Vector2.new(0, 0.5)
	coastTabIcon.Root.Position = UDim2.new(0, 7, 0.5, 0)
	IconKit.JournalHandles.Coast = coastTabIcon
	journalCoastTab.Activated:Connect(function()
		journalTab = "Coast"
		refreshJournal()
	end)

	local journalFishTab = makeButton(journalPanel, {
		Size = UDim2.fromOffset(110, 30),
		Position = UDim2.fromOffset(256, 84),
		BackgroundColor3 = Palette.SAND,
		Text = "Fish",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 12,
		ZIndex = 3,
	})
	addCorner(journalFishTab, 8)
	addPadding(journalFishTab, 18, 0, 6, 0)
	journalFishTab.TextXAlignment = Enum.TextXAlignment.Left
	local fishTabIcon = IconKit.draw(journalFishTab, "fish", 16, Palette.CHARCOAL)
	fishTabIcon.Root.AnchorPoint = Vector2.new(0, 0.5)
	fishTabIcon.Root.Position = UDim2.new(0, 7, 0.5, 0)
	IconKit.JournalHandles.Fish = fishTabIcon
	journalFishTab.Activated:Connect(function()
		journalTab = "Fish"
		refreshJournal()
	end)

	-- Full-height lists: 5 travel cards (5*84 + 4*8 = 452) and 3 workshop rows
	-- (3*132 + 2*8 = 412) now fit without their last row being cut off.
	local travelPanel, travelList = makePanel(modal, "Fast Travel", "Pick a place and the cove will carry you there.", 452)
	travelPanel.Size = UDim2.fromOffset(520, 560)
	travelList.Size = UDim2.new(1, -40, 0, 452)

	local workshopPanel, workshopList = makePanel(modal, "Workshop", "Upgrade your tools with Coins and rare finds.", 452)
	workshopPanel.Size = UDim2.fromOffset(560, 560)
	workshopList.Size = UDim2.new(1, -40, 0, 452)

	local landPanel, landList = makePanel(modal, "Land Deeds", "Claim scenic plots beyond the home farm.", 400)
	landPanel.Size = UDim2.fromOffset(560, 510)
	landList.Size = UDim2.new(1, -40, 0, 400)

	local merchantPanel, merchantList = makePanel(modal, "Traveling Ferryman", "The ferry is away. The minute roulette may bring him back.", 400)
	merchantPanel.Size = UDim2.fromOffset(580, 520)
	merchantList.Size = UDim2.new(1, -40, 0, 380)
	local merchantSubtitle = merchantPanel:FindFirstChild("Subtitle")
	if merchantSubtitle and merchantSubtitle:IsA("TextLabel") then
		merchantSubtitle.Text = "The ferry is away. The minute roulette may bring him back."
	else
		merchantSubtitle = nil
	end

	local socialPanel, socialList = makePanel(
		modal,
		"Neighbors & Guestbook",
		"Visit a nearby shelter, trade notes, and choose who may call.",
		410
	)
	socialPanel.Size = UDim2.fromOffset(620, 560)
	socialList.Size = UDim2.new(1, -40, 0, 410)

	local settingsPanel, settingsList = makePanel(
		modal,
		"Settings",
		"Tune music, ambience, weather, and camera.",
		430
	)

	local settingsOrder = 0
	for _, entry in SETTING_ROWS do
		settingsOrder += 1
		local key = entry.Key
		local row = makeRow(settingsList, 74, settingsOrder)
		makeLabel(row, {
			Size = UDim2.new(1, -140, 0, 20),
			Position = UDim2.fromOffset(14, 9),
			Text = entry.Label,
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			TextColor3 = Palette.CHARCOAL,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		makeLabel(row, {
			Size = UDim2.new(1, -140, 0, 16),
			Position = UDim2.fromOffset(14, 31),
			Text = entry.Description,
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextColor3 = Palette.MUTED,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local toggle = makeButton(row, {
			Position = UDim2.new(1, -12, 0, 22),
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.fromOffset(96, 30),
			BackgroundColor3 = Palette.SAGE,
			Text = "ON",
			TextColor3 = Palette.CREAM,
			TextSize = 12,
		})
		addCorner(toggle, 9)
		toggle.Activated:Connect(function()
			SettingsController.set(key, not SettingsController.get(key))
			refreshSettings()
		end)
		settingsButtons[key] = toggle
	end

	local function addSectionHeading(text: string, color: Color3)
		settingsOrder += 1
		local row = makeRow(settingsList, 34, settingsOrder)
		makeLabel(row, {
			Size = UDim2.new(1, -24, 0, 20),
			Position = UDim2.fromOffset(14, 8),
			Text = text,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = color,
		})
	end

	local function addSliderRow(key: string, label: string)
		settingsOrder += 1
		local row = makeRow(settingsList, 64, settingsOrder)
		makeLabel(row, {
			Size = UDim2.new(1, -140, 0, 18),
			Position = UDim2.fromOffset(14, 7),
			Text = label,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Palette.CHARCOAL,
		})

		local track = makeButton(row, {
			Position = UDim2.fromOffset(14, 38),
			Size = UDim2.new(1, -160, 0, 10),
			BackgroundColor3 = Palette.SAND,
			Text = "",
			AutoButtonColor = false,
		})
		addCorner(track, 5)

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(0.7, 1)
		fill.BackgroundColor3 = Palette.SAGE
		fill.BorderSizePixel = 0
		addCorner(fill, 5)
		fill.Parent = track

		local thumb = Instance.new("Frame")
		thumb.Name = "Thumb"
		thumb.AnchorPoint = Vector2.new(0.5, 0.5)
		thumb.Position = UDim2.fromScale(0.7, 0.5)
		thumb.Size = UDim2.fromOffset(16, 16)
		thumb.BackgroundColor3 = Palette.CREAM
		thumb.BorderSizePixel = 0
		addCorner(thumb, 8)
		addStroke(thumb, Palette.SAGE_DARK, 2)
		thumb.Parent = track

		local minus = makeButton(row, {
			Position = UDim2.new(1, -122, 0, 27),
			Size = UDim2.fromOffset(30, 26),
			BackgroundColor3 = Palette.SAND,
			Text = "-",
			TextColor3 = Palette.CHARCOAL,
			TextSize = 14,
		})
		addCorner(minus, 8)
		local plus = makeButton(row, {
			Position = UDim2.new(1, -86, 0, 27),
			Size = UDim2.fromOffset(30, 26),
			BackgroundColor3 = Palette.SAND,
			Text = "+",
			TextColor3 = Palette.CHARCOAL,
			TextSize = 14,
		})
		addCorner(plus, 8)
		local value = makeLabel(row, {
			Size = UDim2.fromOffset(42, 26),
			Position = UDim2.new(1, -50, 0, 27),
			Text = "70%",
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = Palette.SAGE_DARK,
			TextXAlignment = Enum.TextXAlignment.Right,
		})

		local function setFromPosition(position: Vector2)
			local origin = track.AbsolutePosition
			local width = math.max(1, track.AbsoluteSize.X)
			SettingsController.set(key, math.clamp((position.X - origin.X) / width, 0, 1))
		end

		local dragConnection: RBXScriptConnection? = nil
		local endConnection: RBXScriptConnection? = nil
		local function stopDrag()
			if dragConnection then
				dragConnection:Disconnect()
				dragConnection = nil
			end
			if endConnection then
				endConnection:Disconnect()
				endConnection = nil
			end
		end

		track.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			setFromPosition(Vector2.new(input.Position.X, input.Position.Y))
			stopDrag()
			dragConnection = UserInputService.InputChanged:Connect(function(changed: InputObject)
				if changed.UserInputType == Enum.UserInputType.MouseMovement
					or changed.UserInputType == Enum.UserInputType.Touch
				then
					setFromPosition(Vector2.new(changed.Position.X, changed.Position.Y))
				end
			end)
			endConnection = UserInputService.InputEnded:Connect(function(ended: InputObject)
				if ended.UserInputType == Enum.UserInputType.MouseButton1
					or ended.UserInputType == Enum.UserInputType.Touch
				then
					stopDrag()
				end
			end)
		end)

		minus.Activated:Connect(function()
			SettingsController.set(key, math.clamp(SettingsController.getNumber(key) - 0.05, 0, 1))
		end)
		plus.Activated:Connect(function()
			SettingsController.set(key, math.clamp(SettingsController.getNumber(key) + 0.05, 0, 1))
		end)

		settingsSliders[key] = {
			Track = track,
			Fill = fill,
			Thumb = thumb,
			Value = value,
			Minus = minus,
			Plus = plus,
		}
	end

	addSectionHeading("AUDIO", Palette.SAGE_DARK)
	addSliderRow("MusicVolume", "Music Volume")
	addSliderRow("AmbienceVolume", "Ambience Volume")
	addSliderRow("SfxVolume", "SFX Volume")

	addSectionHeading("VISUAL QUALITY", Palette.SAGE_DARK)
	settingsOrder += 1
	local qualityRow = makeRow(settingsList, 60, settingsOrder)
	local highButton = makeButton(qualityRow, {
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(136, 32),
		BackgroundColor3 = Palette.SAGE,
		Text = "COZY HIGH",
		TextColor3 = Palette.CREAM,
		TextSize = 11,
	})
	addCorner(highButton, 9)
	local liteButton = makeButton(qualityRow, {
		Position = UDim2.fromOffset(158, 14),
		Size = UDim2.fromOffset(96, 32),
		BackgroundColor3 = Palette.SAND,
		Text = "LITE",
		TextColor3 = Palette.MUTED,
		TextSize = 11,
	})
	addCorner(liteButton, 9)
	settingsQualityButtons = { High = highButton, Lite = liteButton }
	highButton.Activated:Connect(function()
		SettingsController.set("GraphicsQuality", "High")
	end)
	liteButton.Activated:Connect(function()
		SettingsController.set("GraphicsQuality", "Lite")
	end)
	makeLabel(qualityRow, {
		Size = UDim2.new(1, -280, 0, 32),
		Position = UDim2.fromOffset(266, 14),
		Text = "Lite halves rain, mist, and world flourishes.",
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Center,
	})

	settingsOrder += 1
	local adminHeading = makeRow(settingsList, 40, settingsOrder)
	makeLabel(adminHeading, {
		Size = UDim2.new(1, -24, 0, 20),
		Position = UDim2.fromOffset(14, 10),
		Text = "ADMIN PASS",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Palette.GOLD,
	})

	settingsOrder += 1
	local adminDescription = makeRow(settingsList, 34, settingsOrder)
	makeLabel(adminDescription, {
		Size = UDim2.new(1, -24, 0, 18),
		Position = UDim2.fromOffset(14, 8),
		Text = "Testing pass for unlimited Coins and faster walking.",
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = Palette.MUTED,
	})

	settingsOrder += 1
	local adminInputRow = makeRow(settingsList, 62, settingsOrder)
	local passBox = Instance.new("TextBox")
	passBox.Name = "AdminPasscode"
	passBox.Position = UDim2.fromOffset(12, 14)
	passBox.Size = UDim2.new(1, -136, 0, 34)
	passBox.BackgroundColor3 = Palette.CREAM
	passBox.BorderSizePixel = 0
	passBox.Font = Enum.Font.Gotham
	passBox.Text = ""
	passBox.PlaceholderText = "Enter passcode"
	passBox.PlaceholderColor3 = Palette.MUTED
	passBox.TextColor3 = Palette.CHARCOAL
	passBox.TextSize = 13
	passBox.TextXAlignment = Enum.TextXAlignment.Left
	passBox.ClearTextOnFocus = false
	passBox.Parent = adminInputRow
	addCorner(passBox, 8)
	addStroke(passBox, Palette.SAND, 1)
	addPadding(passBox, 10, 0, 10, 0)

	local unlockButton = makeButton(adminInputRow, {
		Position = UDim2.new(1, -12, 0, 14),
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(108, 34),
		BackgroundColor3 = Palette.GOLD,
		Text = "UNLOCK",
		TextColor3 = Palette.CREAM,
		TextSize = 12,
	})
	addCorner(unlockButton, 8)
	addHover(unlockButton, Palette.GOLD, Color3.fromRGB(168, 133, 55))

	settingsOrder += 1
	local adminStatusRow = makeRow(settingsList, 40, settingsOrder)
	local settingsAdminStatus = makeLabel(adminStatusRow, {
		Size = UDim2.new(1, -24, 0, 20),
		Position = UDim2.fromOffset(14, 10),
		Text = "Locked",
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Palette.MUTED,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local function submitAdminPass()
		local code = passBox.Text:match("^%s*(.-)%s*$") or ""
		if code == "" then
			return
		end
		Net.fireServer(Net.Events.AdminUnlock, code)
		passBox.Text = ""
		settingsAdminStatus.Text = "Checking..."
		settingsAdminStatus.TextColor3 = Palette.MUTED
	end
	unlockButton.Activated:Connect(submitAdminPass)
	passBox.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitAdminPass()
		end
	end)

	local furnitureTab = makeButton(shelterPanel, {
		Size = UDim2.fromOffset(150, 30),
		Position = UDim2.fromOffset(20, 84),
		BackgroundColor3 = Palette.SAGE,
		Text = "Furniture",
		TextColor3 = Palette.CREAM,
		TextSize = 12,
		ZIndex = 3,
	})
	addCorner(furnitureTab, 8)
	furnitureTab.Activated:Connect(function()
		shelterTab = "Furniture"
		refreshShelter()
	end)

	local upgradeTab = makeButton(shelterPanel, {
		Size = UDim2.fromOffset(150, 30),
		Position = UDim2.fromOffset(178, 84),
		BackgroundColor3 = Palette.SAND,
		Text = "Shelter",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 12,
		ZIndex = 3,
	})
	addCorner(upgradeTab, 8)
	upgradeTab.Activated:Connect(function()
		shelterTab = "Upgrade"
		refreshShelter()
	end)

	local sellAllButton = makeButton(sellPanel, {
		Position = UDim2.new(0, 228, 1, -72),
		Size = UDim2.new(1, -248, 0, 50),
		BackgroundColor3 = Palette.GOLD,
		Text = "Sell All Goods",
		TextColor3 = Palette.CREAM,
		TextSize = 14,
		ZIndex = 3,
	})
	addCorner(sellAllButton, 12)
	addHover(sellAllButton, Palette.GOLD, Color3.fromRGB(168, 133, 55))
	sellAllButton.Activated:Connect(function()
		Net.fireServer(Net.Events.SellAll)
	end)

	local sellProtectChip = makeButton(sellPanel, {
		Name = "SellProtectChip",
		Position = UDim2.new(0, 20, 1, -72),
		Size = UDim2.fromOffset(200, 50),
		BackgroundColor3 = Palette.SAGE,
		Text = "PROTECT UPGRADES: ON",
		TextColor3 = Palette.CREAM,
		TextSize = 10,
		ZIndex = 3,
	})
	addCorner(sellProtectChip, 12)
	sellProtectChip.Activated:Connect(function()
		SettingsController.set(
			"ProtectUpgradeMaterials",
			not SettingsController.getBoolean("ProtectUpgradeMaterials")
		)
	end)

	-- World awareness: docked Ferryman pill under the weather chip.
	local ferryPill = makeButton(screenGui, {
		Name = "FerryPill",
		Position = UDim2.fromOffset(22, 90),
		Size = UDim2.fromOffset(200, 34),
		BackgroundColor3 = Color3.fromRGB(222, 172, 74),
		Text = "",
		Visible = false,
		ZIndex = 5,
	})
	addCorner(ferryPill, 17)
	addStroke(ferryPill, Color3.fromRGB(168, 133, 55), 1)
	local ferryLabel = makeLabel(ferryPill, {
		Size = UDim2.new(1, -20, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		Text = "Ferryman Docked",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	ferryPill.Activated:Connect(function()
		Net.fireServer(Net.Events.TeleportRequest, "ferry")
	end)

	-- Live comfort preview shown just above the Build bar while placing.
	local comfortPreview = Instance.new("Frame")
	comfortPreview.Name = "ComfortPreview"
	comfortPreview.AnchorPoint = Vector2.new(0.5, 1)
	comfortPreview.Position = UDim2.new(0.5, 0, 1, -196)
	comfortPreview.Size = UDim2.fromOffset(0, 28)
	comfortPreview.AutomaticSize = Enum.AutomaticSize.X
	comfortPreview.BackgroundColor3 = Palette.GOLD
	comfortPreview.BackgroundTransparency = 0.05
	comfortPreview.BorderSizePixel = 0
	comfortPreview.Visible = false
	comfortPreview.ZIndex = 6
	addCorner(comfortPreview, 14)
	addPadding(comfortPreview, 12, 0, 12, 0)
	comfortPreview.Parent = screenGui
	local comfortPreviewLabel = makeLabel(comfortPreview, {
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = "",
		TextColor3 = Palette.CREAM,
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- Achievements: the Starter Checklist moved off the HUD and into a normal
	-- modal opened from the Phone's Achievements app (never shown automatically).
	local achievementsPanel, achievementsList = makePanel(
		modal,
		"Achievements",
		"Gentle first-week goals for your cove.",
		382
	)
	achievementsList.Position = UDim2.fromOffset(20, 112)
	achievementsList.Size = UDim2.new(1, -40, 0, 382)

	local achievementsSummary = makeLabel(achievementsPanel, {
		Size = UDim2.new(1, -40, 0, 18),
		Position = UDim2.fromOffset(20, 84),
		Text = "Starter Checklist · 0/5  ·  0 rewards claimed",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Palette.SAGE_DARK,
	})

	local achievementsDismiss = makeButton(achievementsPanel, {
		Position = UDim2.fromOffset(20, 508),
		Size = UDim2.fromOffset(180, 32),
		BackgroundColor3 = Palette.SAND,
		Text = "Dismiss starter goals",
		TextColor3 = Palette.CHARCOAL,
		TextSize = 10,
		ZIndex = 3,
	})
	addCorner(achievementsDismiss, 9)
	achievementsDismiss.Activated:Connect(function()
		if snapshot.Onboarding.Dismissed then
			return
		end
		Net.fireServer(Net.Events.OnboardingDismiss)
	end)

	makeLabel(achievementsPanel, {
		Size = UDim2.fromOffset(180, 20),
		Position = UDim2.new(1, -20, 0, 514),
		AnchorPoint = Vector2.new(1, 0),
		Text = `Reward pool · {OnboardingConfig.TotalReward}c`,
		Font = Enum.Font.GothamMedium,
		TextSize = 10,
		TextColor3 = Palette.MUTED,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	-- Controls & guide card.
	local guidePanel, guideList = makePanel(
		modal,
		"Controls & Guide",
		"Every active keybind, plus a few gentle cove tips.",
		446
	)
	guidePanel.Size = UDim2.fromOffset(620, 560)
	guideList.Size = UDim2.new(1, -40, 0, 446)
	fillGuide(guideList)

	return {
		screenGui = screenGui,
		coinsValue = coinsValue,
		displayedCoins = displayedCoins,
		comfortValue = comfortValue,
		satchelPanel = satchelPanel,
		slots = slots,
		selectedLabel = selectedLabel,
		buildBar = buildBar,
		buildSlots = buildSlots,
		buildCapacityLabel = buildCapacityLabel,
		rotateButton = rotateButton,
		moveButton = moveButton,
		pickupButton = pickupButton,
		comfortPreview = comfortPreview,
		comfortPreviewLabel = comfortPreviewLabel,
		modal = modal,
		backdrop = backdrop,
		menuFx = menuFx,
		shopPanel = shopPanel,
		sellPanel = sellPanel,
		shelterPanel = shelterPanel,
		shopList = shopList,
		sellList = sellList,
		shelterList = shelterList,
		shelterFurnitureTab = furnitureTab,
		shelterUpgradeTab = upgradeTab,
		sellAllButton = sellAllButton,
		toasts = toastContainer,
		journalPanel = journalPanel,
		journalList = journalList,
		journalCompletion = journalCompletion,
		journalMountainTab = journalMountainTab,
		journalCoastTab = journalCoastTab,
		journalFishTab = journalFishTab,
		travelButton = travelButton,
		travelPanel = travelPanel,
		travelList = travelList,
		workshopPanel = workshopPanel,
		workshopList = workshopList,
		landPanel = landPanel,
		landList = landList,
		merchantPanel = merchantPanel,
		merchantList = merchantList,
		merchantSubtitle = merchantSubtitle,
		menuButton = menuButton,
		menuBadge = menuBadge,
		socialPanel = socialPanel,
		socialList = socialList,
		settingsPanel = settingsPanel,
		settingsList = settingsList,
		settingsAdminStatus = settingsAdminStatus,
		ferryPill = ferryPill,
		ferryLabel = ferryLabel,
		sellProtectChip = sellProtectChip,
		phonePanel = phonePanel,
		phoneScroll = phoneScroll,
		achievementsPanel = achievementsPanel,
		achievementsList = achievementsList,
		achievementsSummary = achievementsSummary,
		achievementsDismiss = achievementsDismiss,
		guidePanel = guidePanel,
		weatherLabel = weatherLabel,
		weatherDetail = weatherDetail,
		serenityValue = serenityValue,
		serenityFill = serenityFill,
		serenityHint = serenityHint,
		nowPlaying = nowPlaying,
		musicDisc = musicDisc,
		musicTitle = musicTitle,
		musicArtist = musicArtist,
	} :: UiRefs
end

local function applyShelterState(state: Types.ShelterState)
	snapshot.Shelter = state
	local ui = refs
	if not ui then
		return
	end
	ui.comfortValue.Text = tostring(state.ComfortScore)
	if buildMode then
		refreshBuildBar()
	end
	if modalOpen and ui.shelterPanel.Visible then
		refreshShelter()
	end
end

local function updateReadyCrops(): boolean
	local count = maturePlotCount()
	local changed = count ~= lastMatureCount
	lastMatureCount = count
	local ui = refs
	if ui then
		ui.travelButton.Text = if count > 0 then `TRAVEL [T] · {count} Ready` else "TRAVEL [T]"
		ui.travelButton.BackgroundColor3 = if count > 0 then Palette.SAGE else Palette.CREAM
		ui.travelButton.TextColor3 = if count > 0 then Palette.CREAM else Palette.CHARCOAL
	end
	local refresh = refreshPhoneAppsHook
	if refresh then
		refresh()
	end
	return changed
end

local function updateFerryPill()
	local ui = refs
	if not ui then
		return
	end
	local state = merchantState
	if typeof(state) ~= "table" or state.Docked ~= true then
		ui.ferryPill.Visible = false
		return
	end
	local remaining = 0
	if typeof(state.DepartAt) == "number" then
		remaining = math.max(0, state.DepartAt - os.time())
	elseif typeof(state.SecondsRemaining) == "number" then
		remaining = math.max(0, state.SecondsRemaining)
	end
	ui.ferryPill.Visible = true
	ui.ferryLabel.Text = if remaining > 0
		then `Ferryman Docked · {formatCountdown(remaining)}  [Go]`
		else "Ferryman Docked  [Go]"
end

local function refreshOnboarding()
	local ui = refs
	if not ui then
		return
	end
	local state = snapshot.Onboarding
	local progress = onboardingProgress()
	local total = #OnboardingConfig.Steps
	ui.achievementsSummary.Text = `Starter Checklist · {progress.Completed}/{total}  ·  {progress.Claimed} rewards claimed`
	clearGuiChildren(ui.achievementsList)
	for index, step in OnboardingConfig.Steps do
		local done = state.Steps[step.Id] == true
		local isClaimed = state.Claimed[step.Id] == true
		local row = makeRow(ui.achievementsList, 70, index)
		row.BackgroundColor3 = if isClaimed
			then Color3.fromRGB(236, 242, 232)
			elseif done then Color3.fromRGB(250, 242, 220)
			else Color3.fromRGB(244, 237, 224)

		makeLabel(row, {
			Size = UDim2.new(1, -120, 0, 18),
			Position = UDim2.fromOffset(12, 7),
			Text = if isClaimed then `✓ {step.Title}` else step.Title,
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextColor3 = if isClaimed then Palette.SAGE_DARK elseif done then Palette.GOLD:Lerp(Palette.CHARCOAL, 0.25) else Palette.CHARCOAL,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		makeLabel(row, {
			Size = UDim2.new(1, -120, 0, 32),
			Position = UDim2.fromOffset(12, 27),
			Text = step.Description,
			Font = Enum.Font.Gotham,
			TextSize = 10,
			TextColor3 = Palette.MUTED,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		})

		if done and not isClaimed then
			local claim = makeButton(row, {
				Position = UDim2.new(1, -10, 0, 10),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(88, 28),
				BackgroundColor3 = Palette.GOLD,
				Text = `Claim +{step.Reward}`,
				TextColor3 = Palette.CREAM,
				TextSize = 9,
				ZIndex = 4,
			})
			addCorner(claim, 8)
			addHover(claim, Palette.GOLD, Color3.fromRGB(168, 133, 55))
			claim.Activated:Connect(function()
				Net.fireServer(Net.Events.OnboardingClaim, step.Id)
			end)
		else
			local chip = makeLabel(row, {
				Position = UDim2.new(1, -10, 0, 12),
				AnchorPoint = Vector2.new(1, 0),
				Size = UDim2.fromOffset(78, 24),
				Text = if isClaimed then "Claimed" else `+{step.Reward}c`,
				BackgroundColor3 = if isClaimed then Palette.SAGE else Palette.SAND,
				BackgroundTransparency = 0,
				TextColor3 = if isClaimed then Palette.CREAM else Palette.MUTED,
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})
			addCorner(chip, 8)
		end
	end

	local dismissed = state.Dismissed == true
	ui.achievementsDismiss.Text = if dismissed then "Starter goals hidden" else "Dismiss starter goals"
	ui.achievementsDismiss.BackgroundColor3 = if dismissed then Color3.fromRGB(238, 234, 225) else Palette.SAND
	ui.achievementsDismiss.TextColor3 = if dismissed then Palette.MUTED else Palette.CHARCOAL

	updateMenuBadge()
	local refresh = refreshPhoneAppsHook
	if refresh then
		refresh()
	end
end
refreshOnboardingHook = refreshOnboarding

local function applySnapshot(nextSnapshot: Types.ClientSnapshot, animateCoins: boolean)
	snapshot = {
		Coins = nextSnapshot.Coins or 0,
		Inventory = nextSnapshot.Inventory or {},
		Plots = nextSnapshot.Plots or {},
		Shelter = nextSnapshot.Shelter or defaultShelterState(),
		Journal = nextSnapshot.Journal or {},
		Tools = nextSnapshot.Tools or {},
		UnlockedZones = nextSnapshot.UnlockedZones or {},
		Settings = nextSnapshot.Settings or { Privacy = "Everyone" },
		Guestbook = nextSnapshot.Guestbook or {},
		LockedItems = nextSnapshot.LockedItems or {},
		Onboarding = nextSnapshot.Onboarding or { Steps = {}, Claimed = {}, Dismissed = false },
	}
	SettingsController.apply(snapshot.Settings)
	toolsState = { Tiers = snapshot.Tools }
	zonesState = { Unlocked = snapshot.UnlockedZones }
	applyClaimedFences()
	ensureSelection()
	setCoins(snapshot.Coins, animateCoins)
	refreshHotbar()
	applyShelterState(snapshot.Shelter)
	updateJournalHud()
	updateReadyCrops()
	local refreshChecklist = refreshOnboardingHook
	if refreshChecklist then
		refreshChecklist()
	end
	if modalOpen then
		refreshShop()
		refreshSell()
		if refs and getRefs().journalPanel.Visible then
			refreshJournal()
		end
		if refs and getRefs().workshopPanel.Visible then
			refreshWorkshop()
		end
		if refs and getRefs().landPanel.Visible then
			refreshLand()
		end
		if refs and getRefs().socialPanel.Visible then
			refreshSocial()
		end
		if refs and getRefs().travelPanel.Visible then
			refreshTravel()
		end
	end
end

function UIController.start()
	if started then
		return
	end
	started = true

	-- The game has its own satchel bar; hide Roblox's default tool backpack bar.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	refs = buildUi()
	refreshSettings()
	updateResponsiveScale()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			updateResponsiveScale()
			updateBarWidths()
			local ui = refs
			if ui then
				resizeNowPlaying(ui, camera.ViewportSize.X)
				-- Let the satchel/build bar finish its layout pass first.
				task.defer(function()
					if refs then
						resizeNowPlaying(refs :: UiRefs, (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X) or 1280)
					end
				end)
			end
		end)
	end
	refreshHotbar()
	refreshShop()
	refreshSell()
	refreshJournal()
	updateJournalHud()
	updateAtmosphereHud()
	updateSerenityHud(nil)
	updateReadyCrops()
	updateFerryPill()
	refreshOnboarding()

	PerspectiveController.onChanged(function(_firstPerson: boolean)
		local refresh = refreshPhoneAppsHook
		if refresh then
			refresh()
		end
	end)

	-- One shared refresh handler per setting keeps the open Settings panel in
	-- sync with hotkeys and with values arriving from the server snapshot.
	local function onSettingChanged()
		local ui = refs
		if ui then
			if ui.settingsPanel.Visible then
				refreshSettings()
			end
			if ui.sellPanel.Visible then
				refreshSell()
			end
		end
	end
	for _, entry in SETTING_ROWS do
		SettingsController.onChanged(entry.Key, onSettingChanged)
	end
	for _, key in { "MusicVolume", "AmbienceVolume", "SfxVolume", "GraphicsQuality", "AudioMuted" } do
		SettingsController.onChanged(key, onSettingChanged)
	end

	Net.on(Net.Events.AdminStateSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		adminActive = payload.Admin == true
		refreshSettings()
	end)

	-- The record turns only while the now-playing chip is on screen.
	RunService.RenderStepped:Connect(function(dt: number)
		local ui = refs
		if not ui or not ui.nowPlaying.Visible then
			return
		end
		musicDiscRotation = (musicDiscRotation + dt * 46) % 360
		ui.musicDisc.Rotation = musicDiscRotation
	end)

	local resizeElapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		syncToastPosition()
		resizeElapsed += dt
		if resizeElapsed < 0.4 then
			return
		end
		resizeElapsed = 0
		local ui = refs
		local camera = workspace.CurrentCamera
		if ui and camera then
			resizeNowPlaying(ui, camera.ViewportSize.X)
		end
	end)

	Net.on(Net.Events.DataSync, function(incoming: any)
		if typeof(incoming) == "table" then
			applySnapshot(incoming :: Types.ClientSnapshot, false)
		end
	end)

	Net.on(Net.Events.CoinsChanged, function(coins: any)
		if typeof(coins) ~= "number" then
			return
		end
		snapshot.Coins = coins
		setCoins(coins, true)
		if modalOpen then
			refreshShop()
			refreshSell()
			if refs and getRefs().shelterPanel.Visible then
				refreshShelter()
			end
			if refs and getRefs().workshopPanel.Visible then
				refreshWorkshop()
			end
			if refs and getRefs().landPanel.Visible then
				refreshLand()
			end
			if refs and getRefs().merchantPanel.Visible then
				refreshMerchant()
			end
		end
	end)

	Net.on(Net.Events.InventoryChanged, function(inventory: any)
		if typeof(inventory) ~= "table" then
			return
		end
		snapshot.Inventory = inventory :: Types.Inventory
		refreshHotbar()
		if buildMode then
			refreshBuildBar()
		end
		if modalOpen then
			refreshShop()
			refreshSell()
			if refs and getRefs().shelterPanel.Visible then
				refreshShelter()
			end
			if refs and getRefs().workshopPanel.Visible then
				refreshWorkshop()
			end
			if refs and getRefs().landPanel.Visible then
				refreshLand()
			end
			if refs and getRefs().merchantPanel.Visible then
				refreshMerchant()
			end
		end
	end)

	Net.on(Net.Events.ShelterStateSync, function(state: any)
		if typeof(state) ~= "table" then
			return
		end
		applyShelterState(state :: Types.ShelterState)
	end)

	Net.on(Net.Events.PlotUpdated, function(plot: any)
		if typeof(plot) ~= "table" then
			return
		end
		local state = plot :: Types.PlotState
		if typeof(state.Id) == "string" then
			snapshot.Plots[state.Id] = state
		end
		if updateReadyCrops() and modalOpen and getRefs().travelPanel.Visible then
			refreshTravel()
		end
	end)

	Net.on(Net.Events.LockedItemsSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		local locked: { [string]: boolean } = {}
		for itemId, value in payload do
			if typeof(itemId) == "string" and value == true then
				locked[itemId] = true
			end
		end
		snapshot.LockedItems = locked
		if modalOpen and getRefs().sellPanel.Visible then
			refreshSell()
		end
	end)

	Net.on(Net.Events.OnboardingSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		snapshot.Onboarding = payload :: Types.OnboardingState
		refreshOnboarding()
	end)

	Net.on(Net.Events.JournalSync, function(journal: any)
		if typeof(journal) ~= "table" then
			return
		end
		snapshot.Journal = journal :: Types.JournalData
		updateJournalHud()
		if modalOpen and getRefs().journalPanel.Visible then
			refreshJournal()
		end
	end)

	Net.on(Net.Events.DiscoveryUnlocked, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		journalUnread = not (modalOpen and getRefs().journalPanel.Visible)
		updateJournalHud()
		showDiscoveryBanner(payload :: { [string]: any })
		if modalOpen and getRefs().journalPanel.Visible then
			refreshJournal()
		end
	end)

	Net.on(Net.Events.ToolsSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		toolsState = payload
		snapshot.Tools = payload.Tiers or snapshot.Tools
		if modalOpen and getRefs().workshopPanel.Visible then
			refreshWorkshop()
		end
	end)

	Net.on(Net.Events.ZonesSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		zonesState = payload
		snapshot.UnlockedZones = payload.Unlocked or snapshot.UnlockedZones
		applyClaimedFences()
		if modalOpen and getRefs().landPanel.Visible then
			refreshLand()
		end
	end)

	Net.on(Net.Events.MerchantStateSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		merchantState = payload
		updateFerryPill()
		local ui = getRefs()
		if modalOpen and ui.merchantPanel.Visible then
			if payload.Docked then
				refreshMerchant()
			else
				UIController.closePanel()
				showToast("The Ferryman has departed.", "info")
			end
		end
	end)

	Net.on(Net.Events.AtmosphereSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		atmosphereState = payload :: Types.AtmosphereState
		atmosphereClockAtReceive = if typeof(payload.Clock) == "number" then payload.Clock else AtmosphereConfig.StartClock
		atmosphereReceivedAt = os.clock()
		updateAtmosphereHud()
	end)

	Net.on(Net.Events.WeatherChanged, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		atmosphereState = payload :: Types.AtmosphereState
		atmosphereClockAtReceive = if typeof(payload.Clock) == "number" then payload.Clock else AtmosphereConfig.StartClock
		atmosphereReceivedAt = os.clock()
		updateAtmosphereHud()
	end)

	Net.on(Net.Events.SerenitySync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		updateSerenityHud(payload :: Types.SerenityState)
	end)

	Net.on(Net.Events.SocialSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		socialState = payload :: Types.SocialState
		local state = payload :: Types.SocialState
		local ui = getRefs()

		-- Host left / visit ended: drop guestbook state and any Social modal so
		-- the guest can't keep interacting with stale host data.
		if previousVisitingUserId ~= nil and state.VisitingUserId == nil then
			guestbookDraft = ""
			guestbookDraftHost = nil
			if modalOpen and ui.socialPanel.Visible then
				UIController.closePanel()
				showToast("You returned home. The visit ended.", "info")
			end
		end
		previousVisitingUserId = state.VisitingUserId

		local refreshApps = refreshPhoneAppsHook
		if refreshApps then
			refreshApps()
		end
		if modalOpen and ui.socialPanel.Visible then
			refreshSocial()
		end
	end)

	Net.on(Net.Events.GuestbookSync, function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end
		local current = socialState
		if current then
			current.GuestbookOwnerUserId = payload.GuestbookOwnerUserId or current.GuestbookOwnerUserId
			current.GuestbookOwnerName = payload.GuestbookOwnerName or current.GuestbookOwnerName
			current.Guestbook = payload.Guestbook or current.Guestbook
			current.CanSign = payload.CanSign == true
			current.IsOwnGuestbook = payload.IsOwnGuestbook == true
			-- Clear the draft once our freshly posted note round-trips.
			local localPlayer = Players.LocalPlayer
			if localPlayer then
				local newest = current.Guestbook[1]
				for _, entry in current.Guestbook do
					if entry.CreatedAt >= (newest and newest.CreatedAt or 0) then
						newest = entry
					end
				end
				if newest and newest.AuthorUserId == localPlayer.UserId and os.time() - newest.CreatedAt < 15 then
					guestbookDraft = ""
				end
			end
			if modalOpen and getRefs().socialPanel.Visible then
				refreshSocial()
			end
		end
	end)

	Net.on(Net.Events.Toast, function(message: any, tone: any)
		if typeof(message) ~= "string" then
			return
		end
		local resolved: Types.ToastTone = "info"
		if tone == "success" or tone == "error" then
			resolved = tone
		end
		showToast(message, resolved)
	end)

	Net.on(Net.Events.OpenPanel, function(panel: any)
		if panel == "Shop" then
			UIController.openPanel("Shop")
		elseif panel == "Sell" then
			UIController.openPanel("Sell")
		elseif panel == "Shelter" then
			UIController.openPanel("Shelter")
		elseif panel == "Workshop" then
			UIController.openPanel("Workshop")
		elseif panel == "Land" or panel == "land" then
			UIController.openPanel("Land")
		elseif panel == "Merchant" or panel == "merchant" then
			UIController.openPanel("Merchant")
		elseif panel == "Social" or panel == "social" then
			UIController.openPanel("Social")
		elseif panel == "Settings" or panel == "settings" then
			UIController.openPanel("Settings")
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or modalOpen then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end

		local index = HOTBAR_KEYS[input.KeyCode]
		if index then
			if buildMode then
				selectBuildIndex(index)
			else
				selectHotbarIndex(index)
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.J then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local ui = getRefs()
		if modalOpen then
			if ui.journalPanel.Visible then
				UIController.closePanel()
			end
		else
			UIController.openPanel("Journal")
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.T then
			return
		end
		if UserInputService:GetFocusedTextBox() or buildMode then
			return
		end
		local ui = getRefs()
		if modalOpen then
			if ui.travelPanel.Visible then
				UIController.closePanel()
			end
		else
			UIController.openPanel("Travel")
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.U then
			return
		end
		if UserInputService:GetFocusedTextBox() or buildMode then
			return
		end
		local ui = getRefs()
		if modalOpen then
			if ui.workshopPanel.Visible then
				UIController.closePanel()
			end
		else
			UIController.openPanel("Workshop")
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.V then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local ui = getRefs()
		if modalOpen then
			if ui.socialPanel.Visible then
				UIController.closePanel()
			end
		else
			UIController.openPanel("Social")
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.H then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local ui = getRefs()
		if modalOpen then
			if ui.guidePanel.Visible then
				UIController.closePanel()
			else
				UIController.openPanel("Guide")
			end
		else
			UIController.openPanel("Guide")
		end
	end)

	-- Escape / X close any modal; X stays pickup in Build Mode because that
	-- path only runs when no panel is open.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or not modalOpen then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.X then
			UIController.closePanel()
		end
	end)

	-- Single 1 Hz UI tick: clock readout plus the merchant countdown while its
	-- panel is open.
	task.spawn(function()
		while true do
			task.wait(1)
			if refs then
				updateAtmosphereHud()
				updateFerryPill()
				if merchantState and merchantState.Docked and modalOpen and getRefs().merchantPanel.Visible then
					updateMerchantSubtitle()
				end
			end
		end
	end)

	task.spawn(function()
		local ok, result = pcall(Net.invokeServer, Net.Functions.GetSnapshot)
		if ok and typeof(result) == "table" then
			applySnapshot(result :: Types.ClientSnapshot, false)
		elseif not ok then
			warn(`[UIController] Could not fetch the initial snapshot: {tostring(result)}`)
		end
	end)
end

local function findUiScale(guiObject: GuiObject): UIScale?
	for _, child in guiObject:GetChildren() do
		if child:IsA("UIScale") then
			return child
		end
	end
	return nil
end

local function panelForKind(ui: UiRefs, kind: PanelKind): Frame?
	if kind == "Shop" then
		return ui.shopPanel
	elseif kind == "Sell" then
		return ui.sellPanel
	elseif kind == "Shelter" then
		return ui.shelterPanel
	elseif kind == "Journal" then
		return ui.journalPanel
	elseif kind == "Travel" then
		return ui.travelPanel
	elseif kind == "Workshop" then
		return ui.workshopPanel
	elseif kind == "Land" then
		return ui.landPanel
	elseif kind == "Merchant" then
		return ui.merchantPanel
	elseif kind == "Social" then
		return ui.socialPanel
	elseif kind == "Settings" then
		return ui.settingsPanel
	elseif kind == "Guide" then
		return ui.guidePanel
	elseif kind == "Phone" then
		return ui.phonePanel
	elseif kind == "Achievements" then
		return ui.achievementsPanel
	end
	return nil
end

local function allPanels(ui: UiRefs): { Frame }
	return {
		ui.shopPanel,
		ui.sellPanel,
		ui.shelterPanel,
		ui.journalPanel,
		ui.travelPanel,
		ui.workshopPanel,
		ui.landPanel,
		ui.merchantPanel,
		ui.socialPanel,
		ui.settingsPanel,
		ui.guidePanel,
		ui.phonePanel,
		ui.achievementsPanel,
	}
end

local function nextScaleToken(scale: UIScale): number
	local token = (scaleTokens[scale] or 0) + 1
	scaleTokens[scale] = token
	return token
end

local function tweenPanelPosition(
	panel: GuiObject,
	position: UDim2,
	duration: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection
)
	local previous = panelPositionTweens[panel]
	if previous then
		previous:Cancel()
	end
	local tween = TweenService:Create(
		panel,
		TweenInfo.new(duration, easingStyle, easingDirection),
		{ Position = position }
	)
	panelPositionTweens[panel] = tween
	tween.Completed:Once(function()
		if panelPositionTweens[panel] == tween then
			panelPositionTweens[panel] = nil
		end
	end)
	tween:Play()
end

local function animatePanelIn(panel: GuiObject, strong: boolean)
	local scale = findUiScale(panel)
	local base = responsiveScaleFactor
	local startScale = if strong then 0.88 else 0.94
	local startOffset = if strong then 22 else 14
	local duration = if strong then 0.26 else 0.22
	panel.Position = UDim2.new(0.5, 0, 0.5, startOffset)
	tweenPanelPosition(
		panel,
		UDim2.fromScale(0.5, 0.5),
		duration,
		Enum.EasingStyle.Quint,
		Enum.EasingDirection.Out
	)
	if scale then
		local token = nextScaleToken(scale)
		animatingScales[scale] = true
		local previous = scaleTweens[scale]
		if previous then
			previous:Cancel()
		end
		scale.Scale = base * startScale
		local tween = TweenService:Create(
			scale,
			TweenInfo.new(duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = base }
		)
		scaleTweens[scale] = tween
		tween:Play()
		tween.Completed:Once(function()
			if scaleTweens[scale] == tween then
				scaleTweens[scale] = nil
			end
			if scaleTokens[scale] ~= token then
				return
			end
			animatingScales[scale] = nil
			scale.Scale = responsiveScaleFactor
		end)
	end
end

local function animatePanelOut(panel: GuiObject, token: number)
	local scale = findUiScale(panel)
	if not scale then
		panel.Visible = false
		return
	end
	local base = responsiveScaleFactor
	local scaleToken = nextScaleToken(scale)
	animatingScales[scale] = true
	local previous = scaleTweens[scale]
	if previous then
		previous:Cancel()
	end
	local tween = TweenService:Create(
		scale,
		TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
		{ Scale = base * 0.92 }
	)
	scaleTweens[scale] = tween
	tween:Play()
	tweenPanelPosition(
		panel,
		UDim2.new(0.5, 0, 0.5, 12),
		0.18,
		Enum.EasingStyle.Quint,
		Enum.EasingDirection.In
	)
	tween.Completed:Once(function()
		if scaleTweens[scale] == tween then
			scaleTweens[scale] = nil
		end
		if scaleTokens[scale] ~= scaleToken then
			return
		end
		animatingScales[scale] = nil
		scale.Scale = responsiveScaleFactor
		panel.Position = UDim2.fromScale(0.5, 0.5)
		if modalToken == token then
			panel.Visible = false
		end
	end)
end

-- Phone transition FX ---------------------------------------------------------
-- MENU is more than another panel: opening briefly pops a centered hamburger
-- icon, then fades the icon out as the phone slides in from above. Closing does
-- the reverse: the phone collapses back into the icon, the screen turns black,
-- and that black cover slides off the bottom edge to reveal the HUD again.

function PhoneFx.build(parent: Frame): MenuFxRefs
	local root = Instance.new("Frame")
	root.Name = "PhoneTransitionLayer"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = false
	root.ZIndex = 90
	root.Parent = parent

	local curtain = Instance.new("Frame")
	curtain.Name = "CloseCurtain"
	curtain.AnchorPoint = Vector2.new(0.5, 0.5)
	curtain.Position = UDim2.fromScale(0.5, 0.5)
	curtain.Size = UDim2.fromScale(1, 1)
	curtain.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	curtain.BackgroundTransparency = 0
	curtain.BorderSizePixel = 0
	curtain.Visible = false
	-- Above the icon so the opaque black cover hides it completely; the old
	-- z-order left the icon's rounded stroke ghosting on top of the black frame.
	curtain.ZIndex = 3
	curtain.Parent = root

	-- CanvasGroup lets the whole icon (tile, stroke, bars) fade with one tween.
	local icon = Instance.new("CanvasGroup")
	icon.Name = "MenuIntroIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(108, 108)
	icon.BackgroundColor3 = Palette.SAGE
	icon.BackgroundTransparency = 0
	icon.BorderSizePixel = 0
	icon.GroupTransparency = 0
	icon.ZIndex = 2
	icon.Parent = root
	addCorner(icon, 30)
	addStroke(icon, Palette.SAGE_DARK, 2)

	local iconScale = Instance.new("UIScale")
	iconScale.Name = "IconScale"
	iconScale.Scale = 1
	iconScale.Parent = icon

	for index, barY in { 0.3, 0.5, 0.7 } do
		local bar = Instance.new("Frame")
		bar.Name = `MenuBar{index}`
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, barY)
		bar.Size = UDim2.fromScale(0.46, 0.075)
		bar.BackgroundColor3 = Palette.CREAM
		bar.BorderSizePixel = 0
		bar.ZIndex = 3
		bar.Parent = icon
		addCorner(bar, 0.5)
	end

	return {
		Root = root,
		Curtain = curtain,
		Icon = icon,
		IconScale = iconScale,
	}
end

function PhoneFx.cancelTweens()
	for _, key in { "Backdrop", "IconFade", "IconScale", "CurtainFade", "CurtainSlide" } do
		local tween = PhoneFx.Tweens[key]
		if tween then
			PhoneFx.Tweens[key] = nil
			tween:Cancel()
		end
	end
end

function PhoneFx.reset(ui: UiRefs)
	PhoneFx.cancelTweens()
	local fx = ui.menuFx
	fx.Root.Visible = false
	fx.Curtain.Visible = false
	fx.Curtain.Position = UDim2.fromScale(0.5, 0.5)
	fx.Curtain.BackgroundTransparency = 0
	fx.Icon.Visible = false
	fx.Icon.Position = UDim2.fromScale(0.5, 0.5)
	fx.Icon.GroupTransparency = 0
	fx.IconScale.Scale = 1
end

function PhoneFx.tween(key: string, instance: Instance, info: TweenInfo, properties: { [string]: any }): Tween
	local previous = PhoneFx.Tweens[key]
	if previous then
		previous:Cancel()
	end
	local tween = TweenService:Create(instance, info, properties)
	PhoneFx.Tweens[key] = tween
	tween.Completed:Once(function()
		if PhoneFx.Tweens[key] == tween then
			PhoneFx.Tweens[key] = nil
		end
	end)
	tween:Play()
	return tween
end

function PhoneFx.fadeBackdrop(ui: UiRefs, transparency: number, duration: number, direction: Enum.EasingDirection)
	PhoneFx.tween(
		"Backdrop",
		ui.backdrop,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, direction),
		{ BackgroundTransparency = transparency }
	)
end

function PhoneFx.tweenPanelScale(
	panel: GuiObject,
	targetRelative: number,
	duration: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
	restoreOnComplete: boolean
)
	local scale = findUiScale(panel)
	if not scale then
		return
	end
	local target = responsiveScaleFactor * targetRelative
	local scaleToken = nextScaleToken(scale)
	animatingScales[scale] = true
	local previous = scaleTweens[scale]
	if previous then
		previous:Cancel()
	end
	local tween = TweenService:Create(
		scale,
		TweenInfo.new(duration, easingStyle, easingDirection),
		{ Scale = target }
	)
	scaleTweens[scale] = tween
	tween:Play()
	tween.Completed:Once(function()
		if scaleTweens[scale] == tween then
			scaleTweens[scale] = nil
		end
		if scaleTokens[scale] ~= scaleToken then
			return
		end
		animatingScales[scale] = nil
		scale.Scale = if restoreOnComplete then responsiveScaleFactor else target
	end)
end

function PhoneFx.resetPanelPose(panel: GuiObject)
	local positionTween = panelPositionTweens[panel]
	if positionTween then
		panelPositionTweens[panel] = nil
		positionTween:Cancel()
	end
	local scale = findUiScale(panel)
	if scale then
		local scaleTween = scaleTweens[scale]
		scaleTweens[scale] = nil
		scaleTokens[scale] = nextScaleToken(scale)
		if scaleTween then
			scaleTween:Cancel()
		end
		animatingScales[scale] = nil
		scale.Scale = responsiveScaleFactor
	end
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Visible = false
end

function PhoneFx.open(ui: UiRefs, panel: Frame, token: number)
	local fx = ui.menuFx
	PhoneFx.resetPanelPose(panel)

	-- Beat 1: a brief centered MENU icon pops in while the backdrop dims.
	fx.Root.Visible = true
	fx.Curtain.Visible = false
	fx.Icon.Visible = true
	fx.Icon.Position = UDim2.fromScale(0.5, 0.5)
	fx.Icon.GroupTransparency = 0
	fx.IconScale.Scale = 0.55
	PhoneFx.tween(
		"IconScale",
		fx.IconScale,
		TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)

	-- Beat 2: the icon fades away completely first, then the Phone slides down
	-- from above the top edge. Keeping the two beats sequential stops the icon
	-- ghosting over the centered Phone.
	task.delay(0.32, function()
		if modalToken ~= token or not modalOpen or currentPanel ~= "Phone" then
			return
		end
		PhoneFx.tween(
			"IconFade",
			fx.Icon,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ GroupTransparency = 1 }
		)
		PhoneFx.tween(
			"IconScale",
			fx.IconScale,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 1.16 }
		)
		task.delay(0.18, function()
			if modalToken ~= token or not modalOpen or currentPanel ~= "Phone" then
				return
			end
			fx.Icon.Visible = false
			fx.Root.Visible = false

			-- Beat 3: the Phone enters from above the viewport and settles with a
			-- smooth decelerating slide plus a subtle scale-up.
			panel.Position = UDim2.fromScale(0.5, -0.72)
			panel.Visible = true
			panel.Active = true
			panel.Interactable = true
			local scale = findUiScale(panel)
			if scale then
				scale.Scale = responsiveScaleFactor * 0.92
			end
			PhoneFx.tweenPanelScale(
				panel,
				1,
				0.46,
				Enum.EasingStyle.Quint,
				Enum.EasingDirection.Out,
				true
			)
			tweenPanelPosition(
				panel,
				UDim2.fromScale(0.5, 0.5),
				0.48,
				Enum.EasingStyle.Quint,
				Enum.EasingDirection.Out
			)
		end)
	end)
end

function PhoneFx.close(ui: UiRefs, panel: Frame, token: number)
	local fx = ui.menuFx
	local panelWasVisible = panel.Visible
	local collapseSeconds = if panelWasVisible then 0.28 else 0.2

	-- Beat 1: the Phone collapses back into the centered icon. The icon grows
	-- out of the shrinking Phone rather than snapping on at full size.
	fx.Root.Visible = true
	fx.Curtain.Visible = false
	fx.Curtain.Position = UDim2.fromScale(0.5, 0.5)
	fx.Curtain.BackgroundTransparency = 0
	fx.Icon.Visible = true
	fx.Icon.Position = UDim2.fromScale(0.5, 0.5)
	fx.Icon.GroupTransparency = if panelWasVisible then 1 else 0
	fx.IconScale.Scale = if panelWasVisible then 0.28 else 0.86
	PhoneFx.fadeBackdrop(ui, 0.45, 0.24, Enum.EasingDirection.Out)
	PhoneFx.tween(
		"IconScale",
		fx.IconScale,
		TweenInfo.new(collapseSeconds + 0.04, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)
	if panelWasVisible then
		-- Grow the icon out over the shrinking Phone while staying centered.
		PhoneFx.tween(
			"IconFade",
			fx.Icon,
			TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ GroupTransparency = 0 }
		)
		PhoneFx.tweenPanelScale(
			panel,
			0.14,
			collapseSeconds,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.InOut,
			false
		)
	end

	task.delay(collapseSeconds + 0.02, function()
		if modalToken ~= token then
			return
		end
		PhoneFx.resetPanelPose(panel)
		fx.Icon.Visible = true
		fx.Icon.GroupTransparency = 0
		fx.IconScale.Scale = 1

		-- Beat 2: hold the settled icon for a beat, then flood the screen black
		-- above it (Curtain ZIndex > Icon ZIndex, so no outline can show through).
		task.delay(0.08, function()
			if modalToken ~= token then
				return
			end
			fx.Curtain.Visible = true
			fx.Curtain.Position = UDim2.fromScale(0.5, 0.5)
			fx.Curtain.BackgroundTransparency = 1
			local blackTween = PhoneFx.tween(
				"CurtainFade",
				fx.Curtain,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ BackgroundTransparency = 0 }
			)
			blackTween.Completed:Once(function()
				if modalToken ~= token then
					return
				end
				fx.Icon.Visible = false

				-- Beat 3: the black cover slides down off the bottom edge.
				local slide = PhoneFx.tween(
					"CurtainSlide",
					fx.Curtain,
					TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
					{ Position = UDim2.fromScale(0.5, 1.5) }
				)
				slide.Completed:Once(function()
					if modalToken ~= token then
						return
					end
					fx.Root.Visible = false
					fx.Curtain.Visible = false
					fx.Icon.Visible = false
					panel.Visible = false
					ui.modal.Visible = false
					ui.backdrop.Active = true
					ui.backdrop.Interactable = true
				end)
			end)
		end)
	end)
end

function UIController.openPanel(kind: PanelKind)
	local ui = getRefs()
	if hideHudMenu then
		hideHudMenu()
	end
	-- Switching between apps animates the old panel away under the new one
	-- instead of snapping it off. Reopening the same panel just re-settles it.
	local wasOpen = modalOpen
	local previousPanel: Frame? = nil
	if wasOpen and currentPanel then
		previousPanel = panelForKind(ui, currentPanel :: PanelKind)
	end
	modalToken += 1
	local token = modalToken
	modalOpen = true
	currentPanel = kind
	notifyModalChanged(true)
	ui.modal.Visible = true
	ui.backdrop.Active = true
	ui.backdrop.Interactable = true
	PhoneFx.reset(ui)

	for _, panel in allPanels(ui) do
		panel.Active = false
		panel.Interactable = false
		if panel ~= previousPanel then
			panel.Visible = false
		end
	end
	local target = panelForKind(ui, kind)
	if kind == "Phone" then
		if not wasOpen then
			ui.backdrop.BackgroundTransparency = 1
		end
		if target then
			target.Visible = false
			target.Active = false
			target.Interactable = false
			PhoneFx.open(ui, target, token)
		end
		if previousPanel and previousPanel ~= target and previousPanel.Visible then
			animatePanelOut(previousPanel, token)
		end
		PhoneFx.fadeBackdrop(ui, 0.45, 0.26, Enum.EasingDirection.Out)
	else
		if target then
			target.Visible = true
			target.Active = true
			target.Interactable = true
			animatePanelIn(target, false)
		end
		if previousPanel and previousPanel ~= target and previousPanel.Visible then
			animatePanelOut(previousPanel, token)
		end
		if not wasOpen then
			ui.backdrop.BackgroundTransparency = 1
		end
		PhoneFx.fadeBackdrop(ui, 0.45, if wasOpen then 0.12 else 0.22, Enum.EasingDirection.Out)
	end
	SoundController.play("UiOpen")

	if kind == "Shop" then
		refreshShop()
		ui.shopList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Sell" then
		refreshSell()
		ui.sellList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Journal" then
		journalUnread = false
		updateJournalHud()
		refreshJournal()
		ui.journalList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Travel" then
		refreshTravel()
		ui.travelList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Workshop" then
		refreshWorkshop()
		ui.workshopList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Land" then
		refreshLand()
		ui.landList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Merchant" then
		merchantTab = "Demand"
		refreshMerchant()
		ui.merchantList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Social" then
		socialTab = "Guestbook"
		Net.fireServer(Net.Events.SocialRequest)
		refreshSocial()
		ui.socialList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Settings" then
		syncAdminFromAttribute()
		refreshSettings()
		ui.settingsList.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Guide" then
		-- Static card; nothing to rebuild.
	elseif kind == "Phone" then
		refreshPhoneApps()
		ui.phoneScroll.CanvasPosition = Vector2.new(0, 0)
	elseif kind == "Achievements" then
		refreshOnboarding()
		ui.achievementsList.CanvasPosition = Vector2.new(0, 0)
	else
		shelterTab = "Furniture"
		refreshShelter()
		ui.shelterList.CanvasPosition = Vector2.new(0, 0)
	end

	updateMenuButton()

	-- Token guard: a rapid reopen must not be closed by this open's animation.
	if modalToken ~= token then
		return
	end
end

function UIController.closePanel()
	local ui = getRefs()
	if not modalOpen then
		return
	end
	modalOpen = false
	notifyModalChanged(false)
	modalToken += 1
	local token = modalToken
	local kind = currentPanel
	currentPanel = nil
	local target = if kind then panelForKind(ui, kind :: PanelKind) else nil
	ui.backdrop.Active = false
	ui.backdrop.Interactable = false
	PhoneFx.reset(ui)
	if target then
		target.Active = false
		target.Interactable = false
	end
	for _, panel in allPanels(ui) do
		if panel ~= target then
			panel.Visible = false
			panel.Active = false
			panel.Interactable = false
		end
	end
	SoundController.play("UiClose")
	if kind == "Phone" and target then
		-- Closing MENU uses the icon -> black curtain -> slide-down hand-off.
		-- Backdrop input stays off while it plays so HUD actions (Build/Camera)
		-- are usable immediately and a quick MENU tap can reopen cleanly.
		PhoneFx.close(ui, target, token)
	else
		PhoneFx.fadeBackdrop(ui, 1, 0.18, Enum.EasingDirection.In)
		if target and target.Visible then
			animatePanelOut(target, token)
			task.delay(0.2, function()
				if modalToken == token then
					ui.modal.Visible = false
					ui.backdrop.Active = true
					ui.backdrop.Interactable = true
				end
			end)
		else
			ui.modal.Visible = false
			ui.backdrop.Active = true
			ui.backdrop.Interactable = true
		end
	end
	updateMenuButton()
end

function UIController.isModalOpen(): boolean
	-- Include the modal layer's Visibility so prompts/inputs stay suppressed
	-- through the whole open and close animation, not only while modalOpen.
	return modalOpen
		or (refs ~= nil and refs.modal.Visible)
		or os.clock() < instantActionGuardUntil
end

function UIController.onModalChanged(listener: (boolean) -> ())
	table.insert(modalChangeListeners, listener)
end

function UIController.setBoatPanelHandler(handler: () -> ())
	boatPanelHandler = handler
end

function UIController.setBuildToggleHandler(handler: () -> ())
	buildToggleHandler = handler
end

function UIController.setBuildRotateHandler(handler: () -> ())
	buildRotateHandler = handler
end

function UIController.setBuildPickupHandler(handler: () -> ())
	buildPickupHandler = handler
end

function UIController.setBuildMoveHandler(handler: () -> ())
	buildMoveHandler = handler
end

function UIController.setBuildRotation(rotationSteps: number)
	buildActionRotation = ((math.floor(rotationSteps) % 4) + 4) % 4
	refreshBuildActionButtons()
end

function UIController.setBuildPickupActive(isPickup: boolean)
	buildPickupActiveUi = isPickup
	refreshBuildActionButtons()
end

function UIController.setBuildMoveActive(isMove: boolean)
	buildMoveActiveUi = isMove
	refreshBuildActionButtons()
end

function UIController.setBuildComfortPreview(text: string?)
	local ui = refs
	if not ui then
		return
	end
	local show = text ~= nil and text ~= "" and buildMode
	ui.comfortPreview.Visible = show
	if show then
		ui.comfortPreviewLabel.Text = text :: string
	end
	if buildMode then
		-- The pill sits just above the Build bar, so lift toasts above it.
		ui.toasts.Position = if show then UDim2.new(0.5, 0, 1, -240) else UDim2.new(0.5, 0, 1, -202)
	end
end

function UIController.setBuildMode(active: boolean)
	local ui = getRefs()
	buildMode = active
	ui.satchelPanel.Visible = not active
	ui.buildBar.Visible = active
	-- Build bar top edge is 190 from the bottom; toasts sit just above it.
	-- Outside build mode they sit above the fishing cast prompt (top 218).
	syncToastPosition()
	local resizeNow = resizeNowPlayingHook
	if resizeNow then
		task.defer(resizeNow)
	end
	refreshBuildActionButtons()

	if active then
		refreshBuildBar()
	else
		ui.comfortPreview.Visible = false
	end
	local refresh = refreshPhoneAppsHook
	if refresh then
		refresh()
	end
end

function UIController.isBuildMode(): boolean
	return buildMode
end

function UIController.getBuildSelectedItemId(): string?
	return selectedBuildItemId
end

function UIController.getShelterState(): Types.ShelterState
	return snapshot.Shelter
end

function UIController.getSelectedItemId(): string?
	return selectedItemId
end

function UIController.getToolsTiers(): { [string]: number }
	local state = toolsState
	if typeof(state) == "table" and typeof(state.Tiers) == "table" then
		return state.Tiers :: { [string]: number }
	end
	return snapshot.Tools
end

function UIController.getToolTier(line: string): number
	return UIController.getToolsTiers()[line] or 0
end

function UIController.getPlot(plotId: string): Types.PlotState?
	return snapshot.Plots[plotId]
end

function UIController.toast(message: string, tone: Types.ToastTone?)
	showToast(message, tone)
end

function UIController.setNowPlaying(title: string?, artist: string?)
	local ui = refs
	if not ui then
		return
	end
	if not title or title == "" then
		ui.nowPlaying.Visible = false
		return
	end
	ui.nowPlaying.Visible = true
	setMarquee(ui.musicTitle, title)
	if artist and artist ~= "" then
		ui.musicArtist.Clip.Visible = true
		setMarquee(ui.musicArtist, artist)
	else
		ui.musicArtist.Clip.Visible = false
	end
end

return UIController
