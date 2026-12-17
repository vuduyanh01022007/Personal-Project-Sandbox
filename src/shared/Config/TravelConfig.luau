--!strict
-- Fast-travel destinations. The client uses the display fields; the server uses
-- Position/Yaw to place the character and never accepts client coordinates.
--
-- "farm" is the shared farm/spawn in the settlement centre. "homestead" is the
-- traveller's OWN shelter lot: its Position here is only a fallback in the
-- shelter district for when the player's own zone is not ready, and the
-- server resolves the real arrival per player (see TravelService). Old
-- clients that still send "shelter" keep working through Aliases below.
--
-- Icon is a semantic UI icon key ("sprout", "cottage", "market", "mountain",
-- "wave", "ferry"), not a literal glyph. The client renderer dispatches on
-- this key to draw a procedural vector-style icon; it never renders Icon text.

export type Destination = {
	Id: string,
	DisplayName: string,
	Subtitle: string,
	Icon: string,
	AccentColor: Color3,
	Position: Vector3,
	Yaw: number,
	Order: number,
}

local Destinations: { Destination } = {
	{
		Id = "farm",
		DisplayName = "Farm",
		Subtitle = "Crop plots, spawn, and the farmyard",
		Icon = "sprout",
		AccentColor = Color3.fromRGB(99, 132, 79),
		Position = Vector3.new(0, 0, 20),
		Yaw = 0,
		Order = 1,
	},
	{
		Id = "homestead",
		DisplayName = "Homestead",
		Subtitle = "Your shelter, yard, and guestbook",
		Icon = "cottage",
		AccentColor = Color3.fromRGB(121, 150, 112),
		Position = Vector3.new(222, 0, 0),
		Yaw = 180,
		Order = 2,
	},
	{
		Id = "market",
		DisplayName = "Market Plaza",
		Subtitle = "Seed Shop, Selling Stand, and carpentry",
		Icon = "market",
		AccentColor = Color3.fromRGB(195, 158, 72),
		Position = Vector3.new(0, 0, 150),
		Yaw = 180,
		Order = 3,
	},
	{
		Id = "mountain",
		DisplayName = "Mountain Cliff",
		Subtitle = "Blocky peaks, ridge trails, and mountain forage",
		Icon = "mountain",
		AccentColor = Color3.fromRGB(104, 128, 88),
		Position = Vector3.new(-70, 0, 20),
		Yaw = 90,
		Order = 4,
	},
	{
		Id = "coast",
		DisplayName = "Coast & Pier",
		Subtitle = "Beach, pier, lanterns, and the Boat Dock",
		Icon = "wave",
		AccentColor = Color3.fromRGB(64, 140, 160),
		Position = Vector3.new(0, 0, -160),
		Yaw = 0,
		Order = 5,
	},
	{
		Id = "ferry",
		DisplayName = "Ferry Landing",
		Subtitle = "The Ferryman berths at the pier end when docked",
		Icon = "ferry",
		AccentColor = Color3.fromRGB(195, 158, 72),
		Position = Vector3.new(0, 0, -188),
		Yaw = 0,
		Order = 6,
	},
	{
		Id = "forest",
		DisplayName = "Heartwood Forest",
		Subtitle = "Heartwood Grove at the heart of the forest",
		Icon = "pine",
		AccentColor = Color3.fromRGB(84, 116, 86),
		-- Deep-forest arrival: the Heartwood Grove clearing, not the forest
		-- trailhead at (0, 500). Sits 15 studs out from the shrine toward the
		-- old arrival path, clear of the standing stones, facing the Heartwood.
		Position = Vector3.new(57, 0, 537),
		Yaw = 238,
		Order = 7,
	},
}

local Aliases: { [string]: string } = {
	shelter = "homestead",
}

local TravelConfig = {
	CooldownSeconds = 3,
	ArrivalHeight = 3.2,
	Destinations = Destinations,
	Aliases = Aliases,

	get = function(id: string): Destination?
		local resolvedId = Aliases[id] or id
		for _, destination in Destinations do
			if destination.Id == resolvedId then
				return destination
			end
		end
		return nil
	end,
}

return TravelConfig
