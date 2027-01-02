class_name Job
extends RefCounted
## A job on the board in the space bar. The captain picks one of them for the ship. From then on the host
## counts what the crew does for it, and as soon as it is done, the ship has no job any more. See
## Mission.count().
##
## Every board has one of each kind. How much there is to do depends on the world, on the place and on how
## many jobs the crew has done so far, so there is always something new. All players see the same.

## The kinds, in the order in which they are on the board.
enum Task {
	SHIP,    ## Kill some ships of one type.
	KRAKEN,  ## Kill a kraken.
	PODS,    ## Collect supply pods.
	SCAN,    ## Scan objects. What the crew has scanned before does not count.
	FLY,     ## Fly some kilometers. Jumps do not count.
	NEST,    ## Kill a drone nest.
}

## The types of ships that the first kind can be about: the key in Game.ENTITY_SCENES, what several of them
## are called, the fewest and the most that it can be, and something about them.
const SHIPS: Array[Array] = [
	["drone", "drones", Config.JOB_DRONES, "Small, fast and fragile. They like company."],
	["raider", "raiders", Config.JOB_RAIDERS, "They circle around you and shoot from the side."],
	["gunship", "gunships", Config.JOB_GUNSHIPS, "Slow and armored. Watch out for their torpedoes."],
]
## The fewest and the most that it can be for the others. Kilometers come in steps of STEP.
const PODS := Config.JOB_PODS
const OBJECTS := Config.JOB_SCANS
const KILOMETERS := Config.JOB_KILOMETERS
const STEP := 5
## The job of our ship has this color wherever it is shown.
const COLOR := Color(1.0, 0.78, 0.36)

## Where the board hangs and which of its jobs this is, like "station (1, 0, 3)/0/2".
var id := ""
var task := Task.SHIP
## For ships: their key in Game.ENTITY_SCENES.
var target := ""
## How many, or how many kilometers.
var amount := 1
## What there is to do, in a few words, and one or two more sentences for the board.
var name := ""
var details := ""


func _init(task_: Task, amount_: int, name_: String, details_: String, target_ := "") -> void:
	task = task_
	amount = amount_
	name = name_
	details = details_
	target = target_


## How far the crew is with it, for everyone to read. Nothing if there is only one thing to do.
func progress(done: float) -> String:
	if task == Task.FLY:
		return "%.1f of %d km" % [done, amount]
	return "%d of %d" % [floori(done), amount] if amount > 1 else ""


## The jobs on the board of a station or a titan.
static func at(dock: Dock) -> Array[Job]:
	var board := "%s/%d" % [dock.key(), Game.current.mission.jobs_done]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("%d %s" % [Net.world_number(), board])
	var ship := SHIPS[dice.randi_range(0, SHIPS.size() - 1)]
	var ships := _roll(dice, ship[2])
	var pods := _roll(dice, PODS)
	var objects := _roll(dice, OBJECTS)
	var kilometers := snappedi(_roll(dice, KILOMETERS), STEP)
	var jobs: Array[Job] = [
		Job.new(Task.SHIP, ships, "Kill %d %s" % [ships, ship[1]], ship[3], ship[0]),
		Job.new(Task.KRAKEN, 1, "Kill a kraken", "Any kraken will do. Take enough torpedoes along."),
		Job.new(Task.PODS, pods, "Collect %d supply pods" % pods, "Fly close to one to pick it up."),
		Job.new(Task.SCAN, objects, "Scan %d objects" % objects, "One for Comms. Only what you have never scanned before counts."),
		Job.new(Task.FLY, kilometers, "Fly %d kilometers" % kilometers, "Where to is up to you. Jumps do not count."),
		Job.new(Task.NEST, 1, "Kill a drone nest", "Its drones will not be happy about that."),
	]
	for i in jobs.size():
		jobs[i].id = "%s/%d" % [board, i + 1]
	return jobs


## One of them, or null if it is not on that board.
static func find(dock: Dock, id_: String) -> Job:
	for job in at(dock):
		if job.id == id_:
			return job
	return null


static func _roll(dice: RandomNumberGenerator, between: Vector2i) -> int:
	return dice.randi_range(between.x, between.y)
