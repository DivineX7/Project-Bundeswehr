extends SceneTree
func _initialize():
    call_deferred("_test")

func _test():
    quit(1)
    var fixture = preload("res://tiger_fixture.gd")
    assert(fixture.new().check(root, OS.get_cmdline_user_args()[0]))
    print("TIGER TEST OK")
    quit(0)
