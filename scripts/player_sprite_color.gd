extends AnimatedSprite2D

const SKIN_RENDERER := preload("res://scripts/player_skin.gd")

var _network_skin: Dictionary = {}

func set_network_skin(selection: Dictionary) -> void:
	_network_skin = PlayerData._validated_skin(selection)
	if is_node_ready():
		_apply_skin()

var _humanoid := false
var _spinning := false
var _horse_spin_elapsed := 0.0
var _facing := Vector2.DOWN
var _moving := false
@onready var _original_scale := scale
@onready var _original_rotation := rotation

func _ready() -> void:
	modulate = PlayerData.player_color
	PlayerData.skin_changed.connect(_apply_skin)
	_apply_skin()

func _process(delta: float) -> void:
	_horse_spin_elapsed = fposmod(_horse_spin_elapsed + delta, SKIN_RENDERER.HORSE.SPIN_PERIOD)
	rotation = _original_rotation + SKIN_RENDERER.HORSE.spin_angle(_horse_spin_elapsed)

func _apply_skin() -> void:
	var previous_animation := animation
	var previous_frame := frame
	var previous_progress := frame_progress
	var skin: Dictionary = _network_skin if not _network_skin.is_empty() else PlayerData.get_skin()
	_humanoid = skin[&"chassis"] == &"popsul"
	_spinning = skin[&"chassis"] == &"horse"
	set_process(_spinning)
	sprite_frames = SKIN_RENDERER.frames_for(skin)
	scale = Vector2.ONE if _humanoid or _spinning or skin[&"chassis"] == &"feminine" else _original_scale
	if not _spinning:
		_horse_spin_elapsed = 0.0
		rotation = _original_rotation
	_update_animation()
	if not _spinning and animation == previous_animation:
		set_frame_and_progress(previous_frame, previous_progress)

func update_motion(direction: Vector2, moving: bool) -> void:
	if direction != Vector2.ZERO:
		var horizontal := absf(direction.x) > absf(direction.y)
		if is_equal_approx(absf(direction.x), absf(direction.y)):
			horizontal = _facing.x != 0.0
		_facing = Vector2(signf(direction.x), 0.0) if horizontal else Vector2(0.0, signf(direction.y))
	_moving = moving
	if _humanoid:
		_update_animation()

func _update_animation() -> void:
	if _spinning:
		flip_h = false
		animation = SKIN_RENDERER.ANIMATION
		stop()
		return
	var next_animation := SKIN_RENDERER.POPSUL.animation_for(_facing, _moving) if _humanoid else SKIN_RENDERER.ANIMATION
	flip_h = _humanoid and _facing.x < 0.0
	if animation != next_animation or ((_moving or not _humanoid) and not is_playing()):
		play(next_animation)
