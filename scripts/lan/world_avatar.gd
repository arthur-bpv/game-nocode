extends Node2D

const APPEARANCE := preload("res://scripts/player_sprite_color.gd")
var _sprite: AnimatedSprite2D
var _nickname: Label
var _target := Vector2.ZERO
var _initialized := false
var _skin: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sprite = APPEARANCE.new()
	_sprite.position = Vector2(4, -15)
	_sprite.scale = Vector2(1.0251923, 1.1050872)
	add_child(_sprite)
	_nickname = Label.new()
	_nickname.name = "Nickname"
	_nickname.position = Vector2(-100, -72)
	_nickname.size.x = 200
	_nickname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nickname.add_theme_font_size_override("font_size", 14)
	_nickname.add_theme_color_override("font_color", Color("59e6ee"))
	add_child(_nickname)

func ingest(data: Dictionary) -> void:
	_target = Vector2(float(data.x), float(data.y))
	if not _initialized:
		global_position = _target
		_initialized = true
	_nickname.text = str(data.get("nickname", "Jogador"))
	var skin: Dictionary = data.get("skin", {}) if data.get("skin") is Dictionary else {}
	if skin != _skin or _skin.is_empty():
		_skin = skin.duplicate()
		_sprite.set_network_skin(skin)

func _process(delta: float) -> void:
	if not _initialized:
		return
	var movement := _target - global_position
	global_position = global_position.lerp(_target, 1.0 - exp(-delta * 18.0))
	_sprite.update_motion(movement.normalized(), movement.length_squared() > 1.0)
