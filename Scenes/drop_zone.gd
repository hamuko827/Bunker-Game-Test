class_name DropZone
extends Area3D

signal item_count_changed(count: int)
signal items_changed(items: Array[PickupItem])
signal item_summary_changed(summary: Dictionary)

@export var debug_zone: bool = true

var items_inside: Array[PickupItem] = []

func _ready() -> void:
	add_to_group("drop_zone")
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func get_item_count() -> int:
	return items_inside.size()

func get_item_summary() -> Dictionary:
	var summary: Dictionary = {}
	for item: PickupItem in items_inside:
		if not is_instance_valid(item):
			continue
		var display_name: String = item.item_name.strip_edges()
		if display_name == "":
			display_name = item.name
		summary[display_name] = int(summary.get(display_name, 0)) + 1
	return summary

func _on_body_entered(body: Node3D) -> void:
	var item := body as PickupItem
	if item == null:
		return

	if not item.dropped.is_connected(_on_item_dropped):
		item.dropped.connect(_on_item_dropped.bind(item))
	if not item.picked_up.is_connected(_on_item_picked_up):
		item.picked_up.connect(_on_item_picked_up.bind(item))

	if not item.is_held:
		_add_item(item)

func _on_body_exited(body: Node3D) -> void:
	var item := body as PickupItem
	if item == null:
		return

	if item.dropped.is_connected(_on_item_dropped):
		item.dropped.disconnect(_on_item_dropped)
	if item.picked_up.is_connected(_on_item_picked_up):
		item.picked_up.disconnect(_on_item_picked_up)

	_remove_item(item)

func _on_item_dropped(_player: Node3D, item: PickupItem) -> void:
	if overlaps_body(item):
		_add_item(item)

func _on_item_picked_up(_player: Node3D, item: PickupItem) -> void:
	_remove_item(item)

func _add_item(item: PickupItem) -> void:
	if items_inside.has(item):
		return

	items_inside.append(item)
	_emit_updates()

	if debug_zone:
		print("Dropped in zone: ", item.item_name, " | Total: ", items_inside.size())

func _remove_item(item: PickupItem) -> void:
	if not items_inside.has(item):
		return

	items_inside.erase(item)
	_emit_updates()

	if debug_zone:
		print("Removed from zone: ", item.item_name, " | Total: ", items_inside.size())

func _emit_updates() -> void:
	item_count_changed.emit(items_inside.size())
	items_changed.emit(items_inside)
	item_summary_changed.emit(get_item_summary())
