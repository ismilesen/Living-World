extends StaticBody3D

var _used : bool = false
var _screen_mat : StandardMaterial3D = null

@onready var _prompt_lbl : Label3D = $PromptLabel
@onready var _screen_mi  : MeshInstance3D = $Screen

func _ready() -> void:
	_prompt_lbl.visible = false
	var mat := _screen_mi.get_surface_override_material(0)
	if mat is StandardMaterial3D:
		_screen_mat = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		_screen_mi.set_surface_override_material(0, _screen_mat)
	if has_node("InteractArea"):
		($InteractArea as Area3D).body_entered.connect(_on_body_entered)
		($InteractArea as Area3D).body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player") and not _used:
		_prompt_lbl.visible = true

func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_prompt_lbl.visible = false

func interact(_caller: Node) -> void:
	if _used:
		Dialogue.start("Terminal", [
			"[b][color=cyan]TERMINAL:[/color][/b]  Data already transferred. This terminal is locked."
		])
		return

	_used = true
	_prompt_lbl.visible = false
	State.set_flag("lab_looted", true)
	State.set_flag("player_wanted", true)
	State.add_event({"type": "lab_looted", "by": "player"})

	if _screen_mat:
		_screen_mat.albedo_color = Color(1.0, 0.12, 0.08, 1)
		_screen_mat.emission     = Color(0.8, 0.04, 0.04, 1)

	Dialogue.start("Terminal", [
		"[b][color=cyan]TERMINAL:[/color][/b]  [color=green]ACCESSING...[/color]   [color=green]CONNECTION ESTABLISHED.[/color]",
		"[b][color=cyan]TERMINAL:[/color][/b]  [color=yellow]WARNING: Transferring classified research data (72.4 GB)...[/color]",
		"[b][color=red]TERMINAL:[/color][/b]  [color=red]ALERT: Unauthorised access detected. Security units have been notified.[/color]"
	])
