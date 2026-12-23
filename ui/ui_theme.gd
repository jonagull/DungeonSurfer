class_name UiTheme

## The look shared by the menu and Grimwald's shop: a dark panel with a gold
## edge, flat buttons that warm up on hover, the blackletter title face.

const GOLD := Color(0.95, 0.75, 0.35)
const TEXT := Color(0.95, 0.9, 0.82)


static func make() -> Theme:
	var t := Theme.new()
	t.set_stylebox("panel", "PanelContainer", style(Color(0.08, 0.06, 0.05, 0.96), GOLD.darkened(0.3), 28))
	t.set_stylebox("normal", "Button", style(Color(0.16, 0.12, 0.10), Color(0.35, 0.28, 0.2)))
	t.set_stylebox("hover", "Button", style(Color(0.24, 0.17, 0.12), GOLD.darkened(0.2)))
	t.set_stylebox("pressed", "Button", style(Color(0.30, 0.21, 0.13), GOLD))
	t.set_stylebox("disabled", "Button", style(Color(0.11, 0.09, 0.08), Color(0.22, 0.19, 0.16)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font_size("font_size", "Button", 18)
	t.set_font_size("font_size", "Label", 16)
	t.set_font_size("font_size", "CheckButton", 16)
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.92, 0.75))
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.46, 0.42))
	return t


static func style(fill: Color, edge: Color, pad := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(pad)
	return sb


static func title_font() -> FontVariation:
	var f := FontVariation.new()
	f.base_font = preload("res://art/fonts/GrenzeGotisch.ttf")
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	return f
