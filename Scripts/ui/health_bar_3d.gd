extends Node3D

@onready var _fg : MeshInstance3D = $Foreground

var _mat : StandardMaterial3D = null

func _ready() -> void:
	var mat := _fg.get_surface_override_material(0)
	if mat is StandardMaterial3D:
		_mat = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		_fg.set_surface_override_material(0, _mat)
	visible = false

func update(current: float, maximum: float) -> void:
	if maximum <= 0.0:
		return
	var ratio := clampf(current / maximum, 0.0, 1.0)
	_fg.scale.x = ratio
	_fg.position.x = 0.5 * (ratio - 1.0)
	visible = current < maximum
	if _mat:
		if ratio > 0.6:
			_mat.albedo_color = Color(0.1, 0.85, 0.1, 1)
		elif ratio > 0.3:
			_mat.albedo_color = Color(0.95, 0.75, 0.0, 1)
		else:
			_mat.albedo_color = Color(0.9, 0.12, 0.1, 1)
