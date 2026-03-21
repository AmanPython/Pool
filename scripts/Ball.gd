extends RigidBody3D

# Set by Main.gd when spawning
@export var ball_number: int = 0
var is_pocketed: bool = false
var original_position: Vector3 = Vector3.ZERO

func _ready() -> void:
	# Smooth sphere collision is set by Main.gd (SphereShape3D).
	# The GLB mesh visuals (incl. 3D number bumps) don't affect physics at all.

	# Felt-like damping
	linear_damp  = 1.8
	angular_damp = 1.2

	var mat := PhysicsMaterial.new()
	mat.friction = 0.35
	mat.bounce   = 0.60
	physics_material_override = mat

	GameManager.register_ball(self)
	if ball_number == 0:
		GameManager.set_cue_ball(self)
	else:
		freeze = true
		sleeping = true

func pocket() -> void:
	if is_pocketed:
		return
	is_pocketed = true
	visible = false
	call_deferred("_freeze_ball")

func _freeze_ball() -> void:
	freeze = true
	global_position = Vector3(0.0, -10.0, 0.0)
