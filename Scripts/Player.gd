extends CharacterBody3D

# UI & System Signals
signal stamina_changed(current: float, max_value: float, is_exhausted: bool)
signal interactable_focused(prompt_text: String)
signal interactable_unfocused
signal hands_changed(right_item: Node3D, left_item: Node3D)

@export_group("Movement Speeds")
@export var walk_speed: float = 5.5
@export var sprint_speed: float = 8.5
@export var crouch_speed: float = 2.8
@export var jump_velocity: float = 4.6

@export_group("Acceleration & Air")
@export var acceleration: float = 25.0
@export var friction: float = 30.0
@export var air_control: float = 0.3

@export_group("Physics Interaction")
## How strongly the player pushes RigidBody3D props when walking into them
@export var push_force: float = 1.2
## Maximum object mass (in kg) the player can push with their body
@export var max_pushable_mass: float = 50.0

@export_group("Stamina")
@export var max_stamina: float = 100.0
@export var sprint_drain_rate: float = 22.0
@export var jump_stamina_cost: float = 12.0
@export var stamina_regen_rate: float = 18.0
@export var regen_delay: float = 1.2

@export_group("Crouching")
@export var stand_height: float = 2.0
@export var crouch_height: float = 1.1
@export var stand_eye_height: float = 1.6
@export var crouch_eye_height: float = 0.85
@export var crouch_transition_speed: float = 12.0

@export_group("Camera & Feel")
@export var mouse_sensitivity: float = 0.002
@export var base_fov: float = 75.0
@export var sprint_fov: float = 85.0
@export var fov_lerp_speed: float = 8.0
@export var bob_frequency: float = 2.2
@export var bob_amplitude: float = 0.05

@export_group("Jump Forgiveness")
@export var coyote_duration: float = 0.12
@export var jump_buffer_duration: float = 0.12

@export_group("Dual Hand Holding & Dropping")
@export var default_held_scale: float = 0.45
@export var two_handed_held_scale: float = 0.65
@export var pickup_duration: float = 0.25
@export var drop_distance: float = 0.9
## Safe buffer distance kept between a wall surface and the dropped item's center
@export var drop_wall_margin: float = 0.3
@export var drop_throw_force: float = 3.0
@export var drop_spin_speed: float = 2.5
@export var debug_hands: bool = true

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var ceiling_check: RayCast3D = $CeilingCheck
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var right_hold: Marker3D = $Head/RightHold
@onready var left_hold: Marker3D = $Head/LeftHold

var current_stamina: float
var is_exhausted: bool = false
var regen_timer: float = 0.0
var is_crouching: bool = false

var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var bob_time: float = 0.0

var current_interactable: Object = null
var right_held_item: Node3D = null
var left_held_item: Node3D = null
var action_cooldown: float = 0.0
var right_tween: Tween = null
var left_tween: Tween = null

func _ready() -> void:
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	current_stamina = max_stamina
	camera.fov = base_fov
	stamina_changed.emit(current_stamina, max_stamina, is_exhausted)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))

	# E (interact) ONLY picks up or interacts—never drops
	if event.is_action_pressed("interact") and not event.is_echo() and action_cooldown <= 0.0:
		if current_interactable != null and current_interactable.has_method("interact"):
			if current_interactable is PickupItem:
				if can_pick_up_item(current_interactable):
					current_interactable.interact(self)
			else:
				current_interactable.interact(self)

	# G (drop) drops the currently held item (Two-handed or Left hand first, then Right hand)
	var drop_pressed: bool = false
	if InputMap.has_action("drop"):
		drop_pressed = event.is_action_pressed("drop") and not event.is_echo()
	elif event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_G:
		drop_pressed = true

	if drop_pressed and action_cooldown <= 0.0:
		if left_held_item != null or right_held_item != null:
			drop_item()

func _physics_process(delta: float) -> void:
	if action_cooldown > 0.0:
		action_cooldown -= delta

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	_handle_crouch(delta)
	_handle_jump_timers(delta)

	var wants_sprint: bool = Input.is_action_pressed("sprint") and direction != Vector3.ZERO and not is_crouching and is_on_floor()
	var is_sprinting: bool = _handle_stamina(delta, wants_sprint)

	var target_speed: float = walk_speed
	if is_crouching:
		target_speed = crouch_speed
	elif is_sprinting:
		target_speed = sprint_speed

	if not is_on_floor():
		velocity += get_gravity() * delta

	if jump_buffer_timer > 0.0 and coyote_timer > 0.0 and not is_crouching and not is_exhausted:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		_spend_stamina(jump_stamina_cost)

	var control_factor: float = 1.0 if is_on_floor() else air_control
	if direction != Vector3.ZERO:
		velocity.x = move_toward(velocity.x, direction.x * target_speed, acceleration * control_factor * delta)
		velocity.z = move_toward(velocity.z, direction.z * target_speed, acceleration * control_factor * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * control_factor * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * control_factor * delta)

	move_and_slide()
	_push_rigid_bodies()

	_handle_camera_effects(delta, is_sprinting)
	_handle_interaction_check()

func _push_rigid_bodies() -> void:
	for i: int in get_slide_collision_count():
		var collision: KinematicCollision3D = get_slide_collision(i)
		var collider: Object = collision.get_collider()
		if collider is RigidBody3D and not collider.freeze and collider.mass <= max_pushable_mass:
			var push_dir: Vector3 = -collision.get_normal()
			if push_dir.y < -0.5:
				continue
			push_dir.y = 0.0
			if push_dir.length_squared() > 0.001:
				push_dir = push_dir.normalized()
				var player_horiz_speed: float = Vector2(velocity.x, velocity.z).length()
				var target_push_speed: float = maxf(player_horiz_speed, 1.2)
				if collider.linear_velocity.dot(push_dir) < target_push_speed:
					collider.sleeping = false
					var mass_factor: float = clampf(1.0 / maxf(collider.mass, 0.25), 0.2, 2.0)
					collider.apply_central_impulse(push_dir * push_force * mass_factor)

func _handle_stamina(delta: float, wants_sprint: bool) -> bool:
	var actually_sprinting: bool = false

	if wants_sprint and not is_exhausted and current_stamina > 0.0:
		actually_sprinting = true
		_spend_stamina(sprint_drain_rate * delta)
	else:
		if regen_timer > 0.0:
			regen_timer -= delta
		elif current_stamina < max_stamina:
			current_stamina = min(max_stamina, current_stamina + stamina_regen_rate * delta)
			if is_exhausted and current_stamina >= max_stamina * 0.25:
				is_exhausted = false
			stamina_changed.emit(current_stamina, max_stamina, is_exhausted)

	return actually_sprinting

func _spend_stamina(amount: float) -> void:
	current_stamina = max(0.0, current_stamina - amount)
	regen_timer = regen_delay
	if current_stamina == 0.0:
		is_exhausted = true
	stamina_changed.emit(current_stamina, max_stamina, is_exhausted)

func _handle_crouch(delta: float) -> void:
	var wants_crouch: bool = Input.is_action_pressed("crouch")
	if not wants_crouch and is_crouching and ceiling_check.is_colliding():
		wants_crouch = true

	is_crouching = wants_crouch
	var target_h: float = crouch_height if is_crouching else stand_height
	var target_eye: float = crouch_eye_height if is_crouching else stand_eye_height

	var capsule := collision_shape.shape as CapsuleShape3D
	capsule.height = lerp(capsule.height, target_h, crouch_transition_speed * delta)
	collision_shape.position.y = capsule.height * 0.5
	head.position.y = lerp(head.position.y, target_eye, crouch_transition_speed * delta)

func _handle_jump_timers(delta: float) -> void:
	if is_on_floor():
		coyote_timer = coyote_duration
	else:
		coyote_timer -= delta

	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_duration
	else:
		jump_buffer_timer -= delta

func _handle_camera_effects(delta: float, is_sprinting: bool) -> void:
	var target_fov: float = sprint_fov if is_sprinting else base_fov
	camera.fov = lerp(camera.fov, target_fov, fov_lerp_speed * delta)

	var flat_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and flat_speed > 0.2:
		bob_time += delta * flat_speed * bob_frequency
		camera.transform.origin = Vector3(
			cos(bob_time * 0.5) * bob_amplitude,
			sin(bob_time) * bob_amplitude,
			0.0
		)
	else:
		bob_time = 0.0
		camera.transform.origin = camera.transform.origin.lerp(Vector3.ZERO, 10.0 * delta)

func _handle_interaction_check() -> void:
	var collider: Object = interact_ray.get_collider() if interact_ray.is_colliding() else null

	# If looking at a PickupItem we don't have free hands for, treat as unfocused
	if collider is PickupItem and not can_pick_up_item(collider):
		collider = null

	if collider != current_interactable:
		current_interactable = collider
		if current_interactable != null and current_interactable.has_method("interact"):
			var prompt: String = "Interact"
			if current_interactable.has_method("get_interact_prompt"):
				prompt = current_interactable.get_interact_prompt()
			elif "interact_prompt" in current_interactable:
				prompt = current_interactable.interact_prompt

			if prompt != "":
				interactable_focused.emit(prompt)
			else:
				current_interactable = null
				interactable_unfocused.emit()
		else:
			interactable_unfocused.emit()

func can_pick_up_item(item: Node3D) -> bool:
	if item == null or item == right_held_item or item == left_held_item:
		return false
	var pickup := item as PickupItem
	if pickup != null and pickup.requires_both_hands:
		return right_held_item == null and left_held_item == null
	return right_held_item == null or left_held_item == null

func is_holding_two_handed() -> bool:
	return right_held_item != null and right_held_item == left_held_item

func pick_up_to_offhand(item: Node3D) -> void:
	pick_up_item(item)

func pick_up_item(item: Node3D) -> void:
	if not can_pick_up_item(item):
		return

	var pickup := item as PickupItem
	var needs_two_hands: bool = pickup != null and pickup.requires_both_hands
	var target_parent: Node3D = null
	var base_target_pos: Vector3 = Vector3.ZERO
	var hand_label: String = ""
	var is_right: bool = false

	if needs_two_hands:
		right_held_item = item
		left_held_item = item
		target_parent = head
		base_target_pos = (right_hold.position + left_hold.position) * 0.5
		hand_label = "BOTH"
		is_right = true
	elif right_held_item == null:
		right_held_item = item
		target_parent = right_hold
		hand_label = "RIGHT"
		is_right = true
	elif left_held_item == null:
		left_held_item = item
		target_parent = left_hold
		hand_label = "LEFT"
		is_right = false
	else:
		return

	action_cooldown = 0.2
	current_interactable = null
	interactable_unfocused.emit()

	if item is CollisionObject3D:
		item.collision_layer = 0
		item.collision_mask = 0
	elif "use_collision" in item:
		item.use_collision = false

	item.reparent(target_parent, true)
	item.scale = Vector3.ONE

	if item is RigidBody3D:
		item.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		item.freeze = true
		item.linear_velocity = Vector3.ZERO
		item.angular_velocity = Vector3.ZERO

	var target_pos: Vector3 = base_target_pos
	var target_rot: Vector3 = Vector3.ZERO
	var scale_mult: float = two_handed_held_scale if needs_two_hands else default_held_scale

	if pickup != null:
		target_pos += pickup.held_position_offset
		target_rot = Vector3(
			deg_to_rad(pickup.held_rotation_degrees.x),
			deg_to_rad(pickup.held_rotation_degrees.y),
			deg_to_rad(pickup.held_rotation_degrees.z)
		)
		if pickup.held_scale_override > 0.0:
			scale_mult = pickup.held_scale_override

	var tween: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(item, "position", target_pos, pickup_duration)
	tween.tween_property(item, "rotation", target_rot, pickup_duration)

	if needs_two_hands:
		if right_tween != null and right_tween.is_valid():
			right_tween.kill()
		if left_tween != null and left_tween.is_valid():
			left_tween.kill()
		right_tween = tween
		left_tween = tween
	elif is_right:
		if right_tween != null and right_tween.is_valid():
			right_tween.kill()
		right_tween = tween
	else:
		if left_tween != null and left_tween.is_valid():
			left_tween.kill()
		left_tween = tween

	if item.has_method("animate_visual_scale"):
		item.animate_visual_scale(scale_mult, pickup_duration)

	if item.has_method("on_picked_up"):
		item.on_picked_up(self)

	hands_changed.emit(right_held_item, left_held_item)
	if debug_hands:
		print("Picked up '", item.name, "' into ", hand_label, " hand(s).")

func _get_safe_drop_data(item: Node3D) -> Dictionary:
	var origin: Vector3 = camera.global_position
	var forward_dir: Vector3 = -camera.global_transform.basis.z
	var desired_end: Vector3 = origin + (forward_dir * drop_distance)

	var exclude_rids: Array[RID] = [get_rid()]
	if item is CollisionObject3D:
		exclude_rids.append(item.get_rid())

	var query := PhysicsRayQueryParameters3D.create(origin, desired_end)
	query.exclude = exclude_rids
	query.collide_with_areas = false

	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"]
		var hit_normal: Vector3 = hit["normal"]
		var safe_dist: float = maxf(0.15, origin.distance_to(hit_pos) - drop_wall_margin)
		var safe_pos: Vector3 = origin + (forward_dir * safe_dist) + (hit_normal * 0.05)
		return {
			"position": safe_pos,
			"blocked": true
		}

	return {
		"position": desired_end,
		"blocked": false
	}

func drop_item() -> void:
	var item: Node3D = null
	var hand_label: String = ""

	if is_holding_two_handed():
		if right_tween != null and right_tween.is_valid():
			right_tween.kill()
		if left_tween != null and left_tween.is_valid():
			left_tween.kill()
		item = right_held_item
		right_held_item = null
		left_held_item = null
		hand_label = "BOTH"
	elif left_held_item != null:
		if left_tween != null and left_tween.is_valid():
			left_tween.kill()
		item = left_held_item
		left_held_item = null
		hand_label = "LEFT"
	elif right_held_item != null:
		if right_tween != null and right_tween.is_valid():
			right_tween.kill()
		item = right_held_item
		right_held_item = null
		hand_label = "RIGHT"
	else:
		return

	action_cooldown = 0.2

	var drop_data: Dictionary = _get_safe_drop_data(item)
	var spawn_pos: Vector3 = drop_data["position"]
	var was_blocked: bool = drop_data["blocked"]

	item.reparent(get_tree().current_scene, true)
	item.scale = Vector3.ONE
	item.global_position = spawn_pos

	if item is PickupItem:
		item.restore_collision()
	elif item is CollisionObject3D:
		item.collision_layer = 1
		item.collision_mask = 1
	elif "use_collision" in item:
		item.use_collision = true

	var forward_dir: Vector3 = -camera.global_transform.basis.z
	if item is RigidBody3D:
		item.freeze = false
		item.sleeping = false
		# Reduce forward throw force if pressed against a wall so it drops straight down safely
		var effective_throw: float = 0.25 if was_blocked else drop_throw_force
		item.linear_velocity = velocity + (forward_dir * effective_throw)
		item.angular_velocity = camera.global_transform.basis.x * drop_spin_speed

	if item.has_method("on_dropped"):
		item.on_dropped(self)

	hands_changed.emit(right_held_item, left_held_item)
	if debug_hands:
		print("Dropped '", item.name, "' from ", hand_label, " hand(s).")
