extends CanvasLayer
class_name DialogueUI

signal dialogue_started
signal dialogue_ended
signal choice_selected(choice_id: String)

@onready var speaker_lbl: Label = $Box/Speaker
@onready var text_lbl: RichTextLabel = $Box/Text
@onready var choices_row: HBoxContainer = $Box/Choices   # ⬅ set to VBox if you changed it

var _lines: Array[String] = []
var _idx: int = 0
var _active: bool = false
var _pending_choices: Array = []  # [{label:String, id:String}]

func start_dialogue(speaker: String, lines: Array[String]) -> void:
	if lines.is_empty(): return
	_lines = lines.duplicate()
	_idx = 0
	_active = true
	visible = true
	speaker_lbl.text = speaker
	_render_choices([])
	emit_signal("dialogue_started")
	_show_current()

func is_active() -> bool:
	return _active

func next() -> void:
	if not _active: return
	if _pending_choices.size() > 0: return
	_idx += 1
	if _idx >= _lines.size(): _end()
	else: _show_current()

func show_choices(choices: Array) -> void:
	_pending_choices = choices.duplicate()
	_render_choices(_pending_choices)

func _render_choices(choices: Array) -> void:
	for c in choices_row.get_children():
		c.queue_free()
	if choices.is_empty(): return
	for ch in choices:
		var b := Button.new()
		b.text = String(ch.get("label", "Option"))
		var id := String(ch.get("id", ""))
		b.pressed.connect(func() -> void:
			_pending_choices.clear()
			_render_choices([])
			emit_signal("choice_selected", id)
		)
		choices_row.add_child(b)

func _show_current() -> void:
	text_lbl.bbcode_text = _lines[_idx]

func _end() -> void:
	_active = false
	visible = false
	_lines.clear()
	_idx = 0
	_render_choices([])
	emit_signal("dialogue_ended")

func close() -> void:
	_end()

# Helpers for continuing/LLM
func set_speaker(name: String) -> void:
	speaker_lbl.text = name

func append_line(line: String) -> void:
	_lines.append(line)
	if _idx == _lines.size() - 2:
		_idx = _lines.size() - 1
		_show_current()

func add_lines(lines: Array[String]) -> void:
	if lines.is_empty(): return
	for l in lines: _lines.append(l)
	if not _active:
		_active = true
		visible = true
		_idx = max(0, _lines.size() - lines.size())
		emit_signal("dialogue_started")
	_show_current()

func _unhandled_input(event: InputEvent) -> void:
	if not _active: return
	if (event.is_action_pressed("interact")
		or (event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE))
		or (event is InputEventMouseButton and event.pressed)):
		next()
