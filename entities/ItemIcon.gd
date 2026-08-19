class_name ItemIcon
extends PanelContainer
## Reusable flat-color goods icon: a rounded swatch in the item's color with
## a short glyph, plus an optional quantity badge (used by the inventory
## popup, the settlement order banner, etc).

@onready var glyph_label: Label = $GlyphLabel
@onready var qty_label: Label = $QtyLabel

func setup(item: ItemDef) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = item.icon_color
	style.set_corner_radius_all(8)
	add_theme_stylebox_override("panel", style)
	glyph_label.text = item.icon_glyph
	glyph_label.add_theme_color_override("font_color", _contrast_color(item.icon_color))
	qty_label.visible = false

func set_qty(qty: int) -> void:
	qty_label.visible = qty > 0
	qty_label.text = str(qty)

static func _contrast_color(c: Color) -> Color:
	var luminance := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
	return Color(0.08, 0.08, 0.08) if luminance > 0.6 else Color(1, 1, 1)
