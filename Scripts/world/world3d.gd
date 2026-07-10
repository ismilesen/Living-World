extends Node3D

const TREE = preload("res://Scenes/world/tree3d.tscn")

@onready var nav_region: NavigationRegion3D = $NavigationRegion3D

func _ready() -> void:
	var nm := nav_region.navigation_mesh
	nm.geometry_source_geometry_mode  = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nm.geometry_parsed_geometry_type  = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_region.bake_navigation_mesh(false)
	print("[World3D] Navigation mesh baked.")
	_spawn_trees()
	_spawn_rocks()

func _spawn_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	_ring(rng, 44.0, 5.5)
	_ring(rng, 49.0, 5.2)
	_ring(rng, 54.0, 5.8)

func _ring(rng: RandomNumberGenerator, dist: float, step: float) -> void:
	var count := int(TAU * dist / step)
	for i in range(count):
		var angle := (float(i) / float(count)) * TAU + rng.randf_range(-0.1, 0.1)
		var r := dist + rng.randf_range(-2.5, 2.5)
		var tree := TREE.instantiate()
		tree.position = Vector3(cos(angle) * r, 0.0, sin(angle) * r)
		tree.rotation.y = rng.randf() * TAU
		var s := rng.randf_range(0.7, 1.5)
		tree.scale = Vector3(s, s, s)
		add_child(tree)

func _spawn_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77

	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.5
	rock_mesh.height = 0.72
	rock_mesh.rings = 3
	rock_mesh.radial_segments = 6

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.50, 0.46, 0.4, 1)
	rock_mat.roughness = 0.95
	rock_mesh.surface_set_material(0, rock_mat)

	for _i in range(55):
		var angle := rng.randf() * TAU
		var r     := rng.randf_range(10.0, 40.0)
		var mi    := MeshInstance3D.new()
		mi.mesh      = rock_mesh
		mi.position  = Vector3(
			cos(angle) * r,
			rng.randf_range(-0.05, 0.2),
			sin(angle) * r
		)
		mi.rotation  = Vector3(
			rng.randf_range(-0.3, 0.3),
			rng.randf() * TAU,
			rng.randf_range(-0.2, 0.2)
		)
		mi.scale = Vector3(
			rng.randf_range(0.35, 1.2),
			rng.randf_range(0.22, 0.7),
			rng.randf_range(0.35, 1.1)
		)
		add_child(mi)
