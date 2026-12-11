extends Node

signal skin_changed

const SKIN_PATH := "user://player_skin.cfg"
const MATERIALS := preload("res://scripts/player_material.gd").COLORS
const HORSES := preload("res://scripts/player_horse.gd").TYPES
const ACCESSORIES := preload("res://scripts/player_accessory.gd").CHOICES
const PALETTE := {
	&"cyan": ["Ciano", Color("32ebed")],
	&"amber": ["Âmbar", Color("ffb638")],
	&"lime": ["Lima", Color("a3ed5c")],
	&"violet": ["Violeta", Color("b494ff")],
	&"pink": ["Rosa", Color("ff82b0")],
	&"red": ["Vermelho", Color("ff2424")],
}
const CHASSIS := {&"original": "Original", &"feminine": "Feminino", &"popsul": "Popsul", &"horse": "Cavalo"}
const DEFAULT_SKIN := {&"visor": &"cyan", &"flame": &"cyan", &"chassis": &"original", &"material": &"original", &"horse": &"silver", &"accessory": &"none"}

var player_color: Color = Color.WHITE
var _skin := DEFAULT_SKIN.duplicate()

# Seleção para reabrir a trilha ao retornar da partida.
var story_discipline: StringName
var story_topic: StringName

func _ready() -> void:
	_skin = _load_skin()

func get_skin() -> Dictionary:
	return _skin.duplicate()

func save_skin(selection: Dictionary) -> Error:
	var skin := _validated_skin(selection)
	var config := ConfigFile.new()
	for part in skin:
		config.set_value("skin", String(part), String(skin[part]))
	var temporary_path := SKIN_PATH + ".tmp"
	var error := config.save(temporary_path)
	if error == OK:
		error = DirAccess.rename_absolute(temporary_path, SKIN_PATH)
	if error != OK:
		return error
	_skin = skin
	skin_changed.emit()
	return OK

func _load_skin() -> Dictionary:
	var config := ConfigFile.new()
	if config.load(SKIN_PATH) != OK:
		return DEFAULT_SKIN.duplicate()
	var parts := {}
	for part in DEFAULT_SKIN:
		parts[part] = config.get_value("skin", String(part), DEFAULT_SKIN[part])
	return _validated_skin(parts)

func _validated_skin(selection: Dictionary) -> Dictionary:
	var valid := DEFAULT_SKIN.duplicate()
	for part in DEFAULT_SKIN:
		var value: Variant = selection.get(part)
		if part == &"chassis" and value in ["explorer", &"explorer"]:
			value = &"feminine"
		elif part == &"accessory" and value in ["sentinel", &"sentinel"]:
			value = &"pirate"
		var choices := PALETTE
		if part == &"chassis":
			choices = CHASSIS
		elif part == &"material":
			choices = MATERIALS
		elif part == &"horse":
			choices = HORSES
		elif part == &"accessory":
			choices = ACCESSORIES
		if (value is String or value is StringName) and choices.has(StringName(value)):
			valid[part] = StringName(value)
	return valid
