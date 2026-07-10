extends CharacterBody3D

const SPEED          := 5.0
const GRAVITY        := 20.0
const MOUSE_SENS     := 0.003
const PITCH_MIN      := deg_to_rad(-50.0)
const PITCH_MAX      := deg_to_rad(60.0)
const ATTACK_DAMAGE  := 20.0

@export var health     : float = 100.0
@export var max_health : float = 100.0

@onready var spring_arm    : SpringArm3D = $SpringArm3D
@onready var interact_area : Area3D      = $InteractArea
@onready var _attack_area  : Area3D      = $AttackArea
@onready var _health_bar   : Node3D      = $HealthBar3D
@onready var _hp_label     : Label       = $PlayerHUD/HPLabel

var _is_dead     : bool    = false
var _respawn_pos : Vector3 = Vector3.ZERO

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_respawn_pos = global_position
	_update_hp_display()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			get_tree().quit()
		return

	if _ui_open():
		return

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotation.y         -= event.relative.x * MOUSE_SENS
		spring_arm.rotation.x -= event.relative.y * MOUSE_SENS
		spring_arm.rotation.x  = clamp(spring_arm.rotation.x, PITCH_MIN, PITCH_MAX)

	# Click to re-capture mouse after ESC
	if event is InputEventMouseButton and event.pressed:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if _ui_open():
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	var input := Vector2(
		Input.get_axis("move_left",  "move_right"),
		Input.get_axis("move_up",    "move_down")
	)

	if input != Vector2.ZERO:
		# Move relative to the player's current yaw (camera-relative WASD)
		var fwd   := -transform.basis.z
		var right :=  transform.basis.x
		var dir   := (fwd * -input.y + right * input.x).normalized()
		velocity.x = dir.x * SPEED
		velocity.z = dir.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0.0, SPEED)
		velocity.z = move_toward(velocity.z, 0.0, SPEED)

	move_and_slide()

func _process(_delta: float) -> void:
	# Release / recapture mouse based on UI state
	if _ui_open():
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	elif Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	if Input.is_action_just_pressed("interact"):
		_try_interact()

	if Input.is_action_just_pressed("attack"):
		_try_attack()

func _try_interact() -> void:
	var best  : Node = null
	var best_d := INF
	# Interactable objects take priority over NPC dialogue
	for body in interact_area.get_overlapping_bodies():
		if body.is_in_group("interactable") and body.has_method("interact"):
			var d := global_position.distance_to(body.global_position)
			if d < best_d:
				best_d = d
				best   = body
	if best:
		best.interact(self)
		return
	best_d = INF
	for body in interact_area.get_overlapping_bodies():
		if body.is_in_group("npc") and body.has_method("talk_to_player"):
			var d := global_position.distance_to(body.global_position)
			if d < best_d:
				best_d = d
				best   = body
	if best:
		best.talk_to_player()

func _try_attack() -> void:
	if _is_dead:
		return
	var best  : Node = null
	var best_d := INF
	for body in _attack_area.get_overlapping_bodies():
		if not body.is_in_group("player") and body.has_method("take_damage"):
			var d := global_position.distance_to(body.global_position)
			if d < best_d:
				best_d = d
				best   = body
	if best:
		best.take_damage(ATTACK_DAMAGE)

func take_damage(amount: float) -> void:
	if _is_dead:
		return
	health = maxf(health - amount, 0.0)
	_health_bar.update(health, max_health)
	_update_hp_display()
	if health <= 0.0:
		_die()

func _die() -> void:
	_is_dead = true
	velocity  = Vector3.ZERO
	await get_tree().create_timer(1.5).timeout
	_respawn()

func _respawn() -> void:
	health    = max_health
	_is_dead  = false
	global_position = _respawn_pos
	velocity  = Vector3.ZERO
	State.set_flag("player_wanted", false)
	_health_bar.update(health, max_health)
	_update_hp_display()

func _update_hp_display() -> void:
	if _hp_label:
		_hp_label.text = "HP  %d / %d" % [int(health), int(max_health)]

func _ui_open() -> bool:
	return (typeof(Dialogue) != TYPE_NIL and Dialogue.is_active()) \
		or (typeof(Chat)     != TYPE_NIL and Chat.is_open())
