--!strict
-- Shared types. Keep this module data-only so both the server and the client
-- can require it.

export type FlightState = {
	Flying: boolean,
	Speed: number,
	Altitude: number,
	Boost: boolean,
}

export type FlightMode = "Grounded" | "Hover" | "Cruise" | "Boost"

-- Lua modules must return exactly one value. This module exists for its types.
return {}
