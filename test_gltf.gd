extends SceneTree

func _init():
    var sc = load("res://assets/pool_cue.glb")
    var inst = sc.instantiate()
    
    # We want to see what happens when we clear its transforms
    for c in inst.get_children():
        if c is MeshInstance3D:
            c.position = Vector3.ZERO
            c.rotation = Vector3.ZERO
            print("After clearing transform: Mesh AABB: ", c.get_aabb())
    
    quit()
