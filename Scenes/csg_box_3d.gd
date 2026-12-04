extends CSGBox3D

@export var interact_prompt: String = "Pick Up Box"

func interact(player: Node3D) -> void:
	if player.has_method("pick_up_item"):
		player.pick_up_item(self)
