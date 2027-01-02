class_name Config
## Every number that decides how the game plays, in one file. Change one, save it, and start the game again.
##
## - Distances are in meters, times in seconds and speeds in meters per second, unless it says something else.
## - A Vector2 or Vector2i is the smallest and the largest. The game picks something in between.
## - Chances and shares go from 0 to 1.
##
## What depends on a value follows by itself. If the fog ends farther away, for example, asteroids are built farther away
## as well. If there is a limit, it says so.
##
## Everybody in a crew needs the same values, because every copy of the game works out most of the world by itself.
## Whoever has others cannot join, and is told why.
##
## How things look, and numbers that have to fit a model, a shader or a panel, are at the top of their own scripts. See
## "Change things" in the README.


#region Testing

## What is there soon after a mission begins, so that nobody has to wait for it: "patrol", "titan", "kraken", "storm" and
## "cluster". For example ["titan", "storm"]. The option --meet does the same, and counts for more.
const MEET: Array[String] = []
## What is chosen in the lobby at first: 0 is Peaceful, 1 Relaxed, 2 Standard and 3 Hard.
const DIFFICULTY: int = 2

#endregion
#region Fog

## Everything is clear up to here. Then it gets more and more blurry.
const FOG_BEGINS: float = 800.0
## From here on, nobody can see anything. The farther that is, the more there is to draw, above all in a cluster.
const FOG_ENDS: float = 2000.0
## How far the Gunner can see, as a share of that. Not more than 1.
const GUNNER_SIGHT: float = 0.7

#endregion
#region World

## The ship starts this far in front of a space station.
const START_DISTANCE: float = 650.0
## Space is divided into cubes of so many kilometers. Each of them has a jump gate, and by chance one of each of the
## others below. With less than 5 there is not enough room for drone nests.
const REGION_SIZE: int = 10
## How likely a cube has one of these. The one where the crew starts has all of them.
const STATION_CHANCE: float = 0.7
const NEST_CHANCE: float = 0.4
const TITAN_CHANCE: float = 0.25
const KRAKEN_CHANCE: float = 0.2
## Gates, stations and nests can be heard from this far away. The closest gate and the closest station always can.
const BEACON_RANGE: float = 8000.0

#endregion
#region Asteroids

## The most loose ones in a cubic kilometer: where space is the emptiest, and where it is the busiest.
const ASTEROIDS_LOOSE: Vector2i = Vector2i(1, 2)
## Their radius. Most of them are small.
const ASTEROID_RADIUS: Vector2 = Vector2(8.0, 68.0)
## How much damage an asteroid takes for every meter of its radius. A shot of the Gunner does 9, see GUN_DAMAGE.
const ASTEROID_TOUGHNESS: float = 6.0
## Those with a larger radius than this take even more for every meter: at 0 they do not, and at 1 it is twice as much for
## one that is twice as large.
const ASTEROID_TOUGHER_FROM: float = 22.0
const ASTEROID_TOUGHER: float = 0.45
## Torpedoes do this many times as much damage to asteroids as to ships.
const ASTEROID_TORPEDO_DAMAGE: float = 3.0

## Every cube of so many kilometers can have a cluster. It has to be at least 200 m larger than the largest cluster is wide.
const CLUSTER_FIELD: int = 7
## How likely it has one: where space is the emptiest, and where it is the busiest.
const CLUSTER_CHANCE: Vector2 = Vector2(0.3, 0.85)
## How far it is from the middle of a cluster to its edge.
const CLUSTER_RADIUS: Vector2 = Vector2(2050.0, 2500.0)
## What is in there, from giants to small rocks: how far they are apart, how likely there is one in every free spot, and
## the smallest and the largest radius. That has to be less than 0.28 times the distance. Keep all four lines: if it is not
## likely at all, which is 0, there are none of that size. The last ones cannot be seen from farther away than 1300 m.
const CLUSTER_ASTEROIDS: Array[Array] = [
	[1130.0, 0.45, 95.0, 150.0],
	[378.0, 0.88, 30.0, 86.0],
	[151.0, 0.92, 14.0, 25.0],
	[95.0, 0.95, 7.0, 14.0],
]
## The room that there is at least between two of them.
const CLUSTER_GAP: float = 4.0
## The smaller ones come in clouds, so many meters from one to the next. In between, this share of them is left.
const CLUSTER_CLOUDS: float = 850.0
const CLUSTER_LOOSE: float = 0.5
## So many meters before the edge there begin to be fewer of all of them, until this share is left.
const CLUSTER_THINS_OUT: float = 350.0
const CLUSTER_AT_THE_EDGE: float = 0.35

#endregion
#region Ion storms

## How far it is from the middle of a storm to its edge, in kilometers. Its bumps and waves reach up to 31% farther.
const STORM_RADIUS: float = 100.0
## How fast storms drift, in kilometers per second.
const STORM_SPEED: Vector2 = Vector2(0.3, 0.6)
## Seconds until the first one comes up, and from one to the next.
const STORM_FIRST: Vector2 = Vector2(300.0, 900.0)
const STORM_PAUSE: Vector2 = Vector2(900.0, 1800.0)
## The most at a time: 0, 1 or 2. The maps have no room for more.
const STORMS_AT_ONCE: int = 2
## When one comes up, its edge is this many kilometers away from the ship.
const STORM_COMES_UP_AT: Vector2 = Vector2(30.0, 60.0)
## Its middle passes the ship at up to this many kilometers. If that is less than STORM_RADIUS, every storm gets the ship.
const STORM_PASSES_AT: float = 70.0
## How far one can see in there, as a share of what is normal.
const STORM_VISIBILITY: float = 0.15
## The fog gets thicker up to this many kilometers behind the edge, and that takes at least so many seconds.
const STORM_WALL: float = 1.2
const STORM_CLOSES_IN: float = 6.0
## Every scan takes this many times as long in there.
const STORM_SCAN_SLOWDOWN: float = 2.0
## Space is ionized twice as much for every so many kilometers that a storm is closer. With more, Comms sees it earlier.
const STORM_DOUBLES_EVERY: float = 5.0
## How far the ion map of Comms reaches, in kilometers.
const ION_MAP_REACH: float = 150.0

#endregion
#region Titans

## How fast they fly.
const TITAN_SPEED: Vector2 = Vector2(9.0, 15.0)
## They take along whatever is this close to their hull. The ship gets as fast as they are by so many meters per second
## in every second.
const TITAN_CARRIES_WITHIN: float = 1400.0
const TITAN_CARRIES_UP: float = 5.0
## How much damage one puts up with before its guns shoot back, and how many seconds after the last hit it forgets that.
const TITAN_PATIENCE: float = 40.0
const TITAN_FORGETS_AFTER: float = 40.0
## Its guns: how far they shoot, how fast their shots fly, and how much damage those do to other ships and to ours.
const TITAN_GUN_RANGE: float = 1250.0
const TITAN_GUN_SHOT_SPEED: float = 600.0
const TITAN_GUN_DAMAGE: float = 34.0
const TITAN_GUN_DAMAGE_TO_SHIP: float = 14.0
## Seconds between two shots of a gun, how fast it turns, in radians per second, and how far off it aims, in degrees.
const TITAN_GUN_RELOAD: Vector2 = Vector2(2.4, 3.8)
const TITAN_GUN_TURN_SPEED: float = 0.9
const TITAN_GUN_SPREAD: float = 0.35
## At the start, one is going to pass a gate or a station at this distance, and this far before it. Below zero it already
## has.
const TITAN_PASSES_AT: Vector2 = Vector2(1000.0, 2500.0)
const TITAN_STILL_HAS: Vector2 = Vector2(-1000.0, 3000.0)
## The same for the one that comes because of MEET, and the ship.
const TITAN_MEETS_AT: Vector2 = Vector2(620.0, 1050.0)
const TITAN_MEETS_FROM: Vector2 = Vector2(2700.0, 3600.0)

#endregion
#region Krakens

## How much damage one takes, and how much of that heals in a second while the ship is far away.
const KRAKEN_HEALTH: float = 3600.0
const KRAKEN_HEALS: float = 8.0
## Its health, and how much makes it let go, are multiplied by something between these two: the tougher the others are, the
## closer it is to the second one. See THREAT_OF_CREW.
const KRAKEN_STRENGTH_LEAST: float = 0.6
const KRAKEN_STRENGTH_MOST: float = 1.1
## How fast one swims while it is calm, how many times as fast when it wants to get away, and how fast it turns while it is
## calm and while it hunts, in radians per second.
const KRAKEN_SPEED: float = 40.0
const KRAKEN_HURRY: float = 2.2
const KRAKEN_TURN: float = 0.10
const KRAKEN_TURN_HUNTING: float = 0.62
## When it hunts, it wants to be this much faster than the ship, but it is never faster than the second number. The last one
## is how much faster it gets in a second.
const KRAKEN_CLOSES_IN: float = 95.0
const KRAKEN_TOP_SPEED: float = 230.0
const KRAKEN_ACCELERATION: float = 44.0
## It gets hold of the ship when that is this close to its mouth.
const KRAKEN_REACH: float = 330.0
## How fast it pulls the ship in, and how hard. The engines can do 26, see SHIP_ACCELERATION, and almost 50 with a boost.
const KRAKEN_PULL_SPEED: float = 46.0
const KRAKEN_PULL: float = 34.0
## How much slower both of them get in every second while it has got the ship.
const KRAKEN_HOLD_BRAKE: float = 12.0
## How much damage a bite does, and seconds from one to the next.
const KRAKEN_BITE_DAMAGE: float = 42.0
const KRAKEN_BITE_EVERY: float = 1.15
## How much damage makes it let go of the ship, and for how many seconds it backs away then.
const KRAKEN_LETS_GO_AFTER: float = 330.0
const KRAKEN_RECOVERS_IN: float = 6.5
## It gives up when the ship is this far away, or this close to a station, a titan or a gate.
const KRAKEN_GIVES_UP_BEYOND: float = 3300.0
const KRAKEN_SAFE_NEAR: float = 350.0
## Then it is calm again after so many seconds if the ship is farther away than this, or after the second number if it is not.
const KRAKEN_CALMS_DOWN_BEYOND: float = 1500.0
const KRAKEN_CALMS_DOWN_AFTER: Vector2 = Vector2(15.0, 60.0)
## Its home is this far away from a gate or a station, and it swims around that in a circle with this radius.
const KRAKEN_LIVES_AT: Vector2 = Vector2(2800.0, 5200.0)
const KRAKEN_CIRCLE: Vector2 = Vector2(1000.0, 1600.0)
## The one that comes because of MEET passes the ship at this distance, and comes from this far away.
const KRAKEN_MEETS_AT: Vector2 = Vector2(520.0, 800.0)
const KRAKEN_MEETS_FROM: float = 3000.0

#endregion
#region Drone nests

## How many drones a nest has.
const NEST_DRONES: Vector2i = Vector2i(2, 10)
## How much damage a nest takes, and seconds until it has built another drone.
const NEST_HEALTH: float = 520.0
const NEST_BUILD_TIME: float = 40.0
## It calms down when nobody has shot at it for so many seconds.
const NEST_FORGETS_AFTER: float = 20.0
## How far away from the nest its drones circle, and how fast, as a share of what they can do.
const NEST_RINGS: Vector2 = Vector2(80.0, 215.0)
const NEST_DRONE_PACE: Vector2 = Vector2(0.55, 0.85)
## They keep this far away from each other.
const NEST_ELBOW_ROOM: float = 48.0

#endregion
#region Other ships

## What each type of ship can do:
## - max_health: how much damage it takes.
## - speed, and turn_rate in radians per second.
## - gets_close: drones break away from the ship at this distance, raiders circle around it, and gunships stay there.
## - comes_back_from: after that, drones fly this far away before they attack again.
## - fire_range, bolt_speed and bolt_damage of its lasers.
## - burst_size: how many shots it fires in a row, burst_gap seconds apart. None at 0.
## - reload_time: seconds from one burst to the next. spread: how far off it aims, in degrees.
## - torpedo_reload: seconds between two torpedoes. None at 0. torpedo_range: how close it has to be.
const OTHER_SHIPS: Dictionary = {
	"drone": {
		"max_health": 36.0,
		"speed": 58.0,
		"turn_rate": 1.8,
		"gets_close": 75.0,
		"comes_back_from": 260.0,
		"fire_range": 320.0,
		"bolt_speed": 260.0,
		"bolt_damage": 9.0,
		"burst_size": 3,
		"burst_gap": 0.16,
		"reload_time": 2.5,
		"spread": 1.6,
		"torpedo_reload": 0.0,
		"torpedo_range": 700.0,
	},
	"raider": {
		"max_health": 90.0,
		"speed": 46.0,
		"turn_rate": 1.3,
		"gets_close": 190.0,
		"fire_range": 360.0,
		"bolt_speed": 260.0,
		"bolt_damage": 10.0,
		"burst_size": 4,
		"burst_gap": 0.16,
		"reload_time": 3.0,
		"spread": 2.0,
		"torpedo_reload": 0.0,
		"torpedo_range": 700.0,
	},
	"gunship": {
		"max_health": 230.0,
		"speed": 34.0,
		"turn_rate": 0.5,
		"gets_close": 380.0,
		"fire_range": 320.0,
		"bolt_speed": 260.0,
		"bolt_damage": 4.0,
		"burst_size": 0,
		"burst_gap": 0.16,
		"reload_time": 2.8,
		"spread": 1.6,
		"torpedo_reload": 7.5,
		"torpedo_range": 700.0,
	},
}
## They fly around our ship if it is this close, as long as they are calm.
const OTHERS_MAKE_ROOM: float = 210.0
## They give up when the ship has been docked for so many seconds.
const OTHERS_GIVE_UP_AFTER: float = 9.0
## Their torpedoes: how fast they fly and turn, in radians per second, how much damage they do, and for how long they fly.
const HOSTILE_TORPEDO_SPEED: float = 82.0
const HOSTILE_TORPEDO_TURN_RATE: float = 0.75
const HOSTILE_TORPEDO_DAMAGE: float = 42.0
const HOSTILE_TORPEDO_LIFETIME: float = 16.0

## Who comes by together: the first line counts before the first jump, the second one after it, and so on, and the last
## one from then on. If a line is empty, nobody comes. Small crews meet fewer of them, see THREAT_OF_CREW.
const PATROLS: Array[Array] = [
	["drone", "drone", "drone"],
	["drone", "drone", "raider"],
	["raider", "raider", "drone", "drone"],
	["gunship", "raider", "drone", "drone"],
]
## The most patrols at a time.
const PATROLS_AT_ONCE: int = 2
## Seconds until the first one comes after a jump, and from one to the next.
const PATROL_SOON: Vector2 = Vector2(5.0, 40.0)
const PATROL_PAUSE: Vector2 = Vector2(40.0, 120.0)
## They pass the ship at this distance, and fly this far apart: to the side, up and behind.
const PATROL_PASSES_AT: Vector2 = Vector2(350.0, 1100.0)
const PATROL_APART: Vector3 = Vector3(46.0, 9.0, 38.0)

#endregion
#region Difficulty

## How tough the others are, from 0 to about 1. First for a crew of one, two, three, four and five. That is multiplied
## by the second one, for Peaceful, Relaxed, Standard and Hard. It decides how many ships are in a patrol, how strong a
## kraken is, and how much damage the ship takes.
const THREAT_OF_CREW: Array[float] = [0.4, 0.5, 0.62, 0.74, 0.85]
const THREAT_OF_DIFFICULTY: Array[float] = [0.7, 0.7, 1.0, 1.2]
## All damage to the ship is multiplied by something between these two: with a threat of 0, and with one of 1. If both are
## 0, nothing can hurt it.
const SHIP_DAMAGE_LEAST: float = 0.6
const SHIP_DAMAGE_MOST: float = 1.0

#endregion
#region Flying

## How much faster the ship gets in a second at full throttle, and how many times as much with a boost and backwards.
const SHIP_ACCELERATION: float = 26.0
const SHIP_BOOST: float = 1.9
const SHIP_REVERSE: float = 0.35
## How fast it turns at most, in radians per second: pitch, yaw and roll.
const SHIP_TURN_SPEED: Vector3 = Vector3(0.95, 0.85, 1.4)
## How quickly it begins to turn, and stops again. Higher is snappier.
const SHIP_TURN_RESPONSE: float = 2.8
## How fast W and S move the throttle. At 1 it takes a second from zero to full.
const THROTTLE_SPEED: float = 0.75
## How far the stick moves for every pixel of the mouse, and how large the part in the middle is where it does nothing.
const STICK_SPEED: float = 0.0022
const STICK_DEAD_ZONE: float = 0.07
## How much damage a crash does for every meter per second: to our ship, and to another one that it hits. Nothing happens
## below the last number, in meters per second.
const CRASH_DAMAGE: float = 0.5
const CRASH_DAMAGE_TO_OTHERS: float = 2.0
const CRASH_FROM: float = 6.0

#endregion
#region Engines

## How much hotter an engine gets in a second: always, on top of that at full throttle, and with a boost. At 100 it goes
## out.
const ENGINE_HEAT: float = 2.0
const ENGINE_HEAT_THROTTLE: float = 5.0
const ENGINE_HEAT_BOOST: float = 14.0
## How much it cools down in a second: always, and on top of that while the Engineer has 100% power.
const ENGINE_COOLING: float = 3.0
const ENGINE_COOLING_POWERED: float = 3.0
## How much more that is with an open vent, and how much coolant that takes in a second. The tank holds 100.
const ENGINE_VENT_COOLING: float = 30.0
const ENGINE_VENT_COOLANT: float = 20.0
## How much coolant comes back in a second while no vent is open: always, and on top of that with 100% power.
const ENGINE_REFILL: float = 3.0
const ENGINE_REFILL_POWERED: float = 5.0
## There is no boost when an engine is this hot.
const ENGINE_NO_BOOST_FROM: float = 96.0
## Above this heat, an engine loses so many percent of its condition in a second.
const ENGINE_WEARS_ABOVE: float = 80.0
const ENGINE_WEAR: float = 1.2
## One that has gone out can be restarted below this heat.
const ENGINE_RESTART_BELOW: float = 60.0
## A hit at the stern damages one of them as well, by this share of what gets through.
const ENGINE_DAMAGE: float = 0.6

#endregion
#region Hull and welding

## How many percent one weld repairs while the Engineer has 100% power: a good one, and a perfect one.
const WELD_GOOD: float = 4.0
const WELD_PERFECT: float = 7.0
## With every weld in a row the torch gets this much faster and repairs that much more, compared to normal. The second
## number is the most that it can be.
const WELD_FASTER: float = 0.10
const WELD_FASTEST: float = 100.0
## How many percent of what has been chosen are repaired in a second without any welding.
const WELD_STEADY: float = 0.7
## How long the marker takes from one end to the other at normal speed.
const WELD_SWEEP_TIME: float = 1.15
## How wide the lit zone is, and the bright part in the middle of it, as a share of the bar. Not more than 0.7.
const WELD_ZONE: float = 0.20
const WELD_ZONE_PERFECT: float = 0.055
## Seconds until the torch works again: after a weld, and after a miss.
const WELD_PAUSE: float = 0.5
const WELD_PAUSE_MISSED: float = 1.3

#endregion
#region Shields

## How strong all four shields are together.
const SHIELD_CAPACITY: float = 400.0
## How much of that comes back in a second while the Gunner has 100% power, and how many times as much while they are
## lowered.
const SHIELD_RECHARGE: float = 6.0
const SHIELD_RECHARGE_LOWERED: float = 2.0
## This share of every hit gets through even if a shield is full.
const SHIELD_LEAK: float = 0.2
## How much moves to a side with every press, and how much every side keeps at least, as a share of all.
const SHIELD_FOCUS_STEP: float = 0.15
const SHIELD_FOCUS_MIN: float = 0.10

#endregion
#region Guns

## The Gunner's turrets: seconds between two shots, how fast those fly, and how much damage they do.
const GUN_INTERVAL: float = 0.15
const GUN_SHOT_SPEED: float = 420.0
const GUN_DAMAGE: float = 9.0
## How much hotter a shot makes them, and how much they cool down in a second. At 100 they stop working until they are
## below the last number.
const GUN_HEAT: float = 5.5
const GUN_COOLING: float = 26.0
const GUN_COOL_ENOUGH: float = 35.0
## They fire this many times as fast while the shields are lowered.
const GUN_RATE_LOWERED: float = 1.35
## Shots at something that has been scanned hit it if they are no more than so many degrees off, up to this distance.
const GUN_ASSIST: float = 3.2
const GUN_ASSIST_RANGE: float = 900.0
## Everything does this many times as much damage to what Comms has scanned.
const SCANNED_BONUS: float = 1.3
## How much there is to see in the Gunner's window, in degrees: normally, and zoomed in.
const GUNNER_VIEW: float = 40.0
const GUNNER_VIEW_ZOOMED: float = 14.0
## How far the turret turns for every pixel of the mouse, in radians.
const GUNNER_AIM_SPEED: float = 0.0021

## The same for the Pilot's mini gun, which never gets too hot.
const MINIGUN_INTERVAL: float = 0.28
const MINIGUN_SHOT_SPEED: float = 460.0
const MINIGUN_DAMAGE: float = 3.0
const MINIGUN_ASSIST: float = 2.0
## The mark that shows where to shoot turns up at this distance.
const MINIGUN_RANGE: float = 600.0

## After so many seconds, every shot in the game is gone. So this and its speed is how far it gets. In a cluster,
## asteroids that are farther away than 950 m do not stop any.
const SHOT_LIFETIME: float = 2.2

#endregion
#region Torpedoes

## How many the ship has at the start, and how many it can carry. There is room for about 15 on the panel.
const TORPEDOES_AT_START: int = 6
const TORPEDOES_MOST: int = 9
## Seconds until the next one is loaded while the Gunner has 100% power.
const TORPEDO_RELOAD: float = 3.0
## One locks on to what is this close to the crosshair, in degrees, and no farther away than this.
const TORPEDO_LOCK_DEGREES: float = 12.0
const TORPEDO_LOCK_RANGE: float = 1200.0
## How fast they fly and turn, in radians per second, and for how long they fly.
const TORPEDO_SPEED: float = 200.0
const TORPEDO_TURN_RATE: float = 3.2
const TORPEDO_LIFETIME: float = 10.0
## How much damage one does. It goes off this close to its target, and hurts every ship that is no farther away than the
## last number, but less with the distance.
const TORPEDO_DAMAGE: float = 100.0
const TORPEDO_FUSE: float = 9.0
const TORPEDO_BLAST_RADIUS: float = 28.0
## Without a target it looks for one that is no farther away and no farther off to the side than this, in degrees.
const TORPEDO_SEEKER_RANGE: float = 500.0
const TORPEDO_SEEKER_DEGREES: float = 32.0

#endregion
#region Hyperdrive and jump gates

## How far the hyperdrive takes the ship, in kilometers.
const HYPERDRIVE_RANGE: float = 10000.0
## Seconds that it charges while the Engineer has 100% power. At 0 it is always ready.
const HYPERDRIVE_CHARGE_TIME: float = 60.0
## Seconds that the ship has to stay in a jump gate while the helm has 100% power. At 0 it jumps at once.
const GATE_CHARGE_TIME: float = 0.0
## How long a jump takes, with either of them.
const JUMP_TIME: float = 2.6

#endregion
#region Power

## Six bars of power run a role at 100%, and eight at 150%. All panels are made for that, so it is not in here.

## The bars at the start: for the Pilot, the Gunner, the Engineer, Comms and Power.
const POWER_AT_START: Array[int] = [5, 5, 4, 4, 3]
## How many bars the reactor makes at 100%, and the batteries while it is down.
const POWER_SUPPLY: float = 21.0
const POWER_BACKUP: int = 9
## How far the reactor can be turned down and up, in percent, and by how much with every press.
const POWER_OUTPUT_MIN: int = 50
const POWER_OUTPUT_MAX: int = 150
const POWER_OUTPUT_STEP: int = 10
## How much hotter it gets in a second at 100%. At 150% that is more than twice as much. At a heat of 100 it shuts down.
const POWER_HEATING: float = 6.0
## How much it cools down in a second: always, on top of that for each bar of Power's own share, and while it is down.
const POWER_COOLING: float = 1.5
const POWER_COOLING_PER_BAR: float = 1.5
const POWER_COOLING_DOWN: float = 8.0
## It can be restarted below this heat.
const POWER_RESTART_BELOW: float = 50.0
## How much every bar above six strains a breaker in a second, until it trips at 100, and how much of that is gone in a
## second without.
const POWER_STRAIN: float = 6.0
const POWER_STRAIN_RECOVERY: float = 10.0
## How well a role works while its breaker has tripped.
const POWER_EMERGENCY: float = 0.15
## How likely a hit trips one, for every point of damage that gets through to the hull.
const POWER_SURGE: float = 0.012
## How many arrows there are in the code for a breaker, and in the one for the reactor.
const POWER_CODE: int = 4
const POWER_CODE_REACTOR: int = 6

#endregion
#region Sensors

## How far they reach: always, and on top of that while Comms has 100% power.
const SENSOR_RANGE: float = 500.0
const SENSOR_RANGE_POWERED: float = 1700.0
## Titans and krakens can be this many times as far away.
const SENSOR_RANGE_HUGE: float = 4.0
## Seconds that a scan takes while Comms has 100% power, if the dial is right.
const SCAN_TIME: float = 4.0
## How far off the dial can be, as a share of all of it.
const SCAN_TOLERANCE: float = 0.16
## How far the signal drifts to both sides, as a share of the dial, and how fast.
const SCAN_DRIFT: float = 0.09
const SCAN_DRIFT_SPEED: float = 0.6
## How fast A and D move the dial. At 1 it takes a second from one end to the other.
const SCAN_TUNE_SPEED: float = 0.34
## How many places Comms can ping at a time.
const PINGS_AT_ONCE: int = 5
## A ping is gone after so many seconds, or when the ship is this close to it.
const PING_TIME: float = 300.0
const PING_REACHED: float = 60.0
## How far the Pilot's radar reaches, and the Gunner's tracker.
const RADAR_RANGE: float = 1000.0
const TRACKER_RANGE: float = 1000.0

#endregion
#region Docking

## Seconds from the barrier until the crew can leave again. The doors take 7 of them.
const DOCK_TIME: float = 10.2
## Seconds that it takes the ship from the barrier to its berth.
const DOCK_GLIDE_IN: float = 5.0
## Seconds from when the doors begin to open until the ship is free, and how fast it is then.
const UNDOCK_TIME: float = 6.2
const UNDOCK_SPEED: float = 45.0

#endregion
#region Supply pods

## There are this many in every cube of so many kilometers.
const PODS: int = 4
const POD_FIELD: int = 4
## The ship picks one up when it is this close.
const POD_PICKUP_DISTANCE: float = 42.0
## What is in them: torpedoes, or hull foam, which repairs every side by so many percent, or coolant, which fills the tank
## and cools the engines and the reactor by this much.
const POD_TORPEDOES: int = 3
const POD_HULL: float = 25.0
const POD_COOLING: float = 50.0

#endregion
#region Jobs

## How many of each there are to kill, to collect or to scan, and how many kilometers to fly, in steps of five.
const JOB_DRONES: Vector2i = Vector2i(3, 6)
const JOB_RAIDERS: Vector2i = Vector2i(2, 4)
const JOB_GUNSHIPS: Vector2i = Vector2i(2, 3)
const JOB_PODS: Vector2i = Vector2i(2, 5)
const JOB_SCANS: Vector2i = Vector2i(4, 9)
const JOB_KILOMETERS: Vector2i = Vector2i(10, 40)

#endregion
#region Crew

## When somebody asks to switch stations, the other one has so many seconds to answer.
const SWITCH_ASK_TIME: float = 15.0
## For how many seconds V has to be held down to switch anyway.
const SWITCH_FORCE_TIME: float = 3.0

#endregion
#region Space bar

## How fast one walks, runs, and leaves the floor with a hop. And how much faster one falls in every second.
const BAR_WALK: float = 2.7
const BAR_RUN: float = 4.8
const BAR_HOP: float = 3.4
const BAR_GRAVITY: float = 9.8
## How many sips there are in a drink, and how many seconds it takes until nobody feels it any more.
const BAR_SIPS: int = 4
const BAR_WEARS_OFF: float = 26.0
## The game on the machines: how fast the ship, its shots and those of the krakens are, in its own pixels per second.
const ARCADE_SHIP_SPEED: float = 110.0
const ARCADE_SHOT_SPEED: float = 210.0
const ARCADE_SPIT_SPEED: float = 62.0

#endregion
