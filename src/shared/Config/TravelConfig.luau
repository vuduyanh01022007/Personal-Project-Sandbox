--!strict
-- Fast-travel destinations. The client uses the display fields; the server uses
-- Position/Yaw to place the character and never accepts client coordinates.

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
		Id = "homestead",
		DisplayName = "Homestead",
		Subtitle = "Farm plots, spawn, and the west trail",
		Icon = "H",
		AccentColor = Color3.fromRGB(121, 150, 112),
		Position = Vector3.new(0, 0, 20),
		Yaw = 0,
		Order = 1,
	},
	{
		Id = "shelter",
		DisplayName = "Shelter & Guestbook",
		Subtitle = "Your yard, comfort furniture, and serenity rest",
		Icon = "S",
		AccentColor = Color3.fromRGB(121, 150, 112),
		Position = Vector3.new(116, 0, 12),
		Yaw = 180,
		Order = 2,
	},
	{
		Id = "market",
		DisplayName = "Market Plaza",
		Subtitle = "Seed Shop, Selling Stand, and carpentry",
		Icon = "M",
		AccentColor = Color3.fromRGB(195, 158, 72),
		Position = Vector3.new(36, 0, 84),
		Yaw = 180,
		Order = 3,
	},
	{
		Id = "mountain",
		DisplayName = "Mountain Cliff",
		Subtitle = "Terraced peaks, gravel trails, and mountain forage",
		Icon = "T",
		AccentColor = Color3.fromRGB(104, 128, 88),
		Position = Vector3.new(-70, 0, 20),
		Yaw = 90,
		Order = 4,
	},
	{
		Id = "coast",
		DisplayName = "Coast & Pier",
		Subtitle = "Beach, lanterns, and the fishing pier",
		Icon = "C",
		AccentColor = Color3.fromRGB(64, 140, 160),
		Position = Vector3.new(0, 0, -160),
		Yaw = 0,
		Order = 5,
	},
}

local TravelConfig = {
	CooldownSeconds = 3,
	ArrivalHeight = 3.2,
	Destinations = Destinations,

	get = function(id: string): Destination?
		for _, destination in Destinations do
			if destination.Id == id then
				return destination
			end
		end
		return nil
	end,
}

return TravelConfig
