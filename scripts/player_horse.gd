extends RefCounted

const SHEET := preload("res://assets/sprites/cavalos.png")
const CELL_SIZE := 64
const SPIN_PERIOD := 0.5
const SPIN_FRAMES_PER_TURN := 6
const DEFAULT_TYPE := &"silver"
# A ordem segue as quatro linhas do spritesheet, da esquerda para a direita.
const TYPES := {
	&"silver": "Prateado",
	&"steam": "A vapor",
	&"violet": "Violeta",
	&"gold": "Dourado",
	&"scrap": "Sucata",
	&"fire": "Fogo",
	&"ice": "Gelo",
	&"blocks": "Blocos",
	&"clockwork": "Engrenagem",
	&"tank": "Tanque verde",
	&"cyber": "Cibernético",
	&"winged": "Alado",
	&"neon": "Neon",
	&"lava": "Lava",
	&"sky": "Aço celeste",
	&"mini": "Mini verde",
}

static func texture_for(type_id: StringName) -> AtlasTexture:
	var index := maxi(0, TYPES.keys().find(type_id))
	var origin := Vector2i(index % 4, index >> 2) * CELL_SIZE
	var texture := AtlasTexture.new()
	texture.atlas = SHEET
	texture.region = Rect2(origin, Vector2i.ONE * CELL_SIZE)
	texture.filter_clip = true
	return texture

static func frames_for(type_id: StringName) -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.add_frame(&"default", texture_for(type_id))
	return frames

static func spin_angle(elapsed: float) -> float:
	var turn_progress := fposmod(elapsed, SPIN_PERIOD) / SPIN_PERIOD
	var pose := floorf(turn_progress * SPIN_FRAMES_PER_TURN)
	return TAU * pose / SPIN_FRAMES_PER_TURN
