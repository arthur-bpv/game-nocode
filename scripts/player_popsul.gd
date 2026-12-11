extends RefCounted

const SHEET := preload("res://assets/sprites/popsul.png")
const MATERIAL := preload("res://scripts/player_material.gd")
const CELL_SIZE := 64
# The final cell of the 3×3 sheet is empty. Side motion has one authored stride.
const MOTIONS := {
	&"idle_front": [0], &"walk_front": [1, 0, 2, 0],
	&"idle_side": [3], &"walk_side": [4, 3],
	&"idle_back": [5], &"walk_back": [6, 7],
}
const FRONT_EYES := Rect2i(22, 17, 20, 11)
const SIDE_EYE := Rect2i(37, 16, 8, 12)
const IDLE_CELLS := [0, 3, 5]
const STEP_HOLD := 1.25
const FRONT_STEP_HOLD := 2.4

static func frames_for(visor_id: StringName, material_id: StringName) -> SpriteFrames:
	var tint_material := material_id != MATERIAL.ORIGINAL
	var tint_visor := visor_id != &"cyan"
	var sheet_image := SHEET.get_image() if tint_visor or tint_material else null
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	var textures: Array[Texture2D] = []
	for index in 8:
		var origin := Vector2i(index % 3, floori(index / 3.0)) * CELL_SIZE
		var region := Rect2i(origin, Vector2i.ONE * CELL_SIZE)
		if tint_material or (tint_visor and index < 5):
			var image := sheet_image.get_region(region)
			if tint_material:
				_tint_suit(image, MATERIAL.COLORS[material_id][1])
			if tint_visor and index < 5:
				var color: Color = PlayerData.PALETTE[visor_id][1]
				_tint_eyes(image, FRONT_EYES if index < 3 else SIDE_EYE, color)
			textures.append(ImageTexture.create_from_image(image))
		else:
			var tile := AtlasTexture.new()
			tile.atlas = SHEET
			tile.region = Rect2(region)
			textures.append(tile)
	for animation in MOTIONS:
		frames.add_animation(animation)
		frames.set_animation_speed(animation, 6.0 if animation == &"walk_side" else 9.0)
		frames.set_animation_loop(animation, MOTIONS[animation].size() > 1)
		# De costas, cada passo também ocupa o tempo da pose neutra omitida.
		var step_duration := STEP_HOLD * (2.0 if animation == &"walk_back" else 1.0)
		if animation == &"walk_front":
			step_duration = FRONT_STEP_HOLD
		for index in MOTIONS[animation]:
			var duration := 1.0 if index in IDLE_CELLS else step_duration
			frames.add_frame(animation, textures[index], duration)
	return frames

static func animation_for(direction: Vector2, moving: bool) -> StringName:
	if direction.x != 0.0:
		return &"walk_side" if moving else &"idle_side"
	if direction.y < 0.0:
		return &"walk_back" if moving else &"idle_back"
	return &"walk_front" if moving else &"idle_front"

static func _tint_eyes(image: Image, bounds: Rect2i, color: Color) -> void:
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.b > pixel.r + 0.18 and pixel.g > pixel.r + 0.09:
				var glow := color.darkened(1.0 - pixel.b)
				image.set_pixel(x, y, Color(glow, pixel.a))

static func _tint_suit(image: Image, color: Color) -> void:
	# A armadura azul fica abaixo do rosto. Os tons rosados do cabelo e os contornos escuros ficam intactos.
	for y in range(29, image.get_height()):
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.b >= pixel.r and pixel.g >= pixel.r and pixel.get_luminance() > 0.10:
				image.set_pixel(x, y, MATERIAL.shade(pixel, color))
