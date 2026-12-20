extends Node
class_name Sfx

## One-shot sound effects. Anything can call `Sfx.play(self, "kill")`; it finds
## the Sfx node through its group, so callers need no wiring and a scene with
## no Sfx node (a test, a lone level) just stays silent.
##
## The older sounds are synthesised by tools/make_sounds.py; the rest are CC0
## recordings from Kenney's Impact, Sci-Fi and RPG sound packs (audio/kenney/).
## A sound can have several takes: one is picked at random each time.

const SOUNDS := {
	"fireball": preload("res://audio/fireball.wav"),
	"kill": preload("res://audio/kill.wav"),
	"hit": preload("res://audio/hit.wav"),
	"fall": preload("res://audio/fall.wav"),
	"thunder": preload("res://audio/thunder.wav"),
	"drip": preload("res://audio/drip.wav"),
	"shotgun": [preload("res://audio/kenney/explosionCrunch_000.ogg"),
		preload("res://audio/kenney/explosionCrunch_001.ogg"),
		preload("res://audio/kenney/explosionCrunch_002.ogg")],
	"shell": [preload("res://audio/kenney/impactTin_medium_000.ogg"),
		preload("res://audio/kenney/impactTin_medium_002.ogg"),
		preload("res://audio/kenney/impactTin_medium_004.ogg")],
	"cast": [preload("res://audio/kenney/thrusterFire_000.ogg"),
		preload("res://audio/kenney/thrusterFire_002.ogg")],
	"smack": [preload("res://audio/kenney/impactPunch_heavy_000.ogg"),
		preload("res://audio/kenney/impactPunch_heavy_002.ogg"),
		preload("res://audio/kenney/impactPunch_heavy_004.ogg")],
	"boom": preload("res://audio/kenney/lowFrequency_explosion_001.ogg"),
	"crash": [preload("res://audio/kenney/impactWood_heavy_000.ogg"),
		preload("res://audio/kenney/impactWood_heavy_003.ogg")],
	"coin": preload("res://audio/kenney/handleCoins2.ogg"),
	"zap": preload("res://audio/kenney/forceField_000.ogg"),
}
## dB per sound, so the mix is set in one place.
const VOLUME := {
	"fireball": -10.0, "kill": -4.0, "hit": -3.0, "fall": -6.0,
	"thunder": -2.0, "drip": -12.0,
	"shotgun": -6.0, "shell": -16.0, "cast": -8.0, "smack": -6.0, "boom": -4.0,
	"crash": -4.0, "coin": -14.0, "zap": -10.0,
}
## Seconds after which a long take fades out (the fire takes run 5 s).
const CUT := {"cast": 0.55, "shotgun": 0.7, "zap": 0.4}
const VOICES := 14

var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _fades: Array[Tween] = []


func _ready() -> void:
	add_to_group("sfx")
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
		_fades.append(null)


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
	var i := _next
	var p := _voices[i]
	_next = (_next + 1) % VOICES
	var takes = SOUNDS[sound]
	p.stream = takes.pick_random() if takes is Array else takes
	p.volume_db = VOLUME.get(sound, 0.0) + volume_db
	p.pitch_scale = pitch
	if _fades[i] != null:
		_fades[i].kill()
		_fades[i] = null
	p.play()
	if CUT.has(sound):
		var cut: float = CUT[sound] / maxf(pitch, 0.1)
		var t := create_tween()
		t.tween_interval(cut * 0.5)
		t.tween_property(p, "volume_db", -60.0, cut * 0.5)
		t.tween_callback(p.stop)
		_fades[i] = t
