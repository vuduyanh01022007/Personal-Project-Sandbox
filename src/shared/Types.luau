--!strict
-- Shared type definitions for Saltpine Cove.
-- Keep this module data-only so it can be required from both the server and client.

export type ItemCategory = "Seed" | "Crop" | "Tool" | "Furniture"

export type ToolKind = "WateringCan"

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
}

export type Inventory = { [string]: number }

-- Persisted plot data. Growth is derived from timestamps so offline growth
-- works without ticking or saving every second.
export type PlotSave = {
	SeedId: string,
	PlantedAt: number,
	WateredAt: number?,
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
}

-- Reserved for Phase 3 (discovery journal).
export type JournalData = { [string]: boolean }

export type PlayerData = {
	SchemaVersion: number,
	Coins: number,
	Inventory: Inventory,
	Plots: { [string]: PlotSave },
	Shelter: ShelterData,
	Journal: JournalData,
}

export type ClientSnapshot = {
	Coins: number,
	Inventory: Inventory,
	Plots: { [string]: PlotState },
	Shelter: ShelterState,
}

export type PanelKind = "Shop" | "Sell" | "Shelter"

export type ToastTone = "info" | "success" | "error"

-- Lua modules must return exactly one value. This module exists for its types,
-- so the runtime value is intentionally empty.
return {}
