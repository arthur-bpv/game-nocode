extends RefCounted

const BASE_FRAMES := preload("res://scenes/player/player_frames.tres")
const ANDROIDA_SHEET := preload("res://assets/sprites/Androida.png")
const POPSUL := preload("res://scripts/player_popsul.gd")
const HORSE := preload("res://scripts/player_horse.gd")
const MATERIAL := preload("res://scripts/player_material.gd")
const ACCESSORY := preload("res://scripts/player_accessory.gd")
const ANIMATION := &"default"
const THRUSTER_TOP := 46
const CYAN_INK := 0x00ffff
const FLAME_HIGHLIGHT := 0x94ffff
const FLAME_CORE := 0xffffff
const SHELL_INKS := [0x333333, 0x474747, 0x5c5c5c, 0x7c7c7c, 0xc7c7c7]
const ORIGINAL_ANTENNA_TINT := Color("242424")

static func frames_for(skin: Dictionary) -> SpriteFrames:
	var frames := _chassis_frames_for(skin)
	var id: StringName = skin.get(&"accessory", ACCESSORY.NONE)
	if id == ACCESSORY.NONE:
		return frames
	var tint := Color.TRANSPARENT
	var visor_id: StringName = skin[&"visor"]
	var material_id: StringName = skin.get(&"material", MATERIAL.ORIGINAL)
	if id == &"horns" and visor_id != &"cyan":
		tint = PlayerData.PALETTE[visor_id][1]
	elif id == &"antennae" and material_id != &"titanium":
		tint = ORIGINAL_ANTENNA_TINT if material_id == MATERIAL.ORIGINAL else MATERIAL.COLORS[material_id][1]
	var horse_index := maxi(0, HORSE.TYPES.keys().find(skin.get(&"horse", HORSE.DEFAULT_TYPE)))
	return ACCESSORY.apply(frames, id, skin[&"chassis"], horse_index, tint)

static func _chassis_frames_for(skin: Dictionary) -> SpriteFrames:
	if skin[&"chassis"] == &"horse":
		return HORSE.frames_for(skin.get(&"horse", HORSE.DEFAULT_TYPE))
	var material_id: StringName = skin.get(&"material", MATERIAL.ORIGINAL)
	if skin[&"chassis"] == &"popsul":
		return POPSUL.frames_for(skin[&"visor"], material_id)
	var feminine: bool = skin[&"chassis"] == &"feminine"
	var recolor: bool = skin[&"visor"] != &"cyan" or skin[&"flame"] != &"cyan" or material_id != MATERIAL.ORIGINAL
	if not feminine and not recolor:
		return BASE_FRAMES
	var frames := BASE_FRAMES.duplicate() as SpriteFrames
	var atlas := ANDROIDA_SHEET if feminine else (BASE_FRAMES.get_frame_texture(ANIMATION, 0) as AtlasTexture).atlas
	var source := atlas.get_image() if recolor else null
	for index in frames.get_frame_count(ANIMATION):
		var original := BASE_FRAMES.get_frame_texture(ANIMATION, index) as AtlasTexture
		var texture: Texture2D
		if source == null:
			var tile := original.duplicate() as AtlasTexture
			tile.atlas = atlas
			texture = tile
		else:
			var frame := source.get_region(Rect2i(original.region))
			_apply_colors(frame, skin, material_id)
			texture = ImageTexture.create_from_image(frame)
		frames.set_frame(ANIMATION, index, texture, BASE_FRAMES.get_frame_duration(ANIMATION, index))
	return frames

static func _apply_colors(frame: Image, skin: Dictionary, material_id: StringName) -> void:
	var visor: Color = PlayerData.PALETTE[skin[&"visor"]][1]
	var flame: Color = PlayerData.PALETTE[skin[&"flame"]][1]
	var tint_visor: bool = skin[&"visor"] != &"cyan"
	var tint_flame: bool = skin[&"flame"] != &"cyan"
	var tint_shell := material_id != MATERIAL.ORIGINAL
	var material: Color = MATERIAL.COLORS[material_id][1]
	var highlight := flame.lerp(Color.WHITE, 0.55)
	var core := flame.lerp(Color.WHITE, 0.82)
	for y in frame.get_height():
		var thruster := y >= THRUSTER_TOP
		var tint_light := tint_flame if thruster else tint_visor
		if not tint_light and not tint_shell:
			continue
		for x in frame.get_width():
			var pixel := frame.get_pixel(x, y)
			if pixel.a == 0.0:
				continue
			# A cor exata separa os tons da chama dos cinzas do bocal.
			var ink := pixel.to_rgba32() >> 8
			if tint_shell and ink in SHELL_INKS:
				frame.set_pixel(x, y, MATERIAL.shade(pixel, material))
			elif tint_light and ink == CYAN_INK:
				frame.set_pixel(x, y, Color(flame if thruster else visor, pixel.a))
			elif thruster and tint_flame and ink == FLAME_HIGHLIGHT:
				frame.set_pixel(x, y, Color(highlight, pixel.a))
			elif thruster and tint_flame and ink == FLAME_CORE:
				frame.set_pixel(x, y, Color(core, pixel.a))
