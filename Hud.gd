extends CanvasLayer

@export_group("Crosshair Settings")
@export var crosshair_size: float = 4.0
@export var crosshair_default_color: Color = Color(1.0, 1.0, 1.0, 0.85)
@export var crosshair_focus_color: Color = Color(0.4, 1.0, 0.6, 1.0)

@export_group("Prompt Settings")
@export var interact_key_label: String = "E"
@export var prompt_vertical_offset: float = 24.0

@onready var crosshair: ColorRect = $Crosshair
@onready var prompt_label: Label = $PromptLabel

func _ready() -> void:
	_setup_ui_layout()
	prompt_label.visible = false

	# Automatically find the Player node and connect signals
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		if player.has_signal("interactable_focused"):
			player.interactable_focused.connect(_on_interactable_focused)
		if player.has_signal("interactable_unfocused"):
			player.interactable_unfocused.connect(_on_interactable_unfocused)

func _setup_ui_layout() -> void:
	# Center the crosshair dot
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	var half := crosshair_size * 0.5
	crosshair.offset_left = -half
	crosshair.offset_top = -half
	crosshair.offset_right = half
	crosshair.offset_bottom = half
	crosshair.color = crosshair_default_color

	# Center the prompt label directly below the crosshair
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.offset_left = -160.0
	prompt_label.offset_right = 160.0
	prompt_label.offset_top = prompt_vertical_offset
	prompt_label.offset_bottom = prompt_vertical_offset + 32.0
	prompt_label.add_theme_constant_override("outline_size", 4)
	prompt_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))

func _on_interactable_focused(prompt_text: String) -> void:
	prompt_label.text = "%s (%s)" % [prompt_text, interact_key_label]
	prompt_label.visible = true
	crosshair.color = crosshair_focus_color

func _on_interactable_unfocused() -> void:
	prompt_label.visible = false
	crosshair.color = crosshair_default_color
