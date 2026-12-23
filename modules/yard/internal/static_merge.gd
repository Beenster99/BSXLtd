extends RefCounted
## Joins the kit's plain boxes into a few meshes (23 Dec: the station and dock were over 3,500
## separate boxes, each its own draw in the view and again in every shadow). Every unmoving
## box that hangs straight off `parent` (or off a plain holder under it) goes into one mesh per
## material and cell, with rounded edges, and its node goes. Kept as they are: anything named,
## tagged, in a group, scripted, see-through or marked `keep`.

const DetailMesh := preload("res://modules/yard/internal/detail_mesh.gd")
## Set on a box somebody holds on to (a lamp that blinks, a face that changes colour).
const KEEP := "yard_keep"
## Set on tiles laid edge to edge: joined plain, with no groove between them.
const TILE := "yard_tile"

## What was joined: {box (AABB in parent's space), casts, square (not turned)}, for the tests.
var joined: Array[Dictionary] = []
var meshes := 0


## Joins `parent`'s boxes by `cell` m cells.
func run(parent: Node3D, cell := 12.0) -> void:
	var on := DetailMesh.new()    # casts shadows
	var off := DetailMesh.new()
	for dm: RefCounted in [on, off]:
		dm.set("cell", cell)
	_gather(parent, Transform3D.IDENTITY, on, off)
	var was: Array[AABB] = []
	for j in joined:
		if j.square:   # (not a turned one: its bounds are bigger than it is)
			was.append(j.box)
	parent.set_meta(&"gfx_solid_boxes", was)   # (the flicker check: a face inside one can't be seen)
	meshes = on.commit(parent, "Joined") + off.commit(parent, "JoinedFlat", false)


func _gather(node: Node3D, to_parent: Transform3D, on: RefCounted, off: RefCounted) -> void:
	for c: Node in node.get_children():
		if _holder(c):
			_gather(c as Node3D, to_parent * (c as Node3D).transform, on, off)
			if c.get_child_count() == 0:
				node.remove_child(c)
				c.free()
			continue
		if not joinable(c):
			continue
		var mi := c as MeshInstance3D
		var t := to_parent * mi.transform
		var casts := mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dm: RefCounted = on if casts else off
		var size := (mi.mesh as BoxMesh).size * t.basis.get_scale()
		dm.set("rounded", not mi.has_meta(TILE))
		dm.call("box", mi.material_override, size, t.origin, t.basis.orthonormalized())
		joined.append({"box": t * mi.get_aabb(), "casts": casts, "square": is_equal_approx((t * mi.get_aabb()).get_volume(), size.x * size.y * size.z)})
		node.remove_child(mi)
		mi.free()


## A bare holder of boxes (a truss's): an unnamed Node3D with nothing of its own.
static func _holder(n: Node) -> bool:
	return n.get_class() == "Node3D" and n.get_script() == null and String(n.name).begins_with("@") \
			and n.get_meta_list().is_empty() and n.get_groups().is_empty() and (n as Node3D).visible


static func joinable(n: Node) -> bool:
	if n.get_class() != "MeshInstance3D" or n.get_script() != null or not String(n.name).begins_with("@"):
		return false
	var mi := n as MeshInstance3D
	if not (mi.mesh is BoxMesh) or mi.material_override == null or not mi.visible or mi.get_child_count() > 0:
		return false
	if mi.has_meta(KEEP) or not mi.get_groups().is_empty():
		return false
	for m: StringName in mi.get_meta_list():
		if m != TILE:
			return false
	var sm := mi.material_override as StandardMaterial3D
	return sm == null or sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
