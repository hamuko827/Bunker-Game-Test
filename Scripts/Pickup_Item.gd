class_name PickupItem
extends RigidBody3D

signal picked_up(player: Node3D)
signal dropped(player: Node3D)

@export_group("Item Identity")
@export var item_name: String = "Item"
@export var item_id: StringName = &""
@export var custom_prompt: String = ""
@export var can_pick_up: bool = true
## If true, requires both Right and Left hands to be empty
@export var requires_both_hands: bool = false

@export_group("Hand Grip Adjustments")
## Leave at -1.0 to use the player's default_held_scale
@export var held_scale_override: float = -1.0
## Fine-tune position while held in hand
@export var held_position_offset: Vector3 = Vector3.ZERO
## Fine-tune rotation (in degrees) while held in hand
@export var held_rotation_degrees: Vector3 = Vector3.ZERO

var is_held: bool = false
var _visual_node: Node3D = null
var _original_visual_scale: Vector3 = Vector3.ONE
var _original_collision_layer: int = 1
var _original_collision_mask: int = 1
var _scale_tween: Tween = null

func _ready() -> void:
	scale = Vector3.ONE
	_original_collision_layer = collision_layer
	_original_collision_mask = collision_mask

	_visual_node = get_node_or_null("Visuals") as Node3D
	if _visual_node == null:
		for child in get_children():
			if child is MeshInstance3D:
				_visual_node = child
				break

	if _visual_node != null:
		_original_visual_scale = _visual_node.scale

func get_interact_prompt() -> String:
	if not can_pick_up or is_held:
		return ""
	if custom_prompt != "":
		return custom_prompt
	if requires_both_hands:
		return "Pick Up " + item_name + " [2H]"
	return "Pick Up " + item_name

func interact(player: Node3D) -> void:
	if not can_pick_up or is_held:
		return
	if player.has_method("pick_up_item"):
		player.pick_up_item(self)

func animate_visual_scale(multiplier: float, duration: float) -> void:
	if _visual_node == null:
		return
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	var target_scale := _original_visual_scale * multiplier
	_scale_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(_visual_node, "scale", target_scale, duration)

func reset_visual_scale() -> void:
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	if _visual_node != null:
		_visual_node.scale = _original_visual_scale

func restore_collision() -> void:
	collision_layer = _original_collision_layer
	collision_mask = _original_collision_mask

func on_picked_up(player: Node3D) -> void:
	is_held = true
	picked_up.emit(player)

func on_dropped(player: Node3D) -> void:
	is_held = false
	reset_visual_scale()
	restore_collision()
	dropped.emit(player)
