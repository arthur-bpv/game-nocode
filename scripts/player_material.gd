extends RefCounted

const ORIGINAL := &"original"
const COLORS := {
	ORIGINAL: ["Original", Color("474747")],
	&"titanium": ["Titânio", Color("abbbc8")],
	&"copper": ["Cobre", Color("c07852")],
	&"steel_blue": ["Azul aço", Color("527eb5")],
	&"olive": ["Oliva", Color("809850")],
	&"violet": ["Violeta", Color("9172bc")],
}

static func shade(pixel: Color, material: Color) -> Color:
	# A cor escolhida é o meio-tom. Sombras e reflexos mantêm contraste.
	var luminance := pixel.get_luminance()
	var tint := Color.BLACK.lerp(material, luminance / 0.38) if luminance < 0.38 else material.lerp(Color.WHITE, (luminance - 0.38) / 0.62)
	return Color(tint, pixel.a)
