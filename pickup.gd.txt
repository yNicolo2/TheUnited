extends RigidBody3D

var item: Dictionary = {}
var collected: bool = false
var mesh_node: MeshInstance3D

func _ready() -> void:
	add_to_group("pickups")

# call this after add_child
func setup(data: Dictionary, at: Vector3, kick: Vector3) -> void:
	item = data
	var box := BoxMesh.new()
	var side: float = clampf(0.22 + float(data["w"]) * 0.12, 0.22, 0.46)
	box.size = Vector3.ONE * side

	var mat := StandardMaterial3D.new()
	mat.albedo_color = data["color"]
	mat.roughness = 0.9

	mesh_node = MeshInstance3D.new()
	mesh_node.mesh = box
	mesh_node.material_override = mat
	mesh_node.scale = Vector3.ZERO
	add_child(mesh_node)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	col.shape = shape
	add_child(col)

	mass = 0.3 + float(data["w"]) * 0.6
	global_position = at
	linear_velocity = kick
	angular_velocity = Vector3(randf_range(-4.0, 4.0), randf_range(-2.0, 2.0), randf_range(-4.0, 4.0))

	var tw := create_tween()
	tw.tween_property(mesh_node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func collect() -> void:
	if collected:
		return
	collected = true
	freeze = true
	var tw := create_tween()
	tw.tween_property(mesh_node, "scale", Vector3.ZERO, 0.16).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
