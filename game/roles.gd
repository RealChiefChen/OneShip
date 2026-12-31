class_name Roles
## The five stations.
##
## The order matters: it is also the order of the power channels, the station
## buttons along the top of every station and the F1–F5 keys.

enum { PILOT, GUNNER, ENGINEER, COMMS, POWER }

const NONE := -1
const COUNT := 5

const NAMES: Array[String] = ["Pilot", "Gunner", "Engineer", "Comms", "Power"]

## Shown on the role cards in the lobby.
const DUTIES: Array[String] = [
	"Fly the ship through asteroids and enemy fire, dock at space stations, and fire the mini gun.",
	"Aim the turrets, launch torpedoes and choose which side the shields protect.",
	"Weld the hull before a section fails, keep both engines running, and jump once the hyperdrive is ready.",
	"Find space stations and jump gates, scan ships for the Gunner, ping places for the Pilot, and watch out for ion storms.",
	"Run the reactor and decide how much power every role gets, down to none at all.",
]

## What each role's share of the power feeds.
const POWER_FEEDS: Array[String] = ["Helm", "Weapons", "Repairs", "Sensors", "Cooling"]

const COLORS: Array[Color] = [
	Color(0.36, 0.78, 0.98),
	Color(1.00, 0.47, 0.40),
	Color(1.00, 0.74, 0.32),
	Color(0.45, 0.89, 0.62),
	Color(0.74, 0.62, 1.00),
]

const STATION_SCENES: Array[String] = [
	"res://stations/pilot/pilot_station.tscn",
	"res://stations/gunner/gunner_station.tscn",
	"res://stations/engineer/engineer_station.tscn",
	"res://stations/comms/comms_station.tscn",
	"res://stations/power/power_station.tscn",
]


## The color for a role, or a neutral gray for "nobody" and the ship's computer.
static func color_of(role: int) -> Color:
	return COLORS[role] if role >= 0 and role < COUNT else Color(0.72, 0.79, 0.86)


static func name_of(role: int) -> String:
	return NAMES[role] if role >= 0 and role < COUNT else "Crew"
