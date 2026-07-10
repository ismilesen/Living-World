extends CharacterBody3D

enum GuardState { PATROL, ALERT, CHASE, CHASE_BANDIT, ATTACK_PLAYER, ATTACK_BANDIT }

@export var speed          : float = 3.0
@export var chase_speed    : float = 5.0
@export var arrive_radius  : float = 0.8
@export var attack_damage  : float = 25.0
@export var attack_cooldown: float = 1.5
@export var attack_range   : float = 1.8
@export var health         : float = 100.0
@export var max_health     : float = 100.0
@export var patrol_targets : Array[NodePath] = []

@onready var agent       : NavigationAgent3D = $Agent
@onready var _health_bar : Node3D            = $HealthBar3D

const GRAVITY := 20.0

var state         : GuardState     = GuardState.PATROL
var patrol_points : Array[Vector3] = []
var patrol_i      : int            = 0
var seen_player   : Node           = null
var seen_bandit   : Node           = null
var _patrol_wait  : bool           = false
var _attack_timer : float          = 0.0
var _is_dead      : bool           = false

func _ready() -> void:
	patrol_points.clear()
	for path in patrol_targets:
		var n := get_node_or_null(path)
		if n is Node3D:
			patrol_points.append((n as Node3D).global_position)

	if patrol_points.is_empty():
		push_warning("[Guard] No patrol targets set.")

	agent.target_desired_distance = arrive_radius
	agent.path_desired_distance   = 0.5

	if has_node("SightArea"):
		var sa := $SightArea as Area3D
		sa.body_entered.connect(_on_sight_body_entered)
		sa.body_exited.connect(_on_sight_body_exited)

	await get_tree().physics_frame
	if not patrol_points.is_empty():
		_set_next_patrol()

func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if Dialogue.is_active() or Chat.is_open():
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	match state:
		GuardState.PATROL:
			_handle_patrol()

		GuardState.ALERT:
			velocity.x = 0.0
			velocity.z = 0.0
			if seen_player and State.get_flag("player_wanted"):
				state = GuardState.CHASE
			elif not is_instance_valid(seen_player):
				_patrol_wait = false
				state = GuardState.PATROL
				_set_next_patrol()

		GuardState.CHASE:
			if is_instance_valid(seen_player):
				agent.target_position = seen_player.global_position
				var dist := global_position.distance_to(seen_player.global_position)
				if dist <= attack_range:
					state = GuardState.ATTACK_PLAYER
					_attack_timer = attack_cooldown
				else:
					_step_nav(chase_speed)
			else:
				seen_player  = null
				_patrol_wait = false
				state        = GuardState.PATROL
				_set_next_patrol()

		GuardState.CHASE_BANDIT:
			if is_instance_valid(seen_bandit):
				agent.target_position = seen_bandit.global_position
				var dist := global_position.distance_to(seen_bandit.global_position)
				if dist <= attack_range:
					state = GuardState.ATTACK_BANDIT
					_attack_timer = attack_cooldown
				else:
					_step_nav(chase_speed)
			else:
				seen_bandit  = null
				_patrol_wait = false
				state        = GuardState.PATROL
				_set_next_patrol()

		GuardState.ATTACK_PLAYER:
			_handle_attack_player(delta)

		GuardState.ATTACK_BANDIT:
			_handle_attack_bandit(delta)

	move_and_slide()

func _handle_patrol() -> void:
	if is_instance_valid(seen_player) and State.get_flag("player_wanted"):
		_patrol_wait = false
		state = GuardState.CHASE
		return
	if _patrol_wait:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var target  := agent.target_position
	var xz_dist := Vector2(global_position.x - target.x, global_position.z - target.z).length()
	if xz_dist <= arrive_radius:
		_patrol_wait = true
		await get_tree().create_timer(randf_range(1.0, 2.5)).timeout
		_patrol_wait = false
		if state == GuardState.PATROL:
			_set_next_patrol()
		return
	_step_nav(speed)

func _handle_attack_player(delta: float) -> void:
	if not is_instance_valid(seen_player):
		state = GuardState.PATROL
		_set_next_patrol()
		return
	var dist := global_position.distance_to(seen_player.global_position)
	if dist > attack_range + 1.0:
		state = GuardState.CHASE
		return
	velocity.x = 0.0
	velocity.z = 0.0
	var dir = seen_player.global_position - global_position
	dir.y = 0.0
	if dir.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 0.15)
	_attack_timer -= delta
	if _attack_timer <= 0.0:
		_attack_timer = attack_cooldown
		if seen_player.has_method("take_damage"):
			seen_player.take_damage(attack_damage)
		_flash(Color(1.0, 0.3, 0.1, 1))

func _handle_attack_bandit(delta: float) -> void:
	if not is_instance_valid(seen_bandit):
		seen_bandit  = null
		_patrol_wait = false
		state        = GuardState.PATROL
		_set_next_patrol()
		return
	var dist := global_position.distance_to(seen_bandit.global_position)
	if dist > attack_range + 1.0:
		state = GuardState.CHASE_BANDIT
		return
	velocity.x = 0.0
	velocity.z = 0.0
	var dir = seen_bandit.global_position - global_position
	dir.y = 0.0
	if dir.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 0.15)
	_attack_timer -= delta
	if _attack_timer <= 0.0:
		_attack_timer = attack_cooldown
		if seen_bandit.has_method("take_damage"):
			seen_bandit.take_damage(attack_damage)
		_flash(Color(1.0, 0.3, 0.1, 1))

func _step_nav(spd: float) -> void:
	var next := agent.get_next_path_position()
	var dir  := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	if dir.length() < 0.15:
		next = agent.target_position
		dir  = Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	if dir.length() > 0.05:
		dir        = dir.normalized()
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 0.12)
	else:
		velocity.x = 0.0
		velocity.z = 0.0

func _set_next_patrol() -> void:
	if patrol_points.is_empty():
		return
	agent.target_position = _project_to_nav(patrol_points[patrol_i])
	patrol_i = (patrol_i + 1) % patrol_points.size()

func _project_to_nav(pos: Vector3) -> Vector3:
	var map_rid := agent.get_navigation_map()
	if not map_rid.is_valid():
		return pos
	if NavigationServer3D.map_get_iteration_id(map_rid) == 0:
		return pos
	return NavigationServer3D.map_get_closest_point(map_rid, pos)

# --- Detection ---
func _on_sight_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		seen_player = body
		if State.get_flag("player_wanted"):
			state = GuardState.CHASE
		else:
			state = GuardState.ALERT
	elif body.is_in_group("bandit") and not is_instance_valid(seen_bandit):
		seen_bandit = body
		if state == GuardState.PATROL or state == GuardState.ALERT:
			state = GuardState.CHASE_BANDIT

func _on_sight_body_exited(body: Node) -> void:
	if body == seen_player:
		seen_player = null
		if state == GuardState.ALERT:
			_patrol_wait = false
			state = GuardState.PATROL
			_set_next_patrol()
		elif state == GuardState.CHASE and not State.get_flag("player_wanted"):
			_patrol_wait = false
			state = GuardState.PATROL
			_set_next_patrol()
	elif body == seen_bandit:
		seen_bandit = null
		if state == GuardState.CHASE_BANDIT or state == GuardState.ATTACK_BANDIT:
			_patrol_wait = false
			state = GuardState.PATROL
			_set_next_patrol()

# --- Health ---
func take_damage(amount: float) -> void:
	if _is_dead:
		return
	health = maxf(health - amount, 0.0)
	_health_bar.update(health, max_health)
	if health <= 0.0:
		_die()

func _die() -> void:
	_is_dead = true
	velocity  = Vector3.ZERO
	set_physics_process(false)
	State.add_event({"type": "guard_killed", "by": "player"})
	State.set_flag("player_wanted", false)
	_grey_out()
	await get_tree().create_timer(4.0).timeout
	queue_free()

func _grey_out() -> void:
	for child in get_children():
		if child is MeshInstance3D:
			var mat := (child as MeshInstance3D).get_surface_override_material(0)
			if mat is StandardMaterial3D:
				(mat as StandardMaterial3D).albedo_color = Color(0.5, 0.5, 0.5, 1)

func _flash(col: Color) -> void:
	var mi := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if not mi:
		return
	var mat := mi.get_surface_override_material(0) as StandardMaterial3D
	if not mat:
		return
	var orig := mat.albedo_color
	mat.albedo_color = col
	await get_tree().create_timer(0.18).timeout
	if is_inside_tree() and not _is_dead:
		mat.albedo_color = orig

# --- Dialogue ---
func talk_to_player() -> void:
	if Chat.is_open():
		return

	var lab_looted : bool   = State.get_flag("lab_looted")
	var intent     : String = "accuse_after_theft" if lab_looted else "greet_patrol"
	var fallback   : String = "Stop. The lab's been robbed." if lab_looted else "Evening. Keep to the lit streets."
	var ctx := {
		"lab_looted":    lab_looted,
		"player_wanted": State.get_flag("player_wanted")
	}

	var line: String = await LLM.generate_line(
		"village guard: calm but vigilant, speaks tersely",
		intent, ctx, fallback
	)

	Dialogue.start("Guard", ["[b]Guard:[/b] " + line])
	Dialogue.choices([
		{"label": "Confess"        if lab_looted else "...", "id": "confess" if lab_looted else "noop"},
		{"label": "Deny"           if lab_looted else "...", "id": "deny"    if lab_looted else "noop"},
		{"label": "Ask a question",                           "id": "chat"}
	], self, "_on_guard_choice")

func _on_guard_choice(id: String) -> void:
	match id:
		"confess":
			State.set_flag("player_wanted", true)
			var line: String = await LLM.generate_line(
				"guard: firm and dutiful", "arrest_after_confession",
				{"lab_looted": true, "player_wanted": true},
				"You'll come with me. Do not resist."
			)
			Dialogue.start("Guard", ["[b]Guard:[/b] " + line])
			state = GuardState.CHASE

		"deny":
			State.set_flag("player_suspect", true)
			var line: String = await LLM.generate_line(
				"guard: skeptical", "warn_after_denial",
				{"lab_looted": true, "player_wanted": false},
				"We'll be watching you. Don't leave town."
			)
			Dialogue.start("Guard", ["[b]Guard:[/b] " + line])

		"chat":
			Dialogue.close()
			Chat.open("Guard", "village guard: calm, vigilant, terse", func() -> Dictionary:
				return {
					"lab_looted":    State.get_flag("lab_looted"),
					"player_wanted": State.get_flag("player_wanted")
				}
			)

		"noop":
			pass
