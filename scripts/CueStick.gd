extends Node3D

# ── Config ────────────────────────────────────────────────────────────────────
const CUE_GAP       := 0.06    # distance from cue tip to ball surface
const CUE_LENGTH    := 1.45    # visual length of cue mesh
@export var CUE_MESH_OFFSET: float = 0.725 # Z-offset from mesh origin to tip. Tweak this if the stick swings in an arc!
@export var MAX_POWER: float = 4.0     # Maximum impulse (tuned down to prevent disappearing)
const MAX_DRAG_PX   := 160.0   # pixel drag = full power

# ── References ────────────────────────────────────────────────────────────────
var cue_ball_ref: RigidBody3D = null
var camera: Camera3D = null
var cue_visual: Node3D = null
var aim_line_mesh: ImmediateMesh = null
var aim_line_inst: MeshInstance3D = null

# ── State ─────────────────────────────────────────────────────────────────────
var aim_dir := Vector3(-1, 0, 0)
var power   := 0.0
var charging := false
var drag_start := Vector2.ZERO

# ── Signals ───────────────────────────────────────────────────────────────────
signal power_changed(t: float)   # 0..1
signal shot_fired

# ── Setup ─────────────────────────────────────────────────────────────────────
func _ready() -> void:
	_setup_aim_line()

func setup(ball: RigidBody3D, cam: Camera3D) -> void:
	cue_ball_ref = ball
	camera = cam

	var scene = load("res://assets/pool_cue.glb")
	if scene:
		cue_visual = Node3D.new()
		add_child(cue_visual)
		
		var mesh_inst = scene.instantiate()
		cue_visual.add_child(mesh_inst)
		
		# Counteract Blender export offset
		for c in mesh_inst.get_children():
			if c is Node3D and c.position.length() > 0.001:
				mesh_inst.position = -c.position
				break

# ── Aim Line ──────────────────────────────────────────────────────────────────
func _setup_aim_line() -> void:
	aim_line_mesh = ImmediateMesh.new()
	aim_line_inst = MeshInstance3D.new()
	aim_line_inst.mesh = aim_line_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.95, 0.2, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_line_inst.material_override = mat
	add_child(aim_line_inst)

func _draw_aim_line() -> void:
	if not cue_ball_ref:
		return
	aim_line_mesh.clear_surfaces()
	aim_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var origin := cue_ball_ref.global_position
	# Draw a dotted guide line in the shot direction
	var step := 0.12
	var gap  := 0.06
	var total := 2.5
	var d := 0.0
	while d < total:
		var a: Vector3 = origin + (-aim_dir) * d
		var b: Vector3 = origin + (-aim_dir) * minf(d + step, total)
		aim_line_mesh.surface_set_color(Color(1, 0.95, 0.2, clampf(1.0 - d / total, 0.1, 0.85)))
		aim_line_mesh.surface_add_vertex(a - global_position)
		aim_line_mesh.surface_add_vertex(b - global_position)
		d += step + gap
	aim_line_mesh.surface_end()

# ── Per-Frame ─────────────────────────────────────────────────────────────────
func _process(_delta: float) -> void:
	var can_aim: bool = GameManager.game_state == GameManager.GameState.AIMING
	visible = can_aim and is_instance_valid(cue_ball_ref)
	if not visible:
		charging = false
		return

	if not charging:
		_update_aim()
	_place_cue()
	_draw_aim_line()

func _update_aim() -> void:
	if not camera:
		return
	var mp  := get_viewport().get_mouse_position()
	var ro  := camera.project_ray_origin(mp)
	var rd  := camera.project_ray_normal(mp)
	if abs(rd.y) < 0.001:
		return
	var t := (cue_ball_ref.global_position.y - ro.y) / rd.y
	if t < 0:
		return
	var hit := ro + rd * t
	var v   := hit - cue_ball_ref.global_position
	v.y = 0
	# aim_dir = unit vector from mouse-hit toward ball (cue faces this direction)
	# Cue is placed on the mouse side, pointing at the ball
	if v.length() > 0.01:
		aim_dir = (-v).normalized()   # tip points AWAY from mouse = toward ball

func _place_cue() -> void:
	if not cue_visual or not cue_ball_ref:
		return
	var pullback := (power / MAX_POWER) * 0.35
	# tip_pos is where we mathematically want the actual TIP of the stick to be
	var tip_pos   := cue_ball_ref.global_position - aim_dir * (CUE_GAP + pullback)
	var butt_pos  := tip_pos - aim_dir * CUE_LENGTH
	
	# We push the visual mesh backwards by CUE_MESH_OFFSET along the same direction
	# so that whatever the GLTF pivot point is, the physical tip aligns with tip_pos.
	var visual_pos := tip_pos - aim_dir * CUE_MESH_OFFSET
	cue_visual.global_position = visual_pos
	
	if aim_dir.length() > 0.01:
		# look_at aligns the node's local -Z axis towards the target
		cue_visual.look_at(butt_pos, Vector3.UP)

# ── Input ─────────────────────────────────────────────────────────────────────
func _input(event: InputEvent) -> void:
	if GameManager.game_state != GameManager.GameState.AIMING:
		charging = false
		return
	if not is_instance_valid(cue_ball_ref):
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			charging = true
			drag_start = event.position
			power = 0.0
		else:
			if charging:
				_shoot()
			charging = false

	elif event is InputEventMouseMotion and charging:
		power = clampf((event.position - drag_start).length() / MAX_DRAG_PX * MAX_POWER,
					   0.0, MAX_POWER)
		power_changed.emit(power / MAX_POWER)

func _shoot() -> void:
	if power < 0.4:
		power = 0.0
		power_changed.emit(0.0)
		return
	cue_ball_ref.apply_central_impulse(-aim_dir * power)
	GameManager.game_state = GameManager.GameState.SHOOTING
	power = 0.0
	power_changed.emit(0.0)
	shot_fired.emit()
	visible = false

func set_cue_ball(ball: RigidBody3D) -> void:
	cue_ball_ref = ball
