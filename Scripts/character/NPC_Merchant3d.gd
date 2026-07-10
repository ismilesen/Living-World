extends CharacterBody3D

enum MState { IDLE, MOVE, TALKING }

@export var speed               : float  = 2.0
@export var arrive_radius       : float  = 0.5
@export var wander_radius       : float  = 6.0
@export var idle_wait_seconds   : float  = 2.5
@export var player_chase_radius : float  = 8.0
@export var stall_home             : Vector3 = Vector3.ZERO
@export var chase_probability      : float   = 0.3
@export var chase_cooldown_seconds : float   = 4.0
@export var approach_buffer        : float   = 3.0
@export var health                 : float   = 80.0
@export var max_health             : float   = 80.0

@onready var agent       : NavigationAgent3D = $Agent
@onready var _health_bar : Node3D            = $HealthBar3D

const GRAVITY := 20.0

var _state            : MState                  = MState.IDLE
var _player           : Node3D                  = null
var _idle_timer       : SceneTreeTimer          = null
var _rng              : RandomNumberGenerator   = RandomNumberGenerator.new()
var _next_chase_time  : float                   = 0.0
var _is_dead          : bool                    = false

func _ready() -> void:
	_rng.randomize()
	if stall_home == Vector3.ZERO:
		stall_home = global_position
	agent.target_desired_distance = arrive_radius

	var p := get_tree().get_first_node_in_group("player")
	if p is Node3D:
		_player = p as Node3D

	# Wait one physics frame so NavigationServer completes its first map sync
	await get_tree().physics_frame
	_pick_next_action()

func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if Chat.is_open():
		if _state != MState.TALKING:
			_pause_for_dialogue()
		move_and_slide()
		return

	match _state:
		MState.TALKING:
			velocity.x = 0.0
			velocity.z = 0.0
		MState.IDLE:
			velocity.x = 0.0
			velocity.z = 0.0
		MState.MOVE:
			_move_along_path()

	move_and_slide()

func _move_along_path() -> void:
	var target  := agent.target_position
	var xz_dist := Vector2(global_position.x - target.x, global_position.z - target.z).length()
	if xz_dist <= agent.target_desired_distance:
		_arrived()
		return
	var next := agent.get_next_path_position()
	var dir  := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	# Fallback: path not ready yet — move straight to target
	if dir.length() < 0.15:
		next = target
		dir  = Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	if dir.length() > 0.1:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0

func _arrived() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_state = MState.IDLE
	agent.target_desired_distance = arrive_radius
	_idle_timer = get_tree().create_timer(idle_wait_seconds)
	_idle_timer.timeout.connect(_on_idle_timeout, Object.CONNECT_ONE_SHOT)

func _on_idle_timeout() -> void:
	_pick_next_action()

func _pick_next_action() -> void:
	if _state == MState.TALKING:
		return

	if _player != null and is_instance_valid(_player):
		var dist := global_position.distance_to(_player.global_position)
		var now  := float(Time.get_ticks_msec()) / 1000.0
		if dist <= player_chase_radius and now >= _next_chase_time and _rng.randf() < chase_probability:
			var to_me := (global_position - _player.global_position)
			to_me.y   = 0.0
			if to_me.length() > approach_buffer:
				var target := _player.global_position + to_me.normalized() * approach_buffer
				target.y   = global_position.y
				_go_to(_project_to_nav(target), maxf(approach_buffer * 0.4, arrive_radius))
			else:
				_idle_brief()
			_next_chase_time = now + chase_cooldown_seconds
			return

	if _rng.randf() < 0.7:
		_go_to(_random_wander_point())
	else:
		_go_to(_project_to_nav(stall_home))

func _idle_brief() -> void:
	_state = MState.IDLE
	_idle_timer = get_tree().create_timer(idle_wait_seconds)
	_idle_timer.timeout.connect(_on_idle_timeout, Object.CONNECT_ONE_SHOT)

func _go_to(target: Vector3, desired_dist: float = -1.0) -> void:
	if desired_dist >= 0.0:
		agent.target_desired_distance = desired_dist
	agent.target_position = target
	await get_tree().process_frame
	_state = MState.MOVE

func _random_wander_point() -> Vector3:
	var angle := _rng.randf() * TAU
	var r     := _rng.randf_range(wander_radius * 0.25, wander_radius)
	var pt    := stall_home + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
	return _project_to_nav(pt)

func _project_to_nav(pos: Vector3) -> Vector3:
	var map_rid := agent.get_navigation_map()
	if not map_rid.is_valid():
		return pos
	if NavigationServer3D.map_get_iteration_id(map_rid) == 0:
		return pos
	return NavigationServer3D.map_get_closest_point(map_rid, pos)

func _pause_for_dialogue() -> void:
	_state = MState.TALKING
	velocity  = Vector3.ZERO
	agent.target_position = global_position
	_idle_timer = null

# --- Health ---
func take_damage(amount: float, attacker: Node = null) -> void:
	if _is_dead:
		return
	health = maxf(health - amount, 0.0)
	_health_bar.update(health, max_health)
	if health <= 0.0:
		_die()
		return
	if attacker and is_instance_valid(attacker):
		_flee_from_threat(attacker as Node3D)

func _die() -> void:
	_is_dead = true
	velocity  = Vector3.ZERO
	set_physics_process(false)
	State.add_event({"type": "merchant_killed", "by": "bandit"})
	for child in get_children():
		if child is MeshInstance3D:
			var mat := (child as MeshInstance3D).get_surface_override_material(0)
			if mat is StandardMaterial3D:
				(mat as StandardMaterial3D).albedo_color = Color(0.5, 0.5, 0.5, 1)
	await get_tree().create_timer(4.0).timeout
	queue_free()

func _flee_from_threat(threat: Node3D) -> void:
	var dir := (global_position - threat.global_position)
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	var flee_pos := global_position + dir.normalized() * 12.0
	flee_pos.y = global_position.y
	_go_to(_project_to_nav(flee_pos))

# --- Dialogue / Chat ---
func talk_to_player() -> void:
	if Chat.is_open():
		return
	_pause_for_dialogue()

	var ctx := {
		"lab_looted":    State.get_flag("lab_looted"),
		"player_wanted": State.get_flag("player_wanted")
	}
	var line: String = await LLM.generate_line(
		"village merchant: cheerful, eager to make a sale",
		"invite_player_to_shop", ctx,
		"Welcome traveler! Care to browse my wares?"
	)

	Dialogue.start("Merchant", ["[b]Merchant:[/b] " + line])
	Dialogue.choices([
		{"label": "Show me your goods", "id": "browse"},
		{"label": "Ask a question",     "id": "chat"},
		{"label": "Not today",          "id": "leave"}
	], self, "_on_merchant_choice")
	_bind_dialogue_resume()

func _on_merchant_choice(id: String) -> void:
	match id:
		"browse":
			var ctx := {"lab_looted": State.get_flag("lab_looted"), "player_wanted": State.get_flag("player_wanted")}
			var line: String = await LLM.generate_line(
				"village merchant: cheerful but absent-minded, just realized he sold out today",
				"apologize_for_no_goods", ctx,
				"Oh! Sold my whole stock earlier. My apologies!"
			)
			State.add_event({"type": "asked_for_goods", "by": "player"})
			Dialogue.start("Merchant", ["[b]Merchant:[/b] " + line])
			_bind_dialogue_resume()

		"chat":
			Dialogue.close()
			Chat.open("Merchant", "village merchant: cheerful, chatty, a little pushy about sales",
				func() -> Dictionary:
					return {"lab_looted": State.get_flag("lab_looted"), "player_wanted": State.get_flag("player_wanted")}
			)
			_bind_chat_resume()

		"leave":
			var ctx := {"lab_looted": State.get_flag("lab_looted"), "player_wanted": State.get_flag("player_wanted")}
			var line: String = await LLM.generate_line(
				"village merchant: easily offended, grumpy when rejected",
				"scold_customer_for_leaving_without_purchase", ctx,
				"Hmph! Fine — don't waste my time then."
			)
			Dialogue.start("Merchant", ["[b]Merchant:[/b] " + line])
			_bind_dialogue_resume()

func _bind_dialogue_resume() -> void:
	if Dialogue.ui != null and not Dialogue.ui.dialogue_ended.is_connected(_on_convo_ended):
		Dialogue.ui.dialogue_ended.connect(_on_convo_ended, Object.CONNECT_ONE_SHOT)

func _bind_chat_resume() -> void:
	if Chat.ui != null and not Chat.ui.chat_closed.is_connected(_on_convo_ended):
		Chat.ui.chat_closed.connect(_on_convo_ended, Object.CONNECT_ONE_SHOT)

func _on_convo_ended() -> void:
	await get_tree().process_frame
	_state = MState.IDLE
	_pick_next_action()
