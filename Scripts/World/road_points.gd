class_name RoadPoints
extends RefCounted
## Samples random points on the city's road surfaces (the asphalt box meshes
## under the Roads node). Used to place police spawns, pickups and road markings.

var segments: Array[Dictionary] = [] ## {transform, length, width, top_y, axis}
var _total_weight: float = 0.0

func build(roads_root: Node3D) -> void:
	segments.clear()
	_total_weight = 0.0
	if roads_root == null:
		return
	for n in roads_root.get_children():
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if not (mi.mesh is BoxMesh):
			continue
		var mat := mi.get_active_material(0)
		if mat == null or not mat.resource_path.ends_with("asphalt.tres"):
			continue
		var gt := mi.global_transform
		var sx := gt.basis.x.length()
		var sz := gt.basis.z.length()
		var sy := gt.basis.y.length()
		var length := maxf(sx, sz)
		var width := minf(sx, sz)
		var axis := gt.basis.z.normalized() if sz >= sx else gt.basis.x.normalized()
		var seg := {
			"transform": gt,
			"length": length,
			"width": width,
			"top_y": gt.origin.y + sy * 0.5,
			"axis": axis,
			"long_is_z": sz >= sx,
			"node": mi,
		}
		segments.append(seg)
		_total_weight += length * minf(width, 30.0)

## Returns {position, axis} for a random point on a road, or {} if none exist.
func random_point(rng: RandomNumberGenerator, lateral_fraction: float = 0.3) -> Dictionary:
	if segments.is_empty():
		return {}
	var pick := rng.randf() * _total_weight
	var seg: Dictionary = segments[0]
	for s in segments:
		pick -= s["length"] * minf(s["width"], 30.0)
		if pick <= 0.0:
			seg = s
			break
	var gt: Transform3D = seg["transform"]
	var local := Vector3.ZERO
	if seg["long_is_z"]:
		local = Vector3(rng.randf_range(-lateral_fraction, lateral_fraction), 0.5, rng.randf_range(-0.45, 0.45))
	else:
		local = Vector3(rng.randf_range(-0.45, 0.45), 0.5, rng.randf_range(-lateral_fraction, lateral_fraction))
	var pos := gt * local
	pos.y = seg["top_y"]
	return {"position": pos, "axis": seg["axis"]}
