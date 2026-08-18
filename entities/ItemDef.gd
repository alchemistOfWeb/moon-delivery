class_name ItemDef
extends Resource
## A cargo item type. Icon is a flat color swatch (casual style, no extra
## image assets needed) shown together with name/weight text in the UI.

@export var id: StringName = &""
@export var display_name: String = ""
@export var weight_kg: float = 1.0
@export var price: float = 10.0
@export var icon_color: Color = Color.WHITE
