# E01 check screen: court, net and eight billboard players. Tap or click for the next pose;
# after the four poses, "turn" shows each team's players in all eight directions.
extends Node3D

# near team = black/orange, far team = white/sky blue (made by asset-raw/characters/team_sprites.lua)
const SHEETS := {"back": preload("res://sprites/team_black_orange_sheet.png"),
		"front": preload("res://sprites/team_white_skyblue_sheet.png")}
const POSES: Array[String] = ["idle", "ready", "block", "backswing", "turn"]  # first four: sheet columns
# standing views as sheet cells (column, row), screen direction facing right
const VIEWS := {"s": Vector2i(0, 0), "se": Vector2i(5, 0), "e": Vector2i(4, 0), "ne": Vector2i(5, 1), "n": Vector2i(0, 1)}
# eight directions: [view, mirrored]
const TURN := [["s", false], ["se", false], ["e", false], ["ne", false], ["n", false], ["ne", true],
		["e", true], ["se", true]]
const FRAME := 48
const PIVOT := Vector2(24, 44)  # feet, from long_rig.json
const PIXEL_SIZE := 0.06        # 30 px mannequin is about 1.8 m
const SPOTS: Array[Vector2] = [Vector2(-3, 2), Vector2(0, 1.2), Vector2(3, 2.5), Vector2(0, 6)]  # x, distance from net

var pose := 0
var players: Array[AnimatedSprite3D] = []


func _ready() -> void:
	_build_court()
	_build_camera()
	for side in ["front", "back"]:  # front = opponents (far), back = my team (near)
		var frames := _build_frames(SHEETS[side])
		for spot in SPOTS:
			var p := AnimatedSprite3D.new()
			p.sprite_frames = frames
			p.set_meta("side", side)
			p.position = Vector3(spot.x, 0, spot.y if side == "back" else -spot.y)
			p.pixel_size = PIXEL_SIZE
			p.offset = Vector2(FRAME / 2.0 - PIVOT.x, PIVOT.y - FRAME / 2.0)
			p.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			p.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			p.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			add_child(p)
			players.append(p)
	_show_pose()
	InputMap.add_action("next_pose")
	var click := InputEventMouseButton.new()  # touch arrives as an emulated left click
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("next_pose", click)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("next_pose"):
		pose = (pose + 1) % POSES.size()
		_show_pose()


func _show_pose() -> void:
	for i in players.size():
		var p := players[i]
		var turn := POSES[pose] == "turn"
		var dir: Array = TURN[i % TURN.size()]
		p.animation = dir[0] if turn else "%s_%s" % [POSES[pose], p.get_meta("side")]
		p.flip_h = turn and dir[1]


func _build_frames(sheet: Texture2D) -> SpriteFrames:
	var frames := SpriteFrames.new()
	var sides := ["front", "back"]  # sheet row order
	var cells := VIEWS.duplicate()
	for row in sides.size():
		for col in 4:
			cells["%s_%s" % [POSES[col], sides[row]]] = Vector2i(col, row)
	for name: String in cells:
		var tex := AtlasTexture.new()
		tex.atlas = sheet
		tex.region = Rect2(cells[name] * FRAME, Vector2(FRAME, FRAME))
		frames.add_animation(name)
		frames.add_frame(name, tex)
	return frames


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 30
	var elevation := deg_to_rad(60)  # from the ground
	cam.position = Vector3(0, sin(elevation), cos(elevation)) * 23.0 + Vector3(0, 0, 0.8)
	cam.rotation.x = -elevation
	add_child(cam)


func _build_court() -> void:
	_box(Vector3(80, 0.1, 120), Vector3(0, -0.06, 0), Color("3d6b8c"))  # floor around the court
	_box(Vector3(9, 0.1, 18), Vector3(0, -0.05, 0), Color("d98e4a"))
	for x in [-4.5, 4.5]:
		_box(Vector3(0.08, 0.01, 18), Vector3(x, 0.005, 0), Color.WHITE)
	for z in [-9.0, -3.0, 0.0, 3.0, 9.0]:  # end, attack and centre lines
		_box(Vector3(9, 0.01, 0.08), Vector3(0, 0.005, z), Color.WHITE)
	_box(Vector3(9.5, 1.0, 0.02), Vector3(0, 1.74, 0), Color(0.1, 0.1, 0.12, 0.35))  # net
	_box(Vector3(9.5, 0.08, 0.04), Vector3(0, 2.24, 0), Color.WHITE)
	for x in [-4.75, 4.75]:
		_box(Vector3(0.12, 2.3, 0.12), Vector3(x, 1.15, 0), Color("333340"))


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)
