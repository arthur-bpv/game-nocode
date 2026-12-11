extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var data := root.get_node("PlayerData")
	var renderer := load("res://scripts/player_skin.gd") as GDScript
	var default_skin: Dictionary = data.DEFAULT_SKIN.duplicate()
	assert(data.get_skin() == default_skin)
	_check_android_palettes(renderer)
	var profile: Control = (load("res://scripts/ui/player_profile.gd") as GDScript).new()
	root.add_child(profile)
	profile.open()
	_button(profile, "CustomizeCharacter").pressed.emit()
	await process_frame
	await process_frame
	var editor := profile.find_child("PlayerCustomizer", true, false)
	var preview := editor.find_child("SkinPreview", true, false) as AnimatedSprite2D
	assert(editor.visible and preview.is_playing())
	assert(preview.position.is_equal_approx((preview.get_parent() as Control).size * 0.5))
	var save := _button(editor, "SaveSkin")
	assert(save.disabled)
	var standard := _frame_image(renderer.BASE_FRAMES, 0)
	_button(editor, "visor_amber").pressed.emit()
	assert(not _button(editor, "visor_cyan").button_pressed)
	var tinted_visor := _frame_image(preview.sprite_frames, 0)
	assert(tinted_visor.get_pixel(24, 10).r > tinted_visor.get_pixel(24, 10).b)
	assert(tinted_visor.get_pixel(30, 58) == standard.get_pixel(30, 58))
	_button(editor, "flame_violet").pressed.emit()
	var tinted_flame := _frame_image(preview.sprite_frames, 0)
	assert(tinted_flame.get_pixel(30, 58) != standard.get_pixel(30, 58))
	assert(tinted_flame.get_pixel(24, 10) == tinted_visor.get_pixel(24, 10))
	assert(editor.find_child("chassis_armored", true, false) == null)
	var old_skin: Dictionary = data._validated_skin({&"chassis": "armored", &"material": "steel_blue"})
	assert(old_skin[&"chassis"] == &"original" and old_skin[&"material"] == &"steel_blue")
	assert(data.get_skin() == default_skin and not save.disabled)
	profile.go_back()
	_button(profile, "CustomizeCharacter").pressed.emit()
	assert(save.disabled and preview.sprite_frames == renderer.BASE_FRAMES)

	var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(player)
	var sprite := player.get_node("Player/AnimatedSprite2D") as AnimatedSprite2D
	_button(editor, "visor_amber").pressed.emit()
	_button(editor, "flame_violet").pressed.emit()
	var feminine_button := _button(editor, "chassis_feminine")
	assert(feminine_button.text == "Feminino")
	feminine_button.pressed.emit()
	var feminine := _frame_image(preview.sprite_frames, 0)
	var androida_sheet: Texture2D = renderer.ANDROIDA_SHEET
	var source := androida_sheet.get_image().get_region(Rect2i(0, 0, 64, 64))
	assert(feminine.get_used_rect() == source.get_used_rect())
	_button(editor, "material_copper").pressed.emit()
	var copper := _frame_image(preview.sprite_frames, 0)
	assert(copper.get_data() != feminine.get_data() and copper.get_used_rect() == feminine.get_used_rect())
	for y in source.get_height():
		for x in source.get_width():
			if source.get_pixel(x, y).to_rgba32() >> 8 in [0x00ffff, 0x94ffff, 0xffffff]:
				assert(copper.get_pixel(x, y) == feminine.get_pixel(x, y))
	save.pressed.emit()
	var saved := {&"visor": &"amber", &"flame": &"violet", &"chassis": &"feminine", &"material": &"copper", &"horse": &"silver", &"accessory": &"none"}
	assert(data.get_skin() == saved)
	assert(sprite.scale == Vector2.ONE)
	assert(sprite.is_playing() and sprite.sprite_frames.get_frame_count(&"default") == 4)
	for index in 4:
		assert(_frame_image(sprite.sprite_frames, index).get_data() == _frame_image(preview.sprite_frames, index).get_data())
	var reloaded: Node = data.get_script().new()
	root.add_child(reloaded)
	assert(reloaded.get_skin() == saved)
	assert(reloaded._validated_skin({&"chassis": "explorer"})[&"chassis"] == &"feminine")
	assert(reloaded._validated_skin({&"chassis": "explorer"})[&"material"] == &"original")
	profile.go_back()
	profile.open()
	_button(profile, "CustomizeCharacter").pressed.emit()
	assert(feminine_button.button_pressed)
	assert(_button(editor, "material_copper").button_pressed)
	_button(editor, "ResetSkinDraft").pressed.emit()
	assert(not feminine_button.button_pressed)
	assert(data.get_skin() == saved)
	save.pressed.emit()
	assert(data.get_skin() == default_skin and sprite.sprite_frames == renderer.BASE_FRAMES)
	await _check_popsul(editor, preview, sprite, data)
	_check_horse(editor, preview, sprite, data, renderer.HORSE)
	_check_accessories(editor, preview, sprite, data, renderer)
	_check_accessory_motion(renderer, default_skin)
	_check_accessory_colors(renderer, default_skin)
	_check_head_coverage(renderer, default_skin, &"eclipse")
	_check_head_coverage(renderer, default_skin, &"fox_mask")
	_check_popsul_accessory_directions(renderer, default_skin)
	reloaded.queue_free()
	player.queue_free()
	profile.queue_free()
	await create_timer(0.3).timeout
	print("Player skin checks passed.")
	quit()

func _check_android_palettes(renderer: GDScript) -> void:
	for chassis: StringName in [&"original", &"feminine"]:
		var plain: SpriteFrames = renderer.frames_for({&"chassis": chassis, &"visor": &"cyan", &"flame": &"cyan"})
		var tinted: SpriteFrames = renderer.frames_for({&"chassis": chassis, &"visor": &"amber", &"flame": &"violet"})
		assert(plain.get_frame_count(&"default") == 4 and tinted.get_frame_count(&"default") == 4)
		for index in 4:
			var source := _frame_image(plain, index)
			var output := _frame_image(tinted, index)
			assert(output.get_size() == source.get_size() and output.get_used_rect() == source.get_used_rect())
			var flame_edge_seen := false
			for y in source.get_height():
				for x in source.get_width():
					var pixel := source.get_pixel(x, y)
					var result := output.get_pixel(x, y)
					assert(pixel.a == result.a)
					var ink := pixel.to_rgba32() >> 8
					if pixel.a > 0.0 and ink == 0x00ffff and y < 46:
						assert(result.r > result.b)
					elif pixel.a > 0.0 and y >= 46 and ink in [0x00ffff, 0x94ffff, 0xffffff]:
						assert(result.b > result.g and result != pixel)
						flame_edge_seen = flame_edge_seen or (ink == 0x00ffff and y <= 53)
					else:
						assert(result == pixel)
			assert(flame_edge_seen)

func _check_popsul(editor: Node, preview: AnimatedSprite2D, sprite: AnimatedSprite2D, data: Node) -> void:
	_button(editor, "flame_lime").pressed.emit()
	_button(editor, "chassis_popsul").pressed.emit()
	var flame_options := editor.find_child("flameOptions", true, false) as Control
	assert(not flame_options.visible and preview.animation == &"walk_front")
	_check_walk_frames(preview.sprite_frames)
	var original_face := _frame_image(preview.sprite_frames, 0, &"idle_front")
	_button(editor, "visor_amber").pressed.emit()
	var tinted_face := _frame_image(preview.sprite_frames, 0, &"idle_front")
	assert(tinted_face.get_pixel(26, 21) != original_face.get_pixel(26, 21))
	assert(tinted_face.get_pixel(32, 8) == original_face.get_pixel(32, 8))
	_button(editor, "material_titanium").pressed.emit()
	var titanium := _frame_image(preview.sprite_frames, 0, &"idle_front")
	assert(titanium.get_data() != tinted_face.get_data() and titanium.get_used_rect() == tinted_face.get_used_rect())
	var head_area := Rect2i(0, 0, 64, 29)
	assert(titanium.get_region(head_area).get_data() == tinted_face.get_region(head_area).get_data())
	var directions := editor.find_child("SkinPreviewDirection", true, false) as OptionButton
	directions.select(3)
	directions.item_selected.emit(3)
	assert(preview.flip_h and preview.animation == &"walk_side")
	var walking := editor.find_child("SkinPreviewWalking", true, false) as CheckButton
	walking.button_pressed = false
	assert(preview.animation == &"idle_side")
	assert(is_zero_approx(preview.offset.y))
	_button(editor, "SaveSkin").pressed.emit()
	assert(data.get_skin()[&"chassis"] == &"popsul" and data.get_skin()[&"flame"] == &"lime")
	assert(data.get_skin()[&"material"] == &"titanium")
	assert(sprite.animation == &"idle_front" and sprite.scale == Vector2.ONE)
	var original_position := sprite.position

	for spec in [
		[&"move_left", &"walk_side", &"idle_side", true],
		[&"move_right", &"walk_side", &"idle_side", false],
		[&"move_up", &"walk_back", &"idle_back", false],
		[&"move_down", &"walk_front", &"idle_front", false],
	]:
		Input.action_press(spec[0])
		await physics_frame
		await physics_frame
		assert(sprite.animation == spec[1] and sprite.flip_h == spec[3])
		assert(sprite.sprite_frames.get_frame_count(spec[1]) >= 2)
		assert(is_zero_approx(sprite.offset.y) and sprite.position == original_position)
		Input.action_release(spec[0])
		await physics_frame
		await physics_frame
		assert(sprite.animation == spec[2] and sprite.flip_h == spec[3])
		assert(sprite.sprite_frames.get_frame_count(spec[2]) == 1)
	_button(editor, "chassis_original").pressed.emit()
	assert(flame_options.visible and _button(editor, "flame_lime").button_pressed)
	_button(editor, "ResetSkinDraft").pressed.emit()
	_button(editor, "SaveSkin").pressed.emit()
	assert(sprite.animation == &"default" and sprite.is_playing() and not sprite.flip_h)

func _check_horse(editor: Node, preview: AnimatedSprite2D, sprite: AnimatedSprite2D, data: Node, horse: GDScript) -> void:
	_button(editor, "chassis_horse").pressed.emit()
	var options := editor.find_child("horseOptions", true, false) as Control
	var grid := options.get_child(1) as GridContainer
	assert(grid.columns == 8 and grid.get_child_count() == 16)
	assert(options.visible and not editor.find_child("materialOptions", true, false).visible)
	assert(not editor.find_child("visorOptions", true, false).visible)
	assert(not editor.find_child("flameOptions", true, false).visible)
	assert(horse.SHEET.get_size() == Vector2(256, 256) and horse.TYPES.size() == 16)
	for index in horse.TYPES.size():
		var id: StringName = horse.TYPES.keys()[index]
		var tile := _button(options, "horse_%s" % id).icon as AtlasTexture
		assert(tile.atlas == horse.SHEET and tile.region.position == Vector2(index % 4, index >> 2) * 64)
		assert(tile.get_image().get_used_rect().has_area())
	_button(options, "horse_winged").pressed.emit()
	assert(preview.sprite_frames.get_frame_count(&"default") == 1)
	editor._process(0.04)
	assert(is_zero_approx(preview.rotation))
	editor._process(0.05)
	assert(is_equal_approx(preview.rotation, TAU / 6.0))
	editor._process(0.42)
	assert(is_zero_approx(preview.rotation))
	assert(preview.frame == 0 and not preview.is_playing())
	_button(editor, "SaveSkin").pressed.emit()
	assert(data.get_skin()[&"chassis"] == &"horse" and data.get_skin()[&"horse"] == &"winged")
	assert(sprite.sprite_frames.get_frame_texture(&"default", 0).region == horse.texture_for(&"winged").region)
	var reloaded: Node = data.get_script().new()
	root.add_child(reloaded)
	assert(reloaded.get_skin()[&"horse"] == &"winged")
	reloaded.queue_free()
	var body := sprite.get_parent() as CharacterBody2D
	var body_angle := body.rotation
	assert(sprite.is_processing() and not sprite.is_playing())
	sprite._process(0.4)
	assert(not is_zero_approx(sprite.rotation) and body.rotation == body_angle)
	sprite.update_motion(Vector2.LEFT, true)
	assert(not sprite.flip_h and sprite.frame == 0)
	_button(editor, "chassis_original").pressed.emit()
	assert(not options.visible and is_zero_approx(preview.rotation))
	_button(editor, "SaveSkin").pressed.emit()
	assert(is_zero_approx(sprite.rotation) and not sprite.is_processing() and sprite.is_playing())
	assert(data.get_skin()[&"horse"] == &"winged")
	_button(editor, "ResetSkinDraft").pressed.emit()
	_button(editor, "SaveSkin").pressed.emit()

func _check_accessories(editor: Node, preview: AnimatedSprite2D, sprite: AnimatedSprite2D, data: Node, renderer: GDScript) -> void:
	var tabs := editor.find_child("SkinTabs", true, false) as TabBar
	var options := editor.find_child("accessoryOptions", true, false) as Control
	assert(not options.is_visible_in_tree())
	tabs.current_tab = 1
	assert(options.is_visible_in_tree())
	assert(not editor.find_child("chassisOptions", true, false).is_visible_in_tree())
	assert(data.ACCESSORIES.size() == 13)
	var accessory_grid := options.get_node("AccessoryGrid") as GridContainer
	assert(accessory_grid.columns == 2 and accessory_grid.get_child_count() == 12)
	assert(_button(options, "accessory_none").get_parent() == options)
	assert(_button(options, "accessory_fox_mask").text == "Máscara de raposa gulosa parça")
	assert(data._validated_skin({&"accessory": &"sentinel"})[&"accessory"] == &"pirate")
	var horns := _button(options, "accessory_horns").icon
	var horn_pixels := horns.get_image().get_data()
	var side_skin: Dictionary = data.DEFAULT_SKIN.duplicate()
	side_skin[&"chassis"] = &"popsul"
	side_skin[&"accessory"] = &"horns"
	renderer.frames_for(side_skin)
	assert(horns.get_image().get_data() == horn_pixels)
	for id in data.ACCESSORIES:
		if id != &"none":
			var button := _button(options, "accessory_%s" % id)
			assert(button.icon.get_image().get_used_rect().has_area())
			button.pressed.emit()
			assert(preview.sprite_frames.get_frame_texture(&"default", 0).get_size() == Vector2(96, 96))
	_button(options, "accessory_cowboy").pressed.emit()
	_button(editor, "SaveSkin").pressed.emit()
	assert(data.get_skin()[&"accessory"] == &"cowboy")
	assert(_frame_image(preview.sprite_frames, 0).get_data() == _frame_image(sprite.sprite_frames, 0).get_data())
	var reloaded: Node = data.get_script().new()
	root.add_child(reloaded)
	assert(reloaded.get_skin()[&"accessory"] == &"cowboy")
	assert(reloaded._validated_skin({})[&"accessory"] == &"none")
	reloaded.queue_free()
	tabs.current_tab = 0
	_button(editor, "chassis_popsul").pressed.emit()
	assert(preview.sprite_frames.has_animation(&"walk_back"))
	tabs.current_tab = 1
	_button(options, "accessory_shades").pressed.emit()
	assert(preview.sprite_frames.get_frame_texture(&"walk_side", 0).get_size() == Vector2(96, 96))
	assert(preview.sprite_frames.get_frame_texture(&"walk_back", 0).get_size() == Vector2(64, 64))
	tabs.current_tab = 0
	_button(editor, "chassis_horse").pressed.emit()
	tabs.current_tab = 1
	editor._process(0.1)
	assert(not is_zero_approx(preview.rotation))
	_button(editor, "ResetSkinDraft").pressed.emit()
	_button(editor, "SaveSkin").pressed.emit()
	assert(data.get_skin() == data.DEFAULT_SKIN and preview.sprite_frames == renderer.BASE_FRAMES)

func _check_accessory_motion(renderer: GDScript, default_skin: Dictionary) -> void:
	for spec in [
		[&"original", &"default", 0, 2, 2],
		[&"feminine", &"default", 0, 2, 1],
		[&"popsul", &"walk_front", 0, 1, 1],
		[&"popsul", &"walk_side", 0, 1, -1],
	]:
		var skin := default_skin.duplicate()
		skin[&"chassis"] = spec[0]
		var base: SpriteFrames = renderer.frames_for(skin)
		skin[&"accessory"] = &"cowboy"
		var wearing: SpriteFrames = renderer.frames_for(skin)
		var first := _frame_image(wearing, spec[2], spec[1]).get_used_rect()
		var second := _frame_image(wearing, spec[3], spec[1]).get_used_rect()
		assert(second.position.y - first.position.y == spec[4])
		assert(wearing.get_frame_duration(spec[1], spec[2]) == base.get_frame_duration(spec[1], spec[2]))

func _check_accessory_colors(renderer: GDScript, default_skin: Dictionary) -> void:
	# Esta faixa fica à esquerda da cabeça e só contém pixels do acessório.
	var strip := Rect2i(26, 12, 8, 35)
	for id in [&"horns", &"antennae"]:
		var skin := default_skin.duplicate()
		skin[&"accessory"] = id
		var original := _frame_image(renderer.frames_for(skin), 0).get_region(strip)
		assert(original.get_used_rect().has_area())
		var other_part: StringName = &"material" if id == &"horns" else &"visor"
		skin[other_part] = &"copper" if id == &"horns" else &"red"
		assert(_frame_image(renderer.frames_for(skin), 0).get_region(strip).get_data() == original.get_data())
		skin[&"visor"] = &"red"
		skin[&"material"] = &"copper"
		var recolored := _frame_image(renderer.frames_for(skin), 0).get_region(strip)
		assert(recolored.get_data() != original.get_data())
		assert(recolored.get_used_rect() == original.get_used_rect())
		if id == &"antennae":
			skin[&"material"] = &"titanium"
			var titanium := _frame_image(renderer.frames_for(skin), 0).get_pixel(28, 30)
			var source: Image = renderer.ACCESSORY.texture_for(id).get_image()
			assert(titanium == source.get_pixel(1, 13))
			assert(original.get_pixel(2, 18).get_luminance() < titanium.get_luminance())

func _check_head_coverage(renderer: GDScript, default_skin: Dictionary, accessory: StringName) -> void:
	for chassis in [&"original", &"feminine", &"popsul"]:
		var skin := default_skin.duplicate()
		skin[&"chassis"] = chassis
		skin[&"accessory"] = accessory
		var cyan: SpriteFrames = renderer.frames_for(skin)
		skin[&"visor"] = &"red"
		var red: SpriteFrames = renderer.frames_for(skin)
		for animation in cyan.get_animation_names():
			for index in cyan.get_frame_count(animation):
				assert(_frame_image(cyan, index, animation).get_data() == _frame_image(red, index, animation).get_data())

func _check_popsul_accessory_directions(renderer: GDScript, default_skin: Dictionary) -> void:
	var skin := default_skin.duplicate()
	skin[&"chassis"] = &"popsul"
	var base: SpriteFrames = renderer.frames_for(skin)
	var profile := _frame_image(base, 0, &"walk_side")
	var far_side := Rect2i(34, 0, 30, 32)
	for id in [&"horns", &"antennae"]:
		skin[&"accessory"] = id
		var equipped := _frame_image(renderer.frames_for(skin), 0, &"walk_side")
		assert(equipped.get_region(Rect2i(far_side.position + Vector2i(16, 16), far_side.size)).get_data() == profile.get_region(far_side).get_data())
	skin[&"accessory"] = &"hair"
	var blond_frames: SpriteFrames = renderer.frames_for(skin)
	var body := Rect2i(0, 31, 64, 33)
	for animation in base.get_animation_names():
		for index in base.get_frame_count(animation):
			var plain := _frame_image(base, index, animation)
			var blond := _frame_image(blond_frames, index, animation)
			assert(blond.get_used_rect() == plain.get_used_rect() and blond.get_data() != plain.get_data())
			assert(blond.get_region(body).get_data() == plain.get_region(body).get_data())
	var head := Rect2i(32, 20, 32, 21)
	for id in [&"eclipse", &"solar", &"fox_mask"]:
		skin[&"accessory"] = id
		var helmet: SpriteFrames = renderer.frames_for(skin)
		var front := _frame_image(helmet, 0, &"idle_front").get_region(head).get_data()
		var side := _frame_image(helmet, 0, &"idle_side").get_region(head).get_data()
		var back := _frame_image(helmet, 0, &"idle_back").get_region(head).get_data()
		assert(front != side and side != back and front != back)

func _check_walk_frames(frames: SpriteFrames) -> void:
	var front_idle := frames.get_frame_texture(&"idle_front", 0)
	assert(frames.get_frame_count(&"walk_front") == 4)
	for index in 4:
		var is_idle := index % 2 == 1
		assert((frames.get_frame_texture(&"walk_front", index) == front_idle) == is_idle)
		assert(is_equal_approx(frames.get_frame_duration(&"walk_front", index), 1.0 if is_idle else 2.4))
	assert(frames.get_frame_count(&"walk_side") == 2)
	assert(frames.get_frame_texture(&"walk_side", 0) != frames.get_frame_texture(&"idle_side", 0))
	assert(frames.get_frame_texture(&"walk_side", 1) == frames.get_frame_texture(&"idle_side", 0))
	assert(is_equal_approx(frames.get_frame_duration(&"walk_side", 0), 1.25))
	assert(is_equal_approx(frames.get_frame_duration(&"walk_side", 1), 1.0))
	assert(frames.get_frame_count(&"walk_back") == 2)
	for index in 2:
		assert(frames.get_frame_texture(&"walk_back", index) != frames.get_frame_texture(&"idle_back", 0))
		assert(is_equal_approx(frames.get_frame_duration(&"walk_back", index), 2.5))

func _button(parent: Node, name: String) -> Button:
	return parent.find_child(name, true, false) as Button

func _frame_image(frames: SpriteFrames, index: int, animation := &"default") -> Image:
	var texture := frames.get_frame_texture(animation, index)
	if texture is AtlasTexture:
		return texture.atlas.get_image().get_region(Rect2i(texture.region))
	return texture.get_image()
