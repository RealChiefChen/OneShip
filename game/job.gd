class_name Job
extends RefCounted
## A job on the board in the space bar. The captain picks one of them for the ship, and Mission.job
## says which one that is.
##
## There is nothing in them yet. To change that, fill in what is below in at(). The board shows
## it, and everything that has to do with picking a job is there already. See bar/job_board.gd.

const PER_BOARD := 6

## Where the board hangs and which of its jobs this is, like "station (1, 0, 3)/2". A job has the same
## one for every player, and when the ship comes back to the same place.
var id := ""
## What the crew calls it.
var name := ""
## What it is about, what there is to do, and what one gets for it.
var title := ""
var details := ""
var reward := ""


## The jobs on the board of a station or a titan.
static func at(dock: Dock) -> Array[Job]:
	var jobs: Array[Job] = []
	for i in PER_BOARD:
		var job := Job.new()
		job.id = "%s/%d" % [dock.key(), i + 1]
		job.name = "Job %d, %s" % [i + 1, dock.contact.display_name]
		jobs.append(job)
	return jobs


## One of them, or null if it is not on that board.
static func find(dock: Dock, id_: String) -> Job:
	for job in at(dock):
		if job.id == id_:
			return job
	return null
