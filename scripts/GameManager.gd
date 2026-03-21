extends Node

# ── Signals ──────────────────────────────────────────────────────────────────
signal turn_changed(player: int)
signal ball_pocketed(ball_number: int)
signal game_over(winner: int)
signal foul_committed(player: int)
signal cue_ball_scratched

# ── Enums / State ─────────────────────────────────────────────────────────────
enum GameState { AIMING, SHOOTING, PLACING_CUE, GAME_OVER }

var game_state: GameState = GameState.AIMING
var current_player: int = 1
# -1 = unassigned, 0 = solids (1-7), 1 = stripes (9-15)
var player_type: Dictionary = { 1: -1, 2: -1 }

var all_balls: Array = []
var cue_ball: RigidBody3D = null
var pocketed_this_turn: Array[int] = []
var legal_pocket_this_turn: bool = false

# ── Registration ──────────────────────────────────────────────────────────────
func register_ball(ball: RigidBody3D) -> void:
	all_balls.append(ball)

func set_cue_ball(ball: RigidBody3D) -> void:
	cue_ball = ball

# ── Ball Pocketed ─────────────────────────────────────────────────────────────
func on_ball_pocketed(ball) -> void:
	var num: int = ball.ball_number

	if num == 0:              # cue ball scratch
		_handle_scratch()
		return

	pocketed_this_turn.append(num)
	ball.pocket()

	if num == 8:
		_handle_eight_ball()
		return

	var is_solid := num >= 1 and num <= 7

	# Assign types on first pocket
	if player_type[current_player] == -1:
		player_type[current_player] = 0 if is_solid else 1
		player_type[3 - current_player] = 1 if is_solid else 0

	var my_is_solid: bool = player_type[current_player] == 0
	if (my_is_solid and is_solid) or (not my_is_solid and not is_solid):
		legal_pocket_this_turn = true

	ball_pocketed.emit(num)

func _handle_scratch() -> void:
	cue_ball_scratched.emit()
	foul_committed.emit(current_player)
	_switch_turn(true)

func _handle_eight_ball() -> void:
	var my_type: int = player_type[current_player]
	if my_type == -1 or _count_balls_remaining(current_player) > 0:
		game_over.emit(3 - current_player)  # pocketed 8 early → lose
	else:
		game_over.emit(current_player)      # win!
	game_state = GameState.GAME_OVER

# ── Turn Logic ────────────────────────────────────────────────────────────────
func on_shot_complete() -> void:
	if game_state == GameState.GAME_OVER:
		return
	if pocketed_this_turn.is_empty() or not legal_pocket_this_turn:
		_switch_turn(false)
	else:
		# Valid pocket – same player shoots again
		pocketed_this_turn.clear()
		legal_pocket_this_turn = false
		game_state = GameState.AIMING

func _switch_turn(is_foul: bool) -> void:
	pocketed_this_turn.clear()
	legal_pocket_this_turn = false
	current_player = 3 - current_player
	game_state = GameState.PLACING_CUE if is_foul else GameState.AIMING
	turn_changed.emit(current_player)

# ── Helpers ───────────────────────────────────────────────────────────────────
func _count_balls_remaining(player: int) -> int:
	var t: int = player_type[player]
	var count: int = 0
	for b in all_balls:
		if not is_instance_valid(b) or b.is_pocketed or b.ball_number == 0 or b.ball_number == 8:
			continue
		if t == 0 and b.ball_number <= 7:
			count += 1
		elif t == 1 and b.ball_number >= 9:
			count += 1
	return count

func are_all_balls_stopped() -> bool:
	for b in all_balls:
		if not is_instance_valid(b) or b.is_pocketed:
			continue
		if b.sleeping:
			continue
		if b.linear_velocity.length() > 0.1 or b.angular_velocity.length() > 0.1:
			return false
	return true

func get_player_type_label(player: int) -> String:
	match player_type[player]:
		0: return "Solids (1-7)"
		1: return "Stripes (9-15)"
		_: return "Unassigned"
