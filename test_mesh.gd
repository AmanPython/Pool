extends SceneTree

func _init():
    var files = ["res://assets/ball_05.glb", "res://assets/pool_cue.glb", "res://assets/ball_cue.glb"]
    for f in files:
        var scene = load(f)
        if not scene:
            print("Could not load ", f)
            continue
        var node = scene.instantiate()
        var pos = "None"
        for child in node.get_children():
            if child is Node3D:
                pos = str(child.position)
        print(f, " Mesh offset -> ", pos)
    quit()
