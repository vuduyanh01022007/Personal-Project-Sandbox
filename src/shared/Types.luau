--!strict
-- Shared type definitions for Saltpine Cove.
-- Keep this module data-only so it can be required from both the server and client.

export type ItemCategory = "Seed" | "Crop" | "Tool" | "Furniture" | "Forage" | "Fish" | "RareFind" | "Material"

export type ToolKind = "WateringCan" | "FishingRod" | "ForageBasket" | "Axe" | "Lantern"

export type RarityTier = "Common" | "Uncommon" | "Rare" | "Mythic"

export type Biome = "Mountain" | "Coast" | "Sea"

export type OceanRegion = "Shallows" | "Reef" | "OpenSea" | "DeepTrench"

export type BoatTier = number

export type BoatData = {
	Tier: number,
}

export type BoatState = {
	HasBoat: boolean,
	Seated: boolean,
	Tier: number,
	TierName: string,
	MaxSpeed: number,
	BoatPosition: Vector3?,
	BoatYaw: number,
	NearLimit: boolean,
	PushSerial: number,
	IdeaSeen: boolean,
	IdeaSerial: number,
}

export type JournalTab = "Mountain" | "Coast" | "Fish"

export type FurnitureInteraction = "ToggleLight" | "Sit" | "None"

export type ItemDef = {
	Id: string,
	DisplayName: string,
	Category: ItemCategory,
	Description: string,
	Icon: string,
	AccentColor: Color3,
	Order: number,
	BuyPrice: number?,
	SellPrice: number?,
	CropId: string?,
	SeedId: string?,
	ToolKind: ToolKind?,
	IsMutated: boolean?,
	Rarity: RarityTier?,
	Biome: Biome?,
	JournalTab: JournalTab?,
	Forageable: boolean?,
	MerchantOnly: boolean?,
}

export type CropStageName = "Sprout" | "Growing" | "Mature"

export type CropStageDef = {
	Name: CropStageName,
	Threshold: number,
}

export type CropDef = {
	SeedId: string,
	CropId: string,
	DisplayName: string,
	SeedDisplayName: string,
	CropDisplayName: string,
	Description: string,
	SeedPrice: number,
	SellPrice: number,
	GrowthTimeSeconds: number,
	WaterSpeedMultiplier: number,
	Yield: number,
	Stages: { CropStageDef },
	AccentColor: Color3,
	Icon: string,
	Order: number,
	MutationChance: number?,
	MutationMultiplier: number?,
	MutatedCropId: string?,
	MerchantOnly: boolean?,
}

export type Inventory = { [string]: number }

-- Persisted plot data. Growth is derived from timestamps so offline growth
-- works without ticking or saving every second.
export type PlotSave = {
	SeedId: string,
	PlantedAt: number,
	WateredAt: number?,
	IsMutated: boolean?,
	-- Effective watering speed captured when the crop was watered, so tool
	-- upgrades cannot retroactively change (or roll back) growth.
	WaterMultiplier: number?,
}

export type PlotStage = "Empty" | "Sprout" | "Growing" | "Mature"

-- Replicated view of a plot. Stage is derived on the server.
export type PlotState = {
	Id: string,
	OwnerUserId: number,
	SeedId: string?,
	CropId: string?,
	Stage: PlotStage,
	Progress: number,
	IsWatered: boolean,
	PlantedAt: number?,
	WateredAt: number?,
	MatureAt: number?,
	RemainingSeconds: number,
	IsMutated: boolean?,
}

export type FurnitureDef = {
	ItemId: string,
	DisplayName: string,
	Description: string,
	Price: number,
	Footprint: Vector2,
	ComfortScore: number,
	Interaction: FurnitureInteraction,
	DefaultIsLit: boolean?,
	Icon: string,
	AccentColor: Color3,
	Order: number,
	MerchantOnly: boolean?,
	CraftCost: { [string]: number }?,
}

export type ShelterRecipe = {
	Coins: number,
	Items: { [string]: number },
}

export type ShelterTierDef = {
	Tier: number,
	Name: string,
	Description: string,
	GridCellsX: number,
	GridCellsZ: number,
	MaxFurniture: number,
	UpgradeCost: ShelterRecipe?,
}

export type PlacedItemState = {
	IsLit: boolean?,
}

export type PlacedItemData = {
	Uid: string,
	ItemId: string,
	GridX: number,
	GridZ: number,
	Rotation: number,
	State: PlacedItemState,
}

export type ShelterData = {
	Tier: number,
	PlacedItems: { [string]: PlacedItemData },
}

-- Replicated view of a player's shelter progress and furniture.
export type ShelterState = {
	Tier: number,
	TierName: string,
	MaxTier: number,
	GridCellsX: number,
	GridCellsZ: number,
	MaxFurniture: number,
	PlacedCount: number,
	ComfortScore: number,
	PlacedItems: { [string]: PlacedItemData },
	InteriorMinX: number,
	InteriorMaxX: number,
	InteriorMinZ: number,
	InteriorMaxZ: number,
	InteriorFloorY: number,
	HasInterior: boolean,
}

-- Discovery journal entry. Phase 3 persists one record per discovered item.
export type JournalEntry = {
	DiscoveredAt: number,
	Count: number,
}

export type JournalData = { [string]: JournalEntry }

export type ToolTierDef = {
	Tier: number,
	Name: string,
	ItemId: string,
	Cost: number,
	Materials: { [string]: number },
	WaterSpeedMultiplier: number?,
	WaterRadius: number?,
	LuckMultiplier: number?,
	SweetSpotBonus: number?,
	DoubleDropChance: number?,
	ChopPower: number?,
	MaxTreeScale: number?,
	ChopBonus: number?,
	Blurb: string?,
}

export type LandZoneDef = {
	Id: string,
	DisplayName: string,
	Description: string,
	Subtitle: string,
	PlotCount: number,
	Cost: number,
	Materials: { [string]: number },
	GrowthMultiplier: number,
	Center: Vector3,
	PlotSpacing: Vector2,
	Columns: number,
	SignPosition: Vector3,
	SignYaw: number,
}

export type MerchantOffer = {
	ItemId: string,
	Kind: "Featured" | "Rare",
	Multiplier: number?,
	Price: number?,
	StockLimit: number?,
	Rarity: RarityTier?,
}

export type MerchantState = {
	Docked: boolean,
	DepartAt: number?,
	DurationSeconds: number?,
	VisitLabel: string?,
	VisitRarity: RarityTier?,
	Visit: number?,
	SecondsRemaining: number?,
	VisitNumber: number,
	Featured: { MerchantOffer },
	Rare: { MerchantOffer },
	Stock: { [string]: number },
}

-- Phase 5 -----------------------------------------------------------------

export type WeatherKind = "Clear" | "Cloudy" | "Windy" | "Mist" | "Rain" | "Storm"

export type DayPhase = "Dawn" | "Morning" | "Noon" | "GoldenHour" | "Night"

export type PrivacySetting = "Everyone" | "Friends" | "Nobody"

export type AtmosphereState = {
	Clock: number,
	Phase: DayPhase,
	PresetName: string,
	Weather: WeatherKind,
	WeatherName: string,
	Intensity: number,
	WeatherStartedAt: number,
	WeatherEndsAt: number,
	NextWeatherAt: number,
	ServerTime: number,
	DayLengthSeconds: number,
	IsNight: boolean,
	IsRaining: boolean,
}

export type SerenityTierDef = {
	Tier: number,
	Name: string,
	MinCharge: number,
	MinComfort: number,
	GrowthMultiplier: number,
	LuckMultiplier: number,
	ForageMultiplier: number,
	DoubleDropBonus: number,
	Blurb: string,
}

export type SerenityState = {
	Charge: number,
	MaxCharge: number,
	Tier: number,
	TierName: string,
	Comfort: number,
	Resting: boolean,
	RestProgress: number,
	GrowthMultiplier: number,
	LuckMultiplier: number,
	ForageMultiplier: number,
	DoubleDropBonus: number,
	Hint: string,
	ChangedAt: number,
}

export type GuestbookEntry = {
	Id: string,
	AuthorUserId: number,
	AuthorName: string,
	Message: string,
	CreatedAt: number,
}

export type GraphicsQuality = "High" | "Lite"

export type AudioSettings = {
	MusicVolume: number,
	AmbienceVolume: number,
	SfxVolume: number,
}

-- Items the owner has locked against accidental selling (per-item opt-out).
export type LockedItems = { [string]: boolean }

export type OnboardingState = {
	Steps: { [string]: boolean },
	Claimed: { [string]: boolean },
	Dismissed: boolean,
}

-- Floating world-space feedback label, fired by the server after a valued
-- action (sale, harvest, placement, ...) and rendered by the client.
export type FeedbackEvent = {
	Position: Vector3,
	Kind: string,
	Label: string,
	ColorHex: string?,
}

export type SettingsData = {
	Privacy: PrivacySetting,
	-- Authors the owner has blocked from visiting or signing the guestbook.
	BlockedVisitors: { [number]: boolean }?,
	MusicEnabled: boolean?,
	SoundEnabled: boolean?,
	WeatherEffectsEnabled: boolean?,
	OceanWavesEnabled: boolean?,
	FirstPerson: boolean?,
	-- Alias of Privacy kept in sync by DataService/SocialService; Privacy
	-- remains the canonical field for saved profiles.
	PlotPrivacy: PrivacySetting?,
	AudioMuted: boolean?,
	MusicVolume: number?,
	AmbienceVolume: number?,
	SfxVolume: number?,
	GraphicsQuality: GraphicsQuality?,
	-- When true, Sell All keeps upgrade materials in the satchel.
	ProtectUpgradeMaterials: boolean?,
	-- Wayfinding: the once-per-profile "Sail the Cove" idea banner.
	SailCoveIdeaSeen: boolean?,
}

export type NeighborInfo = {
	UserId: number,
	Name: string,
	DisplayName: string,
	Comfort: number,
	SerenityTier: number,
	SerenityTierName: string,
	Privacy: PrivacySetting,
	CanVisit: boolean,
	IsFriend: boolean,
	Blocked: boolean?,
	BlockedByMe: boolean?,
	VisitingUserId: number?,
	VisitingName: string?,
}

export type BlockedPlayerInfo = {
	UserId: number,
	DisplayName: string,
}

export type SocialState = {
	Neighbors: { NeighborInfo },
	Privacy: PrivacySetting,
	VisitingUserId: number?,
	VisitingName: string?,
	GuestbookOwnerUserId: number?,
	GuestbookOwnerName: string?,
	Guestbook: { GuestbookEntry },
	BlockedPlayers: { BlockedPlayerInfo },
	CanSign: boolean,
	IsOwnGuestbook: boolean,
}

export type PlayerData = {
	SchemaVersion: number,
	Coins: number,
	Inventory: Inventory,
	Plots: { [string]: PlotSave },
	Shelter: ShelterData,
	Journal: JournalData,
	Tools: { [string]: number },
	UnlockedZones: { [string]: boolean },
	Settings: SettingsData,
	Guestbook: { [string]: GuestbookEntry },
	LockedItems: LockedItems,
	Onboarding: OnboardingState,
	Boat: BoatData,
}

export type ClientSnapshot = {
	Coins: number,
	Inventory: Inventory,
	Plots: { [string]: PlotState },
	Shelter: ShelterState,
	Journal: JournalData,
	Tools: { [string]: number },
	UnlockedZones: { [string]: boolean },
	Settings: SettingsData,
	Guestbook: { [string]: GuestbookEntry },
	LockedItems: LockedItems,
	Onboarding: OnboardingState,
}

export type PanelKind =
	"Shop"
	| "Sell"
	| "Shelter"
	| "Journal"
	| "Travel"
	| "Workshop"
	| "Land"
	| "Merchant"
	| "Social"
	| "Settings"
	| "Boat"
	| "Chart"

export type ToastTone = "info" | "success" | "error"

-- Lua modules must return exactly one value. This module exists for its types,
-- so the runtime value is intentionally empty.
return {}
