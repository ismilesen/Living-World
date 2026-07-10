extends CharacterBody3D

enum BanditState { PATROL, CHASE, ATTACK, FLEE, CHASE_MERCHANT, ATTACK_MERCHANT, DEFEATED }

@export var speed            : float = 2.5
@export var chase_speed      : float = 4.5
@export var arrive_radius    : float = 0.8
@export var sight_range      : float = 8.0
@export var attack_range     : float = 2.0
@export var attack_damage    : float = 20.0
@export var attack_cooldown  : float = 1.5
@export var health           : float = 100.0
@export var max_health       : float = 100.0
@export var patrol_targets   : Array[NodePath] = []

@onready var agent       : NavigationAgent3D = $Agent
@onready var mesh_inst   : MeshInstance3D    = $MeshInstance3D
@onready var _health_bar : Node3D            = $HealthBar3D

const GRAVITY            := 20.0
const CHASE_PERSIST_SECS := 8.0
const GUARD_FLEE_RANGE   := 14.0

var state                : BanditState   = BanditState.PATROL
var patrol_points        : Array[Vector3] = []
var patrol_i             : int            = 0
var seen_player          : Node           = null
var seen_merchant        : Node           = null
var flee_target          : Vector3        = Vector3.ZERO
var is_defeated          : bool           = false
var combat_wins          : int            = 0
var combat_losses        : int            = 0
var _original_mat_color  : Color          = Color.WHITE
var _in_combat_dialogue  : bool           = false
var _player_visible      : bool           = false
var _chase_persist_timer : float          = 0.0
var _patrol_wait         : bool           = false
var _attack_timer        : float          = 0.0
var _is_dead             : bool           = false

func _ready() -> void:
	patrol_points.clear()
	for path in patrol_targets:
		var n := get_node_or_null(path)
		if n is Node3D:
			patrol_points.append((n as Node3D).global_position)

	if patrol_points.is_empty():
		_generate_patrol()

	agent.target_desired_distance = arrive_radius
	agent.path_desired_distance   = 0.5

	if has_node("SightArea"):
		($SightArea as Area3D).body_entered.connect(_on_sight_entered)
		($SightArea as Area3D).body_exited.connect(_on_sight_exited)

	if has_node("AttackArea"):
		($AttackArea as Area3D).body_entered.connect(_on_attack_entered)

	if mesh_inst:
		var mat := mesh_inst.get_surface_override_material(0)
		if mat is StandardMaterial3D:
			_original_mat_color = (mat as StandardMaterial3D).albedo_color

	await get_tree().physics_frame
	_set_next_patrol()

func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if Dialogue.is_active() or Chat.is_open():
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	if state != BanditState.FLEE:
		_check_guard_proximity()

	match state:
		BanditState.PATROL:          _handle_patrol()
		BanditState.CHASE:           _handle_chase(delta)
		BanditState.ATTACK:          _handle_attack()
		BanditState.FLEE:            _handle_flee()
		BanditState.CHASE_MERCHANT:  _handle_chase_merchant()
		BanditState.ATTACK_MERCHANT: _handle_attack_merchant(delta)
		BanditState.DEFEATED:
			velocity.x = 0.0
			velocity.z = 0.0

	move_and_slide()

# --- Patrol / Chase / Attack (player) ---
func _handle_patrol() -> void:
	if _patrol_wait:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var target  := agent.target_position
	var xz_dist := Vector2(global_position.x - target.x, global_position.z - target.z).length()
	if xz_dist <= arrive_radius:
		_patrol_wait = true
		await get_tree().create_timer(randf_range(1.0, 3.0)).timeout
		_patrol_wait = false
		if state == BanditState.PATROL:
			_set_next_patrol()
		return
	_step_nav(speed)

func _handle_chase(delta: float) -> void:
	if not is_instance_valid(seen_player):
		_patrol_wait = false
		state = BanditState.PATROL
		_set_next_patrol()
		return

	if _player_visible:
		_chase_persist_timer = CHASE_PERSIST_SECS
	else:
		_chase_persist_timer -= delta
		if _chase_persist_timer <= 0.0:
			seen_player     = null
			_player_visible = false
			_patrol_wait    = false
			state           = BanditState.PATROL
			_set_next_patrol()
			return

	agent.target_position = seen_player.global_position
	if global_position.distance_to(seen_player.global_position) <= attack_range:
		state = BanditState.ATTACK
		return
	_step_nav(chase_speed)

func _handle_attack() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_instance_valid(seen_player):
		state = BanditState.CHASE
		return
	if global_position.distance_to(seen_player.global_position) > attack_range:
		state = BanditState.CHASE
		return
	if not _in_combat_dialogue:
		_threaten_player()

func _handle_flee() -> void:
	var target  := agent.target_position
	var xz_dist := Vector2(global_position.x - target.x, global_position.z - target.z).length()
	if xz_dist <= arrive_radius:
		_patrol_wait = false
		state = BanditState.PATROL
		_set_next_patrol()
		return
	_step_nav(chase_speed)

# --- Merchant Combat ---
func _handle_chase_merchant() -> void:
	if not is_instance_valid(seen_merchant):
		seen_merchant = null
		state = BanditState.PATROL
		_set_next_patrol()
		return
	# Player spotted — switch priority to player
	if is_instance_valid(seen_player) and _player_visible:
		state = BanditState.CHASE
		return
	agent.target_position = seen_merchant.global_position
	var dist := global_position.distance_to(seen_merchant.global_position)
	if dist <= attack_range:
		state = BanditState.ATTACK_MERCHANT
		_attack_timer = attack_cooldown
		return
	_step_nav(speed)

func _handle_attack_merchant(delta: float) -> void:
	if not is_instance_valid(seen_merchant):
		seen_merchant = null
		state = BanditState.PATROL
		_set_next_patrol()
		return
	if is_instance_valid(seen_player) and _player_visible:
		state = BanditState.CHASE
		return
	var dist := global_position.distance_to(seen_merchant.global_position)
	if dist > attack_range + 0.8:
		state = BanditState.CHASE_MERCHANT
		return
	velocity.x = 0.0
	velocity.z = 0.0
	var dir = seen_merchant.global_position - global_position
	dir.y = 0.0
	if dir.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 0.15)
	_attack_timer -= delta
	if _attack_timer <= 0.0:
		_attack_timer = attack_cooldown
		if seen_merchant.has_method("take_damage"):
			seen_merchant.call("take_damage", attack_damage, self)
		_flash(Color(1.0, 0.5, 0.0))

# --- Nav ---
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

func _generate_patrol() -> void:
	var center := global_position
	for i in range(4):
		var angle := (i * PI * 0.5) + randf() * PI * 0.25
		var r     := randf_range(4.0, 8.0)
		patrol_points.append(center + Vector3(cos(angle) * r, 0.0, sin(angle) * r))

func _project_to_nav(pos: Vector3) -> Vector3:
	var map_rid := agent.get_navigation_map()
	if not map_rid.is_valid():
		return pos
	if NavigationServer3D.map_get_iteration_id(map_rid) == 0:
		return pos
	return NavigationServer3D.map_get_closest_point(map_rid, pos)

func _check_guard_proximity() -> void:
	for node in get_tree().get_nodes_in_group("guard"):
		if node is Node3D:
			if global_position.distance_to((node as Node3D).global_position) < GUARD_FLEE_RANGE:
				_flee_from(node as Node3D)
				return

# --- Detection ---
func _on_sight_entered(body: Node) -> void:
	if body.is_in_group("player") and not _is_dead:
		seen_player          = body
		_player_visible      = true
		_chase_persist_timer = CHASE_PERSIST_SECS
		if State.is_player_wanted() and randf() < 0.3:
			_offer_alliance()
		else:
			state = BanditState.CHASE
	elif body.is_in_group("merchant") and not _is_dead and not is_instance_valid(seen_merchant):
		seen_merchant = body
		if state == BanditState.PATROL:
			state = BanditState.CHASE_MERCHANT

func _on_sight_exited(body: Node) -> void:
	if body == seen_player:
		_player_visible = false
	elif body == seen_merchant:
		seen_merchant = null
		if state == BanditState.CHASE_MERCHANT or state == BanditState.ATTACK_MERCHANT:
			_patrol_wait = false
			state = BanditState.PATROL
			_set_next_patrol()

func _on_attack_entered(body: Node) -> void:
	if body.is_in_group("player") and not _is_dead:
		state = BanditState.ATTACK

# --- Health ---
func take_damage(amount: float) -> void:
	if _is_dead:
		return
	health = maxf(health - amount, 0.0)
	_health_bar.update(health, max_health)
	if health <= 0.0:
		_defeated()

func _defeated() -> void:
	_is_dead    = true
	is_defeated = true
	state       = BanditState.DEFEATED
	velocity    = Vector3.ZERO
	set_physics_process(false)
	State.add_event({"type": "bandit_defeated", "by": "player"})
	State.change_reputation(15)
	_grey_out()
	await get_tree().create_timer(4.0).timeout
	queue_free()

func _grey_out() -> void:
	for child in get_children():
		if child is MeshInstance3D:
			var mat := (child as MeshInstance3D).get_surface_override_material(0)
			if mat is StandardMaterial3D:
				(mat as StandardMaterial3D).albedo_color = Color(0.5, 0.5, 0.5, 1)

func _flash(color: Color) -> void:
	if not mesh_inst:
		return
	var mat := mesh_inst.get_surface_override_material(0)
	if not mat is StandardMaterial3D:
		return
	var sm := mat as StandardMaterial3D
	sm.albedo_color = color
	await get_tree().create_timer(0.18).timeout
	if is_inside_tree() and not _is_dead:
		sm.albedo_color = _original_mat_color

func _flee_from(threat: Node3D) -> void:
	var dir := (global_position - threat.global_position)
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = -transform.basis.z
	flee_target           = global_position + dir.normalized() * 16.0
	flee_target.y         = 0.0
	agent.target_position = _project_to_nav(flee_target)
	state                 = BanditState.FLEE
	seen_player           = null
	_player_visible       = false

# --- Dialogue (player combat) ---
func talk_to_player() -> void:
	if _is_dead:
		return
	if state == BanditState.ATTACK:
		_threaten_player()
	elif State.is_player_wanted() and randf() < 0.5:
		_offer_alliance()
	else:
		_threaten_player()

func _threaten_player() -> void:
	if _in_combat_dialogue:
		return
	_in_combat_dialogue = true
	var ctx := {"player_wanted": State.is_player_wanted(), "bandit_health": health}
	var line: String = await LLM.generate_line(
		"wilderness bandit: aggressive, threatening, demands tribute",
		"threaten_player", ctx,
		"Hand over your gold, or face the consequences!"
	)
	Dialogue.start("Bandit", ["[b]Bandit:[/b] " + line])
	Dialogue.choices([
		{"label": "Fight back",     "id": "fight"},
		{"label": "Pay tribute",    "id": "pay"},
		{"label": "Try to escape",  "id": "escape"},
		{"label": "Ask a question", "id": "chat"}
	], self, "_on_bandit_choice")

func _offer_alliance() -> void:
	if _in_combat_dialogue:
		return
	_in_combat_dialogue = true
	var ctx := {"player_wanted": State.is_player_wanted()}
	var line: String = await LLM.generate_line(
		"wilderness bandit: opportunistic, sees potential ally",
		"offer_alliance", ctx,
		"Ah, a fellow outlaw! Perhaps we could work together..."
	)
	Dialogue.start("Bandit", ["[b]Bandit:[/b] " + line])
	Dialogue.choices([
		{"label": "Accept alliance", "id": "accept"},
		{"label": "Decline",         "id": "decline"},
		{"label": "Ask a question",  "id": "chat"}
	], self, "_on_bandit_choice")

func _on_bandit_choice(id: String) -> void:
	_in_combat_dialogue = false
	match id:
		"fight":   _start_combat()
		"pay":     _demand_tribute()
		"escape":  _allow_escape()
		"accept":  _form_alliance()
		"decline": _become_hostile()
		"chat":
			Dialogue.close()
			Chat.open("Bandit",
				"wilderness bandit: gruff, opportunistic, aggressive, but will talk if pressed",
				func() -> Dictionary:
					return {
						"player_wanted": State.is_player_wanted(),
						"bandit_health": health,
						"combat_wins":   combat_wins,
						"combat_losses": combat_losses
					}
			)
			if Chat.ui and not Chat.ui.chat_closed.is_connected(_on_chat_closed):
				Chat.ui.chat_closed.connect(_on_chat_closed, Object.CONNECT_ONE_SHOT)

func _on_chat_closed() -> void:
	_patrol_wait = false
	state = BanditState.PATROL
	_set_next_patrol()

func _start_combat() -> void:
	if randf() < 0.5:
		_player_wins()
	else:
		_bandit_wins()

func _player_wins() -> void:
	combat_losses += 1
	State.add_event({"type": "defeated_bandit", "by": "player"})
	State.change_reputation(10)
	_flash(Color.RED)
	var line: String = await LLM.generate_line(
		"wilderness bandit: defeated, humiliated",
		"bandit_defeated", {},
		"You got lucky this time!"
	)
	Dialogue.continue_dialogue("Bandit", ["[b]Bandit:[/b] " + line])
	if is_instance_valid(seen_player):
		_flee_from(seen_player)
	else:
		_patrol_wait = false
		state = BanditState.PATROL
		_set_next_patrol()
	await get_tree().create_timer(3.0).timeout
	if state == BanditState.FLEE:
		_patrol_wait = false
		state = BanditState.PATROL
		_set_next_patrol()

func _bandit_wins() -> void:
	combat_wins += 1
	State.add_event({"type": "robbed_by_bandit", "by": "player"})
	State.change_reputation(-15)
	_flash(Color.GREEN)
	var line: String = await LLM.generate_line(
		"wilderness bandit: victorious, arrogant",
		"bandit_victory", {},
		"Ha! Hand over everything you've got!"
	)
	Dialogue.continue_dialogue("Bandit", ["[b]Bandit:[/b] " + line])
	_patrol_wait = false
	state = BanditState.PATROL
	_set_next_patrol()

func _demand_tribute() -> void:
	State.add_event({"type": "paid_tribute", "to": "bandit", "amount": 50})
	State.change_reputation(-10)
	var line: String = await LLM.generate_line(
		"wilderness bandit: satisfied, slightly less hostile",
		"accept_tribute", {},
		"Smart choice. Now get lost."
	)
	Dialogue.continue_dialogue("Bandit", ["[b]Bandit:[/b] " + line])
	_patrol_wait = false
	state = BanditState.PATROL
	_set_next_patrol()

func _allow_escape() -> void:
	_patrol_wait = false
	state = BanditState.PATROL
	_set_next_patrol()
	Dialogue.continue_dialogue("Bandit", ["[b]Bandit:[/b] Run while you can!"])

func _form_alliance() -> void:
	State.add_event({"type": "allied_with_bandit", "by": "player"})
	State.change_reputation(-20)
	var line: String = await LLM.generate_line(
		"wilderness bandit: pleased, considers player an ally",
		"alliance_formed", {},
		"Excellent! We'll make a fine team."
	)
	Dialogue.continue_dialogue("Bandit", ["[b]Bandit:[/b] " + line])
	_patrol_wait = false
	state = BanditState.PATROL
	_set_next_patrol()

func _become_hostile() -> void:
	Dialogue.continue_dialogue("Bandit", ["[b]Bandit:[/b] Your loss! Now you'll pay!"])
	state = BanditState.CHASE
