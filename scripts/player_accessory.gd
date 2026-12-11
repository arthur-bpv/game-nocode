extends RefCounted

const NONE := &"none"
const CHOICES := {
	NONE: "Sem acessório",
	&"horns": "Chifres de liga",
	&"antennae": "Antenas indutoras multiespectrais",
	&"cowboy": "Chapéu de cowboy",
	&"shades": "Óculos escuros",
	&"fedora": "Fedora",
	&"bow": "Lacinho",
	&"tiara": "Tiara",
	&"hair": "Cabelo ondulado",
	&"eclipse": "Capacete Eclipse",
	&"solar": "Capacete Solar",
	&"pirate": "Chapéu de pirata",
	&"fox_mask": "Máscara de raposa gulosa parça",
}

const SHEET := preload("res://assets/sprites/player_accessories.png")
const PIRATE_SHEET := preload("res://assets/sprites/player_pirate_fox.png")
const HORN := preload("res://assets/sprites/player_horn.png")
const ANTENNA := preload("res://assets/sprites/player_antenna.png")
const RAFFOX_SIDE := preload("res://assets/sprites/player_raffox_side.png")
const RAFFOX_BACK := preload("res://assets/sprites/player_raffox_directions.png")
const FULL_HELMETS := {
	&"eclipse": [preload("res://assets/sprites/player_eclipse_helmet.png"), preload("res://assets/sprites/player_eclipse_directions.png")],
	&"solar": [preload("res://assets/sprites/player_solar_helmet.png"), preload("res://assets/sprites/player_solar_directions.png")],
	&"fox_mask": [preload("res://assets/sprites/player_raffox.png")],
}
const MATERIAL := preload("res://scripts/player_material.gd")
const COLUMNS := 4
const SIZE := Vector2i(32, 28)
const ATLAS_CELLS := {&"cowboy": 0, &"shades": 1, &"fedora": 2, &"bow": 3, &"tiara": 4, &"hair": 5}
const SIDE_SHADES_CELL := 6
const HEAD_ORIGIN := Vector2i(16, 13)
const HORN_INSET := 3
const HORN_ORIGIN := Vector2i(25 - HORN_INSET, 8)
const ANTENNA_PAIR_WIDTH := 42
const ANTENNA_ORIGIN := Vector2i(21, 2)
const POPSUL_HAIR_INKS := {
	0x614a66: Color("69442e"), 0x694c6d: Color("71492f"), 0x715c78: Color("7b5533"),
	0x734c6e: Color("7e5130"), 0x846886: Color("916439"),
	0x795778: Color("805633"), 0x865e80: Color("906136"), 0x8e6688: Color("9a6a3b"),
	0x966796: Color("a5723e"), 0x987594: Color("ad7942"), 0x9b6e90: Color("ad7942"),
	0xa47a9b: Color("c5934d"), 0xa784a0: Color("c99751"), 0xb48aaa: Color("d4a259"),
	0xb491ad: Color("d9a95e"), 0xb495a7: Color("dcaa61"), 0xbfa0b7: Color("e2b466"),
	0xc0a9ba: Color("e7ba6b"), 0xc298b6: Color("e2b466"), 0xcaa6be: Color("ecc074"),
	0xd2a5c2: Color("ebbd73"), 0xd8adc6: Color("f1c87c"),
	0xa290a5: Color("cfaa71"), 0xce9dc2: Color("e7b76a"),
	0xdcb6cf: Color("f6d184"), 0xedc4df: Color("fbdb97"), 0xf3cde6: Color("ffe3a6"),
	0xefd1e3: Color("ffebb4"),
}
const PADDING := Vector2i(16, 16)
const HEAD_TOP_MARGIN := 2
const HEAD_Y_OFFSETS := {
	&"shades": {&"original": 3, &"feminine": 1},
	&"hair": {&"original": 4, &"feminine": 3, &"popsul": 5},
}
const HEAD_HEIGHTS := {&"original": 23, &"feminine": 22, &"popsul": 28}

# Na mesma ordem dos tipos na folha de cavalos.
const HORSE_HEADS := [Vector2i(46, 11), Vector2i(48, 10), Vector2i(47, 10), Vector2i(48, 12),
	Vector2i(45, 10), Vector2i(47, 12), Vector2i(49, 10), Vector2i(50, 15),
	Vector2i(48, 12), Vector2i(48, 12), Vector2i(49, 11), Vector2i(49, 13),
	Vector2i(49, 12), Vector2i(49, 10), Vector2i(47, 12), Vector2i(44, 14)]

static var _horn_pair: ImageTexture
static var _antenna_pair: ImageTexture

static func texture_for(id: StringName) -> Texture2D:
	if id == &"horns":
		return _horn_texture()
	if id == &"antennae":
		return _antenna_texture()
	if FULL_HELMETS.has(id):
		return FULL_HELMETS[id][0]
	var tile := AtlasTexture.new()
	if id == &"pirate":
		tile.atlas = PIRATE_SHEET
		tile.region = Rect2(0, 0, 32, 32)
	else:
		tile.atlas = SHEET
		tile.region = Rect2(_cell_region(ATLAS_CELLS[id]))
	tile.filter_clip = true
	return tile

static func apply(frames: SpriteFrames, id: StringName, chassis: StringName, horse_index: int, tint: Color) -> SpriteFrames:
	if id == NONE or not CHOICES.has(id):
		return frames
	var result := frames.duplicate() as SpriteFrames
	var artwork := SHEET.get_image()
	var horse := chassis == &"horse"
	var horns := id == &"horns"
	var antennae := id == &"antennae"
	var helmet_assets: Array = FULL_HELMETS.get(id, [])
	var full_helmet := not helmet_assets.is_empty()
	var origin := HORN_ORIGIN if horns else HEAD_ORIGIN
	if id == &"pirate":
		origin = Vector2i(16, 16)
	var custom_art: Image
	if horns:
		custom_art = _horn_texture().get_image()
	elif antennae:
		custom_art = _antenna_texture().get_image()
		origin = ANTENNA_ORIGIN
	elif full_helmet:
		var helmet: Image = helmet_assets[0].get_image()
		custom_art = helmet.get_region(helmet.get_used_rect())
		origin = Vector2i(roundi(custom_art.get_width() * 0.5), 8)
	if custom_art != null and tint.a > 0.0:
		custom_art = custom_art.duplicate() as Image
		_tint_pair(custom_art, tint, horns)
	var head_y_offset: int = HEAD_Y_OFFSETS.get(id, {}).get(chassis, 0)
	for animation in frames.get_animation_names():
		var back := animation.ends_with("_back")
		if back and id == &"shades":
			continue
		var popsul_side := chassis == &"popsul" and animation.ends_with("_side")
		var side := horse or popsul_side
		if chassis == &"popsul" and id == &"hair":
			_apply_popsul_hair(frames, result, animation)
			continue
		var overlay: Image
		if id == &"pirate":
			var view := 2 if back else int(side)
			overlay = PIRATE_SHEET.get_image().get_region(Rect2i(view * 32, 0, 32, 32))
		elif full_helmet and (popsul_side or back):
			var direction_cell: Image
			if id == &"fox_mask":
				direction_cell = (RAFFOX_BACK if back else RAFFOX_SIDE).get_image()
			else:
				var directions: Image = helmet_assets[1].get_image()
				direction_cell = directions.get_region(Rect2i(32 if back else 0, 0, 32, 32))
			overlay = direction_cell.get_region(direction_cell.get_used_rect())
		elif custom_art != null:
			overlay = custom_art.duplicate() as Image
		else:
			var cell: int = SIDE_SHADES_CELL if side and id == &"shades" else ATLAS_CELLS[id]
			overlay = artwork.get_region(_cell_region(cell))
		var full_size := overlay.get_size()
		var overlay_size := full_size
		if horse:
			overlay_size = Vector2i(21, 10) if horns else Vector2i(19, 18)
			if antennae:
				overlay_size = Vector2i(22, 16)
		elif side:
			overlay_size.x = 34 if horns else 25
			if antennae:
				overlay_size.x = 33
		if full_helmet:
			overlay_size = Vector2i(22, 24) if horse else Vector2i(30, 32)
			if popsul_side:
				overlay_size.x = 27
		if overlay_size != full_size:
			overlay.resize(overlay_size.x, overlay_size.y, Image.INTERPOLATE_NEAREST)
		var anchor := origin * overlay_size / full_size
		if full_helmet and (popsul_side or back):
			anchor.x = roundi(overlay_size.x * 0.5)
		if popsul_side and (horns or antennae):
			# O perfil do Popsul olha para a direita e já é espelhado pelo AnimatedSprite2D.
			overlay.fill_rect(Rect2i(anchor.x, 0, overlay_size.x - anchor.x, overlay_size.y), Color.TRANSPARENT)
		for index in frames.get_frame_count(animation):
			var source := _frame_image(frames.get_frame_texture(animation, index))
			# Nos três robôs, o primeiro pixel opaco acompanha o topo da cabeça.
			var head := Vector2i(34 if side else 32, source.get_used_rect().position.y + HEAD_TOP_MARGIN)
			head.y += head_y_offset
			if horse:
				head = HORSE_HEADS[horse_index]
			var canvas_size := source.get_size() + PADDING * 2
			var canvas := Image.create_empty(canvas_size.x, canvas_size.y, false, Image.FORMAT_RGBA8)
			canvas.blit_rect(source, Rect2i(Vector2i.ZERO, source.get_size()), PADDING)
			var overlay_position := PADDING + head - anchor
			if full_helmet and horse:
				var neck_x := head.x - 9
				var head_area := Rect2i(neck_x, 0, source.get_width() - neck_x, head.y + 16)
				overlay_position.y += 2
				canvas.fill_rect(Rect2i(PADDING + head_area.position, head_area.size), Color.TRANSPARENT)
			elif full_helmet:
				# A máscara substitui o visor, a cabeça e o cabelo da pose atual.
				var neck_y: int = head.y - HEAD_TOP_MARGIN + HEAD_HEIGHTS[chassis]
				canvas.fill_rect(Rect2i(PADDING, Vector2i(source.get_width(), neck_y)), Color.TRANSPARENT)
				overlay_position.y = PADDING.y + neck_y - overlay_size.y + 3
			canvas.blend_rect(overlay, Rect2i(Vector2i.ZERO, overlay_size), overlay_position)
			result.set_frame(animation, index, ImageTexture.create_from_image(canvas), frames.get_frame_duration(animation, index))
	return result

static func _apply_popsul_hair(frames: SpriteFrames, result: SpriteFrames, animation: StringName) -> void:
	for index in frames.get_frame_count(animation):
		var source := _frame_image(frames.get_frame_texture(animation, index)).duplicate() as Image
		for y in range(31):
			for x in range(14, 51):
				var pixel := source.get_pixel(x, y)
				var ink := pixel.to_rgba32() >> 8
				if pixel.a > 0.0 and POPSUL_HAIR_INKS.has(ink):
					source.set_pixel(x, y, Color(POPSUL_HAIR_INKS[ink], pixel.a))
		result.set_frame(animation, index, ImageTexture.create_from_image(source), frames.get_frame_duration(animation, index))

static func _tint_pair(pair: Image, tint: Color, horns: bool) -> void:
	for y in pair.get_height():
		for x in pair.get_width():
			var pixel := pair.get_pixel(x, y)
			if pixel.a == 0.0:
				continue
			if horns:
				# Só o brilho ciano muda. O suporte e o contorno permanecem escuros.
				if pixel.b - pixel.r > 0.1 and pixel.g - pixel.r > 0.1:
					var highlight := tint.lerp(Color.WHITE, (1.0 - pixel.s) * 0.45)
					pair.set_pixel(x, y, Color(highlight.darkened(1.0 - pixel.v), pixel.a))
			elif pixel.get_luminance() >= 0.10:
				pair.set_pixel(x, y, MATERIAL.shade(pixel, tint))

static func _horn_texture() -> ImageTexture:
	if _horn_pair == null:
		var original := HORN.get_image()
		var bounds := original.get_used_rect()
		var mirrored_left := original.get_width() - bounds.end.x
		var width := bounds.end.x - mirrored_left - HORN_INSET * 2
		var left := original.get_region(bounds)
		left.flip_x()
		_horn_pair = _pair_texture(left, width)
	return _horn_pair

static func _antenna_texture() -> ImageTexture:
	if _antenna_pair == null:
		var original := ANTENNA.get_image()
		var left := original.get_region(original.get_used_rect())
		var mounted := Image.create_empty(11, left.get_height(), false, Image.FORMAT_RGBA8)
		mounted.fill_rect(Rect2i(6, 10, 5, 7), Color("121418"))
		mounted.blend_rect(left, Rect2i(Vector2i.ZERO, left.get_size()), Vector2i.ZERO)
		_antenna_pair = _pair_texture(mounted, ANTENNA_PAIR_WIDTH)
	return _antenna_pair

static func _pair_texture(left: Image, width: int) -> ImageTexture:
	var pair := Image.create_empty(width, left.get_height(), false, Image.FORMAT_RGBA8)
	var region := Rect2i(Vector2i.ZERO, left.get_size())
	pair.blit_rect(left, region, Vector2i.ZERO)
	var right := left.duplicate() as Image
	right.flip_x()
	pair.blit_rect(right, region, Vector2i(width - right.get_width(), 0))
	return ImageTexture.create_from_image(pair)

@warning_ignore("integer_division")
static func _cell_region(cell: int) -> Rect2i:
	return Rect2i(Vector2i(cell % COLUMNS, cell / COLUMNS) * SIZE, SIZE)

static func _frame_image(texture: Texture2D) -> Image:
	if texture is AtlasTexture:
		return texture.atlas.get_image().get_region(Rect2i(texture.region))
	return texture.get_image()
