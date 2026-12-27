# Court screen: plays back an automatic 4v4 match simulated by match.gd. No input.
extends Node3D

const Rules := preload("res://match.gd")
# [team][libero?]; near team = black/orange, far team = white/sky blue, liberos in the spare colours
const SHEETS := [
	[preload("res://sprites/team_black_orange_sheet.png"), preload("res://sprites/team_lightgreen_black_sheet.png")],
	[preload("res://sprites/team_white_skyblue_sheet.png"), preload("res://sprites/team_white_purple_sheet.png")],
]
const SIDES: Array[String] = ["back", "front"]  # per team: the near team is seen from behind
const ROWS: Array[String] = ["front", "back"]   # sheet row order
const POSES: Array[String] = ["idle", "ready", "block", "backswing"]  # sheet columns
const FRAME := 48
const PIVOT := Vector2(24, 44)  # feet, from long_rig.json
const PIXEL_SIZE := 0.06        # 30 px mannequin is about 1.8 m
const NAMES: Array[String] = ["HOME", "AWAY"]
const TOUCH_POSE := {"serve": "backswing", "receive": "ready", "set": "block", "attack": "backswing", "block": "block"}
const FLIGHT := {"serve": [1.2, 1.5], "receive": [1.0, 2.0], "set": [0.9, 1.5], "attack": [0.5, 0.0],
		"block": [0.7, 0.8]}  # seconds, arc height
const JUMP := {"attack": 0.9, "block": 0.8}
const NET_CLEARANCE := 2.6
# Billboards lean back toward the net, which then cuts through near-team players. They are drawn
# this much closer to the camera and smaller by the same ratio (the parent node's scale): same picture, nearer depth.
const NEAR_PULL := 0.85

var seed_value := randi()
var game := Rules.new()
var players: Array[AnimatedSprite3D] = []  # five per team in Rules.ROLES order, near team first
var ball: MeshInstance3D
var shadow: MeshInstance3D
var score_label: Label
var note_label: Label
var action := ""  # the touch whose ball is in the air


func _ready() -> void:
	_build_court()
	_build_camera()
	_build_players()
	_build_ball()
	score_label = _build_label(Control.PRESET_TOP_WIDE, Control.GROW_DIRECTION_END)
	note_label = _build_label(Control.PRESET_BOTTOM_WIDE, Control.GROW_DIRECTION_BEGIN)
	game.rng.seed = seed_value
	_play()


func _play() -> void:
	while game.winner < 0:
		_show_score(game.points, game.sets)  # before play_rally, which already scores
		await _show_rally(game.play_rally())
	note_label.text = "%s WINS %d - %d" % [NAMES[game.winner], game.sets[game.winner], game.sets[1 - game.winner]]


func _show_rally(rally: Dictionary) -> void:
	note_label.text = ""
	for team in 2:
		for id in Rules.ROLES.size():
			var p := _player(team, id)
			var spot: int = rally.lineup[team].find(id)
			if spot >= 0 and not p.visible:  # libero swap
				p.position = _base(team, spot)
			p.visible = spot >= 0
	var events: Array = rally.events
	ball.visible = false
	await _fly(events[0].at, events[0].at, 0.8, 0.0, _moves(rally, {}, events[0]))
	ball.visible = true
	for i in events.size():
		var e: Dictionary = events[i]
		var next: Dictionary = events[i + 1] if i + 1 < events.size() else {}
		action = e.action
		var flight: Array = FLIGHT[action]
		await _fly(e.at, e.to, flight[0], _arc(e.at, e.to, flight[1]), _moves(rally, e, next))
	var last: Vector3 = events[-1].to
	if last.y > 0.5:  # stopped by the net: drop to the floor
		await _fly(last, Vector3(last.x, 0.1, last.z), 0.4, 0.0, {})
	var landing := {}  # blockers and attacker still in the air
	for p in players:
		if p.position.y > 0:
			landing[p] = Vector3(p.position.x, 0, p.position.z)
	if landing:
		await _fly(ball.position, ball.position, 0.3, 0.0, landing)
	action = ""
	_show_score(rally.points, rally.sets)
	note_label.text = "%s\nPoint %s" % [rally.reason, NAMES[rally.winner]]
	await get_tree().create_timer(1.5).timeout


# Poses everyone for the flight that follows touch "now" and returns where each player runs to
# meet touch "next". Either can be empty (before the serve, after the last touch).
func _moves(rally: Dictionary, now: Dictionary, next: Dictionary) -> Dictionary:
	var moves := {}
	var poses := {}
	for team in 2:
		for spot in 4:
			var p := _player(team, rally.lineup[team][spot])
			moves[p] = _base(team, spot)
			poses[p] = "ready" if now and now.team != team else "idle"
	if now:
		for id in now.blockers:  # stay up while the attack reaches the net
			var p := _player(1 - now.team, id)
			moves[p] = p.position
			poses[p] = "block"
		poses[_player(now.team, now.player)] = TOUCH_POSE[now.action]
	if next:
		var side := Rules.side(next.team)
		var p := _player(next.team, next.player)
		moves[p] = Vector3(next.at.x, JUMP.get(next.action, 0.0), next.at.z + side * 0.3)
		if next.action == "attack":
			poses[p] = "backswing"
			var other: int = 1 - next.team
			for i in next.blockers.size():
				var blocker := _player(other, next.blockers[i])
				var x: float = next.at.x - signf(next.at.x) * 1.2 * i
				moves[blocker] = Vector3(x, JUMP.block, -side * 0.45)
				poses[blocker] = "block"
	for p: AnimatedSprite3D in poses:
		p.animation = "%s_%s" % [poses[p], p.get_meta("side")]
	return moves


func _fly(from: Vector3, to: Vector3, seconds: float, arc: float, moves: Dictionary) -> void:
	var start := {}
	for p in moves:
		start[p] = p.position
	var step := func(t: float) -> void:
		ball.position = from.lerp(to, t) + Vector3.UP * arc * 4 * t * (1 - t)
		shadow.position = Vector3(ball.position.x, 0.02, ball.position.z)
		shadow.visible = ball.visible
		for p: AnimatedSprite3D in moves:
			var at: Vector3 = start[p].lerp(moves[p], t)
			# take off late, land early
			var jump := clampf(t * 2 - 1 if moves[p].y > start[p].y else t * 2, 0, 1)
			at.y = lerpf(start[p].y, moves[p].y, jump)
			p.position = at
	var tween := create_tween()
	tween.tween_method(step, 0.0, 1.0, seconds)
	await tween.finished


# raises an arc that would otherwise pass through the net
func _arc(from: Vector3, to: Vector3, arc: float) -> float:
	if from.z * to.z >= 0:
		return arc
	var t := from.z / (from.z - to.z)
	return maxf(arc, (NET_CLEARANCE - lerpf(from.y, to.y, t)) / (4 * t * (1 - t)))


func _player(team: int, id: int) -> AnimatedSprite3D:
	return players[team * Rules.ROLES.size() + id]


func _base(team: int, spot: int) -> Vector3:
	return Rules.court(team, Rules.SPOTS[spot].x, Rules.SPOTS[spot].y, 0)


func _show_score(points: Array, sets: Array) -> void:
	score_label.text = "%s  %d : %d  %s\nSETS  %d - %d" % [NAMES[0], points[0], points[1], NAMES[1], sets[0], sets[1]]


func _build_players() -> void:
	var near := Node3D.new()  # children keep court coordinates in "position"
	near.position = get_viewport().get_camera_3d().position * (1 - NEAR_PULL)
	near.scale = Vector3.ONE * NEAR_PULL
	add_child(near)
	for team in 2:
		var frames := [_build_frames(SHEETS[team][0]), _build_frames(SHEETS[team][1])]
		for id in Rules.ROLES.size():
			var p := AnimatedSprite3D.new()
			p.sprite_frames = frames[int(id == Rules.LIBERO)]
			p.set_meta("side", SIDES[team])
			p.animation = "idle_" + SIDES[team]
			p.visible = false
			p.pixel_size = PIXEL_SIZE
			p.offset = Vector2(FRAME / 2.0 - PIVOT.x, PIVOT.y - FRAME / 2.0)
			p.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			p.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			p.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			(near if team == 0 else self).add_child(p)
			players.append(p)


func _build_frames(sheet: Texture2D) -> SpriteFrames:
	var frames := SpriteFrames.new()
	for row in ROWS.size():
		for col in POSES.size():
			var tex := AtlasTexture.new()
			tex.atlas = sheet
			tex.region = Rect2(Vector2(col, row) * FRAME, Vector2(FRAME, FRAME))
			var anim := "%s_%s" % [POSES[col], ROWS[row]]
			frames.add_animation(anim)
			frames.add_frame(anim, tex)
	return frames


func _build_ball() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.22  # oversized so it reads on a phone
	sphere.height = 0.44
	ball = _mesh(sphere, Vector3.ZERO, Color("ffe14d"))
	var mat: StandardMaterial3D = ball.material_override
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA  # drawn after the players
	mat.no_depth_test = true  # always visible, even behind a player or the net
	var disc := CylinderMesh.new()
	disc.top_radius = 0.22
	disc.bottom_radius = 0.22
	disc.height = 0.01
	shadow = _mesh(disc, Vector3.ZERO, Color(0, 0, 0, 0.35))
	ball.visible = false
	shadow.visible = false


func _build_label(preset: Control.LayoutPreset, grow: Control.GrowDirection) -> Label:
	var layer := CanvasLayer.new()
	add_child(layer)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 80)
	label.grow_vertical = grow
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 72)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 16)
	layer.add_child(label)
	return label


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
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(mesh, at, color)


func _mesh(mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)
	return node
