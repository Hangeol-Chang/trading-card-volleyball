# Fast (skips the many-match groups): godot --headless --fixed-fps 60 --path . -s tests/check.gd
# Full, when rules or AI change and at epic end: godot --headless --fixed-fps 60 --path . -s tests/check.gd -- --full
# Screenshots (need a window; scene and app checks only): godot --path . -s tests/check.gd -- <screenshot folder>
extends SceneTree

const Rules := preload("res://match.gd")
const Team := preload("res://team.gd")
const I18n := preload("res://i18n.gd")
const SAVE := "user://team_check.json"
const SETTINGS := "user://settings_check.cfg"
# written by team.gd of 8163056, the last build before the bench: every part changed from the default
const OLD_SAVE := '{"deck":{"block":["kill_left","kill_middle","soft_left","soft_right"],"dig":["cross","straight","feint","deep"],"set":["quick","open","back","slide"]},"hands":[{"attack":["feint","seam","straight"],"serve":["safe","jump_float","short"]},{"attack":["feint","long","roll"],"serve":["safe","float","sky"]},{"attack":["straight","roll","cut"],"serve":["safe","side_spin","jump_float"]},{"attack":["cross","straight","seam"],"serve":["power","side_spin","jump_float"]},{}],"level":"hard","libero":false,"setter":3,"swapped":true}'
const MATCHES := 500
const LEVEL_MATCHES := 2000  # enough to tell normal from hard
const STILL := 1e-5  # metres per frame
const GROUPS := ["rules", "kits", "matches", "cards", "punch", "lineups", "decks", "stats", "levels", "picks",
		"peeking", "habits", "hands", "receive", "taps", "occlusion", "framing", "scene", "app", "languages", "sound", "record"]
const SLOW := ["matches", "decks", "stats", "levels", "picks", "peeking", "habits", "hands", "receive"]


# the rules, noting every decision of both teams
class Spy extends Rules:
	var picks := []  # [touches so far, team, kind, the card, the cards offered]

	func _decide(rally: Dictionary, team: int, kind: String, cards: Array, pending: Dictionary,
			value: Callable, answers := Callable()) -> Dictionary:
		var at: int = rally.events.size()
		var card: Dictionary = await super(rally, team, kind, cards, pending, value, answers)
		picks.append([at, team, kind, card, cards])
		return card

# a script error only aborts its function and the run goes on: note it, so that it fails
class ScriptErrors extends Logger:
	var seen := false

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		seen = seen or error_type == ERROR_TYPE_SCRIPT


var failed := false
var errors := ScriptErrors.new()


func _initialize() -> void:
	OS.add_logger(errors)
	_run()


func _expect(ok: bool, what: String) -> void:
	if not ok and not failed:
		printerr("FAIL: ", what)  # the first failure only: invariants repeat
	failed = failed or not ok


func _run() -> void:
	var full := "--full" in OS.get_cmdline_user_args()
	var skipped := []
	for group: String in GROUPS:
		if not full and (group in SLOW or not _shot_args().is_empty() and group not in ["scene", "app", "languages"]):
			skipped.append(group)
		else:
			await call("_check_" + group)
	_expect(not errors.seen, "no script errors")
	if skipped:
		print("SKIPPED, not checked: ", ", ".join(skipped))
	print("FAILED" if failed else "OK", " (%d groups skipped)" % skipped.size() if skipped else "")
	quit(1 if failed else 0)


# the user arguments that are not flags: the screenshot folder, if any
func _shot_args() -> Array:
	return Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--"))


func _check_rules() -> void:
	var g := Rules.new()
	g.points = [4, 3]
	g.point_to(0)
	_expect(g.sets == [1, 0] and g.points == [0, 0] and g.server == 1, "5-3 ends the set, far team serves set 2")

	g = Rules.new()
	g.points = [4, 4]
	g.point_to(0)
	_expect(g.sets == [0, 0] and g.points == [5, 4], "5-4 continues")
	g.point_to(0)
	_expect(g.sets == [1, 0], "6-4 ends the set")
	g.points = [4, 0]
	g.point_to(0)
	_expect(g.winner == 0 and g.sets == [2, 0], "two sets win the match")
	_expect((await g.play_rally()).is_empty(), "no rally after the match")
	g.point_to(1)
	_expect(g.points == [5, 0], "no points after the match")

	g = Rules.new()
	g.point_to(0)
	_expect(g.server == 0 and g.rotation == [[0, 1, 2, 3], [0, 1, 2, 3]], "point on serve keeps server")
	g.point_to(1)
	_expect(g.server == 1 and g.rotation[1] == [1, 2, 3, 0] and g.rotation[0] == [0, 1, 2, 3], "side-out rotates")

	g = Rules.new()
	_expect(g.on_court(0) == [0, 1, 2, 3], "serving MB stays")
	_expect(g.on_court(1) == [4, 1, 2, 3], "libero for the receiving back-row MB")
	g.rotation[1] = [3, 0, 1, 2]  # MB 0 at the front, MB 2 at position 4
	_expect(g.on_court(1) == [3, 0, 1, 4], "MB returns at the front, libero takes the other one")
	g.libero = [false, false]
	g.rotation[1] = [0, 1, 2, 3]
	_expect(g.on_court(1) == [0, 1, 2, 3], "libero is optional")


# a libero sheet is its team sheet, pixel for pixel, with the two kit colours exchanged
func _check_kits() -> void:
	var black := Color("26232b")
	var orange := Color("ff7a1a")
	var white := Color("f4f2ee")
	var sky := Color("8ecdf2")
	var pairs := [["black_orange", "orange_black", black, orange], ["white_skyblue", "skyblue_white", white, sky]]
	for pair in pairs:
		var team: Image = load("res://sprites/team_%s_sheet.png" % pair[0]).get_image()
		var libero: Image = load("res://sprites/team_%s_sheet.png" % pair[1]).get_image()
		_expect(team.get_size() == libero.get_size(), "%s: same sheet size" % pair[1])
		var count := {pair[2]: 0, pair[3]: 0}  # exchanged pixels, by their colour on the team sheet
		for y in team.get_height():
			for x in team.get_width():
				var a := team.get_pixel(x, y)
				var b := libero.get_pixel(x, y)
				if a.is_equal_approx(b):
					continue
				var main: bool = a.is_equal_approx(pair[2]) and b.is_equal_approx(pair[3])
				_expect(main or a.is_equal_approx(pair[3]) and b.is_equal_approx(pair[2]),
						"%s: only the kit colours are exchanged, %s -> %s at %d,%d" % [pair[1], a, b, x, y])
				count[pair[2] if main else pair[3]] += 1
		_expect(count[pair[2]] > 100 and count[pair[3]] > 100, "%s: both colours exchanged %s" % [pair[1], count])
	_check_motion_frames()


# every frame of every motion is on all four sheets, painted in that kit, and unlike the frame before it
func _check_motion_frames() -> void:
	var main: GDScript = load("res://main.gd")
	var kits := {"black_orange": ["26232b", "ff7a1a"], "orange_black": ["ff7a1a", "26232b"],
			"white_skyblue": ["f4f2ee", "8ecdf2"], "skyblue_white": ["8ecdf2", "f4f2ee"]}
	var size: int = main.FRAME
	for kit: String in kits:
		var sheet: Image = load("res://sprites/team_%s_sheet.png" % kit).get_image()
		var rows: int = main.ROWS.size() * (1 + main.MOTIONS.size())
		_expect(sheet.get_height() == rows * size, "%s: a row per view and motion" % kit)
		for row in range(main.ROWS.size(), rows):
			var motion: String = main.MOTIONS.keys()[row / main.ROWS.size() - 1]
			var count: int = main.MOTIONS[motion]
			_expect(count in [3, 4], "%s has 3 or 4 frames: %d" % [motion, count])
			var before := PackedByteArray()
			for col in count:
				var cell := sheet.get_region(Rect2i(col * size, row * size, size, size))
				var colours := {}
				for y in size:
					for x in size:
						var c := cell.get_pixel(x, y)
						if c.a > 0:
							colours[c.to_html(false)] = colours.get(c.to_html(false), 0) + 1
				var what := "%s %s frame %d" % [kit, motion, col]
				_expect(colours.get(kits[kit][0], 0) > 10 and colours.get(kits[kit][1], 0) > 0, "%s is in the kit: %s" % [what, colours])
				_expect("b9b4c2" not in colours and "8d879b" not in colours, what + " has no unpainted pixels")
				_expect(cell.get_data() != before, what + " differs from the frame before")
				before = cell.get_data()


# the frame a serve, set or spike is hit: the contact frame shows, and a hand of it is under the ball
func _check_contact(main: Node) -> void:
	var action: String = main.touch.action
	var p: AnimatedSprite3D = main._player(main.touch.team, main.touch.player)
	var cue: Array = [0.0, "block", 1] if action == "block" else main.SWING[action][0]
	var motion: String = cue[1]
	if action == "attack" and main.hit_strength(main.touch, main.game.stats[main.touch.team][main.touch.player]) >= main.HARD:
		motion = "smash"  # REQ-17: only a hard spike twists
	_expect(p.animation == "%s_%s" % [motion, p.get_meta("side")] and p.frame == cue[2],
			"%s: the contact frame at the hit, not %s %d" % [action, p.animation, p.frame])
	var cam := root.get_camera_3d()  # where the ball shows on the hitter's billboard, from the feet, in pixels
	var feet := cam.to_local(Vector3(p.position.x, main.JUMP[action], p.position.z))
	# a set flight starts with "contact" already on the spiker's hand: the ball is still at its start
	var spot := cam.to_local(main.ball.position if action in ["set", "block"] else main.contact)
	var at: Vector2 = (Vector2(spot.x, spot.y) * (feet.z / spot.z) - Vector2(feet.x, feet.y)) / main.PIXEL_SIZE
	var frame: AtlasTexture = p.sprite_frames.get_frame_texture(p.animation, p.frame)
	var sheet: Image = frame.atlas.get_image()
	var centre: Vector2 = main.PIVOT + Vector2(at.x, -at.y)
	var radius: float = main.BALL_SIZE / main.PIXEL_SIZE / 2
	# where the art has the hands, in sheet pixels: skin there, and the ball against it. A face is skin too,
	# and from behind a setter's hands sit just outside the ball, so counting skin under the ball proves nothing.
	var back: bool = p.get_meta("side") == "back"
	var hands: Array = {"serve": [Vector2i(32 if back else 16, 23)], "attack": [Vector2i(32 if back else 16, 23)],
			"set": [Vector2i(16 if back else 17, 24), Vector2i(32 if back else 31, 24)],
			"block": [Vector2i(15, 24), Vector2i(33, 24)]}[action]
	var near := INF
	for hand: Vector2i in hands:
		var skin := sheet.get_pixelv(Vector2i(frame.region.position) + hand).to_html(false)
		_expect(skin == "f4c29a", "%s: a hand at %s, not %s" % [action, hand, skin])
		near = minf(near, Vector2(hand).distance_to(centre - Vector2(0.5, 0.5)))
	_expect(near <= radius + 3.5, "%s: the ball is on the hand, %.1f pixels from it at %s" % [action, near, centre])
	_expect(action in ["set", "block"] or at.x * Rules.side(main.touch.team) > 0, "%s: on the right hand's side %s" % [action, at])


# REQ-06, 07: at the hit a far ball is dived for and a near one passed, with a hand or arm under the ball
func _check_receive_contact(main: Node, hit: Dictionary, received: Dictionary) -> void:
	var p: AnimatedSprite3D = main._player(main.touch.team, main.touch.player)
	var at3: Vector3 = main.touch.at
	var far: bool = Vector2(hit.at[p].x - at3.x, hit.at[p].z - at3.z).length() >= main.FAR
	var motion := "dive" if far else "pass"
	received[motion] = received.get(motion, 0) + 1
	_expect(p.animation == "%s_%s" % [motion, p.get_meta("side")] and p.frame == 1 and p.position.y == 0,
			"%s ball: the %s contact frame, not %s %d" % ["far" if far else "near", motion, p.animation, p.frame])
	if far:
		_expect(p.flip_h == (at3.x < hit.at[p].x), "a dive faces the ball: %s from %s" % [at3, hit.at[p]])
	var cam := root.get_camera_3d()
	var feet := cam.to_local(p.position)
	var spot := cam.to_local(at3)
	var at: Vector2 = (Vector2(spot.x, spot.y) * (feet.z / spot.z) - Vector2(feet.x, feet.y)) / main.PIXEL_SIZE
	if p.flip_h:
		at.x = -at.x
	var frame: AtlasTexture = p.sprite_frames.get_frame_texture(p.animation, p.frame)
	var sheet: Image = frame.atlas.get_image()
	var centre: Vector2 = main.PIVOT + Vector2(at.x, -at.y)
	var covered := 0  # bare arm and hand under the ball
	for y in main.FRAME:
		for x in main.FRAME:
			if Vector2(x + 0.5, y + 0.5).distance_to(centre) <= main.BALL_SIZE / main.PIXEL_SIZE / 2 \
					and sheet.get_pixel(int(frame.region.position.x) + x, int(frame.region.position.y) + y).to_html(false) == "f4c29a":
				covered += 1
	if motion == "pass" and p.get_meta("side") == "back":  # the body hides the arms: the ball is at the waist
		_expect(absf(centre.x - main.PIVOT.x) < 2 and centre.y > 32 and centre.y < 40, "pass: at the waist %s" % centre)
	else:
		_expect(covered >= 3, "%s %s: the arms are on the ball, %d pixels under it at %s" % [motion, p.animation, covered, centre])


func _down(p: AnimatedSprite3D) -> bool:
	return p.animation.get_slice("_", 0) in ["dive", "getup"]


# REQ-09, 10: run frames on the move and a standing pose when stopped; the approach frames, in order, before
# the jump of a serve or spike. "gait" holds per player where they were, the frames seen and what was counted.
func _check_gait(main: Node, p: AnimatedSprite3D, was: Vector3, gait: Dictionary) -> void:
	var motion: String = p.animation.get_slice("_", 0)
	var step := Vector2(p.position.x - was.x, p.position.z - was.z).length()
	var idling: bool = step < STILL and motion in ["run", "approach"] and not main.burst.visible  # a hit freezes a run
	gait.still[p] = gait.still.get(p, 0) + 1 if idling else 0
	var standing := motion in ["idle", "ready", "guard"]
	# nor on the floor in a pass wind-up or contact frame, or a blocker's landing frame
	standing = standing or p.position.y == 0 and (motion == "pass" and p.frame < 2 and main.action != "receive" or motion == "block" and p.frame == 2)
	# over 0.7 m/s two frames running: the one frame a run arrives in may still show a move
	gait.slid[p] = gait.slid.get(p, 0) + 1 if step > 0.012 and standing else 0
	_expect(gait.slid[p] < 2, "no sliding: %s moved %.3f m in %s" % [p.animation, step, main.action])
	if step > 0.012 and not standing:
		if motion not in ["run", "approach", "sidestep", "dive"]:
			gait.other[motion] = gait.other.get(motion, 0) + 1
	if motion in ["run", "approach"]:
		_expect(p.position.y == 0 and not p.flip_h, "%s on the floor, not mirrored: %s" % [motion, p.position])
		_expect(gait.still[p] < 10, "a stopped player stands: %s" % p.animation)
		var seen: Dictionary = gait.cycled if motion == "run" else gait.approach
		var frames: Array = seen.get_or_add(p, [])
		if frames.is_empty() or frames[-1] != p.frame:
			frames.append(p.frame)
		if motion == "run" and frames.size() == main.MOTIONS.run + 1:
			gait.runs += 1
	else:
		gait.cycled.erase(p)


# REQ-10: at the hit of a serve, or of a spike by a front-row player who ran in, the approach has played
func _check_run_up(main: Node, gait: Dictionary) -> void:
	var p: AnimatedSprite3D = main._player(main.touch.team, main.touch.player)
	var front: bool = main.playing.lineup[main.touch.team].find(main.touch.player) in [1, 2]
	var frames: Array = gait.approach.get(p, [])
	if main.touch.action == "serve" or front:
		_expect(frames == range(main.MOTIONS.approach), "%s: the approach before the jump: %s" % [main.touch.action, frames])
		gait[main.touch.action] = gait.get(main.touch.action, 0) + 1
	gait.approach.erase(p)


# REQ-04: a side-step is on the floor and faces the way of travel
func _check_sidestep(p: AnimatedSprite3D, stepped: Dictionary) -> void:
	var moved: float = p.position.x - stepped.get(p, p.position.x)
	stepped[p] = p.position.x
	if p.animation.begins_with("getup"):
		_expect(p.position.y == 0 and absf(moved) < 0.001, "no sliding while getting up: %f" % moved)
	if not p.animation.begins_with("sidestep"):
		_expect(not p.flip_h or _down(p), "only a side view is mirrored: %s" % p.animation)
		return
	_expect(p.position.y == 0, "side-step on the floor: %s" % p.position)
	if absf(moved) > 0.01:
		_expect(p.flip_h == (moved < 0), "side-step faces the way of travel: moved %f, mirrored %s" % [moved, p.flip_h])
		var way := "left" if moved < 0 else "right"
		stepped[way] = stepped.get(way, 0) + 1


# REQ-04: no side-step at the block spot or for a step straight at the net; else one before the jump
func _check_block_cues(main: Node) -> void:
	var from := Vector3(1, 0, 2)
	for to: Vector3 in [Vector3(1, 0.8, 2), Vector3(1.2, 0.8, 0.45)]:
		var still: Array = main._block_cues(from, to, 1.0)
		_expect(still.all(func(c): return c[1] != "sidestep"), "no side-step to %s: %s" % [to, still])
	for x: float in [-2.0, 4.0]:
		var cues: Array = main._block_cues(from, Vector3(x, 0.8, 0.45), 1.5)
		var steps := cues.filter(func(c): return c[1] == "sidestep")
		_expect(steps.size() > 2 and steps.all(func(c): return c[3] == (x < from.x) and c[0] < 1.5 - main.JUMP_TIME),
				"side-step to %f before the jump: %s" % [x, cues])


# REQ-01, 02: a swing's frames show in order, all of them; "swings" holds the run under way per player
func _check_swing(main: Node, p: AnimatedSprite3D, swings: Dictionary, done: Dictionary) -> void:
	var motion: String = p.animation.get_slice("_", 0)
	var run: Dictionary = swings.get(p, {})
	if motion == "smash":  # the same swing as a spike; one picked late turns into it at the hit
		done["smash"] = done.get("smash", 0) + 1
		motion = "spike"
	if motion == "approach":
		return  # within the serve's toss and backswing, see _check_gait
	if run and run.motion != motion:
		var count: int = main.MOTIONS[run.motion]
		_expect(run.frames == range(count) or run.frames == range(run.first, count), "%s frames play in order: %s" % [run.motion, run.frames])
		done[run.motion] = done.get(run.motion, 0) + 1
		swings.erase(p)
		run = {}
	if motion in main.MOTIONS and motion not in ["sidestep", "run"]:  # cycles, see _check_sidestep and _check_gait
		if run.is_empty():
			# one still running to the ball skips the pass wind-up
			run = {"motion": motion, "frames": [], "first": int(motion == "pass" and done.get(p) == "run")}
			swings[p] = run
		if run.frames.is_empty() or run.frames[-1] != p.frame:
			run.frames.append(p.frame)
	done[p] = motion


func _check_matches() -> void:
	var reasons := {}
	var back_attacks := 0
	var played := 0
	var attacks_out := 0
	for n in MATCHES:
		var g := Rules.new()
		g.rng.seed = n
		var rallies := 0
		while g.winner < 0 and rallies < 500:
			var server := g.server
			var rotation := g.rotation.duplicate(true)
			var set_count: int = g.sets[0] + g.sets[1]
			var rally: Dictionary = await g.play_rally()
			rallies += 1
			_check_rally(rally, rotation)
			reasons[rally.reason] = true
			played += 1
			attacks_out += int(rally.reason == "Attack out")
			for e in rally.events:
				if e.action == "attack" and rally.lineup[e.team].find(e.player) in Rules.BACK_ROW:
					back_attacks += 1
			if g.sets[0] + g.sets[1] > set_count:
				var high: int = maxi(rally.points[0], rally.points[1])
				var low: int = mini(rally.points[0], rally.points[1])
				_expect(high >= 5 and high - low >= 2 and (high == 5 or high - low == 2), "set score %s" % [rally.points])
			elif g.winner < 0:
				var expected := rotation.duplicate(true)
				if rally.winner != server:
					expected[rally.winner].push_back(expected[rally.winner].pop_front())
				_expect(g.rotation == expected and g.server == rally.winner, "rotation only on side-out")
		_expect(g.winner >= 0 and g.sets[g.winner] == 2, "match %d ends at two sets" % n)
	_expect(reasons.size() == 8, "every way to end a rally happens: %s" % [reasons.keys()])
	_expect(back_attacks > 0, "back-row attacks happen")
	var rate := float(attacks_out) / played
	_expect(rate >= 0.115 and rate <= 0.125, "attack out ends 12%% of rallies: %f" % rate)

	var a := Rules.new()
	var b := Rules.new()
	a.rng.seed = 7
	b.rng.seed = 7
	while a.winner < 0:
		_expect(str(await a.play_rally()) == str(await b.play_rally()), "same seed, same match")


func _check_rally(rally: Dictionary, rotation: Array) -> void:
	for team in 2:
		var lineup: Array = rally.lineup[team]
		for i in 4:
			var p: int = rotation[team][i]
			var swap: bool = Rules.ROLES[p] == "MB" and i in Rules.BACK_ROW and not (team == rally.serving and i == 0)
			_expect(lineup[i] == (Rules.LIBERO if swap else p), "libero replaces exactly the back-row MB")
	var events: Array = rally.events
	_expect(events[0].action == "serve" and events[0].team == rally.serving
			and events[0].player == rally.lineup[rally.serving][0], "position 1 serves")
	var contacts := 0
	for i in events.size():
		var e: Dictionary = events[i]
		var spot: int = rally.lineup[e.team].find(e.player)
		_expect(spot >= 0, "toucher is on court")
		if i > 0:
			var last: Dictionary = events[i - 1]
			_expect(e.at == last.to, "ball is continuous")
			_expect(e.team != last.team or e.player != last.player or last.action == "block", "no double contact")
			if e.team != last.team:
				contacts = 0
		if e.action in ["receive", "set", "attack"]:
			contacts += 1
			_expect(contacts <= 3, "three contacts at most")
		if e.action in ["serve", "attack", "block"]:
			_expect(e.player != Rules.LIBERO, "libero never serves, attacks or blocks")
		if e.action == "block":
			_expect(spot in [1, 2], "back row never blocks")
		for id in e.blockers:
			_expect(rally.lineup[1 - e.team].find(id) in [1, 2], "blockers are front row")
		if e.action == "attack" and spot in Rules.BACK_ROW:
			_expect(e.at.z * Rules.side(e.team) >= 3.0, "back-row attack from behind 3 m")
		if e.action == "receive":
			_check_receiver(rally, events, i)
		if e.action == "attack":
			_check_direction(rally, events, i)


# the ball goes the way of the attack card: a straight out ball on the hitter's side, a cross or cut out
# ball on the other one, and diagonally into the net or the block. From the middle no way is wrong.
func _check_direction(rally: Dictionary, events: Array, i: int) -> void:
	var e: Dictionary = events[i]
	if e.card not in ["straight", "cross", "cut"] or absf(e.at.x) < 0.5:
		return
	var cross: bool = e.card != "straight"
	var last: bool = i == events.size() - 1
	if last and rally.reason == "Attack out":
		_expect(absf(e.to.x) > 4.5 or absf(e.to.z) > 9, "%s out is out of bounds: %s" % [e.card, e.to])
		_expect((e.to.x * e.at.x < 0) == cross, "%s out goes its own way: %s -> %s" % [e.card, e.at, e.to])
	elif cross and (last and rally.reason == "Attack into net" or not last and events[i + 1].action == "block"):
		_expect((e.to.x - e.at.x) * e.at.x < 0 and absf(e.to.x - e.at.x) > 0.15,
				"%s goes diagonally: %s -> %s" % [e.card, e.at, e.to])


# The nearest non-setter plays a receive or a dig, counting from where the team stood when the
# opponent hit the ball. The setter plays it only when no non-setter can get there.
func _check_receiver(rally: Dictionary, events: Array, i: int) -> void:
	var e: Dictionary = events[i]
	var last: Dictionary = events[i - 1]
	var attack: Dictionary = events[i - 2] if last.action == "block" else last
	var lineup: Array = rally.lineup[e.team]
	var reach: float = {"serve": 11.0, "attack": 4.5, "block": 6.5}[last.action]
	var gaps := {}
	for spot in 4:
		var p: int = lineup[spot]
		var at := Vector2(Rules.SPOTS[spot].x, Rules.SPOTS[spot].y) * Rules.side(e.team)
		if last.action == "serve" and p != Rules.SETTER:  # by the receive card
			at.y = {"forward": [3.2, 5.0], "back": [4.5, 7.5]}[last.formation][int(spot in Rules.BACK_ROW)] * Rules.side(e.team)
		var block: int = attack.blockers.find(p) if attack.action == "attack" else -1
		if block >= 0:
			if last.action == "attack":
				_expect(e.player != p, "a blocker does not dig the attack")
				continue
			var x: float = attack.block_x
			at = Vector2(x - (signf(x) if x != 0 else 1.0) * 1.2 * block, 0.45 * Rules.side(e.team))
		elif attack.action == "attack" and attack.defence.has(p):
			at = Vector2(attack.defence[p].x, attack.defence[p].z)
		gaps[p] = at.distance_to(Vector2(e.at.x, e.at.z))
	var others: Array = gaps.keys().filter(func(p): return p != Rules.SETTER)
	var nearest: float = others.map(func(p): return gaps[p]).min()
	if e.player == Rules.SETTER:
		_expect(nearest > reach and gaps[e.player] <= reach, "setter receives only when no one else can: %s" % [gaps])
	else:
		_expect(gaps[e.player] <= nearest + 0.001, "the nearest non-setter receives: %s got it, %s" % [e.player, gaps])
		_expect(nearest <= reach or gaps.get(Rules.SETTER, INF) > reach, "the setter takes what no one else can: %s" % [gaps])


func _check_scene() -> void:
	var shots := _shot_args()
	var main: Node = load("res://main.tscn").instantiate()
	main.seed_value = 1
	main.log_path = "user://decisions_check.csv"
	main.matches_path = "user://matches_check.csv"
	root.add_child(main)
	await process_frame
	# screenshot name: [touch in the air ("point" = between rallies), seconds into it]
	var wanted := {"toss": ["toss", 0.55], "serve": ["serve", 0.6], "set": ["set", 0.0], "attack": ["attack", 0.12],
			"mark": ["bounce", 0.5], "point": ["point", 0.3]} if not shots.is_empty() else {}
	var last := {}   # player -> position last frame
	var still := {}  # player -> frames since its floor position changed
	var steps := {}  # player -> floor steps of the run under way
	var runs := 0
	var landed := {}  # players who came down during this flight
	var chased := {}  # and ran in the same flight
	var touch := {}
	var spin := {}  # ball frames seen
	var serving := {}  # the serve being prepared: server, phases seen, toss height and travel
	var serves := 0
	var seen := {}
	var reasons := {}
	var current := ""
	var before: Array = []  # the board while the rally was in the air
	var since := 0
	var hit := {}      # the flight under way: where everyone started
	var bounce := {}   # the bounce under way
	var setters := 0
	var chases := 0
	var approach := {}  # what _check_approach saw
	var impact := {}    # the hard hit on screen
	var impacts := {}   # action -> hard hits felt
	var waves := []      # [strength, pixels across] of each hard hit
	var trails := 0      # frames with a trail behind the ball
	var swings := {}     # player -> the motion under way and its frames so far
	var swung := {}      # motion -> whole runs seen
	var stepped := {}    # player -> x last frame; "left" and "right" count side-step frames on the move
	var bounces := 0
	var stuffs := 0     # blocked balls, checked on the blocker's hands
	var gait := {"slid": {}, "still": {}, "cycled": {}, "approach": {}, "other": {}, "runs": 0}
	var received := {}   # "pass", "dive", "miss" -> times seen
	var start := Time.get_ticks_msec()
	while not " WINS " in main.note_label.text:
		await process_frame
		if Time.get_ticks_msec() - start > 600000:
			_expect(false, "match finishes in time (run with --fixed-fps 60)")
			return
		if not shots.is_empty() and main.cards.get_parent().visible and "cards" not in seen:
			for i in 60:  # let the slow flight move on
				await process_frame
			seen["cards"] = true
			await _shot(shots[0], "cards_%d" % seen.size())
		var view: Camera3D = main.get_viewport().get_camera_3d()
		_expect(main.blur.visible == main.burst.visible, "the picture is blurred only during a hit")
		if main.ghosts.any(func(g: Sprite3D) -> bool: return g.visible):
			trails += 1
			_expect(main.touch.action in ["serve", "attack", "block"] and main.hit_strength(main.touch,
					main.game.stats[main.touch.team][main.touch.player]) >= main.HARD,
					"a trail only behind a hard hit: %s" % [main.touch])
		# sped up for screenshots, the next impact can start with no frame between the two
		if main.burst.visible and impact and not is_same(impact.touch, main.touch):
			impact = {}
		if main.burst.visible:
			if impact.is_empty():
				impact = {"touch": main.touch, "ball": main.ball.position, "frames": 0, "still": 0, "shook": false}
				impacts[main.touch.action] = impacts.get(main.touch.action, 0) + 1
				waves.append([main.hit_strength(main.touch, main.game.stats[main.touch.team][main.touch.player]),
						main.burst.get_global_transform().get_scale().x * main.burst.size.x])
				impact.progress = 0.0
				_expect(main.touch.action in ["serve", "attack", "block"] and main.hit_strength(main.touch,
						main.game.stats[main.touch.team][main.touch.player]) >= main.HARD,
						"feedback only on a hard serve, spike or block: %s" % [main.touch])
				if not shots.is_empty() and "impact" not in seen:
					seen["impact"] = true
					await _shot(shots[0], "impact")
			var progress: Variant = main.burst.material.get_shader_parameter("progress")
			if progress != null and impact.frames > 0:
				_expect(progress >= impact.progress, "the wave only spreads")
				impact.progress = progress
			impact.frames += 1
			impact.still += int(main.ball.position == impact.ball)
			impact.shook = impact.shook or view.h_offset != 0.0
			_expect(not main.cards.get_parent().visible and main.leaving.get_child_count() == 0, "no cards during a hit")
		elif impact:
			if shots.is_empty():
				_expect(impact.progress > 0.8, "the wave spreads and fades out: %s" % [impact])
				_expect(impact.still >= 3 and impact.shook, "the action stops and the picture shakes: %s" % [impact])
				_expect(impact.frames <= (main.SLOW_MAX + main.FREEZE * 2) * 60 + 3, "a hit is brief: %s" % [impact])
			_expect(view.h_offset == 0.0 and view.v_offset == 0.0, "the picture comes back")
			impact = {}
		var action: String = main.action
		if action == "" and "Point " in main.note_label.text:
			action = "point"
			reasons[main.note_label.text] = true
			if current != "point":
				_check_point(before, _board(main), 0 if "Point HOME" in main.note_label.text else 1)
				_expect(main.players.all(func(p): return p.position.y == 0), "everyone lands before the point")
				_expect(main.players.all(func(p): return not p.visible or p.animation.get_slice("_", 0) not in ["set", "block", "sidestep", "pass", "dive", "getup", "run", "approach"]),
						"everyone stands after a set, a block or a dive")
		elif action != "":
			before = _board(main)
		if not shots.is_empty():
			pass  # fast-forwarded frames skip parts of a serve
		elif action == "held" and current != "held":
			var near: Array = main.players.filter(func(p): return p.visible)
			near.sort_custom(func(a, b): return a.position.distance_to(main.ball.position) < b.position.distance_to(main.ball.position))
			serving = {"server": near[0], "phases": ["held"], "ball": main.ball.position, "from": near[0].position}
			_expect(main.ball.visible and absf(near[0].position.z) > 9 and near[0].position.y == 0
					and near[0].position.distance_to(main.ball.position) < 1.6,
					"the server holds the ball behind the end line: %s, ball %s" % [near[0].position, main.ball.position])
		elif action == "toss" and serving:
			var p: AnimatedSprite3D = serving.server
			if current != "toss":
				serving.phases.append("toss")
			if main.ball.position.y > serving.ball.y + 0.5 and absf(main.ball.position.z) < absf(serving.ball.z):
				serving["rose"] = true
			if p.position.y == 0 and absf(p.position.z) < absf(serving.from.z) - 0.5 and "run" not in serving.phases:
				serving.phases.append("run")
			if p.position.y > 0 and "jump" not in serving.phases:
				serving.phases.append("jump")
		elif action == "serve" and current != "serve":
			var p: AnimatedSprite3D = main._player(main.touch.team, main.touch.player)
			_expect(serving and p == serving.server and serving.phases == ["held", "toss", "run", "jump"]
					and serving.has("rose"), "held, tossed up and forward, run, jump, hit: %s" % [serving])
			_expect(absf(p.position.z) > 9 and p.position.y > 0.3, "take-off behind the end line: %s" % p.position)
			var cam := root.get_camera_3d()  # where the ball shows on the server's billboard, from the feet
			var feet := cam.to_local(p.get_parent().global_transform * p.position)
			var spot := cam.to_local(main.ball.global_position)
			var at := Vector2(spot.x, spot.y) * (feet.z / spot.z) - Vector2(feet.x, feet.y)
			if p.get_parent() != main:  # a near player is drawn pulled: compare at the true distance
				at /= p.get_parent().scale.x
			var x: float = at.x * Rules.side(main.touch.team)  # to the server's own hitting side
			_expect(x > 0.2 and x < 0.8 and at.y > 1.1 and at.y < 1.7,
					"the ball is on the raised hand at the hit: %s" % at)
			serving = {}
			serves += 1
		if action != current and shots.is_empty():
			if action in ["serve", "set", "attack"]:
				_check_contact(main)
			if action == "block":
				_check_contact(main)
				stuffs += 1
			if action in ["serve", "attack"]:
				_check_run_up(main, gait)
			if action == "receive":
				_check_receive_contact(main, hit, received)
			if current == "serve":
				setters += int(_check_setter(main, hit))
			if current in ["serve", "attack", "block"] and hit.event.to.y < 0.5:
				_check_chase(main, hit, received)
				chases += 1
			if current == "bounce":
				_expect(bounce.top > 0.6, "the ball bounces up: %s" % bounce.top)
				var on: Vector3 = main.ball.position - bounce.spot
				_expect(Vector2(on.x, on.z).length() > 0.3 and Vector2(on.x, on.z).dot(bounce.heading) > 0,
						"the ball carries on: %s, heading %s" % [on, bounce.heading])
				bounces += 1
			if action in ["serve", "attack", "block"]:
				hit = {"event": main.touch, "at": {}}
				for p: AnimatedSprite3D in main.players:
					if p.visible:
						hit.at[p] = p.position
				if action == "serve":
					var receiving: int = 1 - main.touch.team
					for spot in 4:  # the receivers stand by the card as the ball is hit
						var id: int = main.playing.lineup[receiving][spot]
						var at: Vector3 = main._player(receiving, id).position
						var want := Rules.receive_spot(receiving, spot, id, main.touch.formation)
						_expect(id == Rules.SETTER or at.distance_to(want) < 0.05,
								"%s receive: %s at %s, not %s" % [main.touch.formation, id, at, want])
					for spot in 4:
						var team: int = 1 - main.touch.team
						var id: int = main.game.rotation[team][spot]
						if id == Rules.SETTER:  # the board may have rotated already: find the spot on screen
							var p: AnimatedSprite3D = main._player(team, id)
							_expect(range(4).any(func(i): return p.position.distance_to(main._base(team, i)) < 0.01),
									"the setter waits on a rotation spot until the serve is hit: %s" % p.position)
			if action == "bounce":
				var to: Vector3 = main.touch.to
				var from: Vector3 = main.touch.at
				var heading := Vector2(to.x - from.x, to.z - from.z)
				if to.y > 0.5:  # off the net: back the way it came
					heading = Vector2(0, signf(to.z))
				bounce = {"spot": Vector3(to.x, 0, to.z), "heading": heading, "top": 0.0}
		if action == "bounce" and shots.is_empty():
			bounce.top = maxf(bounce.top, main.ball.position.y)
		if shots.is_empty():
			if action == "bounce" or action == "point":
				_expect(main.mark.visible and Vector2(main.mark.position.x - bounce.spot.x,
						main.mark.position.z - bounce.spot.z).length() < 0.01, "one mark, where the ball first landed")
			elif action != "":
				_expect(not main.mark.visible, "no mark while the ball is in play: %s" % action)
		if action != current:
			current = action
			since = Time.get_ticks_msec()
		seen[action] = true
		if action not in ["", "point"]:
			spin[main.ball.frame] = true
		if shots.is_empty():
			if not is_same(main.touch, touch):
				if main.touch:
					_check_touch(main, main.touch, touch, still)
					_check_approach(main, main.touch, touch, approach)
				touch = main.touch
				for p in chased:  # only the next toucher and a spiker pulling off have a reason to hurry off
					var who: int = main.players.find(p)
					_expect(touch and p == main._player(touch.team, touch.player)
							or touch and touch.action == "set" and who / 5 == touch.team
							and main.playing.lineup[touch.team].find(who % 5) in [1, 2], "a landed player does not dash off")
				landed.clear()
				chased.clear()
			for p: AnimatedSprite3D in main.players:
				if not p.visible:
					last.erase(p)
					continue
				if last.has(p):
					var step := Vector2(p.position.x - last[p].x, p.position.z - last[p].z).length()
					if p.position.y > 0 or last[p].y > 0:
						_expect(step < STILL, "no floor movement in the air: %s -> %s, %s after %s" % [last[p], p.position, main.action, touch])
					if main.touch and last[p].y > 0 and p.position.y == 0:  # not between rallies
						landed[p] = true
					# 15 m/s; only the dig of a spike (the late ball) may be faster
					_expect(main.action == "attack" or step < 0.25, "no snapping: %.2f m in a frame, %s" % [step, main.touch])
					if step >= STILL:
						if landed.has(p):
							chased[p] = true
						still[p] = 0
						steps.get_or_add(p, []).append(step)
					else:
						still[p] = still.get(p, 0) + 1
						var run: Array = steps.get(p, [])
						if run.size() >= 10:
							runs += 1
							_expect(maxf(run[0], run[-1]) < 0.5 * run.max(), "a run speeds up and slows down: %s" % [run])
						steps.erase(p)
					_check_gait(main, p, last[p], gait)
				last[p] = p.position
				_check_swing(main, p, swings, swung)
				_check_sidestep(p, stepped)
		for p in main.players.slice(0, 5):  # a raised arm, about 2.1 m up a billboard leaning at 60 degrees
			var top: float = p.global_position.z - 35 * p.pixel_size * p.global_basis.get_scale().y * sin(deg_to_rad(60))
			_expect(not p.visible or top > 0, "near team stays in front of the net")
		for team in 2:
			var on: Array = main.players.slice(team * 5, team * 5 + 5).filter(func(p): return p.visible)
			if action != "":
				_expect(on.size() == 4, "four players per side")
				_expect(on.all(func(p): return p.position.z * Rules.side(team) > 0), "players stay on their side")
		for i in main.players.size():  # a flat shadow on the floor, under each player on court
			var p: AnimatedSprite3D = main.players[i]
			var disc: MeshInstance3D = main.player_shadows[i]
			_expect(disc.visible == p.visible, "a shadow for each player on court, none for the bench")
			if p.visible:
				var at := disc.global_position
				_expect(Vector2(at.x, at.z).distance_to(Vector2(p.position.x, p.position.z)) < 0.01 and at.y < 0.05,
						"shadow stays on the floor under the player: %s for %s" % [at, p.position])
		for name: String in wanted.keys():
			if wanted[name][0] == current and Time.get_ticks_msec() - since >= wanted[name][1] * 1000:
				await _shot(shots[0], name)
				wanted.erase(name)
				if wanted.is_empty():
					Engine.time_scale = 40.0  # motion is only checked without screenshots
	_expect(not shots.is_empty() or stuffs > 0, "blocks were measured: %d" % stuffs)
	_expect(not shots.is_empty() or serves > 10, "serves were measured: %d" % serves)
	_expect(not shots.is_empty() or setters > 10 and chases > 5 and bounces > 10,
			"setter, chase and bounce were measured: %d %d %d" % [setters, chases, bounces])
	for team in 2:
		for what in ["received", "dug", "ran up"]:
			_expect(not shots.is_empty() or approach.get("%s %d" % [what, team], 0) > 0,
					"%s was measured for team %d: %s" % [what, team, approach])
	_expect(not shots.is_empty() or ["serve", "spike", "smash", "set", "block", "pass", "dive", "getup"].all(
			func(m): return swung.get(m, 0) > 10), "every motion was measured: %s" % [swung])
	_expect(not shots.is_empty() or ["pass", "dive", "miss"].all(func(m): return received.get(m, 0) > 0),
			"passes, dive saves and dive misses were seen: %s" % [received])
	print("receives: ", received)
	_expect(not shots.is_empty() or stepped.get("left", 0) > 0 and stepped.get("right", 0) > 0,
			"side-steps both ways were measured: %d %d" % [stepped.get("left", 0), stepped.get("right", 0)])
	_expect(not shots.is_empty() or gait.runs > 100 and gait.get("serve", 0) > 10 and gait.get("attack", 0) > 10,
			"whole run cycles and approaches were measured: %s" % [[gait.runs, gait.get("serve"), gait.get("attack")]])
	print("run cycles: ", gait.runs, ", approaches: ", [gait.get("serve", 0), gait.get("attack", 0)],
			", frames moving in another motion: ", gait.other)
	_check_block_cues(main)
	_expect(spin.size() == main.ball.hframes, "the ball spins: saw frames %s" % [spin.keys()])
	_expect(main.ball.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "a pixel ball")
	_expect(not shots.is_empty() or runs > 100, "runs were measured: %d" % runs)
	for action in ["serve", "receive", "set", "attack"]:
		_expect(seen.has(action), "screen shows " + action)
	_expect(not shots.is_empty() or trails > 0, "hard hits left a trail")
	print("trail frames: ", trails)
	waves.sort()
	_expect(waves.size() > 1 and waves[0][1] < waves[-1][1], "a stronger hit sends a larger wave: %s" % [waves])
	for i in range(1, waves.size()):
		_expect(waves[i][1] >= waves[i - 1][1] - 0.01, "wave size follows strength")
	_expect(not shots.is_empty() or impacts.get("serve", 0) > 0 and impacts.get("attack", 0) > 0,
			"hard serves and spikes were felt: %s" % [impacts])
	print("hard hits: ", impacts)
	_expect(reasons.size() > 1, "point reasons shown")
	var g: RefCounted = main.game
	_expect(g.winner >= 0 and main.score_label.text.ends_with("SETS  %d - %d" % [g.sets[0], g.sets[1]]),
			"final sets on the board")
	if not shots.is_empty():
		await _shot(shots[0], "match_end")
	else:
		await _check_net_drop(main)


# a serve into the net drops on the server's side: nobody dives for it
func _check_net_drop(main: Node) -> void:
	for team in 2:
		var rally := {"lineup": [[0, 1, 2, 3], [0, 1, 2, 3]], "points": [0, 0], "sets": [0, 0], "reason": "Serve into net",
				"winner": 1 - team, "events": [{"team": team, "player": 0, "action": "serve", "card": "safe", "formation": "back",
				"at": Rules.court(team, 2.5, 9.8, 2.8), "to": Rules.court(team, 0, 0.05, 1.6), "blockers": []}]}
		var done := [false]
		var play := func():
			await main._show_rally(rally)
			done[0] = true
		play.call()
		var dived := false
		while not done[0]:
			await process_frame
			dived = dived or main.players.any(func(p): return p.visible and _down(p))
		_expect(not dived and main.mark.position.z * Rules.side(team) > 0, "no dive for a net drop, team %d" % team)


# cards fit the situation, and a right guess pays
func _check_cards() -> void:
	var seen := {}  # kind -> the cards applied for the near team
	for n in 100:
		var g := Rules.new()
		g.rng.seed = n
		g.decided.connect(func(kind, card, _by_player): seen.get_or_add(kind, {})[card] = true)
		while g.winner < 0:
			var rally: Dictionary = await g.play_rally()
			var passed := ""
			var setter := -1
			for e: Dictionary in rally.events:
				if e.action == "receive":
					passed = e.pass
				elif e.action == "set":
					setter = e.player
					_expect(passed == "A" or e.set != "quick", "no quick after a rough pass")
				elif e.action == "attack":
					_expect(e.player != setter and e.player != Rules.LIBERO, "setter and libero never attack")
			for i in rally.events.size():
				var e: Dictionary = rally.events[i]
				if e.action == "attack":
					_expect(rally.events[i - 1].set != "quick" or e.card not in ["cross", "cut"], "no cross or cut after a quick")
	var counts := {"serve": 7, "attack": 8, "block": 6, "dig": 4, "set": 5, "receive": 2}
	for kind: String in counts:
		_expect(seen[kind].size() == counts[kind], "every %s card turns up: %s" % [kind, seen[kind].keys()])
	_expect(Rules.set_cards([0, 1, 2, 3], 1, "A").map(func(c): return c.id) == ["back", "quick", "back"],
			"set cards by row")
	_expect(Rules.set_cards([4, 1, 2, 3], 1, "rough").map(func(c): return c.id) == ["open", "back"],
			"a rough pass has no quick")
	var timed := Rules.new()  # with no tap, the card shown as the random pick is the one applied
	timed.rng.seed = 5
	var offered := [""]
	timed.chooser = func(_kind, cards, _pending, _rally, fallback):
		offered[0] = cards[fallback].id
		return -1
	timed.decided.connect(func(_kind, card, _by_player):
		_expect(offered[0] in ["", card], "the random pick is applied: %s, %s" % [offered[0], card])
		offered[0] = "")
	while timed.winner < 0:
		await timed.play_rally()
	var main: GDScript = load("res://main.gd")
	for passed: String in ["A", "rough"]:  # each set card draws its own arrow, inside the court
		for lineup: Array in [[0, 1, 2, 3], [1, 2, 3, 0], [2, 3, 0, 1], [3, 0, 1, 2]]:
			var targets := []
			for card: Dictionary in Rules.set_cards(lineup, Rules.SETTER, passed):
				var arrow: PackedVector2Array = main.set_arrow(Vector3(0.75, 2.3, 1.45), card)
				_expect(main.DIAGRAM.has_point(arrow[0]) and main.DIAGRAM.has_point(arrow[1]),
						"the arrow is on the court: %s" % arrow)
				_expect(targets.all(func(t): return t.distance_to(arrow[1]) > 50), "arrows differ: %s %s" % [targets, arrow[1]])
				targets.append(arrow[1])
	for hit: Vector3 in [Vector3(-2.5, 2.9, 0.8), Vector3(1.0, 2.9, 0.6), Vector3(0, 2.9, 3.6), Vector3(2.5, 2.9, 3.6)]:
		var ends := []  # each attack card draws its own path, from the hitter over the net
		var net: float = main._on_diagram(0, 0, main.BOTH_HALVES).y
		for card: String in Rules.ATTACK_ODDS:
			var path: PackedVector2Array = main.attack_path(hit, card)
			_expect(Array(path).all(func(p): return main.DIAGRAM.has_point(p)), "%s: the path is on the court: %s" % [card, path])
			_expect(path[0] == main._on_diagram(hit.x, hit.z, main.BOTH_HALVES) and path[0].y > net and path[-1].y < net,
					"%s: from the hitter over the net: %s" % [card, path])
			_expect(ends.all(func(e): return e.distance_to(path[-1]) > 20), "%s: its own end: %s %s" % [card, ends, path[-1]])
			ends.append(path[-1])
	var served := []  # each serve card draws its own path, over the net
	var far: float = main._on_diagram(0, 0, main.WHOLE_COURT).y
	for card: String in Rules.SERVE_ODDS:
		var path: PackedVector2Array = main.serve_path(Rules.court(0, 2.5, 9.8, 2.8), card)
		_expect(Array(path).all(func(p): return main.DIAGRAM.has_point(p)), "%s: the serve is on the court" % card)
		_expect(path[0].y > far and path[-1].y < far, "%s: from the server over the net: %s" % [card, path])
		_expect(served.all(func(e): return e.distance_to(path[-1]) > 20), "%s: its own end: %s %s" % [card, served, path[-1]])
		served.append(path[-1])
	var rules := Rules.new()
	for blockers: Array in [[1], [2], [1, 2]]:  # each dig card sends the defenders somewhere else
		for hit_x: float in [-2.5, 0.0, 2.5]:
			var pictures := []
			for expect: String in Rules.DEFENCES:
				var moves: Array = main.dig_moves([0, 1, 2, 3],
						{"spots": rules._defence(0, [0, 1, 2, 3], blockers, hit_x, expect)})
				_expect(moves.size() == 4 - blockers.size()
						and moves.all(func(m): return main.DIAGRAM.has_point(m[0]) and main.DIAGRAM.has_point(m[1])),
						"%s: one arrow on the court per defender: %s" % [expect, moves])
				_expect(str(moves) not in pictures, "%s: its own picture" % expect)
				pictures.append(str(moves))
	for lineup: Array in [[0, 1, 2, 3], [1, 2, 3, 0], [2, 3, 0, 1], [3, 0, 1, 2]]:  # each receive card its own arrangement
		var tips := []
		for formation: String in Rules.FORMATIONS:
			var moves: Array = main.receive_moves(lineup, formation)
			_expect(moves.size() == 4 and moves.all(func(m): return main.DIAGRAM.has_point(m[0]) and main.DIAGRAM.has_point(m[1])),
					"%s: the four players are on the court: %s" % [formation, moves])
			for spot in 4:
				var moved: float = moves[spot][0].distance_to(moves[spot][1])
				_expect(lineup[spot] != Rules.SETTER or moved == 0, "%s: the setter stays: %s" % [formation, moves[spot]])
			_expect(moves.any(func(m): return m[0].distance_to(m[1]) > 30), "%s: someone moves: %s" % [formation, moves])
			tips.append(moves.map(func(m): return m[1]))
		_expect(tips[0] != tips[1], "forward and back differ: %s" % [tips])
	var lanes := []
	for lane: String in Rules.LANES:
		for count in [1, 2]:
			var marks: PackedVector2Array = main.block_marks({"lane": lane, "count": count})
			_expect(marks.size() == 2 + count and Array(marks).all(func(p): return main.DIAGRAM.has_point(p)),
					"%s x%d: an arrow and one mark per blocker on the court: %s" % [lane, count, marks])
			_expect(count == 1 or marks[2].distance_to(marks[3]) > 34, "two blockers stand apart: %s" % marks)
		var to: Vector2 = main.block_marks({"lane": lane, "count": 1})[1]
		_expect(lanes.all(func(l): return l.distance_to(to) > 50), "block directions differ: %s %s" % [lanes, to])
		lanes.append(to)
	for card: String in Rules.ATTACK_ODDS:
		var wrong := _share(Rules.attack_odds(card, false, 2, false), "blocked")
		var one := _share(Rules.attack_odds(card, true, 1, false), "blocked")
		var two := _share(Rules.attack_odds(card, true, 2, false), "blocked")
		_expect(wrong == 0.0 and one > wrong and two > one, "%s: a right and a double block touch more" % card)
		_expect(_share(Rules.attack_odds(card, true, 1, true), "dug") > _share(Rules.attack_odds(card, true, 1, false), "dug"),
				"%s: the right defence digs more" % card)
	_expect(Rules.BLOCK_ODDS.kill.kill > Rules.BLOCK_ODDS.soft.kill
			and Rules.BLOCK_ODDS.soft.touch > Rules.BLOCK_ODDS.kill.touch, "a kill block stuffs, soft hands keep it up")
	for soft: String in ["feint", "long", "roll"]:
		_expect(Rules.ATTACK_ODDS[soft].blocked < Rules.ATTACK_ODDS.cross.blocked, "%s is stuffed less" % soft)
	for what: String in ["ace", "net", "out"]:
		_expect(Rules.SERVE_ODDS.power[what] > Rules.SERVE_ODDS.float[what]
				and Rules.SERVE_ODDS.float[what] > Rules.SERVE_ODDS.safe[what], "a harder serve risks more: " + what)


# REQ-01, 02 and 07 of the hit feedback: who and what hits hard
func _check_punch() -> void:
	var main: GDScript = load("res://main.gd")
	var weak := {"power": 40}
	var strong := {"power": 75}
	for event: Dictionary in [{"card": "power"}, {"card": "cross"}, {"style": "kill"}]:
		_expect(main.hit_strength(event, strong) > main.hit_strength(event, weak), "more power hits harder: %s" % [event])
		_expect(main.hit_strength(event, strong) >= main.HARD, "a strong player's %s is felt" % [event])
	_expect(main.hit_strength({"card": "power"}, strong) > main.hit_strength({"card": "safe"}, strong)
			and main.hit_strength({"card": "straight"}, strong) > main.hit_strength({"card": "feint"}, strong)
			and main.hit_strength({"style": "kill"}, strong) > main.hit_strength({"style": "soft"}, strong),
			"a stronger kind of hit hits harder")
	for soft: Dictionary in [{"card": "safe"}, {"card": "feint"}, {"style": "soft"}, {"pass": "A"}, {"set": "quick"}]:
		_expect(main.hit_strength(soft, strong) < main.HARD, "no feedback for %s" % [soft])
	for card: String in Rules.SERVE_ODDS.keys() + Rules.ATTACK_ODDS.keys() + Rules.BLOCK_ODDS.keys():
		_expect(main.PUNCH.has(card), "a strength for every hit: " + card)


# every stat moves the results of its own action, and a right prediction outweighs any stat gap
func _check_stats() -> void:
	for team in 2:
		for p: Dictionary in Rules.new().stats[team]:
			_expect(p.size() == 9 and p.has_all(["height", "weight"] + Rules.SCALE.keys()), "nine stats: %s" % [p])
	var high := _player_with(1000)
	var low := _player_with(0)
	var average := _player_with(-1)
	for what: Array in [["control", "net", false], ["control", "out", false], ["power", "ace", true]]:
		var up := _share(Rules.serve_odds("float", _with(what[0], high)), what[1])
		var down := _share(Rules.serve_odds("float", _with(what[0], low)), what[1])
		_expect(up > down if what[2] else up < down, "%s moves a serve's %s: %f %f" % [what[0], what[1], up, down])
	for key: String in ["control", "balance", "stamina"]:
		_expect(Rules.rough_chance("serve", _with(key, high), Rules.TIRED_AFTER)
				< Rules.rough_chance("serve", _with(key, low), Rules.TIRED_AFTER), key + " keeps a pass clean")
	_expect(Rules.rough_chance("serve", _with("stamina", low), 0) == Rules.ROUGH.serve, "nobody is tired at the start")
	var odds := Rules.attack_odds("cross", true, 1, false)
	var plain := Rules.skill_odds(odds, average, [average], [average], Rules.TIRED_AFTER)
	for what: String in odds:
		_expect(is_equal_approx(plain[what], odds[what]), "average players keep the card's odds: " + what)
	# [stat, outcome, whose stat, up when high]
	for what: Array in [["control", "net", 0, false], ["control", "out", 0, false], ["stamina", "out", 0, false],
			["power", "kill", 0, true], ["spike_reach", "blocked", 0, false], ["block_reach", "blocked", 1, true],
			["agility", "dug", 2, true]]:
		var shares := []
		for player: Dictionary in [_with(what[0], high), _with(what[0], low)]:
			var who := [average, average, average]
			who[what[2]] = player
			shares.append(_share(Rules.skill_odds(odds, who[0], [who[1]], [who[2]], Rules.TIRED_AFTER), what[1]))
		_expect(shares[0] > shares[1] if what[3] else shares[0] < shares[1], "%s moves %s: %s" % [what[0], what[1], shares])
	for style: String in Rules.BLOCK_ODDS:
		_expect(_share(Rules.block_odds(Rules.BLOCK_ODDS[style], _with("block_reach", high)), "kill")
				> _share(Rules.block_odds(Rules.BLOCK_ODDS[style], _with("block_reach", low)), "kill"), "a tall block stuffs more")
	for card: String in Rules.ATTACK_ODDS:  # the best hitter, read, kills less often than the worst, unread
		for blockers in [1, 2]:
			var read := Rules.skill_odds(Rules.attack_odds(card, true, blockers, true), high, [low], [low], 0)
			var unread := Rules.skill_odds(Rules.attack_odds(card, true, blockers, false), low, [high], [high], 0)
			_expect(_share(read, "kill") < _share(unread, "kill"), "%s: the prediction outweighs the stats" % card)
	var kills := []  # over the same seeds, the near team's power shows in its results
	for power: int in [100, 10]:
		var count := 0
		for n in 100:
			var g := Rules.new()
			g.rng.seed = n
			for p: Dictionary in g.stats[0]:
				p.power = power
			while g.winner < 0:
				var rally: Dictionary = await g.play_rally()
				count += int(rally.winner == 0 and rally.reason in ["Attack landed", "Serve ace"])
		kills.append(count)
	_expect(kills[0] > kills[1], "power wins points: %s" % [kills])


# the away stats sit below, at and above the home stats, and the home team wins less as the level rises
func _check_levels() -> void:
	var wins := []
	for level: String in ["easy", "normal", "hard"]:
		var g := Rules.new()
		g.level = "hard"
		g.level = level  # changing it again does not add up
		for id in 5:
			for key: String in Rules.STATS[id]:
				var gap: int = g.stats[1][id][key] - g.stats[0][id][key]
				var wanted: int = 0 if key in ["height", "weight"] else {"easy": -10, "normal": 0, "hard": 10}[level]
				_expect(gap == wanted, "%s: away %s is %d from home" % [level, key, gap])
		var count := 0
		for n in LEVEL_MATCHES:
			g = Rules.new()
			g.level = level
			g.rng.seed = n
			while g.winner < 0:
				await g.play_rally()
			count += int(g.winner == 0)
		wins.append(count)
	print("home wins of %d on easy, normal, hard: %s" % [LEVEL_MATCHES, wins])
	_expect(wins[0] > wins[1] and wins[1] > wins[2], "the home team wins less as the level rises: %s" % [wins])


# the away team's picks in fixed situations: even on easy, leaning to the better card above it
func _check_picks() -> void:
	for level: String in ["easy", "normal", "hard"]:
		# receive: against a server with no short serve, standing back is the better card
		var received := {"forward": 0, "back": 0}
		# dig: the home hitters only tip, so expecting a tip is the better card
		var dug := {}
		var dig_offers := {}
		# set: one away attacker is far better than the others
		var sets := {}
		var set_offers := {}
		# attack: the block-out card is worse than the other two
		var attacks := {"straight": 0, "cross": 0, "blockout": 0}
		var reached := 0  # blocks on a side the home team can set to
		var blocks := 0
		for n in 1500:
			var g := Spy.new()
			g.level = level
			g.rng.seed = n
			for p in 4:
				g.hands[0][p] = {"serve": ["safe", "float", "power"], "attack": ["feint", "roll", "feint"]}
				g.hands[1][p].attack = ["straight", "cross", "blockout"]
			for key: String in Rules.SCALE:
				g.stats[1][3][key] = 1000
			await g.play_rally()
			for i in g.picks.size():
				var pick: Array = g.picks[i]
				if pick[1] != 1:
					continue
				var id: String = pick[3].id
				match pick[2]:
					"receive":
						received[id] += 1
					"dig":
						dug[id] = dug.get(id, 0) + 1
						for card: Dictionary in pick[4]:
							dig_offers[card.id] = dig_offers.get(card.id, 0) + 1
					"set":
						for card: Dictionary in pick[4]:
							set_offers[card.attacker] = set_offers.get(card.attacker, 0) + 1
						sets[pick[3].attacker] = sets.get(pick[3].attacker, 0) + 1
					"attack":
						if pick[4].size() == 3:  # not a quick
							attacks[id] += 1
					"block":
						var x: Array = g.picks[i + 1][4].map(func(s): return Rules.lane(s.x))  # the home sets
						reached += int(pick[3].lane in x)
						blocks += 1
		var share := func(of: Dictionary, offers: Dictionary, key): return float(of.get(key, 0)) / offers[key]
		var forward: float = float(received.forward) / (received.forward + received.back)
		var tip: float = share.call(dug, dig_offers, "feint")
		var other_dig: float = share.call(dug, dig_offers, "straight")
		var star: float = share.call(sets, set_offers, 3)
		var mate: float = share.call(sets, set_offers, 2)
		if level == "easy":
			_expect(absf(forward - 0.5) < 0.05 and absf(tip - 1.0 / 3) < 0.05 and absf(other_dig - 1.0 / 3) < 0.05
					and absf(star - mate) < 0.06, "easy picks evenly: %f %f %f %f %f" % [forward, tip, other_dig, star, mate])
			for id: String in attacks:
				_expect(absf(float(attacks[id]) / (attacks.straight + attacks.cross + attacks.blockout) - 1.0 / 3) < 0.05,
						"easy attacks evenly: %s" % [attacks])
		else:
			_expect(forward < 0.3 and tip > other_dig + 0.2 and star > mate + 0.2
					and mini(attacks.straight, attacks.cross) > 2 * attacks.blockout and attacks.blockout > 0,
					"%s favours the better card: %f %f %f %f %f %s" % [level, forward, tip, other_dig, star, mate, attacks])
		var on_target := float(reached) / blocks
		print(level, " blocks where a set can go: ", on_target)
		_expect(on_target < 0.75 if level == "easy" else on_target > 0.8, "%s blocks where a set can go: %f" % [level, on_target])

	# serve: the safe serve wins more points than the power serve, which misses far more than it aces
	var served := {}
	for n in 1500:
		var g := Rules.new()
		g.server = 1
		g.rng.seed = n
		g.hands[1][0].serve = ["power", "float", "safe"]
		var id: String = (await g.play_rally()).events[0].card
		served[id] = served.get(id, 0) + 1
	_expect(served.safe > 2 * served.power and served.size() == 3,
			"the better serve comes more often: %s" % [served])


# with the same seed, another home pick on a touch leaves the away pick of that touch as it was
func _check_peeking() -> void:
	var tried := {}  # home kinds answered by the away team on the same touch
	for level: String in ["normal", "hard"]:
		for n in 40:
			for turn in 12:  # the decision the second run changes
				var runs := []
				for change: bool in [false, true]:
					var g := Spy.new()
					g.level = level
					g.rng.seed = n
					g.server = n % 2
					var asked := [0]
					g.chooser = func(_kind, cards, _pending, _rally, _fallback):
						asked[0] += 1
						return cards.size() - 1 if change and asked[0] == turn + 1 else 0
					await g.play_rally()
					runs.append(g.picks)
				var home: Array = runs[0].filter(func(p): return p[1] == 0 and p[4].size() > 1)
				if turn >= home.size():
					break
				var at: int = home[turn][0]
				var away := func(picks): return picks.filter(func(p): return p[1] == 1 and p[0] == at).map(
						func(p): return [p[2], p[3].id, p[3].get("attacker")])
				var before: Array = away.call(runs[0])
				_expect(before == away.call(runs[1]), "%s: the away pick ignores the home %s: %s %s"
						% [level, home[turn][2], before, away.call(runs[1])])
				if not before.is_empty():
					tried[home[turn][2]] = true
	_expect(tried.size() == 6, "every home card is tried against the away pick: %s" % [tried.keys()])


# hard answers the serve, set and attack the home team repeats more often than normal does, and a new
# match starts without them
func _check_habits() -> void:
	var shares := {}  # per level: receive, dig, block against a set, block against an attack,
	# dig against cut, block against a slide set, block against a pipe set
	for level: String in ["normal", "hard"]:
		var tally := [[0, 0], [0, 0], [0, 0], [0, 0], [0, 0], [0, 0], [0, 0]]  # answered, chances
		for repeated: Array in [["short", "back", "feint"], ["cross"], ["cut"], ["slide"], ["pipe"]]:
			for n in (1500 if repeated[0] in ["slide", "pipe"] else 300):
				var g := Spy.new()
				g.level = level
				g.rng.seed = n
				for p in 4:
					g.hands[0][p] = {"serve": ["safe", "float", "short"], "attack": ["straight", "cross", "feint"]}
					if repeated == ["cross"] and p != 3:  # only the outside hitter has it
						g.hands[0][p].attack = ["straight", "roll", "feint"]
					if repeated == ["cut"]:
						g.hands[0][p].attack = ["straight", "roll", "cut"]
				g.chooser = func(_kind, cards, _pending, _rally, _fallback):
					for i in cards.size():
						if cards[i].id in repeated:
							return i
					return -1
				while g.winner < 0:
					await g.play_rally()
				for i in g.picks.size():
					var pick: Array = g.picks[i]
					if pick[1] != 1:
						continue
					var found := -1
					var at := 3 if repeated == ["cross"] else -1
					if repeated == ["cut"]:
						if pick[2] == "dig" and pick[4].any(func(c): return c.id == "cross"):
							tally[4][0] += int(pick[3].id == "cross")
							tally[4][1] += 1
						continue
					if repeated == ["slide"] or repeated == ["pipe"]:
						if pick[2] == "block" and g.picks[i + 1][3].id == repeated[0]:  # the set that followed
							var slot := 5 if repeated == ["slide"] else 6
							tally[slot][0] += int(pick[3].lane == Rules.lane(g.picks[i + 1][3].x))
							tally[slot][1] += 1
						continue
					match pick[2]:
						"receive":
							at = 0 if at < 0 else -1
							found = int(pick[3].id == "forward")
						"dig":
							at = 1 if at < 0 and pick[4].any(func(c): return c.id == "feint") else -1
							found = int(pick[3].id == "feint")
						"block":
							var wanted: Array = g.picks[i + 1][4].filter(
									func(c): return c.attacker == 3 if repeated == ["cross"] else c.id == "back")
							if not wanted.is_empty():
								at = 2 if at < 0 else 3
								found = int(pick[3].lane == Rules.lane(wanted[0].x))
							else:
								at = -1
						_:
							at = -1
					if at >= 0:
						tally[at][0] += found
						tally[at][1] += 1
		shares[level] = tally.map(func(t): return float(t[0]) / t[1])
	print("habit answered (receive, dig, block on set, block on attack, dig on cut, block on slide, block on pipe): ", shares)
	for i in 7:
		# a slide or pipe is seldom set, so hard can lean only a little: a smaller gap over more matches
		_expect(shares.hard[i] > shares.normal[i] + (0.02 if i >= 5 else 0.05), "hard answers habit %d: %s" % [i, shares])

	var played := Rules.new()
	played.level = "hard"
	while played.winner < 0:
		await played.play_rally()
	_expect(not played.seen.is_empty(), "a match remembers the home picks")
	var runs := []
	for n in 2:  # the same seed, after another match
		var g := Spy.new()
		g.level = "hard"
		g.rng.seed = 7
		_expect(g.seen.is_empty(), "a new match has no record of earlier picks")
		await g.play_rally()
		runs.append(var_to_str(g.picks))
	_expect(runs[0] == runs[1], "a new match picks like a fresh one")


# a player is offered only their own equipped cards that fit the set
func _check_hands() -> void:
	var fresh := Rules.new()
	for team in 2:
		for id in Rules.ROLES.size():
			var hand: Dictionary = fresh.hands[team][id]
			if id == Rules.LIBERO:
				_expect(hand.is_empty(), "the libero equips nothing")
				continue
			for kind: Array in [["serve", Rules.SERVE_ODDS], ["attack", Rules.ATTACK_ODDS]]:
				var ids: Array = hand[kind[0]]
				_expect(ids.size() == 3 and ids.all(func(c): return c in kind[1] and ids.count(c) == 1),
						"3 different %s cards: %s" % [kind[0], ids])
	var changed := {"serve": ["sky", "short", "power"], "attack": ["cross", "cut", "long"]}  # one player's, per team
	var offered := {}  # kind -> the card ids offered to the changed near player
	var quick := [false]  # a quick left that player a single card
	for n in 200:
		var g := Rules.new()
		g.rng.seed = n
		g.hands[0][3] = changed
		g.chooser = func(kind, cards, pending, _rally, _fallback):
			if kind in ["serve", "attack"]:
				var hand: Array = g.hands[0][pending.player][kind]
				var ids: Array = cards.map(func(c): return c.id)
				_expect(ids.all(func(c): return c in hand), "only equipped cards: %s of %s" % [ids, hand])
				_expect(kind == "attack" or ids == hand, "every equipped serve: %s" % [ids])
				if pending.player == 3:
					offered.get_or_add(kind, {}).merge({",".join(ids): true})
			return -1
		while g.winner < 0:
			for e: Dictionary in (await g.play_rally()).events:
				if e.team == 0 and e.action in ["serve", "attack"]:
					_expect(e.card in g.hands[0][e.player][e.action], "the applied card is equipped: %s" % [e])
					quick[0] = quick[0] or (e.player == 3 and e.card == "long")
	_expect(offered.serve.keys() == ["sky,short,power"], "the changed serves are offered: %s" % [offered.serve])
	_expect(offered.attack.has("cross,cut,long"), "the changed attacks are offered: %s" % [offered.attack])
	_expect(Rules.attack_cards(["cross", "cut", "long"], "quick").map(func(c): return c.id) == ["long"],
			"one card fits a quick")


# forward receives a short serve better, back a deep one
func _check_receive() -> void:
	for spot in 4:  # the card moves the receivers, not the setter
		for card: String in Rules.FORMATIONS:
			_expect(Rules.receive_spot(0, spot, Rules.SETTER, card) == Rules.court(0, Rules.SPOTS[spot].x, Rules.SPOTS[spot].y, 0),
					"the setter keeps their spot")
		_expect(Rules.receive_spot(0, spot, 0, "forward").z < Rules.receive_spot(0, spot, 0, "back").z, "forward is nearer the net")
	for serve: String in ["short", "power"]:
		var lost := {}  # card -> [aces, rough first passes] against the far team's serve
		for card: String in Rules.FORMATIONS:
			lost[card] = [0, 0]
			for n in 400:
				var g := Rules.new()
				g.rng.seed = n
				g.server = 1
				for p in Rules.ROLES.size() - 1:
					g.hands[1][p].serve = [serve]
				g.chooser = func(kind, cards, _pending, _rally, _fallback):
					return cards.map(func(c): return c.id).find(card) if kind == "receive" else -1
				var rally: Dictionary = await g.play_rally()
				lost[card][0] += int(rally.reason == "Serve ace")
				lost[card][1] += int(rally.events.size() > 1 and rally.events[1].pass == "rough")
		var good := "forward" if serve == "short" else "back"
		var bad := "back" if serve == "short" else "forward"
		_expect(lost[good][0] < lost[bad][0] and lost[good][1] < lost[bad][1], "%s serve: %s" % [serve, lost])
		var worst := _player_with(0)
		var best := _player_with(1000)
		_expect(_share(Rules.serve_odds(serve, best), "ace") * Rules.RECEIVE_FITS
				< _share(Rules.serve_odds(serve, worst), "ace") * Rules.RECEIVE_MISSES, "the right card outweighs the stats")


# every stat that changes results at "value", or average for -1
func _player_with(value: int) -> Dictionary:
	var player := {}
	for key: String in Rules.SCALE:
		player[key] = Rules.SCALE[key][0] if value < 0 else value
	return player


# an average player but for one stat
func _with(key: String, from: Dictionary) -> Dictionary:
	var player := _player_with(-1)
	player[key] = from[key]
	return player


func _share(odds: Dictionary, what: String) -> float:
	var total := 0.0
	for weight: float in odds.values():
		total += weight
	return odds[what] / total


# a whole match by taps and timeouts: cards show, taps apply, the log and the final share agree
func _check_taps() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.seed_value = 3
	main.log_path = "user://decisions_check.csv"
	main.matches_path = "user://matches_check.csv"
	DirAccess.remove_absolute(main.log_path)
	var applied := []  # [kind, card, by_player]
	root.add_child(main)
	main.game.decided.connect(func(kind, card, by_player): applied.append([kind, card, by_player]))
	Engine.time_scale = 1.0
	var kinds := {}
	var asked := 0
	await process_frame
	var waited := 0
	var first := 0
	var open := 0.0  # seconds the panel has been up
	var frames := 0
	var shown := {}  # the panel up: its cards, where they rest, which one should rise
	var gone := {}  # the same, once it is leaving
	var timeouts := 0
	while not " WINS " in main.note_label.text and frames < 2000000:
		await process_frame
		frames += 1
		var panel: Control = main.cards.get_parent()
		if shown and shown.cards[0].get_parent() == main.leaving:
			gone = shown
			shown = {}
		if gone:
			gone.t += root.get_process_delta_time()
			if gone.t >= 0.1:  # a card that slows down is well ahead of a constant speed by now
				for i in gone.cards.size():
					var card: Button = gone.cards[i]
					if i == gone.rising:
						_expect((gone.y - card.position.y) / main.RISE > gone.t / main.RISE_TIME + 0.15 and card.modulate.a < 1.0,
								"the applied card rises, slowing, and fades: %s from %s" % [card.position.y, gone.y])
					else:
						_expect((card.position.y - gone.y) / main.SLIDE > gone.t / main.SLIDE_TIME + 0.15,
								"the other cards drop, slowing: %s from %s" % [card.position.y, gone.y])
				gone = {}
		if not panel.visible:
			waited = 0
			continue
		var count: int = main.cards.get_child_count()
		_expect(count in [2, 3], "2 or 3 cards: %d" % count)
		if main.cards.get_child(0).get_instance_id() != first:  # the next panel may open in the same frame
			first = main.cards.get_child(0).get_instance_id()
			waited = 0
			open = 0.0
		waited += 1
		open += root.get_process_delta_time()
		if waited == 1:
			asked += 1
			for card: Button in main.cards.get_children():
				_expect(card.get_meta("kind") != "set" or Rules.ROLES.any(
						func(r): return card.accessibility_name.ends_with(" " + r)),
						"a set card says who hits: " + card.accessibility_name)
			var kind: String = main.cards.get_child(0).get_meta("kind")
			if kind == "receive":
				_expect(count == 2 and main.action == "held", "two receive cards, before the toss: %d %s" % [count, main.action])
			kinds[kind] = true
			if kind == "attack":  # the block is coming while the player chooses
				_expect(main.action == "set", "attack cards show while the set is in the air: " + main.action)
		if waited == 19:
			shown = {"cards": main.cards.get_children(), "y": main.cards.get_child(0).global_position.y,
					"rising": main.auto_pick, "t": 0.0}
			timeouts += int(asked % 2 == 0)
		if asked % 2 == 1 and waited == 20:  # tap every other decision, leave the rest to the clock
			var button: Button = main.cards.get_child(count - 1)
			shown.rising = count - 1
			button.pressed.emit()
		if waited == 19:
			_expect(_lit(main) < 0.5, "the court is dark while the cards are out: %f" % _lit(main))
		if open > 3.5:
			_expect(false, "cards resolve within 3 seconds")
			break
	_expect(timeouts > 0, "a decision times out")
	_expect(kinds.size() == 6, "every kind of card shows: %s" % [kinds.keys()])
	var by_player := applied.filter(func(d): return d[2]).size()
	_expect(by_player > 0 and by_player < applied.size(), "taps and timeouts both happen: %d of %d" % [by_player, applied.size()])
	_expect("YOUR PICKS %d / %d" % [by_player, applied.size()] in main.note_label.text,
			"the end screen shows the player's share: " + main.note_label.text)
	var lines := FileAccess.get_file_as_string(main.log_path).strip_edges().split("\n")
	_expect(lines.size() == applied.size(), "one log line per decision: %d, %d" % [lines.size(), applied.size()])
	_expect(lines[0].ends_with("player") or lines[0].ends_with("auto"), "a log line says who chose")
	DirAccess.remove_absolute(main.log_path)
	_expect(main.leaving.get_child_count() == 0, "old cards are freed")
	_expect(is_equal_approx(_lit(main), 1.0), "the court lights up again: %f" % _lit(main))
	main.queue_free()


# brightness of the orange court floor, as a share of its own colour
func _lit(main: Node) -> float:
	var floor_mesh: MeshInstance3D = main.court[1]
	return floor_mesh.material_override.albedo_color.v / (floor_mesh.get_meta("color") as Color).v


# a player covers the ball only when the line from the camera to the ball runs through their upright body
func _check_occlusion() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.seed_value = 1
	root.add_child(main)
	await process_frame
	var cam := root.get_camera_3d()
	# [what, team, player, ball, hidden]
	for case in [
		["HOME receive", 0, Vector3(0, 0, 5), Vector3(0, 0.8, 4.7), true],
		["ball before a HOME player", 0, Vector3(0, 0, 5), Vector3(0, 0.8, 5.3), false],
		["ball behind an AWAY player", 1, Vector3(0, 0, -5), Vector3(0, 0.8, -5.3), true],
		["AWAY receive", 1, Vector3(0, 0, -5), Vector3(0, 0.8, -4.7), false],
		["HOME spike: above the head", 0, Vector3(0, 0.9, 1.1), Vector3(0, 2.9, 0.8), false],
		["ball passing above a HOME head", 0, Vector3(0, 0, 5), Vector3(0, 2.3, 4.6), false],
		["ball across the net", 0, Vector3(0, 0, 5), Vector3(0, 1.0, -1), false],
		["ball beside a player", 0, Vector3(0, 0, 5), Vector3(3, 0.8, 4.7), false],
	]:
		for p in main.players:
			p.visible = false
		var p: AnimatedSprite3D = main._player(case[1], 0)
		p.visible = true
		p.position = case[2]
		main.ball.position = case[3]
		main._hide_ball()
		var depth := func(node: Node3D) -> float: return -cam.to_local(node.global_position).z
		var hidden: bool = not main.ball.no_depth_test and depth.call(main.ball) > depth.call(p)
		var over: bool = main.ball.no_depth_test or depth.call(main.ball) < depth.call(p)
		_expect(hidden if case[4] else over, "%s: hidden %s" % [case[0], case[4]])
		_expect(cam.unproject_position(main.ball.global_position).distance_to(cam.unproject_position(case[3])) < 0.5,
				"%s: the ball stays on its spot of the screen" % case[0])
	for p in main.players:
		p.visible = false
	# the net, its tape and the posts draw over a ball on the far side, and under one on the near side
	for case in [
		["low behind the net", Vector3(1, 0.8, -0.5), true],
		["behind the tape", Vector3(1, 1.4, -0.5), true],
		["behind a post", Vector3(-4.75, 1.2, -0.5), true],
		["before the net", Vector3(1, 1.4, 0.15), false],
	]:
		main.ball.position = case[1]
		main._hide_ball()
		for node: MeshInstance3D in main.court.slice(-4):
			var mat: StandardMaterial3D = node.material_override
			_expect(mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA  # drawn in the same pass as the ball
					and (mat.render_priority > main.ball.render_priority) == case[2], "%s: net over ball %s" % [case[0], case[2]])
		_expect(cam.unproject_position(main.ball.global_position).distance_to(cam.unproject_position(case[1])) < 0.5
				and main.ball.scale == Vector3.ONE, "%s: the ball keeps its spot and size" % case[0])
	var near: AnimatedSprite3D = main._player(0, 0)
	var far: AnimatedSprite3D = main._player(0, 1)
	near.position = Vector3(2.5, 0, 6)
	far.position = Vector3(2.5, 0, 2)
	near.visible = true
	far.visible = true
	var moves := {near: Vector3.ZERO, far: far.position}
	var cues := {}
	main._chase(moves, cues, Vector3(2.5, 0.1, 6.3), 0.5)
	_expect(cues.is_empty(), "a player at the spot does not dive: %s" % [cues])
	_expect(moves[near] == near.position and moves[far] == far.position,
			"a ball at a player's feet: that player stands, nobody else runs: %s" % [moves.values()])
	main.queue_free()


# the far server, their raised arm and the ball stay clear of the score, on a 16:9 screen and the tall one
func _check_framing() -> void:
	var was := root.size
	for size: Vector2i in [Vector2i(1080, 1920), Vector2i(1080, 2400)]:
		root.size = size
		var main: Node = load("res://main.tscn").instantiate()
		main.seed_value = 1
		main.log_path = "user://decisions_check.csv"
		main.matches_path = "user://matches_check.csv"
		root.add_child(main)
		await process_frame
		var cam := root.get_camera_3d()
		var measured := 0
		var start := Time.get_ticks_msec()
		while measured == 0 or main.action in ["held", "toss"]:
			await process_frame
			if Time.get_ticks_msec() - start > 60000:
				_expect(false, "the far team serves")
				break
			if main.action not in ["held", "toss", "serve"] or main.playing.events[0].team != 1 if main.playing.get("events") \
					else main.action != "held":
				continue
			var far: Array = main.players.slice(5).filter(func(p): return p.visible and p.position.z < -8.5)
			if far.is_empty():
				continue
			measured += 1
			var at: Vector3 = far[0].position
			var feet := cam.unproject_position(at)
			var head := cam.unproject_position(at + cam.basis.y * 38 * main.PIXEL_SIZE)
			var half: float = cam.unproject_position(at + cam.basis.x * 12 * main.PIXEL_SIZE).x - feet.x
			var seen := [Rect2(feet.x - half, head.y, half * 2, feet.y - head.y)]
			if main.ball.visible:
				var r: float = cam.unproject_position(main.ball.position + cam.basis.x * main.BALL_SIZE / 2).x \
						- cam.unproject_position(main.ball.position).x
				seen.append(Rect2(cam.unproject_position(main.ball.position) - Vector2(r, r), Vector2(r, r) * 2))
			for line: Rect2 in _text_rects(main.score_label):
				for what: Rect2 in seen:
					_expect(not line.intersects(what), "%s: the score %s is on the far server %s" % [size, line, what])
		main.free()
	root.size = was


# where each line of a label's text is on the screen
func _text_rects(label: Label) -> Array:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var box := label.get_global_rect()
	var lines := label.text.split("\n")
	var rects := []
	for i in lines.size():
		var width := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var left := box.position.x
		if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			left = box.end.x - width
		elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			left = box.get_center().x - width / 2
		rects.append(Rect2(left, box.position.y + box.size.y / lines.size() * i, width, font.get_ascent(font_size)))  # to the baseline
	return rects


# the end of a serve flight: the receiving setter is at the net, the others have not left their spots
func _check_setter(main: Node, hit: Dictionary) -> bool:
	var team: int = 1 - hit.event.team
	var setter: AnimatedSprite3D = main._player(team, Rules.SETTER)
	var receiver: AnimatedSprite3D = main._player(team, main.touch.player) if main.touch.team == team else null
	var chaser := _chaser(main, hit) if hit.event.to.y < 0.5 else null
	for p: AnimatedSprite3D in hit.at:
		if main.players.find(p) / 5 == team and p not in [setter, receiver, chaser]:
			_expect(p.position.distance_to(hit.at[p]) < 0.01, "only the setter and the receiver move: %s -> %s" % [hit.at[p], p.position])
	if setter == chaser:
		return false
	var spot := Rules.court(team, 0.75, 1.45, 0)
	_expect(setter.position.distance_to(spot) < 0.05, "the setter reaches the setting spot: %s" % setter.position)
	return true


# who answers a ball that is going to the floor: the nearest defender standing
func _chaser(main: Node, hit: Dictionary) -> AnimatedSprite3D:
	var to := Vector2(hit.event.to.x, hit.event.to.z)
	var team := 0 if to.y > 0 else 1
	var best: AnimatedSprite3D = null
	for p: AnimatedSprite3D in hit.at:
		var gap := Vector2(hit.at[p].x, hit.at[p].z).distance_to(to)
		if main.players.find(p) / 5 == team and hit.at[p].y == 0:
			if not best or gap < Vector2(hit.at[best].x, hit.at[best].z).distance_to(to):
				best = p
	return best


func _check_chase(main: Node, hit: Dictionary, received: Dictionary) -> void:
	var p := _chaser(main, hit)
	var to := Vector2(hit.event.to.x, hit.event.to.z)
	var was := Vector2(hit.at[p].x, hit.at[p].z).distance_to(to)
	var now := Vector2(p.position.x, p.position.z).distance_to(to)
	if was < 0.5:  # too near to run at it and fall short: stays put, and nobody runs past
		_expect(p.position.distance_to(hit.at[p]) < 0.01, "a player at the spot stands: %s -> %s" % [hit.at[p], p.position])
	else:
		_expect(now < was - 0.1 and now >= 0.3, "the chaser runs and falls short: %.2f m -> %.2f m, %s" % [was, now, hit.event])
		received["miss"] = received.get("miss", 0) + 1
		_expect(p.animation.begins_with("dive_") and p.frame == 1 and p.flip_h == (to.x < hit.at[p].x),
				"the chaser dives after the ball: %s %d" % [p.animation, p.frame])


# the frame a touch happens: the toucher is in place, and waiting unless the flight before was short
func _check_touch(main: Node, now: Dictionary, before: Dictionary, still: Dictionary) -> void:
	var p: AnimatedSprite3D = main._player(now.team, now.player)
	var spot := Vector2(now.at.x, now.at.z + Rules.side(now.team) * 0.3)
	if now.action in ["serve", "set", "attack"]:  # where the hands are on it: see _check_contact
		spot.x = p.position.x
		_expect(absf(p.position.x - now.at.x) < 1.1, "%s: toucher is beside the ball: %s" % [now.action, p.position])
	if now.action == "receive":  # hands on the ball: see _check_receive_contact
		spot = Vector2(p.position.x, p.position.z)
		_expect(absf(p.position.x - now.at.x) < 1.3 and absf(p.position.z - now.at.z) < 0.6,
				"receive: toucher is at the ball: %s for %s" % [p.position, now.at])
	_expect(Vector2(p.position.x, p.position.z).distance_to(spot) < 0.05, "%s: toucher is under the ball" % now.action)
	if (now.action == "serve" or before.action in ["serve", "receive", "set"]) and not _down(p):
		_expect(still.get(p, 0) >= 12, "%s: toucher waits 0.2 s, waited %d frames %s" % [now.action, still.get(p, 0), now])
	if now.action in ["serve", "set", "attack", "block"]:
		_expect(p.position.y > 0.3, "%s: toucher is in the air" % now.action)


# Front-row spikers wait off the net for a serve, are back off it again when the set starts, and the
# chosen one runs in before jumping.
func _check_approach(main: Node, now: Dictionary, before: Dictionary, seen: Dictionary) -> void:
	var team: int = 1 - now.team if now.action == "serve" else now.team
	var lineup: Array = main.playing.lineup[team]
	var front: Array = [lineup[1], lineup[2]].filter(func(id): return id != Rules.SETTER)
	if now.action in ["serve", "set"]:
		for id in front:
			var p: AnimatedSprite3D = main._player(team, id)
			if now.action == "serve" or id != now.player:  # an emergency setter is under the ball
				_expect(absf(p.position.z) >= 3.0 and p.position.y == 0,
						"%s: spiker %d is off the net: %s after %s" % [now.action, id, p.position, before])
	if now.action == "serve":
		seen["received %d" % team] = seen.get("received %d" % team, 0) + 1
	elif now.action == "set":
		if before.action == "receive" and seen.get("attacked", false):
			seen["dug %d" % team] = seen.get("dug %d" % team, 0) + 1
		seen["z"] = front.map(func(id): return absf(main._player(team, id).position.z))
		seen["ids"] = front
	elif now.action == "attack" and now.player in seen.ids:
		var p: AnimatedSprite3D = main._player(team, now.player)
		var ran: float = seen.z[seen.ids.find(now.player)] - absf(p.position.z)
		_expect(ran >= 1.5, "the attacker runs up: %.2f m" % ran)
		seen["ran up %d" % team] = seen.get("ran up %d" % team, 0) + 1
	seen["attacked"] = now.action == "attack" or now.action == "block" or (seen.get("attacked", false) and now.action == "receive")
	if now.action == "serve":
		seen["attacked"] = false


# [home points, away points, home sets, away sets]
func _board(main: Node) -> Array:
	var digits := RegEx.create_from_string("\\d+")
	return digits.search_all(main.score_label.text).map(func(m): return m.get_string().to_int())


func _check_point(before: Array, after: Array, winner: int) -> void:
	var expected := before.duplicate()
	expected[winner] += 1
	if expected[winner] >= 5 and expected[winner] - expected[1 - winner] >= 2:
		expected[2 + winner] += 1
	_expect(after == expected, "board goes from %s to %s, shows %s" % [before, expected, after])


# the lobby leads to a match and the team screens, and back
func _check_app() -> void:
	var shots := _shot_args()
	Engine.time_scale = 1.0
	DirAccess.remove_absolute(SAVE)
	_save_language("en")  # not the phone's
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP  # a portrait phone: the headless window is square
	var app: Node = await _open_app()
	_expect(ProjectSettings.get_setting("application/run/main_scene") == "res://app.tscn", "the app starts in the lobby")
	_expect(app.screen == "lobby" and _buttons(app) == ["MATCH START", "EASY", "NORMAL", "HARD"] + I18n.LOCALES.values() \
			+ ["SOUND ON", "DECK\nEDIT", "PLAYER\nPLACEMENT", "PLAYER\nMANAGEMENT"], "lobby buttons: %s" % [_buttons(app)])
	var marked := func(): return app.page.find_children("*", "Button", true, false).filter(
			func(b): return b.button_pressed and b.text not in I18n.LOCALES.values()).map(func(b): return b.text)
	_expect(marked.call() == ["NORMAL"], "normal is marked at first: %s" % [marked.call()])
	for level: String in ["EASY", "HARD", "HARD"]:  # picking the marked one again keeps it
		await _press(app, level)
		_expect(marked.call() == [level], "the picked level is marked: %s" % [marked.call()])
	app = await _restart(app)
	marked = func(): return app.page.find_children("*", "Button", true, false).filter(
			func(b): return b.button_pressed and b.text not in I18n.LOCALES.values()).map(func(b): return b.text)
	_expect(marked.call() == ["HARD"], "the level is marked after a restart: %s" % [marked.call()])
	if not shots.is_empty():
		await _shot(shots[0], "lobby")
	for entry: Array in [["DECK\nEDIT", "deck"], ["PLAYER\nPLACEMENT", "placement"], ["PLAYER\nMANAGEMENT", "players"]]:
		await _press(app, entry[0])
		_expect(app.screen == entry[1], "%s opens its screen: %s" % [entry[0], app.screen])
		await _press(app, "BACK")
		_expect(app.screen == "lobby", "back button leaves " + entry[1])
		await _press(app, entry[0])
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		_expect(app.screen == "lobby", "Android back leaves " + entry[1])
	for n in 2:  # a whole match, the result, a tap, and a new match from 0-0
		await _press(app, "MATCH START")
		var court: Node = app.court
		_expect(court.game.points == [0, 0] and court.game.sets == [0, 0] and court.game.seen.is_empty(),
				"a new match starts at 0-0 with no record of picks")
		_expect(court.game.level == "hard" and court.game.stats[1][0].power == Rules.STATS[0].power + 10
				and court.game.stats[0] == Rules.STATS, "the match uses the picked level")
		if n == 1:
			break
		court.log_path = "user://decisions_check.csv"
		court.matches_path = "user://matches_check.csv"
		Engine.time_scale = 20.0
		var frames := 0
		while not court.over and frames < 500000:
			await process_frame
			frames += 1
		Engine.time_scale = 1.0
		_expect(" WINS " in court.note_label.text and court.score_label.text.contains("SETS"),
				"the result stays up: " + court.note_label.text)
		for i in 120:
			await process_frame
		_expect(app.screen == "match", "the result waits for a tap")
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.position = Vector2(200, 600)
			root.push_input(click)
			await process_frame
		await process_frame
		_expect(app.screen == "lobby" and app.court == null, "a tap returns to the lobby")
	await _check_placement_screen(app)
	DirAccess.remove_absolute(SAVE)
	DirAccess.remove_absolute("user://decisions_check.csv")


func _check_sound() -> void:
	var main: GDScript = load("res://main.gd")
	_expect(["set", "receive", "serve", "attack", "block"].map(func(a): return main.hit_sound(a, 1.0))
			== ["hit-4", "hit-4", "hit-6", "hit-6", "hit-6"], "hard contacts")
	_expect(["set", "receive", "serve", "attack", "block"].map(func(a): return main.hit_sound(a, 0.9))
			== ["hit-4", "hit-4", "hit-5", "hit-5", "hit-5"], "other contacts")
	DirAccess.remove_absolute(SAVE)
	_save_language("en")
	var app: Node = await _open_app()
	_expect(app.music.playing and app.music.stream in app.MUSIC, "music plays in the lobby")
	var heard := {}
	for i in 40:
		app._play_music()
		heard[app.music.stream] = true
	_expect(heard.size() == 2, "both tracks are picked")
	_expect(app.MUSIC.all(func(s): return s.loop_mode == AudioStreamWAV.LOOP_FORWARD), "the tracks loop")
	await _press(app, "SOUND ON")
	_expect(AudioServer.is_bus_mute(0), "the button switches the sound off")
	await _press(app, "SOUND OFF")
	_expect(not AudioServer.is_bus_mute(0), "and on again")
	await _press(app, "SOUND ON")
	AudioServer.set_bus_mute(0, false)  # the restart alone has to mute it
	app = await _restart(app)
	_expect(AudioServer.is_bus_mute(0), "off is kept over a restart")
	await _press(app, "SOUND OFF")

	app.show_screen("match")
	var court: Node = app.court
	court.log_path = "user://decisions_check.csv"
	court.matches_path = "user://matches_check.csv"
	var sounds := []
	var touches := []  # the sounds that the touches of the finished rallies call for
	var taps := 0
	court.sounded.connect(func(name):
		sounds.append(name)
		if name == "point-4":
			for e: Dictionary in court.playing.events:
				touches.append(court.hit_sound(e.action, court.hit_strength(e, court.game.stats[e.team][e.player]))))
	Engine.time_scale = 1.0
	while court.cards.get_child_count() == 0:
		await process_frame
	court.cards.get_child(0).pressed.emit()
	taps += 1
	Engine.time_scale = 20.0
	var frames := 0
	while not court.over and frames < 200000:
		await process_frame
		frames += 1
	Engine.time_scale = 1.0
	var hits: Array = sounds.filter(func(n): return n.begins_with("hit"))
	_expect(court.over and sounds.count("point-4") >= 10, "a point sound for each point: %d" % sounds.count("point-4"))
	_expect(sounds.count("card-4") == taps, "a card sound for the tapped card only: %d" % sounds.count("card-4"))
	_expect(hits == touches, "one sound for each contact: %d for %d" % [hits.size(), touches.size()])
	for name: String in ["hit-4", "hit-5", "hit-6"]:
		_expect(name in hits, name + " is heard in a match")
	app.queue_free()
	await process_frame


# two matches leave two lines; a record that cannot be written changes nothing else
func _check_record() -> void:
	var path := "user://matches_check.csv"
	DirAccess.remove_absolute(path)
	_save_language("ko")  # the record stays in English
	var app: Node = await _open_app()
	for to: String in [path, path, "user://no_such_folder/matches.csv"]:
		app.show_screen("match")
		var court: Node = app.court
		court.log_path = "user://decisions_check.csv"
		court.matches_path = to
		Engine.time_scale = 20.0
		var frames := 0
		while not court.over and frames < 200000:
			await process_frame
			frames += 1
		Engine.time_scale = 1.0
		_expect(court.over, "the match ends, record at " + to)
		if to == path:
			var line: PackedStringArray = Array(FileAccess.get_file_as_string(path).strip_edges().split("\n"))[-1].split(",")
			_expect(line.size() == 3 and line[0].length() == 19 and line[1] == ["HOME", "AWAY"][court.game.winner]
					and line[2] == "%d-%d" % court.game.sets, "date and time, winner, set score: %s" % [line])
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		court._unhandled_input(tap)
		for i in 3:
			await process_frame
		_expect(app.screen == "lobby" and "MATCH START" in _buttons(app), "the result leads back to the lobby")
	var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	_expect(lines.size() == 2, "a line for each match: %d" % lines.size())
	app.queue_free()
	await process_frame
	I18n.use("en")


func _save_language(code: String) -> void:
	var settings := ConfigFile.new()
	settings.set_value("app", "language", code)
	settings.save(SETTINGS)


# every text of the screen, as shown; names of languages, roles and units stay as they are
func _latin(node: Node) -> Array:
	var words := RegEx.create_from_string("[A-Za-z]{2,}")
	var left := []
	for c: Control in node.find_children("*", "Control", true, false):
		if not (c is Label or c is Button) or c.text in I18n.LOCALES.values():
			continue
		for found in words.search_all(c.atr(c.text)):
			if found.get_string() not in ["MB", "OH", "cm", "kg", "SV"]:
				left.append(c.atr(c.text))
	return left


func _check_languages() -> void:
	_expect(I18n.pick("", "ko") == "ko" and I18n.pick("", "ja") == "ja" and I18n.pick("", "en") == "en"
			and I18n.pick("", "fr") == "en", "the phone language, else English")
	_expect(I18n.pick("ja", "ko") == "ja" and I18n.pick("xx", "ko") == "ko", "a saved language wins")
	for key: String in I18n.TEXT.keys() + I18n.CARDS.keys():
		var entry: Array = I18n.TEXT.get(key, I18n.CARDS.get(key))
		for translated: String in entry:
			_expect(translated.count("%d") == key.count("%d") and translated.count("%s") == key.count("%s"), "formats of " + key)
	for i in 2:  # each language's font holds its every character, and the other language's name
		var code: String = ["ja", "ko"][i]
		var font := I18n.body_font(code)
		for entry: Array in I18n.TEXT.values() + I18n.CARDS.values():
			for c in entry[i].replace("\n", ""):
				_expect(font.has_char(c.unicode_at(0)), "%s is in the %s font" % [c, code])
	for c in "日本語한국어":
		_expect(I18n.JA_FONT.has_char(c.unicode_at(0)), c + " is in the Japanese font")
	for code: String in I18n.TITLE_FONTS:
		var face := I18n.title_font(code)
		for title: String in ["TRADING CARD\nVOLLEYBALL", "DECK EDIT", "PLACEMENT", "PLAYERS", "PLAYER"]:
			for c in I18n.TEXT[title][0 if code == "ja" else 1].replace("\n", ""):
				_expect(face.has_char(c.unicode_at(0)), "%s is in the %s title font" % [c, code])
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var was := root.size
	root.size = Vector2i(450, 1000)
	DirAccess.remove_absolute(SAVE)
	_save_language("en")
	var app: Node = await _open_app()
	for code: String in ["ko", "ja"]:
		await _press(app, I18n.LOCALES[code])
		_expect(TranslationServer.get_locale() == code, "the lobby changes the language to " + code)
		app = await _restart(app)
		_expect(TranslationServer.get_locale() == code, "the language is kept: " + code)
		for screen: String in ["lobby", "placement", "player", "players", "deck"]:
			app.show_screen(screen)
			for i in 3:
				await process_frame
			_expect(_latin(app.page).is_empty(), "%s %s: untranslated %s" % [code, screen, _latin(app.page)])
			_expect(app.box.get_combined_minimum_size().x <= root.get_visible_rect().size.x - 80,
					"%s %s: too wide, %d" % [code, screen, app.box.get_combined_minimum_size().x])
			if not _shot_args().is_empty():
				await _shot(_shot_args()[0], "%s_%s" % [code, screen])
		app._open_swap("serve", 0)
		for kind: String in Rules.DECK_POOL:
			for card: String in Rules.DECK_POOL[kind]:
				_expect_translated(load("res://main.gd").card_name(kind, card), code)
		for card: String in Rules.SERVE_ODDS:
			_expect_translated(load("res://main.gd").card_name("serve", card), code)
		for card: String in Rules.ATTACK_ODDS:
			_expect_translated(load("res://main.gd").card_name("attack", card), code)
		for card: String in Rules.FORMATIONS:
			_expect_translated(load("res://main.gd").card_name("receive", card), code)
		app.team.deck.dig = ["cross", "straight", "feint"]
		_expect(app.team.toggle("dig", "cross") != "A deck needs at least 3 dig cards", "the deck rule is translated")
		# a match: the board, the point messages and the result
		app.show_screen("match")
		var court: Node = app.court
		court.log_path = "user://decisions_check.csv"
		court.matches_path = "user://matches_check.csv"
		Engine.time_scale = 20.0
		var pointed := false
		var frames := 0
		while not court.over and frames < 200000:
			await process_frame
			frames += 1
			if not pointed and court.action == "" and court.note_label.text != "":
				pointed = true
				_expect(_latin(court).is_empty(), "%s match: untranslated %s" % [code, _latin(court)])
				if not _shot_args().is_empty():
					await _shot(_shot_args()[0], code + "_point")
		Engine.time_scale = 1.0
		_expect(pointed and court.over, code + ": the match ends")
		_expect(_latin(court).is_empty(), "%s result: untranslated %s" % [code, _latin(court)])
		if not _shot_args().is_empty():
			await _shot(_shot_args()[0], code + "_result")
		app.show_screen("lobby")
		await process_frame
	app.queue_free()
	await process_frame
	I18n.use("en")
	root.size = was


func _expect_translated(name: String, code: String) -> void:
	_expect(RegEx.create_from_string("[A-Za-z]").search(name) == null, "%s card %s" % [code, name])


func _open_app() -> Node:
	var app: Node = load("res://app.tscn").instantiate()
	app.save_path = SAVE  # never the player's own save
	app.settings_path = SETTINGS
	root.add_child(app)
	await process_frame
	return app


func _restart(app: Node) -> Node:
	app.queue_free()
	await process_frame
	return await _open_app()


func _check_placement_screen(app: Node) -> void:
	var shots := _shot_args()
	app.show_screen("lobby")  # out of the second match
	await _press(app, "PLAYER\nPLACEMENT")
	_expect(_line_up(app) == ["KANG TAEO", "SEO YUJIN", "BAEK DOHA", "HAN JIWOO"], "the default line-up: %s" % [_line_up(app)])
	_expect("KANG TAEO, RIGHT BACK, SERVE 1st" in _buttons(app) and "YOON SORA" in _buttons(app),
			"position 1 serves, the libero is there: %s" % [_buttons(app)])
	var texts: Array = app.page.find_children("*", "Label", true, false).map(func(l): return l.text)
	_expect(["KANG TAEO\nMB", "SEO YUJIN\nS", "HAN JIWOO\nOH", "SERVE 1st", "LIBERO", "BENCH"].all(
			func(t): return t in texts), "names, roles and places: %s" % [texts])
	_expect(["NAM HARU", "MOON RIO", "CHOI BOM"].all(func(n): return n in _buttons(app)),
			"three on the bench: %s" % [_buttons(app)])
	if not shots.is_empty():
		await _shot(shots[0], "placement")
	await _press(app, "ROT")  # as a side-out: position 2 comes to serve
	var rules := Rules.new()
	rules.point_to(1)
	rules.point_to(0)
	_expect(app.team.lineup() == rules.rotation[0], "ROT turns as the match does: %s" % [app.team.lineup()])
	_expect(_line_up(app) == ["SEO YUJIN", "BAEK DOHA", "HAN JIWOO", "KANG TAEO"], "turned: %s" % [_line_up(app)])
	await _drag(app, "SEO YUJIN", "HAN JIWOO")  # position 1 to 3
	_expect(_line_up(app) == ["HAN JIWOO", "KANG TAEO", "SEO YUJIN", "BAEK DOHA"], "she lands there: %s" % [_line_up(app)])
	await _drag(app, "BAEK DOHA", "KANG TAEO")  # the middle blockers
	_expect(_line_up(app) == ["HAN JIWOO", "BAEK DOHA", "SEO YUJIN", "KANG TAEO"], "exchanged: %s" % [_line_up(app)])
	var before := FileAccess.get_file_as_string(SAVE)
	await _drag(app, "SEO YUJIN", "", Vector2(40, 0))  # dropped on herself
	_expect(app.screen == "placement", "a longer movement is no tap")
	for refused: Array in [["SEO YUJIN", "BENCH"], ["SEO YUJIN", "LIBERO"],
			["SEO YUJIN", "YOON SORA"], ["YOON SORA", "SEO YUJIN"], ["YOON SORA", "ROT"], ["SEO YUJIN", "PLACEMENT"],
			["MOON RIO", "BAEK DOHA"], ["CHOI BOM", "HAN JIWOO"], ["NAM HARU", "SEO YUJIN"], ["NAM HARU", "BENCH"],
			["NAM HARU", "LIBERO"], ["NAM HARU", "YOON SORA"], ["NAM HARU", "ROT"], ["HAN JIWOO", "NAM HARU"]]:
		await _drag(app, refused[0], refused[1])
		_expect(app.screen == "placement" and FileAccess.get_file_as_string(SAVE) == before and app.team.libero,
				"nothing changes: %s" % [refused])
	# while a player is held: who refuses is greyed, and the accepting one under the pointer is outlined
	var others := ["KANG TAEO", "SEO YUJIN", "BAEK DOHA", "HAN JIWOO", "YOON SORA", "NAM HARU", "MOON RIO",
			"CHOI BOM", "LIBERO", "BENCH"]
	await _drag(app, "MOON RIO", "SEO YUJIN", Vector2.INF, func():
		_expect(_coloured(app) == ["SEO YUJIN"], "a bench setter fits the setter only: %s" % [_coloured(app)])
		_expect(app.drop != null and _label(app.drop).begins_with("SEO YUJIN"), "she is outlined: %s" % [app.drop])
		if not shots.is_empty():
			await _shot(shots[0], "placement_drag"))
	_expect(_coloured(app) == others and app.drop == null, "all is normal after the drop: %s" % [_coloured(app)])
	await _drag(app, "SEO YUJIN", "MOON RIO")  # she is on the bench now; back again
	await _drag(app, "YOON SORA", "BENCH", Vector2.INF, func():
		_expect("BENCH" in _coloured(app) and "LIBERO" not in _coloured(app) and app.drop == _at(app, "BENCH").get_parent().get_parent(),
				"the libero may go to the bench: %s, %s" % [_coloured(app), app.drop]))
	app.team.libero = true
	app.show_screen("placement")
	await _drag(app, "SEO YUJIN", "ROT", Vector2.INF, func():
		_expect(app.drop == null, "no outline over nothing: %s" % [app.drop]))
	_expect(_coloured(app) == others, "all is normal after a refused drop: %s" % [_coloured(app)])
	before = FileAccess.get_file_as_string(SAVE)
	await _drag(app, "YOON SORA", "BENCH")
	texts = app.page.find_children("*", "Label", true, false).map(func(l): return l.text)
	_expect(not app.team.libero and "EMPTY" in texts, "the libero area is empty: %s" % [texts])
	if not shots.is_empty():
		await _shot(shots[0], "placement_empty")
	app = await _restart(app)
	await _press(app, "PLAYER\nPLACEMENT")
	_expect(_line_up(app) == ["HAN JIWOO", "BAEK DOHA", "SEO YUJIN", "KANG TAEO"] and not app.team.libero,
			"the same after a restart: %s" % [_line_up(app)])
	var saved: Array = app.team.lineup()
	await _press(app, "BACK")
	await _press(app, "MATCH START")
	_expect(app.court.game.rotation[0] == saved and not app.court.game.libero[0] and app.court.game.libero[1],
			"the match starts in the saved positions: %s" % [app.court.game.rotation])
	app = await _restart(app)
	await _press(app, "PLAYER\nPLACEMENT")
	await _drag(app, "YOON SORA", "EMPTY")
	_expect(app.team.libero and "EMPTY" not in app.page.find_children("*", "Label", true, false).map(func(l): return l.text),
			"the libero is back")
	await _drag(app, "NAM HARU", "HAN JIWOO")  # the outside hitters exchange
	var on_court := _line_up(app)
	_expect("NAM HARU" in on_court and "HAN JIWOO" not in on_court and "HAN JIWOO" in _buttons(app),
			"the bench hitter is on court: %s" % [on_court])
	if not shots.is_empty():
		await _shot(shots[0], "placement_substituted")
	await _drag(app, "NAM HARU", "KANG TAEO")  # a substitute turns the line-up like any court player
	_expect(_line_up(app)[on_court.find("KANG TAEO")] == "NAM HARU", "they land there: %s" % [_line_up(app)])
	on_court = _line_up(app)
	app = await _restart(app)
	await _press(app, "PLAYER\nPLACEMENT")
	_expect(_line_up(app) == on_court, "the substitute is there after a restart: %s" % [_line_up(app)])
	await _press(app, "BACK")
	await _press(app, "MATCH START")
	_expect(app.court.game.stats[0][3] == Team.stats(5) and app.court.game.hands[0][3] == app.team.hands[5],
			"the match plays the substitute: %s" % [app.court.game.stats[0][3]])
	app = await _restart(app)
	await _press(app, "PLAYER\nPLACEMENT")
	await _drag(app, "HAN JIWOO", "NAM HARU")
	for tapped: Array in [["SEO YUJIN", 1], ["YOON SORA", 4], ["MOON RIO", 6]]:
		await _drag(app, tapped[0], tapped[0], Vector2(12, 0))  # a shaky tap
		_expect(app.screen == "player" and app.player == tapped[1], "a tap opens %s: %s" % [tapped[0], app.screen])
		await _press(app, "BACK")
		_expect(app.screen == "placement", "back returns to the placement screen")
		await _drag(app, tapped[0], tapped[0], Vector2.ZERO)
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		_expect(app.screen == "placement", "so does Android back")
	await _check_players_screen(await _restart(app))


# the names on the court, from position 1
func _line_up(app: Node) -> Array:
	var names := []
	for position: String in app.POSITIONS:
		for label: String in _buttons(app):
			if label.get_slice(", ", 1) == position:
				names.append(label.get_slice(", ", 0))
	return names


# Real mouse input from the player (a court player or a chip) to another one, to "BENCH" or "LIBERO" (their
# title) or to a button or label; a press and release on the spot but for "shake" is a tap.
func _drag(app: Node, from: String, to: String, shake := Vector2.INF, held := Callable()) -> void:
	for i in 3:
		await process_frame  # containers have placed their rows
	var start := _centre(app, from)
	var end := start + shake if shake.is_finite() else _centre(app, to)
	var last := start
	for step: Array in [[start, true], [start.lerp(end, 0.5), null], [end, null], [end, false]]:
		var event: InputEventMouse
		if step[1] == null:
			event = InputEventMouseMotion.new()
			event.relative = step[0] - last
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = step[1]
		event.position = step[0]
		event.global_position = step[0]
		last = step[0]
		if held.is_valid() and step[1] == false:
			await held.call()
		root.push_input(event, true)
		await process_frame
	for i in 3:
		await process_frame


# the players and areas of the placement screen that are not greyed, by name
func _coloured(app: Node) -> Array:
	var names := ["KANG TAEO", "SEO YUJIN", "BAEK DOHA", "HAN JIWOO", "YOON SORA", "NAM HARU", "MOON RIO",
			"CHOI BOM", "LIBERO", "BENCH"]
	return names.filter(func(n):
		var node := _at(app, n)
		if node is Label:  # an area: its panel carries the look, which the title shares
			node = node.get_parent().get_parent()
		return node.material == null)


func _at(app: Node, text: String) -> Control:
	var found: Array = app.page.find_children("*", "Control", true, false).filter(func(c):
		if c is Button:
			return _label(c).get_slice(", ", 0) == text
		return c is Label and c.text == text)
	return found[0] if found else null


# where to point at it; scrolls it into view first
func _centre(app: Node, text: String) -> Vector2:
	var found := _at(app, text)
	_expect(found != null, "something to drag at: %s" % text)
	if found == null:
		return Vector2.ZERO
	app.page.get_child(0).ensure_control_visible(found)
	var at: Vector2 = found.get_global_rect().get_center()
	_expect(Rect2(Vector2.ZERO, root.get_visible_rect().size).has_point(at), "%s is on screen: %s" % [text, at])
	return at


func _check_players_screen(app: Node) -> void:
	for reach: Array in [[270, 0], [280, 0], [360, 100], [370, 100]]:  # jump stays on the hexagon
		var stats: Dictionary = Rules.STATS[0].duplicate()
		stats.spike_reach = reach[0]
		_expect(app.hex_values(stats)[5] == reach[1], "jump of a %d cm reach: %s" % [reach[0], app.hex_values(stats)])
	var shots := _shot_args()
	await _press(app, "PLAYER\nMANAGEMENT")
	await _check_rows(app, [8], "players")
	# [full name, role, body lines, stat hexagon]; jump of 335 cm is 68.75, shown as 69
	var shown := [
		["KANG TAEO", "MIDDLE BLOCKER", "HEIGHT 195 cm · 88 kg", "SPIKE 335 · BLOCK 325 cm",
				"CONTROL 45, POWER 60, AGILITY 45, BALANCE 45, STAMINA 50, JUMP 69"],
		["SEO YUJIN", "SETTER", "HEIGHT 183 cm · 75 kg", "SPIKE 315 · BLOCK 300 cm",
				"CONTROL 85, POWER 40, AGILITY 65, BALANCE 65, STAMINA 60, JUMP 44"],
		["BAEK DOHA", "MIDDLE BLOCKER", "HEIGHT 198 cm · 92 kg", "SPIKE 340 · BLOCK 330 cm",
				"CONTROL 40, POWER 65, AGILITY 40, BALANCE 40, STAMINA 45, JUMP 75"],
		["HAN JIWOO", "OUTSIDE HITTER", "HEIGHT 190 cm · 82 kg", "SPIKE 330 · BLOCK 315 cm",
				"CONTROL 55, POWER 75, AGILITY 55, BALANCE 55, STAMINA 65, JUMP 63"],
		["YOON SORA", "LIBERO", "HEIGHT 175 cm · 68 kg", "SPIKE 290 · BLOCK 280 cm",
				"CONTROL 80, POWER 30, AGILITY 85, BALANCE 80, STAMINA 70, JUMP 13"],
		["NAM HARU", "OUTSIDE HITTER", "HEIGHT 187 cm · 79 kg", "SPIKE 325 · BLOCK 310 cm",
				"CONTROL 50, POWER 65, AGILITY 60, BALANCE 50, STAMINA 55, JUMP 56"],
		["MOON RIO", "SETTER", "HEIGHT 180 cm · 72 kg", "SPIKE 305 · BLOCK 295 cm",
				"CONTROL 70, POWER 35, AGILITY 60, BALANCE 55, STAMINA 50, JUMP 31"],
		["CHOI BOM", "MIDDLE BLOCKER", "HEIGHT 193 cm · 86 kg", "SPIKE 330 · BLOCK 320 cm",
				"CONTROL 35, POWER 55, AGILITY 35, BALANCE 40, STAMINA 55, JUMP 63"]]
	for id in 8:
		var name: String = shown[id][0]
		await _press(app, name)
		var texts: Array = app.page.find_children("*", "Label", true, false).map(func(l): return l.text)
		_expect(shown[id].slice(0, 4).all(func(t): return t in texts), "the panel of %s: %s" % [name, texts])
		_expect(app.page.find_children("*", "Control", true, false).any(
				func(c): return c.accessibility_name == shown[id][4]), "the stat hexagon of " + name)
		var pictures: Array = app.page.find_children("*", "TextureRect", true, false).filter(
				func(t): return t.texture is AtlasTexture)  # the scroll bar has its own
		_expect(pictures.size() == 1 and pictures[0].texture.atlas.resource_path.ends_with(
				"team_orange_black_sheet.png" if id == 4 else "team_black_orange_sheet.png"), "the picture of " + name)
		var cards := _buttons(app).size() - 9  # back and eight players
		_expect(cards == (0 if id == Rules.LIBERO else 6), "3 serves and 3 attacks, none for the libero: %d" % cards)
		_expect(app.page.find_children("*", "LineEdit", true, false).is_empty()
				and app.page.find_children("*", "Range", true, false).filter(func(r): return r is Slider or r is SpinBox).is_empty(),
				"stats have no edit control")
	await _press(app, "KANG TAEO")
	await _press(app, "JUMP FLOAT")  # an equipped serve
	var offered := func(): return app.swap.find_children("*", "Button", true, false).map(_label)
	_expect(offered.call() == ["CLOSE", "JUMP FLOAT", "SAFE", "POWER", "SKY", "SIDE SPIN"],
			"the window has the card and only cards not equipped: %s" % [offered.call()])
	if not shots.is_empty():
		for i in 3:
			await process_frame
		await _shot(shots[0], "swap")
	var before := FileAccess.get_file_as_string(SAVE)
	var hands: Dictionary = app.team.hands[0].duplicate(true)
	await _click(Vector2(20, 20))  # outside the window
	_expect(app.swap == null and app.screen == "players", "a tap outside closes it: %s" % app.screen)
	await _press(app, "JUMP FLOAT")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_expect(app.swap == null and app.screen == "players", "back closes it, and no more: %s" % app.screen)
	_expect(app.team.hands[0] == hands and FileAccess.get_file_as_string(SAVE) == before, "cancel keeps the cards")
	await _press(app, "JUMP FLOAT")
	await _press(app, "SKY")
	_expect(app.swap == null, "a pick closes the window")
	if not shots.is_empty():
		await _shot(shots[0], "players")
	await _press(app, "SEAM DRIVE")
	await _press(app, "CUT SHOT")
	app = await _restart(app)
	await _press(app, "PLAYER\nMANAGEMENT")
	_expect(app.team.hands[0] == {"serve": ["float", "sky", "short"], "attack": ["feint", "cut", "straight"]}
			and "SKY" in _buttons(app) and "CUT SHOT" in _buttons(app),
			"the new cards are there after a restart: %s" % [app.team.hands[0]])
	await _press(app, "BACK")
	await _press(app, "MATCH START")
	_expect(app.court.game.hands[0][0] == app.team.hands[0] and app.court.game.hands[1] == Rules.HANDS,
			"the match uses the equipped cards of the home team only")
	await _check_deck_screen(await _restart(app))


func _check_deck_screen(app: Node) -> void:
	var shots := _shot_args()
	await _press(app, "DECK\nEDIT")
	var texts := func(): return app.page.find_children("*", "Label", true, false).filter(
			func(l): return l.visible).map(func(l): return l.text)
	for header in ["MY SET", "MY BLOCK", "MY DIG", "5/5 (min 3)", "4/5 (min 3)", "SERVE RECEIVE 2/2"]:
		_expect(header in texts.call(), "%s: %s" % [header, texts.call()])
	var in_deck := _in_deck.bind(app)
	var slots := []
	var outside := []
	for kind: String in Rules.DECK_POOL:
		slots.append(5)
		outside.append(Rules.DECK_POOL[kind].size() - app.team.deck[kind].size())
	await _check_rows(app, [slots[0], outside[0], slots[1], outside[1], slots[2], outside[2]], "deck")
	await _check_touch_scroll(app)
	var locked: Array = app.page.find_children("*", "Button", true, false).filter(func(b): return b.disabled)
	_expect(locked.map(func(b): return b.accessibility_name) == ["FORWARD", "BACK"], "the receive cards are locked")
	_expect(app.page.find_children("*", "Button", true, false).size() == 1 + 15 + 2,
			"back, every deck card once and the two receive cards: %s" % [_buttons(app)])
	await _press(app, "SOFT MIDDLE")  # from the collection
	_expect("A deck holds at most 5 block cards" in texts.call() and app.team.deck.block.size() == 5
			and not in_deck.call("SOFT MIDDLE"), "a sixth block card is refused: %s" % [texts.call()])
	await _press(app, "KILL LEFT")
	_expect(not in_deck.call("KILL LEFT") and "A deck holds at most 5 block cards" not in texts.call(),
			"a tapped deck card goes to the collection")
	await _press(app, "SOFT MIDDLE")
	_expect(in_deck.call("SOFT MIDDLE") and app.team.deck.block.size() == 5, "a tapped collection card goes to the deck")
	await _press(app, "CROSS")  # the dig card: no attack card shows here
	await _press(app, "DEEP")
	_expect("A deck needs at least 3 dig cards" in texts.call() and app.team.deck.dig.size() == 3
			and in_deck.call("DEEP"), "a second dig card cannot go: %s" % [app.team.deck.dig])
	if not shots.is_empty():
		await _shot(shots[0], "deck")
		var scroll: ScrollContainer = app.page.get_child(0)
		scroll.scroll_vertical = 100000
		await process_frame
		await _shot(shots[0], "deck_end")
	app = await _restart(app)
	await _press(app, "DECK\nEDIT")
	_expect(not _in_deck("KILL LEFT", app) and _in_deck("SOFT MIDDLE", app) and not _in_deck("CROSS", app),
			"the deck is the same after a restart")
	await _press(app, "BACK")
	await _press(app, "MATCH START")
	_expect(app.court.game.decks[0] == app.team.deck and app.court.game.decks[1] == Rules.DECK_POOL,
			"the match uses the deck for the home team only")
	app.queue_free()
	await process_frame


func _in_deck(card: String, app: Node) -> bool:
	return [0, 2, 4].any(func(i): return app.rows[i].find_children("*", "Button", true, false).any(
			func(b): return b.accessibility_name == card))


# the sideways rows of a screen hold these many items, and no light panel is behind them
func _check_rows(app: Node, sizes: Array, what: String) -> void:
	for i in 3:
		await process_frame
	var held: Array = app.rows.map(func(r): return r.get_child(0).get_child(0).get_child_count())
	_expect(held == sizes, "the rows of %s: %s" % [what, held])
	var panels: Array = app.page.find_children("*", "PanelContainer", true, false).filter(
			func(p): return p.name != &"_focus")  # a ScrollContainer's own
	_expect(panels.is_empty(), "no panel on " + what)
	for row: ScrollContainer in app.rows:
		var bar := row.get_h_scroll_bar()
		_expect(row.size.x <= app.page.size.x and (bar.max_value > bar.page) == (row.get_child(0).get_combined_minimum_size().x > row.size.x),
				"a wide row of %s scrolls: %s in %s" % [what, row.get_child(0).size.x, row.size.x])


# touch on the deck screen: a sideways drag scrolls the row, a vertical one the page, a shaky tap picks
func _check_touch_scroll(app: Node) -> void:
	Input.emulate_touch_from_mouse = true  # a ScrollContainer follows a drag on a touchscreen only
	var page: ScrollContainer = app.page.get_child(0)
	var row: ScrollContainer = app.rows[2]  # the block slots
	_expect(row.get_h_scroll_bar().max_value > row.get_h_scroll_bar().page, "five slots are wider than the screen")
	page.ensure_control_visible(row)
	await process_frame
	var deck: Dictionary = app.team.deck.duplicate(true)
	var start := row.get_global_rect().position + Vector2(600, 200)
	await _swipe(start, Vector2(-400, 6))
	_expect(row.scroll_horizontal > 200 and app.team.deck == deck, "a sideways drag scrolls the row: %d" % row.scroll_horizontal)
	for i in 120:
		await process_frame  # the row stops sliding
	var across := row.scroll_horizontal
	var down := page.scroll_vertical
	await _swipe(start, Vector2(-200, -500))  # a slanted vertical swipe
	_expect(page.scroll_vertical > down + 200 and row.scroll_horizontal == across and app.team.deck == deck,
			"a vertical drag scrolls the page: %d to %d, row %d" % [down, page.scroll_vertical, row.scroll_horizontal])
	for i in 60:
		await process_frame  # the page stops sliding
	page.ensure_control_visible(row)
	await process_frame
	across = row.scroll_horizontal
	await _swipe(row.get_global_rect().position + Vector2(500, 200), Vector2(10, 8))  # a shaky tap
	for i in 3:
		await process_frame
	_expect(app.team.deck.block.size() == deck.block.size() - 1, "a tap picks the card: %s" % [app.team.deck.block])
	_expect(app.rows[2].scroll_horizontal == across, "the row stays where it was: %d, %d" % [app.rows[2].scroll_horizontal, across])
	app.team.deck = deck
	app.team.save(SAVE)
	Input.emulate_touch_from_mouse = false
	app.show_screen("deck")
	for i in 3:
		await process_frame


func _click(at: Vector2) -> void:
	await _swipe(at, Vector2.ZERO)
	await process_frame


# a finger: the engine makes the mouse events from it, as on a phone
func _swipe(from: Vector2, by: Vector2) -> void:
	var last := from
	for i in 12:
		var at := from + by * clampf((i - 1) / 9.0, 0, 1)
		var event: InputEvent
		if i in [0, 11]:
			event = InputEventScreenTouch.new()
			event.pressed = i == 0
		else:
			event = InputEventScreenDrag.new()
			event.relative = root.get_final_transform().basis_xform(at - last)
		event.position = root.get_final_transform() * at
		last = at
		Input.parse_input_event(event)
		await process_frame


# the home team is offered only the set, block and dig cards of its deck
func _check_decks() -> void:
	var deck := {"set": ["quick", "open", "pipe"], "block": ["kill_left", "soft_left", "kill_right"],
			"dig": ["straight", "feint", "deep"]}
	var offered := {}
	for n in 100:
		var g := Rules.new()
		g.rng.seed = n
		g.decks[0] = deck
		g.chooser = func(kind, cards, _pending, _rally, _fallback):
			offered.get_or_add(kind, {})
			for card: Dictionary in cards:
				offered[kind][card.id] = true
			_expect(cards.size() in [2, 3], "2 or 3 cards from a deck: %s" % [cards])
			return -1
		while g.winner < 0:
			await g.play_rally()
	for kind: String in ["block", "dig"]:
		_expect(offered[kind].keys().all(func(c): return c in deck[kind]) and offered[kind].size() == deck[kind].size(),
				"%s cards come from the deck: %s" % [kind, offered[kind].keys()])
	# "back" shows only where no deck set fits the row, e.g. the back-row players after a rough pass
	_expect(offered.set.has("pipe") and not offered.set.has("slide"), "sets follow the deck: %s" % [offered.set.keys()])
	var ids := func(cards): return cards.map(func(c): return c.id)
	_expect(ids.call(Rules.set_cards([0, 1, 2, 3], 1, "A", null, ["quick", "open", "back"])) == ["back", "quick", "back"],
			"a full row of fitting sets")
	_expect(ids.call(Rules.set_cards([0, 1, 2, 3], 1, "A", null, ["slide", "open", "pipe"])) == ["slide", "pipe"],
			"a player with no set in the deck drops out")
	_expect(ids.call(Rules.set_cards([0, 1, 2, 3], 1, "rough", null, ["quick", "slide", "pipe"])) == ["back", "open", "back"],
			"no fitting set in the deck: the usual sets")


# 8 line-ups with diagonal pairs, used at the start of every set; a bad save gives the default
func _check_lineups() -> void:
	var all := {}
	for setter in 4:
		for swapped in [false, true]:
			var team := Team.new()
			team.setter = setter
			team.swapped = swapped
			var spots := team.lineup()
			all[spots] = true
			_expect(spots[setter] == Rules.SETTER and spots[(setter + 2) % 4] == 3 and spots[(setter + 1) % 4] in [0, 2]
					and spots[(setter + 3) % 4] in [0, 2] and spots[(setter + 1) % 4] != spots[(setter + 3) % 4],
					"diagonal pairs: %s" % [spots])
			team.libero = false
			var g := Rules.new()
			team.apply(g)
			for winner in 2:  # sets 2 and 3
				g.points = [4, 0] if winner == 0 else [0, 4]
				g.point_to(winner)
				_expect(g.rotation[0] == spots and g.rotation[1] == [0, 1, 2, 3],
						"a new set starts in the saved positions: %s" % [g.rotation])
				_expect(Rules.LIBERO not in g.on_court(0), "no home libero when switched off")
	_expect(all.size() == 8, "8 line-ups: %d" % all.size())

	DirAccess.remove_absolute(SAVE)
	var fresh := Team.load_from(SAVE)
	_expect(fresh.lineup() == [0, 1, 2, 3] and fresh.libero and fresh.hands.slice(0, 5) == Rules.HANDS
			and fresh.deck == Team.default_deck() and fresh.level == "normal", "no save: the default setup")
	var team := Team.new()
	team.setter = 3
	team.equip(0, "serve", 0, "safe")
	team.toggle("set", "pipe")
	team.save(SAVE)
	var back := Team.load_from(SAVE)
	_expect(back.setter == 3 and back.hands == team.hands and back.deck == team.deck, "a save loads as it was")
	_check_bench()
	team.save(SAVE)
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	for level: Variant in [null, "", "HARD", "insane", 2, ["hard"]]:  # null: a save from before levels
		var data := good.duplicate(true)
		if level == null:
			data.erase("level")
		else:
			data.level = level
		var file := FileAccess.open(SAVE, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
		var loaded := Team.load_from(SAVE)
		_expect(loaded.level == "normal" and loaded.setter == 3 and loaded.hands == team.hands and loaded.deck == team.deck,
				"a save without a usable level is normal and keeps the team: %s" % [level])
	var broken := good.duplicate(true)
	broken.level = "hard"
	broken.setter = 9
	var out := FileAccess.open(SAVE, FileAccess.WRITE)
	out.store_string(JSON.stringify(broken))
	out.close()
	_expect(Team.load_from(SAVE).level == "hard" and Team.load_from(SAVE).setter == Rules.SETTER,
			"a broken team keeps its readable level")
	var bad := ["", "{", "[]", "null"]
	for change: Callable in [func(d): d.setter = 4, func(d): d.setter = 1.5, func(d): d.setter = "1",
			func(d): d.libero = 1, func(d): d.erase("deck"), func(d): d.hands.pop_back(),
			func(d): d.hands[0].serve[0] = "nope", func(d): d.hands[0].serve[1] = d.hands[0].serve[2],
			func(d): d.hands[0].attack.pop_back(), func(d): d.hands[4] = d.hands[0],
			func(d): d.deck.set = ["quick", "open"], func(d): d.deck.block = Rules.DECK_POOL.block,
			func(d): d.deck.dig = ["cross", "cross", "deep"], func(d): d.deck.receive = [],
			func(d): d.squad = [5, 1, 2, 3], func(d): d.squad = [0, 1, 0, 3], func(d): d.squad = [0, 1, 2],
			func(d): d.squad = [0, 1, 2, 8], func(d): d.squad = [0, 1.5, 2, 3], func(d): d.squad = "0123",
			func(d): d.bench.pop_back(), func(d): d.bench[0].serve[0] = "nope", func(d): d.bench = {}]:
		var data := good.duplicate(true)
		change.call(data)
		bad.append(JSON.stringify(data))
	for text: String in bad:
		var file := FileAccess.open(SAVE, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var loaded := Team.load_from(SAVE)
		_expect(loaded.setter == Rules.SETTER and loaded.squad == [0, 1, 2, 3] and loaded.hands == Team.default_hands()
				and loaded.deck == Team.default_deck(),
				"a bad save gives the default: " + text)
	DirAccess.remove_absolute(SAVE)


# the roster, substitutions, the players of a match and a save from before the bench
func _check_bench() -> void:
	_expect(Team.ROLES.slice(0, 5) == Rules.ROLES and Team.ROLES.slice(5) == ["OH", "S", "MB"],
			"the roster: five and a bench of one hitter, setter and blocker")
	var out := FileAccess.open(SAVE, FileAccess.WRITE)
	out.store_string(OLD_SAVE)
	out.close()
	var old := Team.load_from(SAVE)
	var was: Dictionary = JSON.parse_string(OLD_SAVE)
	_expect(old.setter == 3 and old.swapped and not old.libero and old.level == "hard" and old.deck == was.deck
			and old.hands.slice(0, 5) == was.hands, "an old save keeps the team: %s %s" % [old.hands, old.deck])
	_expect(old.squad == [0, 1, 2, 3] and old.hands.slice(5) == [Rules.HANDS[3], Rules.HANDS[1], Rules.HANDS[0]],
			"and the bench has default cards: %s %s" % [old.squad, old.hands.slice(5)])
	old.save(SAVE)
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	_expect(written.hands == was.hands and written.deck == was.deck and written.setter == was.setter
			and written.swapped == was.swapped and written.libero == was.libero and written.level == was.level,
			"saved again, an older build reads the same team: %s" % [written])
	var team := Team.new()
	for refused: Array in [[5, 0], [5, 4], [6, 3], [7, 1], [4, 3], [0, 2], [5, 7]]:  # [player, onto]
		team.substitute(refused[0], refused[1])
		_expect(team.squad == [0, 1, 2, 3], "no exchange: %s %s" % [refused, team.squad])
	team.substitute(5, 3)
	team.substitute(6, 1)
	team.substitute(7, 2)
	_expect(team.squad == [0, 6, 7, 5], "each takes the place of their role: %s" % [team.squad])
	team.equip(5, "attack", 0, "cut")
	team.save(SAVE)
	var back := Team.load_from(SAVE)
	_expect(back.squad == team.squad and back.hands == team.hands, "the squad is saved: %s" % [back.squad])
	var g := Rules.new()
	back.apply(g)
	for place: Array in [[0, 0], [1, 6], [2, 7], [3, 5]]:
		_expect(g.stats[0][place[0]] == Team.stats(place[1]) and g.hands[0][place[0]] == team.hands[place[1]],
				"the match has player %d in place %d" % [place[1], place[0]])
	_expect(g.stats[0][3].height == 187 and g.hands[0][3].attack == ["cut", "straight", "blockout"]
			and g.hands[0][4].is_empty() and g.stats[0][4] == Rules.STATS[4],
			"with their own stats and cards: %s %s" % [g.stats[0][3], g.hands[0][3]])
	_expect(g.stats[1] == Rules.STATS and g.hands[1] == Rules.HANDS, "the away team is as before")
	team.substitute(3, 5)  # the starter comes back off the bench
	_expect(team.squad == [0, 6, 7, 3], "and back: %s" % [team.squad])


func _buttons(app: Node) -> Array:
	return app.page.find_children("*", "Button", true, false).map(_label)


# a card draws its name itself; a player chip shows the given name and is named in full
func _label(button: Button) -> String:
	return button.accessibility_name if button.accessibility_name else button.text


func _press(app: Node, text: String, nth := 0) -> void:
	var found: Array = app.page.find_children("*", "Button", true, false).filter(func(b): return _label(b) == text)
	_expect(found.size() > nth and not found[nth].disabled, "a button to press: %s in %s" % [text, _buttons(app)])
	if found.size() > nth:
		found[nth].pressed.emit()
	await process_frame
	await process_frame


func _shot(folder: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
