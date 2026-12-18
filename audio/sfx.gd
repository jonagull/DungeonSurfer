extends Node
class_name Sfx

## One-shot sound effects. Anything can call `Sfx.play(self, "kill")`; it finds
## the Sfx node through its group, so callers need no wiring and a scene with
## no Sfx node (a test, a lone level) just stays silent.
##
## The sounds are synthesised by tools/make_sounds.py.

const SOUNDS := {
	"fireball": preload("res://audio/fireball.wav"),
	"kill": preload("res://audio/kill.wav"),
	"hit": preload("res://audio/hit.wav"),
	"fall": preload("res://audio/fall.wav"),
	"thunder": preload("res://audio/thunder.wav"),
	"drip": preload("res://audio/drip.wav"),
}
## dB per sound, so the mix is set in one place.
const VOLUME := {
	"fireball": -10.0, "kill": -4.0, "hit": -3.0, "fall": -6.0,
	"thunder": -2.0, "drip": -12.0,
}
const VOICES := 8

var _voices: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	add_to_group("sfx")
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)


static func play(from: Node, sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if from == null or not from.is_inside_tree():
		return
	var sfx := from.get_tree().get_first_node_in_group("sfx") as Sfx
	if sfx != null:
		sfx._play(sound, volume_db, pitch)


func _play(sound: String, volume_db: float, pitch: float) -> void:
	if not SOUNDS.has(sound):
		push_warning("no sound named " + sound)
		return
	# Round-robin: a burst of kills steals the oldest voice instead of
	# stacking unlimited players.
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = SOUNDS[sound]
	p.volume_db = VOLUME.get(sound, 0.0) + volume_db
	p.pitch_scale = pitch
	p.play()
