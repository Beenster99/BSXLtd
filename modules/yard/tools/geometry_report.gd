extends Node
## What the station's geometry costs, headless: mesh nodes, draw surfaces, shadow casters and
## triangles under each child of the station, dearest first, for keeping detail passes to a budget.
##   godot --headless --path . res://modules/yard/tools/geometry_report.tscn -- [--depth=2] [--flags=...]

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var depth := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--depth="):
			depth = int(arg.trim_prefix("--depth="))
	if not Modules.ready_done:
		await Modules.modules_ready
	var t0 := Time.get_ticks_msec()
	var station := (load(YardBus.SCENE_PATH) as PackedScene).instantiate() as Node3D
	add_child(station)
	print("station built in %d ms" % (Time.get_ticks_msec() - t0))
	for i in 10:
		await get_tree().process_frame
	_report(station, depth, "")
	get_tree().quit()


func _report(root: Node, depth: int, indent: String) -> void:
	var rows: Array[Dictionary] = []
	var loose := {"name": "(own small nodes)", "nodes": 0, "surfaces": 0, "shadows": 0, "tris": 0, "node": null}
	for c: Node in root.get_children():
		var r := count(c)
		r.name = String(c.name)
		r.node = c
		if int(r.surfaces) < 8:
			for k: String in ["nodes", "surfaces", "shadows", "tris"]:
				loose[k] = int(loose[k]) + int(r[k])
		else:
			rows.append(r)
	rows.append(loose)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.surfaces) > int(b.surfaces))
	for r: Dictionary in rows:
		if int(r.surfaces) == 0:
			continue
		print("%s%-28s meshes %6d  surfaces %6d  casting %6d  triangles %9d" % [indent, r.name, r.nodes, r.surfaces, r.shadows, r.tris])
		if depth > 1 and r.node != null:
			_report(r.node, depth - 1, indent + "    ")


static func count(n: Node) -> Dictionary:
	var out := {"nodes": 0, "surfaces": 0, "shadows": 0, "tris": 0}
	var all: Array[Node] = n.find_children("*", "GeometryInstance3D", true, false)
	all.append(n)
	for g: Node in all:
		var mesh: Mesh = null
		var times := 1
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
			times = (g as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null or not (g as Node3D).is_visible_in_tree():
			continue
		out.nodes += 1
		out.surfaces += mesh.get_surface_count()
		if (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			out.shadows += mesh.get_surface_count()
		out.tris += mesh.get_faces().size() / 3 * times
	return out
