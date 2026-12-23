@tool
extends Node3D
class_name SurfCourse

## Holds the level list and swaps between them.
##
## Levels are plain scenes, listed in the Inspector on this node. Drop a new one
## into the array and it joins the M rotation; reorder the array to reorder the
## game. Nothing is generated at runtime -- the course instances whichever level
## scene is current and reads its checkpoints and finish.

signal reached_goal
## Fired whenever a different level is loaded, including through a portal.
signal level_changed

## Level scenes, in play order. Each root must have level.gd on it.
@export var levels: Array[PackedScene] = []:
	set(value):
		levels = value
		if is_inside_tree():
				build_map(map_index)

## Which level to show in the editor viewport and start the game on.
@export var start_level := 0:
	set(value):
		start_level = value
		if is_inside_tree():
			build_map(value)

var checkpoints: Array[Vector3] = []
var map_index := 0

var _level: SurfLevel = null


func _ready() -> void:
	# Portals find the course through this group.
	add_to_group("course")
	build_map(start_level)


## Below this height at z the player has fallen off. -INF when the level does
## not define one, and the player falls back to its air timer.
## Depth tier at p (course/zones.gd). Hand-built levels are depth 1.
func depth_tier(p: Vector3) -> int:
	if _level != null and _level.has_method("depth_tier"):
		return _level.depth_tier(p)
	return 1


## Zone at p (course/zones.gd). Hand-built levels are all "dungeon".
func zone_at(p: Vector3) -> String:
	if _level != null and _level.has_method("zone_at"):
		return _level.zone_at(p)
	return "dungeon"


## How high the player may go at p (under a roof). INF where nothing caps it.
func ceiling_height(p: Vector3) -> float:
	if _level != null and _level.has_method("ceiling_height"):
		return _level.ceiling_height(p)
	return INF


func kill_height(p: Vector3) -> float:
	if _level != null and _level.has_method("kill_height"):
		return _level.kill_height(p)
	return -INF


## 0 at the top of the level, 1 deep underground. Levels that do not descend
## (everything hand-built so far) stay at 0.
## How far along the course a point is. Plain z on a straight, hand-built
## level; along the track on Endless, where the track turns.
func progress_of(p: Vector3) -> float:
	if _level != null and _level.has_method("track_z"):
		return _level.track_z(p)
	return p.z


func checkpoint_progress(i: int) -> float:
	if _level != null and _level.has_method("checkpoint_track_z"):
		return _level.checkpoint_track_z(i)
	return checkpoints[i].z


## Which way the track runs at a checkpoint, as a yaw from +Z.
func checkpoint_heading(i: int) -> float:
	if _level != null and _level.has_method("checkpoint_heading"):
		return _level.checkpoint_heading(i)
	return 0.0


## Top speed for a player at `level`, where the level caps it (Endless);
## INF elsewhere, so hand-built maps keep their full speed.
func speed_cap(level: int) -> float:
	if _level != null and _level.has_method("speed_cap"):
		return _level.speed_cap(level)
	return INF


## True where a roof keeps the rain off (Endless, past the castle gate).
func sheltered(p: Vector3) -> bool:
	return _level != null and _level.has_method("sheltered") and _level.sheltered(p)


func depth_at(y: float) -> float:
	if _level != null and _level.has_method("depth_at"):
		return _level.depth_at(y)
	return 0.0


## Put the run stats up wherever the level has a board for them.
func show_stats(text: String) -> void:
	if _level != null and _level.has_method("show_stats"):
		_level.show_stats(text)


## Whether the player has left the start, which starts the clock. Levels
## without a rule of their own: once you are 3 m from the spawn point.
func left_start(p: Vector3) -> bool:
	if _level != null and _level.has_method("left_start"):
		return _level.left_start(p)
	return checkpoints.is_empty() or p.distance_to(checkpoints[0]) > 3.0


func level_count() -> int:
	return levels.size()


## Look a level up by its display name, so callers never depend on an index --
## inserting a level shifts every index after it, silently.
func index_of(level_name: String) -> int:
	var slug := level_name.to_lower().replace(" ", "_")
	for i in levels.size():
		if levels[i] == null:
			continue
		var file := levels[i].resource_path.get_file()
		if file.trim_suffix(".tscn").trim_suffix(".scn").ends_with(slug):
			return i
	push_error("no level matching: " + level_name)
	return 0


func map_name() -> String:
	return _level.level_name if _level != null else "?"


func map_blurb() -> String:
	return _level.blurb if _level != null else ""


func next_map() -> void:
	if not levels.is_empty():
		build_map((map_index + 1) % levels.size())


func build_map(index: int) -> void:
	if levels.is_empty():
		push_warning("Course has no levels assigned -- drop level scenes into its `levels` array.")
		return
	map_index = clampi(index, 0, levels.size() - 1)
	_instantiate(levels[map_index])


## Load a level scene directly. Used by portals, which hold a scene rather than
## an index so that reordering the `levels` array cannot silently repoint them.
func load_scene(scene: PackedScene) -> void:
	if scene == null:
		return
	var known := levels.find(scene)
	map_index = known if known >= 0 else map_index
	_instantiate(scene)


func _instantiate(scene: PackedScene) -> void:
	# Detach before freeing: queue_free() is deferred, and leaving the old level
	# colliding for a frame would drop the player through the new one.
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_level = null
	checkpoints.clear()

	var instance := scene.instantiate()
	add_child(instance)
	if instance is SurfLevel:
		_level = instance
		# Shared, not copied: the endless level keeps appending as it builds.
		checkpoints = _level.checkpoints
		if not Engine.is_editor_hint():
			_level.reached_goal.connect(func() -> void: reached_goal.emit())
	else:
		push_error("level root is not a SurfLevel: " + scene.resource_path)
	level_changed.emit()
