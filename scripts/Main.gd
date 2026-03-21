extends Node3D

# ════════════════════════════════════════════════════════════════════
#  Adjust in the Inspector on the Main node
# ════════════════════════════════════════════════════════════════════
@export_category("Ball Placement")
@export var CUE_BALL_START: Vector3 = Vector3(-0.6, 0.80757, 0.0)
@export var RACK_APEX_START: Vector3 = Vector3(0.6, 0.80757, 0.0)
@export var BALL_RADIUS:   float = 0.0285

@export_category("Table Dimensions (for collision)")
@export var TABLE_LENGTH:  float = 2.54    # X : playing-surface length
@export var TABLE_WIDTH:   float = 1.27    # Z : playing-surface width
@export var TABLE_Y:       float = 0.77907 # Y : exact calculated felt surface top
@export var RAIL_H:        float = 0.055
@export var RAIL_T:        float = 0.07
@export var POCKET_INSET:  float = -0.02
@export var POCKET_RADIUS: float = 0.06

# ── Rack layout ──────────────────────────────────────────────────────
const RACK := [
	[1],
	[2, 3],
	[4, 8, 5],
	[9, 6, 7, 10],
	[11, 12, 13, 14, 15],
]

# ── Scene references ─────────────────────────────────────────────────
@onready var _camera:      Camera3D      = $Camera3D
@onready var _cue:         Node3D        = $CueStick
@onready var _table_body:  StaticBody3D  = $TableBody
@onready var _balls_root:  Node3D        = $Balls
@onready var _turn_lbl:    Label         = $HUD/Panel/VBox/TurnLabel
@onready var _p1_lbl:      Label         = $HUD/Panel/VBox/P1Label
@onready var _p2_lbl:      Label         = $HUD/Panel/VBox/P2Label
@onready var _power_bar:   ProgressBar   = $HUD/PowerPanel/VBox/PowerBar
@onready var _msg_lbl:     Label         = $HUD/MessageLabel

var _settle_timer:  float = 0.0
var _initial_drop:  bool  = true     # true while we wait for opening rack to settle

# ═════════════════════════════════════════════════════════════════════
func _ready() -> void:
	_camera.global_position = Vector3(0.0, 4.0, 0.0)
	_camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	
	_build_table_collision()
	_setup_pockets()
	_spawn_balls()
	_connect_signals()
	# Start in WAITING state; switch to AIMING once balls settle
	GameManager.game_state = GameManager.GameState.SHOOTING
	_show_message("Waiting for balls to settle…")
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(GameManager.cue_ball):
		_cue.setup(GameManager.cue_ball, _camera)
		_cue.power_changed.connect(func(t: float): _power_bar.value = t)
		_cue.shot_fired.connect(_on_shot_fired)

# ── Table collision ──────────────────────────────────────────────────
func _build_table_collision() -> void:
	var mat := PhysicsMaterial.new()
	mat.friction = 0.35
	mat.bounce   = 0.0
	_table_body.physics_material_override = mat

	# Felt surface
	_add_box(_table_body,
			 Vector3(TABLE_LENGTH, 0.04, TABLE_WIDTH),
			 Vector3(0.0, TABLE_Y - 0.02, 0.0))

	# Long cushions (Z sides) — bouncy
	var cushion_mat := PhysicsMaterial.new()
	cushion_mat.friction = 0.05
	cushion_mat.bounce   = 0.75
	for s: float in [-1.0, 1.0]:
		_add_box(_table_body,
				 Vector3(TABLE_LENGTH - POCKET_INSET * 4.0, RAIL_H, RAIL_T),
				 Vector3(0.0, TABLE_Y + RAIL_H * 0.5,
						 s * (TABLE_WIDTH * 0.5 + RAIL_T * 0.5)))

	# Short cushions (X sides) — bouncy
	for s: float in [-1.0, 1.0]:
		_add_box(_table_body,
				 Vector3(RAIL_T, RAIL_H, TABLE_WIDTH - POCKET_INSET * 4.0),
				 Vector3(s * (TABLE_LENGTH * 0.5 + RAIL_T * 0.5),
						 TABLE_Y + RAIL_H * 0.5, 0.0))

func _add_box(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs  := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size    = size
	cs.shape    = box
	cs.position = pos
	body.add_child(cs)

# ── Pockets ──────────────────────────────────────────────────────────
func _setup_pockets() -> void:
	var py := TABLE_Y + 0.02
	var hw := TABLE_WIDTH  * 0.5 - POCKET_INSET
	var hl := TABLE_LENGTH * 0.5 - POCKET_INSET
	var pts: Array[Vector3] = [
		Vector3(-hl, py, -hw), Vector3(-hl, py,  hw),
		Vector3(0.0, py, -hw),
		Vector3(0.0, py,  hw),
		Vector3( hl, py, -hw), Vector3( hl, py,  hw),
	]
	for pos in pts:
		var area := Area3D.new()
		var cs   := CollisionShape3D.new()
		var sph  := SphereShape3D.new()
		sph.radius = POCKET_RADIUS
		cs.shape   = sph
		area.add_child(cs)
		area.position = pos
		area.body_entered.connect(_on_pocket_entered)
		
		# Visible pocket circle
		var mesh_inst := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = POCKET_RADIUS
		cyl.bottom_radius = POCKET_RADIUS
		cyl.height = 0.005
		mesh_inst.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.1, 0.1, 0.1, 0.95)
		mesh_inst.material_override = mat
		mesh_inst.position = Vector3(0, -0.015, 0)
		area.add_child(mesh_inst)
		
		add_child(area)

	# --- Out of bounds floor ---
	var oob_area := Area3D.new()
	var oob_cs   := CollisionShape3D.new()
	var oob_box  := BoxShape3D.new()
	oob_box.size = Vector3(50.0, 2.0, 50.0)
	oob_cs.shape = oob_box
	oob_area.add_child(oob_cs)
	oob_area.position = Vector3(0.0, -2.0, 0.0)
	oob_area.body_entered.connect(_on_out_of_bounds_entered)
	add_child(oob_area)

func _on_out_of_bounds_entered(body: Node3D) -> void:
	if body is RigidBody3D and body.has_method("pocket") and not body.is_pocketed:
		if body.ball_number == 0:
			GameManager.on_ball_pocketed(body)
		else:
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			body.global_position = body.original_position

func _on_pocket_entered(body: Node3D) -> void:
	if body is RigidBody3D and body.has_method("pocket") and not body.is_pocketed:
		GameManager.on_ball_pocketed(body)

# ── Ball spawning — drops balls at exact Vector3 locations ────────────
func _spawn_balls() -> void:
	# Add 1mm gap so balls don't spawn overlapping (which causes physics explosions)
	var diameter: float = BALL_RADIUS * 2.0 + 0.001
	var row_step: float = diameter * sin(deg_to_rad(60.0))

	# Cue ball
	_create_ball(0, CUE_BALL_START)

	# Racked balls
	for ri in range(RACK.size()):
		var row: Array = RACK[ri]
		var rx: float  = RACK_APEX_START.x + (ri * row_step)
		for ci in range(row.size()):
			var oz: float = RACK_APEX_START.z + (ci - (row.size() - 1) * 0.5) * diameter
			_create_ball(row[ci], Vector3(rx, RACK_APEX_START.y, oz))
			print("Racked Ball ", row[ci], " exact start pos: ", Vector3(rx, RACK_APEX_START.y, oz))

func _create_ball(num: int, pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Ball_%02d" % num
	body.set_script(load("res://scripts/Ball.gd"))
	body.ball_number = num

	# Perfect sphere — 3D number bumps on GLB are purely visual, not physics
	var cs  := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = BALL_RADIUS
	cs.shape   = sph
	body.add_child(cs)

	var path := "res://assets/ball_cue.glb" if num == 0 \
				else "res://assets/ball_%02d.glb" % num
	var sc := load(path)
	if sc:
		var visual = sc.instantiate()
		body.add_child(visual)
		# Counteract Blender export offset
		for c in visual.get_children():
			if c is Node3D and c.position.length() > 0.001:
				visual.position = -c.position
				break

	_balls_root.add_child(body)     # add to tree FIRST
	body.global_position = pos      # THEN set world position
	body.original_position = pos    # Track for respawning later
	return body

# ── Cue stick ────────────────────────────────────────────────────────
# (set up in _ready after await)

# ── Signals ──────────────────────────────────────────────────────────
func _connect_signals() -> void:
	GameManager.turn_changed.connect(_on_turn_changed)
	GameManager.ball_pocketed.connect(_on_ball_pocketed)
	GameManager.game_over.connect(_on_game_over)
	GameManager.cue_ball_scratched.connect(_on_scratch)
	GameManager.foul_committed.connect(_on_foul)

# ── Main loop ────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	# --- DEBUG PRINT FOR POSITION ---
	if is_instance_valid(GameManager.cue_ball) and _initial_drop:
		print("DEBUG - White Ball Position: ", GameManager.cue_ball.global_position)
	# --------------------------------

	match GameManager.game_state:
		GameManager.GameState.SHOOTING:
			_settle_timer += delta
			# Wait briefly for physics to settle on the exact height
			var min_wait := 0.5 if _initial_drop else 1.5
			if _settle_timer > min_wait and GameManager.are_all_balls_stopped():
				_settle_timer  = 0.0
				if _initial_drop:
					_initial_drop = false
					GameManager.game_state = GameManager.GameState.AIMING
					_refresh_hud()
					if is_instance_valid(GameManager.cue_ball):
						_cue.set_cue_ball(GameManager.cue_ball)
					_show_message("")
				else:
					GameManager.on_shot_complete()
					_refresh_hud()
					if GameManager.game_state == GameManager.GameState.AIMING:
						_cue.set_cue_ball(GameManager.cue_ball)
						_show_message("")

		GameManager.GameState.PLACING_CUE:
			_handle_cue_placement()

# ── After-scratch cue-ball placement ─────────────────────────────────
func _handle_cue_placement() -> void:
	if not is_instance_valid(GameManager.cue_ball):
		return
	var mp := get_viewport().get_mouse_position()
	var ro := _camera.project_ray_origin(mp)
	var rd := _camera.project_ray_normal(mp)
	if abs(rd.y) < 0.001:
		return
	var t  := (TABLE_Y + BALL_RADIUS - ro.y) / rd.y
	if t < 0:
		return
	var hit := ro + rd * t
	hit.x = clampf(hit.x, -TABLE_LENGTH * 0.5 + BALL_RADIUS, TABLE_LENGTH * 0.5 - BALL_RADIUS)
	hit.z = clampf(hit.z, -TABLE_WIDTH  * 0.5 + BALL_RADIUS, TABLE_WIDTH * 0.5 - BALL_RADIUS)
	GameManager.cue_ball.global_position = hit
	GameManager.cue_ball.linear_velocity  = Vector3.ZERO
	GameManager.cue_ball.angular_velocity = Vector3.ZERO

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		GameManager.game_state = GameManager.GameState.AIMING
		GameManager.cue_ball.visible = true
		_cue.set_cue_ball(GameManager.cue_ball)
		_show_message("")

# ── Signal handlers ──────────────────────────────────────────────────
func _on_turn_changed(player: int) -> void:
	_refresh_hud()
	if GameManager.game_state == GameManager.GameState.PLACING_CUE:
		GameManager.cue_ball.visible = true
		GameManager.cue_ball.freeze  = false
		_show_message("Foul! Player %d — place cue ball" % player)

func _on_ball_pocketed(_num: int) -> void:
	_refresh_hud()

func _on_shot_fired() -> void:
	_settle_timer = 0.0
	for b in GameManager.all_balls:
		if is_instance_valid(b) and b.freeze and b.ball_number != 0:
			b.freeze = false

func _on_scratch() -> void:
	_show_message("Scratch! Opponent places cue ball")

func _on_foul(_player: int) -> void:
	pass

func _on_game_over(winner: int) -> void:
	_show_message("🎱  Player %d WINS!  Press R to restart" % winner, Color.LIME_GREEN)

func _refresh_hud() -> void:
	_turn_lbl.text = "▶  Player %d's Turn" % GameManager.current_player
	_p1_lbl.text   = "P1 · " + GameManager.get_player_type_label(1)
	_p2_lbl.text   = "P2 · " + GameManager.get_player_type_label(2)

func _show_message(text: String, col := Color.YELLOW) -> void:
	_msg_lbl.text = text
	_msg_lbl.add_theme_color_override("font_color", col)
	_msg_lbl.visible = text != ""

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		get_tree().reload_current_scene()
