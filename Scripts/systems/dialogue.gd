extends Node
# Autoload name: Dialogue

var ui: DialogueUI

func _ready() -> void:
	# ⬇️ FIX PATH if your folder is 'Scenes' instead of 'scenes'
	var packed: PackedScene = preload("res://scenes/ui/DialogueUI.tscn")
	ui = packed.instantiate() as DialogueUI
	get_tree().root.call_deferred("add_child", ui)
	ui.hide()

func start(speaker: String, lines: Array[String]) -> void:
	if ui == null: return
	ui.start_dialogue(speaker, lines)

func is_active() -> bool:
	return ui != null and ui.is_active()

func choices(array_of_choices: Array, target: Object, method: String) -> void:
	if ui == null:
		return
	# Clear previous handler to avoid stacking
	for c in ui.choice_selected.get_connections():
		ui.choice_selected.disconnect(c.callable)
	ui.choice_selected.connect(func(id: String) -> void:
		if is_instance_valid(target) and target.has_method(method):
			target.call(method, id)
	)
	ui.show_choices(array_of_choices)

# Continue the current dialogue (append lines)
func continue_dialogue(speaker: String, lines: Array[String]) -> void:
	if ui == null or lines.is_empty(): return
	ui.set_speaker(speaker)
	ui.add_lines(lines)

# Append one line
func append_line(speaker: String, line: String) -> void:
	if ui == null or line == "": return
	ui.set_speaker(speaker)
	ui.append_line(line)

# Close/hide
func close() -> void:
	if ui != null and ui.visible:
		ui.close()
