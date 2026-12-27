# Run: godot --path . -s tests/check.gd [-- <screenshot folder>]   (screenshots need a window)
extends SceneTree

var failed := false


func _initialize() -> void:
	_run()


func _expect(ok: bool, what: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", what)


func _run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var players: Array = main.players
	_expect(players.size() == 8, "8 players")
	_expect(players.filter(func(p): return p.position.z > 0 and p.animation.ends_with("_back")).size() == 4, "4 back views near")
	_expect(players.filter(func(p): return p.position.z < 0 and p.animation.ends_with("_front")).size() == 4, "4 front views far")
	var shots := OS.get_cmdline_user_args()
	for pose in ["idle", "ready", "block", "backswing", "turn", "idle"]:
		if pose == "turn":
			var seen := {}
			for p in players:
				seen[[p.animation, p.flip_h]] = true
				_expect(p.sprite_frames.get_frame_texture(p.animation, 0) != null, "frame " + p.animation)
			_expect(seen.size() == 8, "eight directions")
		else:
			_expect(players.all(func(p): return p.animation.begins_with(pose + "_") and not p.flip_h), "pose " + pose)
		if not shots.is_empty():
			for i in 3:
				await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(shots[0].path_join(pose + ".png"))
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = Vector2(100, 100)
			click.pressed = down
			Input.parse_input_event(click)
		await process_frame
		await process_frame
	print("FAILED" if failed else "OK")
	quit(1 if failed else 0)
