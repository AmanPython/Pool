extends SceneTree

func _init():
	var files = ["res://assets/ball_05.glb", "res://assets/pool_cue.glb", "res://assets/ball_cue.glb"]
	var result = {}
	for f in files:
		var scene = load(f)
		if not scene: continue
		var node = scene.instantiate()
		var p = _get_mesh_pos(node)
		result[f] = p
	var file = FileAccess.open("res://offsets.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "  "))
	file.close()
	quit()

func _get_mesh_pos(node: Node) -> Dictionary:
	for c in node.get_children():
		if c is MeshInstance3D:
			return {"pos": [c.position.x, c.position.y, c.position.z]}
		elif c is Node3D:
			var res = _get_mesh_pos(c)
			if res.size() > 0: return res
	return {}
