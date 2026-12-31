class_name SmallTalk
extends RefCounted
## What the aliens in the space bar are called, and what they have to say.
##
## Some of it is only talk. But they also know what is out there around this place: rumors are true, and
## come from the same seed as the world itself.

const NAMES := {
	"Grey": [["Vel", "Oru", "Iss", "Ael", "Thi"], ["ith", "ara", "uum", "elle", "osi"]],
	"Brute": [["Gor", "Brug", "Thok", "Mar", "Dum"], ["dak", "mund", "gar", "bo", "rosh"]],
	"Toad": [["Plo", "Gub", "Bol", "Wub", "Oog"], ["pp", "bo", "lup", "bin", "gles"]],
	"Mantis": [["Kzi", "Tik", "Zri", "Xek", "Chr"], ["rr", "tak", "ix", "itt", "zza"]],
	"Mushroom": [["My", "Spo", "Mor", "Por", "Tru"], ["co", "rel", "chel", "cini", "ffel"]],
	"Squid": [["Ool", "Cthe", "Nau", "Phl", "Yog"], ["oth", "mur", "tilo", "egma", "u"]],
	"Furry": [["Nib", "Pip", "Muf", "Ziz", "Bun"], ["bles", "kin", "fit", "zo", "ny"]],
	"Crystal": [["Sha", "Gra", "Oby", "Qua", "Fel"], ["rd", "nit", "dian", "rtz", "dspar"]],
	"Jelly": [["Lu", "Aur", "Med", "Bli", "Sel"], ["ma", "elia", "usa", "nk", "ene"]],
}

const LINES := {
	"Grey": [
		"You are very short. Do not worry, it is fine here.",
		"I have seen the end of the universe. The drinks were better there.",
		"Your thoughts are loud. Yes, that one too.",
		"I used to abduct cows. Now I am retired.",
	],
	"Brute": [
		"You look strong! For somebody with only two hearts. One? Oh.",
		"I cry at weddings. And at launches. Launches are beautiful.",
		"My mother has bigger tusks. Everybody says so.",
		"Somebody told me to smile more. I am smiling.",
	],
	"Toad": [
		"Blorp. That means hello. Or fire. It depends.",
		"The flies here are terrible. I have had eleven.",
		"I am not swollen. I am comfortable.",
		"Never dock on an empty stomach. Never do anything on an empty stomach.",
	],
	"Mantis": [
		"I count four limbs on you. How do you manage?",
		"My husband was delicious. Company! I said good company.",
		"I have been waiting for my order since last week. I am good at waiting.",
		"With these eyes I can see you from behind as well.",
	],
	"Mushroom": [
		"I came for one drink. Then I put down roots.",
		"Everybody says I am a fun guy.",
		"It is nice and damp under the counter. You should try it.",
		"I do not have a ship. I have a wind.",
	],
	"Squid": [
		"I have read your future. You will ask for the bill.",
		"In the deep, nobody hears you order.",
		"The kraken is a distant cousin. We do not talk about him at dinner.",
		"What you call a storm, we call weather.",
	],
	"Furry": [
		"Are you going to eat that? Are you going to eat ANY of that?",
		"I fixed your ship! No? Then I fixed somebody's ship.",
		"I can hear your engine from here. Left one sounds sad.",
		"I am not cute. I am a certified pilot.",
	],
	"Crystal": [
		"I sat down here before they built the station.",
		"Patience. In a million years this will be sand.",
		"You are very soft. Is that on purpose?",
		"I had a brother. He is a countertop now.",
	],
	"Jelly": [
		"...",
		"We are happy. All of us. There are nine hundred in here.",
		"Your bones must be so heavy. Let go. Float.",
		"I heard you with my edges.",
	],
}

const ADJECTIVES: Array[String] = ["Rusty", "Drunken", "Blind", "Last", "Broken", "Singing", "Crooked", "Floating", "Lucky", "Quiet", "Thirsty", "Burning"]
const NOUNS: Array[String] = ["Airlock", "Kraken", "Asteroid", "Comet", "Thruster", "Nebula", "Tentacle", "Reactor", "Satellite", "Moon", "Wormhole", "Gunner"]

## What a rumor begins with.
const OPENERS: Array[String] = ["You did not hear this from me.", "Listen.", "A friend of a friend saw it.", "Keep this to yourself.", "If you are looking for trouble:"]


static func name_for(species: String, dice: RandomNumberGenerator) -> String:
	var parts: Array = NAMES[species]
	return parts[0][dice.randi() % parts[0].size()] + parts[1][dice.randi() % parts[1].size()]


static func name_of_bar(dice: RandomNumberGenerator) -> String:
	return "The %s %s" % [ADJECTIVES[dice.randi() % ADJECTIVES.size()], NOUNS[dice.randi() % NOUNS.size()]]


## True stories about what is around a place, the closest first.
static func rumors(here: Place) -> Array[String]:
	var universe := Game.current.universe
	var found: Array[Array] = []
	var region := Universe._divide(here.cell, Universe.REGION)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var there := region + Vector3i(x, y, z)
				var nest := universe.nest_in(there)
				for site: Universe.Site in universe.giants_in(there) + ([nest] if nest else []):
					if not universe.broken.has(site.key):
						found.append([here.to(site.place), site.scene])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0].length() < b[0].length())
	var stories: Array[String] = []
	for item in found.slice(0, 6):
		stories.append("%s %s" % [_story(item[1]), _way(item[0])])
	return stories


static func _story(what: String) -> String:
	match what:
		"kraken":
			return "There is a kraken. It always swims in the same circle. The middle of that is"
		"titan":
			return "A titan came by. They like to shake hands, if one does not shoot first. I saw it"
	return "Drones have built a nest. It glows, and they are fine as long as nobody touches it. It is"


## The way there, in the same words as on the maps and on the Pilot's compass.
static func _way(way: Vector3) -> String:
	var flat := Vector2(way.x, way.z).length()
	var text := "about %d km from here, heading %03d" % [maxi(1, roundi(way.length() / Place.KILOMETER)), posmod(roundi(rad_to_deg(atan2(way.x, -way.z)) / 5.0) * 5, 360)]
	var steep := absf(atan2(way.y, flat))
	if steep > 0.9:
		text += " and almost straight %s" % ("up" if way.y > 0.0 else "down")
	elif steep > 0.35:
		text += " and far %s us" % ("above" if way.y > 0.0 else "below")
	elif steep > 0.1:
		text += " and a bit %s us" % ("above" if way.y > 0.0 else "below")
	return text + "."
