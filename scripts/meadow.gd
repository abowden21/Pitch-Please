extends Node3D
## Lightweight decorative perimeter for the campsite. Everything is visual only.

const TREE_SCENE := preload("res://assets/models/pine_tree.glb")
const ROCK_SCENE := preload("res://assets/models/rock.glb")
const SHRUB_SCENE := preload("res://assets/models/alpine_shrub.glb")
const MUSHROOM_SCENE := preload("res://assets/models/toadstools.glb")

var _rng := RandomNumberGenerator.new()
var _pines: Array[Transform3D] = []


func _ready() -> void:
	_rng.seed = 47291
	_add_mountain_ridges()
	_add_bluffs()
	_add_groves()
	_add_ground_cover()
	_add_clouds()


func _add_mountain_ridges() -> void:
	# Painted distance colors follow the three existing times of day.
	var light: Color = [Color.WHITE, Color("#e8aebc"), Color("#5663a1")][GameState.current_level]
	_add_ridge(65.0, 13, 23.0, Color("#766dab") * light, Color("#ffe3b8") * light)
	_add_ridge(49.0, 20, 11.0, Color("#4d8391") * light, Color.TRANSPARENT)


func _add_ridge(radius: float, count: int, height: float, stone: Color, snow: Color) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arc := TAU / count
	# Each peak shares the saddle and foothill of the next peak.
	var saddles: Array[Vector3] = []
	for i in count:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, i * arc)
		saddles.append(direction * radius + Vector3.UP * height * _rng.randf_range(0.28, 0.55))
	for i in count:
		var left := saddles[i]
		var right := saddles[(i + 1) % count]
		var peak := left.lerp(right, _rng.randf_range(0.27, 0.73))
		peak.y = height * _rng.randf_range(0.72, 1.22)
		var foot := Vector3(peak.x, -1.0, peak.z) * _rng.randf_range(0.72, 0.92)
		for side: Vector3 in [left, right]:
			var base := Vector3(side.x, -1.0, side.z)
			var tint := stone.lightened(_rng.randf_range(0.04, 0.22)) if side == left else stone
			var edge := peak.lerp(side, _rng.randf_range(0.24, 0.45))
			var spur := peak.lerp(foot, 0.13)
			_triangle(surface, peak, edge, spur, tint.lerp(snow, snow.a * (0.72 if side == left else 0.28)))
			_triangle(surface, edge, side, spur, tint.lightened(0.1))
			_triangle(surface, side, foot, spur, tint)
			_triangle(surface, side, base, foot, tint.darkened(0.22))

	var ridge := MeshInstance3D.new()
	ridge.mesh = surface.commit()
	ridge.material_override = _painted_material()
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ridge)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	surface.set_color(tint.srgb_to_linear())
	surface.set_normal((c - a).cross(b - a).normalized())
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _painted_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _add_bluffs() -> void:
	# Groups of grassy rock shelves break up the tree line beyond the clearing.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var yaw := TAU * i / 14.0 + _rng.randf_range(-0.11, 0.11)
		var radial := Vector3.FORWARD.rotated(Vector3.UP, yaw)
		var center := radial * _rng.randf_range(26.0, 37.0)
		var height := _rng.randf_range(5.0, 14.0)
		for tier in 3:
			var offset := Vector3.UP.cross(radial) * (tier - 1) * 4.6
			var top := height if tier == 1 else height * _rng.randf_range(0.23, 0.78)
			_add_outcrop(surface, center + offset, _rng.randf_range(3.1, 5.4), top)
	var bluffs := MeshInstance3D.new()
	bluffs.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	bluffs.material_override = material
	bluffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bluffs)


func _add_outcrop(surface: SurfaceTool, center: Vector3, radius: float, height: float) -> void:
	var corners: Array[Vector3] = []
	var sides := _rng.randi_range(6, 9)
	var slant := _rng.randf_range(-0.22, 0.22)
	var summit := center + Vector3(slant * height, height, 0.0)
	if _rng.randf() < 0.72:
		_pines.append(_placement(summit - Vector3.UP * 0.1, _rng.randf_range(0.42, 0.78)))
	for i in sides:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / sides)
		corners.append(direction * radius * _rng.randf_range(0.79, 1.08))
	for i in sides:
		var a := corners[i]
		var b := corners[(i + 1) % sides]
		var low_a := center + a * 1.24 - Vector3.UP
		var low_b := center + b * 1.24 - Vector3.UP
		var top_a := summit + a + Vector3.UP * a.z * slant
		var top_b := summit + b + Vector3.UP * b.z * slant
		var bevel := Vector3.UP * 0.48
		var rock := Color("#88829a").lightened(_rng.randf_range(0.0, 0.19))
		var moss := Color("#96c951")
		_triangle(surface, low_a, top_a - bevel, low_b, rock)
		_triangle(surface, low_b, top_a - bevel, top_b - bevel, rock.darkened(0.09))
		_triangle(surface, top_a - bevel, top_a, top_b - bevel, moss.darkened(0.14))
		_triangle(surface, top_b - bevel, top_a, top_b, moss)
		_triangle(surface, top_a, summit, top_b, moss.lightened(0.1))


func _add_clouds() -> void:
	# Overlapping soft polygonal lobes, drawn as one batch.
	var mesh := SphereMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 4
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("#fff4df")
	white.roughness = 1.0
	mesh.material = white
	var clouds := _make_batch(mesh, 12 * 5)
	for i in 12:
		var rotation := Basis(Vector3.UP, TAU * i / 12.0)
		var height := _rng.randf_range(26.0, 42.0)
		for j in 5:
			var size := _rng.randf_range(6.0, 11.0) * (1.6 - 0.44 * absf(j - 2.0))
			var pos := Vector3((j - 2) * 5.4, height + size * 0.53, -80.0)
			var shape := Basis.from_scale(Vector3(12, size, 11))
			clouds.set_instance_transform(i * 5 + j, Transform3D(rotation * shape, rotation * pos))


func _add_groves() -> void:
	# The more distant trees stand on ledges. Keep the others below the cliffs.
	for grove in 16:
		var yaw := TAU * grove / 16.0 + _rng.randf_range(-0.11, 0.11)
		var center := Vector3.FORWARD.rotated(Vector3.UP, yaw) * _rng.randf_range(14.0, 22.0)
		for i in _rng.randi_range(4, 7):
			var offset := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf_range(0.0, TAU))
			var pos := center + offset * _rng.randf_range(1.0, 4.0)
			_pines.append(_placement(pos, _rng.randf_range(0.6, 1.52)))
	_place_scene(TREE_SCENE, _pines)


func _placement(pos: Vector3, size: float) -> Transform3D:
	var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size)
	return Transform3D(basis, pos)


func _add_ground_cover() -> void:
	var shrubs: Array[Transform3D] = []
	var mushrooms: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	# A few hand-placed groups frame the pitch without obscuring its corners.
	for pos in [Vector3(-5, 0, 1), Vector3(5, 0, -3), Vector3(-3, 0, -6), Vector3(7, 0, 5)]:
		shrubs.append(_placement(pos, 0.96))
		mushrooms.append(_placement(pos + Vector3(-0.68, 0, 0.78), 0.86))
	for i in 52:
		var yaw := TAU * i / 52.0 + _rng.randf_range(-0.09, 0.09)
		var center := Vector3.FORWARD.rotated(Vector3.UP, yaw) * _rng.randf_range(9.0, 23.0)
		shrubs.append(_placement(center, _rng.randf_range(0.7, 1.7)))
		rocks.append(_placement(center + Vector3(1, 0, -0.5), _rng.randf_range(0.35, 1.2)))
		if i % 3 == 0:
			mushrooms.append(_placement(center + Vector3(-0.86, 0, 0.53), 1.1))
	_place_scene(SHRUB_SCENE, shrubs)
	_place_scene(MUSHROOM_SCENE, mushrooms)
	_place_scene(ROCK_SCENE, rocks)


func _place_scene(scene: PackedScene, placements: Array[Transform3D]) -> void:
	# Read each imported hierarchy once and batch copies of its mesh parts.
	var source := scene.instantiate() as Node3D
	add_child(source)
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var local_part := global_transform.affine_inverse() * part.global_transform
		var batch := _make_batch(part.mesh, placements.size())
		for i in placements.size():
			batch.set_instance_transform(i, placements[i] * local_part)
	source.free()


func _make_batch(mesh: Mesh, count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return batch
