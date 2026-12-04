extends CanvasLayer

@export_group("Crosshair Settings")
@export var crosshair_size: float = 4.0
@export var crosshair_default_color: Color = Color(1.0, 1.0, 1.0, 0.85)
@export var crosshair_focus_color: Color = Color(0.4, 1.0, 0.6, 1.0)

@export_group("Prompt Settings")
@export var interact_key_label: String = "E"
@export var prompt_vertical_offset: float = 24.0

@export_group("List Settings")
@export var empty_list_text: String = "Bunker: Empty"

@onready var crosshair: ColorRect = $Crosshair
@onready var prompt_label: Label = $PromptLabel
@onready var item_list_label: Label = $ItemListLabel

func _ready() -> void:
	_setup_ui_layout()
	prompt_label.visible = false
	_update_item_list_display({})

	await get_tree().process_frame

	var player: Node = get_tree().get_first_node_in_group("player")
	if player != null:
		if player.has_signal("interactable_focused"):
			player.interactable_focused.connect(_on_interactable_focused)
		if player.has_signal("interactable_unfocused"):
			player.interactable_unfocused.connect(_on_interactable_unfocused)

	var zone := get_tree().get_first_node_in_group("drop_zone") as DropZone
	if zone != null:
		zone.item_summary_changed.connect(_update_item_list_display)
		_update_item_list_display(zone.get_item_summary())

func _setup_ui_layout() -> void:
	# Center crosshair dot
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	var half: float = crosshair_size * 0.5
	crosshair.offset_left = -half
	crosshair.offset_top = -half
	crosshair.offset_right = half
	crosshair.offset_bottom = half
	crosshair.color = crosshair_default_color

	# Interaction prompt below crosshair
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.offset_left = -180.0
	prompt_label.offset_right = 180.0
	prompt_label.offset_top = prompt_vertical_offset
	prompt_label.offset_bottom = prompt_vertical_offset + 32.0
	_apply_label_style(prompt_label, 18)

	# Top-left itemized list
	item_list_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_list_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	item_list_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	item_list_label.offset_left = 24.0
	item_list_label.offset_right = 360.0
	item_list_label.offset_top = 20.0
	item_list_label.offset_bottom = 420.0
	_apply_label_style(item_list_label, 20)

func _apply_label_style(label: Label, font_size: int) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))

func _update_item_list_display(summary: Dictionary) -> void:
	if summary.is_empty():
		item_list_label.text = empty_list_text
		return

	var item_names: Array = summary.keys()
	item_names.sort()

	var lines: PackedStringArray = PackedStringArray()
	for item_name: String in item_names:
		var qty: int = int(summary[item_name])
		lines.append("%s x%d" % [item_name, qty])

	item_list_label.text = "\n".join(lines)

func _on_interactable_focused(prompt_text: String) -> void:
	prompt_label.text = "%s (%s)" % [prompt_text, interact_key_label]
	prompt_label.visible = true
	crosshair.color = crosshair_focus_color

func _on_interactable_unfocused() -> void:
	prompt_label.visible = false
	crosshair.color = crosshair_default_color
