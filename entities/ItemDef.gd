class_name ItemDef
extends Resource
## A cargo item type. Icon is a small colored swatch + short glyph (casual
## style, no extra image assets needed) - see entities/ItemIcon.gd.

@export var id: StringName = &""
@export var name_key: StringName = &"" ## Settings.STRINGS lookup key
@export var icon_glyph: String = ""
@export var weight_kg: float = 1.0
@export var price: float = 10.0
@export var icon_color: Color = Color.WHITE
