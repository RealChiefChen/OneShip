extends Node
## Plays sounds by name: Sfx.play("laser").
##
## Sounds are the .wav files in assets/sounds. To replace one, overwrite the
## file; to add one, drop it in the folder and list it here.

const FOLDER := "res://assets/sounds/%s.wav"
const NAMES: Array[String] = [
	"laser", "enemy_laser", "minigun", "torpedo", "explosion", "shield_hit", "hull_hit",
	"click", "deny", "message", "attention", "scan_done", "good", "perfect", "pickup",
	"weld", "breaker", "jump", "turret", "barrier", "doors", "lock", "thunder", "cannon", "roar", "song",
	"step", "pour", "sip", "glass", "beep", "voice_1", "voice_2", "voice_3",
]
## These repeat until they are told to stop.
const LOOPS: Array[String] = ["engine", "alarm", "vent", "nest", "bar_music", "bar_crowd"]
const VOICES := 20

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _loops := {}
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sound in NAMES:
		_streams[sound] = load(FOLDER % sound)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(voice)
		_voices.append(voice)
	for sound in LOOPS:
		var stream: AudioStreamWAV = load(FOLDER % sound)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(player)
		_loops[sound] = player


func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if Settings.is_headless():
		return
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = _streams[sound]
	voice.volume_db = volume_db
	voice.pitch_scale = pitch * randf_range(0.97, 1.03)
	voice.play()


## Plays a sound that fades with distance from the crew's ship.
func play_at(sound: String, distance: float, volume_db := 0.0, pitch := 1.0) -> void:
	var loss := distance / 28.0
	if loss < 30.0:
		play(sound, volume_db - loss, pitch)


## Starts, adjusts or stops a looping sound. It starts at the place where it would be if it had been
## playing for `since` seconds, so that music is at the same bar for everyone.
func loop(sound: String, on: bool, volume_db := 0.0, pitch := 1.0, since := 0.0) -> void:
	if Settings.is_headless():
		return
	var player: AudioStreamPlayer = _loops[sound]
	if on:
		player.volume_db = volume_db
		player.pitch_scale = pitch
		if not player.playing:
			player.play(fposmod(since, player.stream.get_length()))
	elif player.playing:
		player.stop()


func stop_loops() -> void:
	for sound in LOOPS:
		loop(sound, false)
