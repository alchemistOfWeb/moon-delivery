class_name OrderPanel
extends PanelContainer
## Floating timer + goods-icon panel for one settlement's active order.
## Fixed 3 icon slots (orders never need more - see Settlement._spawn_order),
## hidden when unused. Pure data-binding, no nodes created in script.

@onready var timer_label: Label = $VBox/TimerLabel
@onready var icon_slots: Array[ItemIcon] = [
	$VBox/IconsRow/Icon0,
	$VBox/IconsRow/Icon1,
	$VBox/IconsRow/Icon2,
]

func setup(order: Order) -> void:
	var i := 0
	for item: ItemDef in order.items.keys():
		if i >= icon_slots.size():
			break
		icon_slots[i].visible = true
		icon_slots[i].setup(item)
		icon_slots[i].set_qty(order.items[item])
		i += 1
	for j in range(i, icon_slots.size()):
		icon_slots[j].visible = false

func update_timer(order: Order) -> void:
	if order.is_overdue():
		timer_label.text = "%ds" % int(ceil(order.red_time_left()))
		timer_label.modulate = Color(1.0, 0.3, 0.25)
	else:
		timer_label.text = "%ds" % int(ceil(order.time_left()))
		timer_label.modulate = Color(1, 1, 1)
