class_name SmallTalk
extends RefCounted
## What the aliens in the space bar are called, and what they have to say.
##
## They talk about themselves and about you, and never about what is around. Finding that is up to the crew.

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
		"You are very short. Do not worry, I don't judge anymore.",
		"I have traveled to the end of the universe. The drinks were better there.",
		"Your thoughts are loud. Yes, that one too.",
		"I used to abduct cows but I am retired now.",
	],
	"Brute": [
		"You look strong! For somebody with only two hearts. One? Oh...",
		"I cry at weddings. And at launches. Launches are beautiful.",
		"My mother has bigger tusks. Everybody says so.",
		"Somebody told me to smile more but I am smiling.",
	],
	"Toad": [
		"Bluorp. That means you're tall...or ugly...I forget which.",
		"The flies here are terrible. I have had eleven.",
		"I am not swollen. I am comfortable.",
		"Never dock on an empty stomach. Never do anything on an empty stomach.",
	],
	"Mantis": [
		"I count only four limbs on you. How do you manage?",
		"My late husband was very delicious company...Uh I meant to say good company...",
		"I have been waiting for my order since last week. I am good at waiting.",
		"With these eyes I can see you behind me as well.",
	],
	"Mushroom": [
		"I came for one drink. Then I put down roots.",
		"Everybody says I am a fun guy.",
		"I am not a topping. People keep asking.",
		"I do not have a ship. I have a wind.",
	],
	"Squid": [
		"I have read your future. You will ask for the bill.",
		"In the space, no one can hear you order.",
		"I have eight arms under this coat. Please do not ask how I put it on.",
		"You have only one brain? How do you win an argument with yourself?",
	],
	"Furry": [
		"Are you going to eat that? Are you going to eat ANY of that?",
		"These ears are not for listening. They are for looking good.",
		"I bit somebody important once. They bit back. Now we are friends.",
		"I am not cute. I am a certified pilot.",
	],
	"Crystal": [
		"I blinked once. I missed your whole history.",
		"Patience. In a million years this will be sand.",
		"You are very soft. Is that on purpose?",
		"I had a brother. He is a countertop now.",
	],
	"Jelly": [
		"...",
		"We are happy. All of us. There are nine hundred in here.",
		"Your bones must be so heavy. Let go. Float away.",
		"I heard you with my edges.",
		"I have killed 37 people but the charges never stick.",
	],
}

const ADJECTIVES: Array[String] = ["Rusty", "Drunken", "Blind", "Last", "Broken", "Singing", "Crooked", "Floating", "Lucky", "Quiet", "Thirsty", "Burning", "Fat", "Loopy", "Happy", "First", "White", "Blue", "Red", "Quick", "Mended", "Negative", "Wasted", "Unwanted", "Lazy"]
const NOUNS: Array[String] = ["Airlock", "Kraken", "Asteroid", "Comet", "Thruster", "Nebula", "Tentacle", "Reactor", "Satellite", "Moon", "Wormhole", "Gunner", "Space Horse", "Bar", "Engine", "Pirate", "Space Mermaid", "Titan", "Wallet", "Figure", "Lamp", "Xeno", "Black Hole"]


static func name_for(species: String, dice: RandomNumberGenerator) -> String:
	var parts: Array = NAMES[species]
	return parts[0][dice.randi() % parts[0].size()] + parts[1][dice.randi() % parts[1].size()]


static func name_of_bar(dice: RandomNumberGenerator) -> String:
	return "The %s %s" % [ADJECTIVES[dice.randi() % ADJECTIVES.size()], NOUNS[dice.randi() % NOUNS.size()]]
