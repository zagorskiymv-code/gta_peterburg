extends AudioStreamPlayer

const TRACKS := {
	&"menu": preload("res://resources/audio/music/tchaikovsky_waltz.ogg"),
	&"exploration": preload("res://resources/audio/music/promenade.ogg"),
	&"mission": preload("res://resources/audio/music/glinka_trio.ogg"),
	&"tension": preload("res://resources/audio/music/mussorgsky_promenade.ogg"),
	&"chase": preload("res://resources/audio/music/mussorgsky_promenade.ogg"),
	&"combat": preload("res://resources/audio/music/mussorgsky_promenade.ogg"),
	&"success": preload("res://resources/audio/music/resolution.ogg"),
	&"defeat": preload("res://resources/audio/music/salon.ogg"),
}
const PRIORITY := {&"combat": 2, &"tension": 2, &"chase": 3, &"success": 4, &"defeat": 4}


var state: StringName = &"silent"
var _wait := 26.0
var _pending: StringName = &"silent"
var dialogue := false
var _combat_rest := 0.0


func _ready() -> void:
	bus = &"Music"
	process_mode = Node.PROCESS_MODE_ALWAYS
	volume_db = -64.0
	finished.connect(_on_finished)


func _exit_tree() -> void:
	stop()
	stream = null


func cue(next: StringName) -> void:
	var incoming: int = PRIORITY.get(next, 1)
	if (playing and incoming < PRIORITY.get(state, 1)) or incoming < PRIORITY.get(_pending, 1):
		return
	if next == &"combat":
		if _combat_rest > 0.0:
			return
		_combat_rest = 45.0
	_pending = next
	_wait = 58.0


func set_dialogue(active: bool) -> void:
	dialogue = active


func _on_finished() -> void:
	state = &"silent"
	volume_db = -64.0


func _process(delta: float) -> void:
	if not get_tree().paused:
		_combat_rest = maxf(0.0, _combat_rest - delta)
	var target := (-22.0 if state in [&"chase", &"combat", &"tension"] else -17.0) if playing else -64.0
	if dialogue or get_tree().paused:
		target = -42.0
	if _pending != &"silent" and _pending != state:
		target = -64.0
		if volume_db <= -60.0:
			stream = TRACKS.get(_pending)
			state = _pending
			_pending = &"silent"
			if stream:
				play()
	if _pending == state:
		_pending = &"silent"
	volume_db = move_toward(volume_db, target, delta * 28.0)
	if get_tree().paused or playing or state != &"silent":
		return
	if get_tree().get_first_node_in_group(&"district_audio") != null:
		_wait -= delta
		if _wait <= 0.0:
			cue(&"exploration")


func reset(keep_menu: bool) -> void:
	if keep_menu and (_pending == &"menu" or state == &"menu"):
		return
	stop()
	state = &"silent"
	_pending = &"silent"
	volume_db = -64.0
	_wait = 26.0
	dialogue = false
	_combat_rest = 0.0
