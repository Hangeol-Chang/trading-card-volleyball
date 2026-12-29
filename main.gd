# Court screen: plays a 4v4 match simulated by match.gd. The near team's decisions are cards: the
# simulation waits, the screen plays up to that moment and slows while the cards are out.
extends Node3D

const Rules := preload("res://match.gd")
const I18n := preload("res://i18n.gd")
# [team][libero?]; near team = black/orange, far team = white/sky blue, liberos in the team kit with its colours swapped
const SHEETS := [
	[preload("res://sprites/team_black_orange_sheet.png"), preload("res://sprites/team_orange_black_sheet.png")],
	[preload("res://sprites/team_white_skyblue_sheet.png"), preload("res://sprites/team_skyblue_white_sheet.png")],
]
const SIDES: Array[String] = ["back", "front"]  # per team: the near team is seen from behind
const ROWS: Array[String] = ["front", "back"]   # sheet row order
const POSES: Array[String] = ["idle", "ready", "guard", "backswing"]  # sheet columns
# frames of each motion; below the two rows of poses, a front and a back row per motion, one column per frame
const MOTIONS := {"serve": 4, "spike": 4, "set": 4, "block": 3, "sidestep": 4, "pass": 3, "dive": 3, "getup": 3,
		"run": 4, "approach": 3, "smash": 4}  # smash: the spike of a hard hit
const FRAME := 48
const PIVOT := Vector2(24, 44)  # feet, from long_rig.json
const PIXEL_SIZE := 0.06        # 30 px mannequin is about 1.8 m
const NAMES: Array[String] = ["HOME", "AWAY"]
const FLIGHT := {"serve": [1.2, 1.5], "receive": [1.0, 2.0], "set": [0.9, 1.5], "attack": [0.5, 0.0],
		"block": [0.7, 0.8]}  # seconds, arc height
const JUMP := {"serve": 0.6, "set": 0.5, "attack": 0.9, "block": 0.8}
const JUMP_TIME := 0.3  # seconds up, and the same down
const APPROACH := 0.6  # metres a server steps in while the toss is in the air
const HOLD := Vector3(0.75, 1.2, 0.2)  # the held ball: server's right, height, toward the net
const TOSS := [1.1, 1.5]  # seconds, arc height
const HIT := Vector2(8, 23) * PIXEL_SIZE  # the ball on a swing's contact frame: to the hitting side, up from the feet
const SET_HIT := Vector2(0, 21) * PIXEL_SIZE  # the same for the set's contact frame, between the hands
const BLOCK_HIT := Vector2(9, 21) * PIXEL_SIZE  # the same for the block's raised frame: on the right hand
const PASS_HAND := Vector2(0, 8) * PIXEL_SIZE   # the same for the forearm pass, in front of the waist
const DIVE_HAND := Vector2(9, 7) * PIXEL_SIZE  # the same for the stretched dive: toward the way it dives
# a touch's swing from its contact on, as cues: [seconds into the ball's flight, animation, frame, mirrored]
const SWING := {
	"set": [[0.0, "set", 1], [0.1, "set", 2], [JUMP_TIME, "set", 3], [0.48, "idle", 0]],
	"serve": [[0.0, "serve", 2], [0.1, "serve", 3], [0.45, "idle", 0]],
	"attack": [[0.0, "spike", 1], [0.1, "spike", 2], [JUMP_TIME, "spike", 3], [0.48, "idle", 0]],
	"receive": [[0.0, "pass", 1], [0.12, "pass", 2], [0.4, "idle", 0]],
}
const LANDING := [[0.0, "block", 1], [JUMP_TIME, "block", 2], [0.48, "idle", 0]]  # a blocker coming down
const SWING_LEAD := 0.08  # seconds the contact frame shows before the ball arrives
# after the stretched frame of a dive: flat on the floor, then up
const GET_UP := [[0.0, "dive", 1], [0.08, "dive", 2], [0.24, "getup", 0], [0.36, "getup", 1], [0.47, "getup", 2], [0.58, "idle", 0]]
const FAR := 3.0         # metres a receiver has to cover from which they dive
const DIVE_LEAD := 0.22  # seconds a dive starts before the ball arrives
const RECOVER := 0.4     # extra seconds of the pass after a dive, to get up in
const SIDESTEP_MIN := 0.5  # metres along the net from which a blocker side-steps
const STEP_TIME := 0.1     # seconds a side-step frame shows
const STRIDE_TIME := 0.1   # seconds a run frame shows
const RUN_MIN := 0.1       # metres from which a move is run; a nudge shorter than that is not seen
const TOSS_SHOW := 0.15    # seconds of the toss before the server's approach shows
const LIFT_SHOW := 0.25    # seconds into a flight a passer holds the lift before running off
const STANDS: Array[String] = ["idle", "ready", "guard"]  # still poses: what a run or an approach replaces
const SERVE_HEIGHT := 3.3  # metres, where the ball is when the hand meets it
const SETTING := Vector2(0.75, 1.45)  # the setter's spot: to the team's own right, from the net
const BOUNCES := [Vector2(1.2, 0.6), Vector2(0.55, 0.4), Vector2(0.2, 0.25)]  # height, seconds
const BOUNCE_KEEP := 0.35  # share of its floor speed a landed ball keeps
const NET_REBOUND := 1.5   # m/s back off the net, for a ball that dropped from it
const CHASE_SHORT := 1.6   # metres a chaser's feet are short when the ball lands; their hands reach 1.1 of it
const CHASE_MIN := 0.5     # a player nearer the spot than this stands: they cannot run at it and fall short
const SPEED := 7.0   # top m/s of an unhurried run
const ACCEL := 14.0  # its top m/s²
const SPRINT := 2.0  # how much quicker than unhurried a player may run to be early
const EARLY := 0.2   # seconds a player waits under the ball
const SETTLE := 0.05 # standing still between a run and a jump
const AIRBORNE := 0.6  # extra seconds of ball flight for a toucher still in the air
const BALL_SHEET := preload("res://sprites/ball_sheet.png")  # one spin, 16 px frames
const BALL_SIZE := 0.6   # metres; oversized so it reads on a phone
const SPIN_FPS := 16.0
const DECIDE := 3.0    # real seconds to tap a card
const DIM := 0.7       # how much the court darkens while the cards are out; players and ball stay lit
const DIM_TIME := 0.15
const SLIDE := 600.0   # pixels below their place the cards come from and leave to: off the screen
const SLIDE_TIME := 0.2
const RISE := 300.0    # pixels the tapped card goes up as it fades
const RISE_TIME := 0.35
const CLOCK := 150     # pixels across the countdown ring
const CARD := Vector2(330, 416)  # a card is drawn at this size and scaled to the width it is given
const DIAGRAM := Rect2(12, 96, 306, 308)  # on a card: the court from above, the far side at the top
const LETTERS := {"serve": "SV", "set": "S", "attack": "A", "block": "B", "dig": "D", "receive": "R"}
const KIND_COLOURS := {"serve": Color("2e7d32"), "set": Color("1565c0"), "attack": Color("c62828"),
		"block": Color("6a1b9a"), "dig": Color("8a5a00"), "receive": Color("00695c")}  # the frame and badge of a card
const NEAR_HALF := Vector2(0, 6)    # metres from the net at its top and bottom edge, negative beyond the net
const BOTH_HALVES := Vector2(-9, 4.5)  # for an attack, which crosses the net
const WHOLE_COURT := Vector2(-9, 11)  # for a serve, hit from behind the near end line
const DIG_HALF := Vector2(0, 8.8)     # the near half, with room behind the back-row spots
const DIG_STRETCH := 1.6              # dig arrows are longer than the move, to read on a phone
const INK := Color("26232b")
const CREAM := Color("f4f2ee")
const BODY := Vector2(FRAME / 2.0, PIVOT.y) * PIXEL_SIZE  # half width and height of a player's frame
const SHORT_SCREEN := 1150.0  # logical width past which (wider than about 9:19) the far server reaches up into the score
const NET_CLEARANCE := 2.6
const STANDING := 1.8  # metres, an upright body
# render priorities: the net, its tape and the posts draw over a ball on their far side only
const NET_PRIORITY := 2
const BALL_BEYOND := 1
const BALL_BEFORE := 3
# Billboards lean back toward the net, which then cuts through near-team players. They are drawn
# this much closer to the camera and smaller by the same ratio (the parent node's scale): same picture, nearer depth.
const NEAR_PULL := 0.85
# how hard each serve, attack and block style hits, times the player's power against the average
const PUNCH := {"power": 1.4, "side_spin": 1.15, "jump_float": 1.1, "float": 0.7, "sky": 0.6, "safe": 0.6, "short": 0.5,
		"seam": 1.3, "straight": 1.25, "cross": 1.2, "blockout": 1.1, "cut": 1.0, "roll": 0.45, "long": 0.4, "feint": 0.35,
		"kill": 1.2, "soft": 0.4}
const HARD := 1.0        # the strength from which a hit is felt; the amounts below are per unit of strength
const FREEZE := 0.06     # real seconds the action stops at the contact
const SLOW_TIME := 0.25  # real seconds of slow motion after it, never over SLOW_MAX
const SLOW_MAX := 0.5
const SLOW_SPEED := 0.3
const SHAKE := 0.12      # metres the picture moves, dying out
const WAVE_SIZE := 900.0 # pixels across the shockwave at strength 1
# a thin ring, barely roughened by noise, with a soft falloff instead of an edge
const WAVE_SHADER := """
shader_type canvas_item;

uniform float progress;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float cloud = noise(p * 6.0) * 0.65 + noise(p * 14.0) * 0.35;
	float left = 1.0 - progress;
	float front = mix(0.05, 0.6, 1.0 - left * left);  // spreads, slowing down
	float across = (length(p) + (cloud - 0.5) * 0.05 - front) / mix(0.022, 0.04, progress);
	float alpha = exp(-across * across) * (0.8 + cloud * 0.4) * 0.6 * pow(left, 1.5);  // faint, gone early
	COLOR = vec4(1.0, 1.0, 1.0, clamp(alpha, 0.0, 1.0) * (1.0 - smoothstep(0.92, 1.0, length(p))));
}
"""
const BLUR := 0.035      # share of the way to the contact that a strength 1 hit smears the picture
const BLUR_SHADER := """
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 center;  // the contact, in screen UV
uniform float amount;

void fragment() {
	vec2 away = SCREEN_UV - center;
	float reach = amount * smoothstep(0.03, 0.25, length(away));  // the contact itself stays sharp
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		sum += texture(screen, SCREEN_UV - away * reach * float(i) / 7.0).rgb;
	}
	COLOR = vec4(sum / 8.0, 1.0);
}
"""
const GHOSTS := 5        # copies of the ball trailing a hard hit
const GHOST_LAG := 0.025 # seconds of flight between one copy and the next

const SOUNDS := {"hit-4": preload("res://sounds/hit-4.wav"), "hit-5": preload("res://sounds/hit-5.wav"),
		"hit-6": preload("res://sounds/hit-6.wav"), "point-4": preload("res://sounds/point-4.wav"),
		"card-4": preload("res://sounds/card-4.wav")}

signal closed  # tapped after the match has ended
signal sounded(name: String)  # a key of SOUNDS was played

var seed_value := randi()
var game := Rules.new()
var players: Array[AnimatedSprite3D] = []  # five per team in Rules.ROLES order, near team first
var player_shadows: Array[MeshInstance3D] = []  # same order as "players"
var ball: Sprite3D
var ghosts: Array[Sprite3D] = []  # the trail of a hard hit, nearest first
var ball_lens := Node3D.new()  # the ball's parent; "ball.position" stays in court coordinates
var shadow: MeshInstance3D
var mark: MeshInstance3D  # where the ball first touched the floor
var score_label: Label
var note_label: Label
var pass_label: Label  # how good the last pass was, clear of the cards
var action := ""  # the touch whose ball is in the air; "held" and "toss" before a serve
var touch := {}   # its event
var cards: HBoxContainer  # the card buttons of the decision under way
var clock: Control        # the countdown ring above them
var time_left := 0.0      # real seconds it shows
var leaving := CanvasLayer.new()  # cards of a closed decision, on their way out
var sliding: Tween        # the cards coming up
var court: Array[MeshInstance3D] = []  # floor, lines and net: what darkens
var dim := 0.0
var dimming: Tween
var choice := -1          # the tapped card
var auto_pick := -1       # the card the rules apply if none is tapped
var asked := ""           # the kind of the decision under way
var asked_at := Vector3.ZERO  # where the ball is played next, for the arrows on the cards
var asked_lineup := []        # the player's team, for where its defenders start on a dig card
var log_path := "user://decisions.csv"
var matches_path := "user://matches.csv"  # one line per finished match
var decisions := 0        # cards applied for the player's team, and how many the player tapped
var tapped := 0
var playing := {}         # the rally on screen
var shown := 0            # its touches already played
var takeoff := Vector3.ZERO  # where the server leaves the floor, once the ball is held
var held := Vector3.ZERO
var contact := Vector3.ZERO  # where the server's, setter's or spiker's hands meet the ball
var heading := Vector3.ZERO  # the last flight's floor velocity, m/s
var over := false           # the result is up, a tap closes the match
var burst: ColorRect        # soft shockwave at a hard hit
var blur: ColorRect         # the picture smeared away from a hard hit


func _ready() -> void:
	_build_court()
	_build_camera()
	_build_players()
	_build_ball()
	_build_burst()  # under the text
	score_label = _build_label(Control.PRESET_TOP_WIDE, Control.GROW_DIRECTION_END)
	note_label = _build_label(Control.PRESET_BOTTOM_WIDE, Control.GROW_DIRECTION_BEGIN)
	pass_label = _build_label(Control.PRESET_TOP_WIDE, Control.GROW_DIRECTION_END)
	pass_label.position.y += 250  # under the score
	_build_cards()
	game.rng.seed = seed_value
	game.chooser = _ask
	game.decided.connect(_record)
	_play()


func _play() -> void:
	while game.winner < 0:
		_show_score(game.points, game.sets)  # before play_rally, which already scores
		var rally: Dictionary = await game.play_rally()
		await _show_rally(rally)
	_append(matches_path, [Time.get_datetime_string_from_system(), NAMES[game.winner], "%d-%d" % game.sets],
			"match record")
	note_label.text = tr("%s WINS %d - %d\nYOUR PICKS %d / %d (%d%%)\nTAP TO CONTINUE") % [tr(NAMES[game.winner]),
			game.sets[game.winner], game.sets[1 - game.winner], tapped, decisions,
			roundi(100.0 * tapped / maxi(decisions, 1))]
	over = true


func _unhandled_input(event: InputEvent) -> void:  # a touch arrives as a mouse click too
	if over and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		over = false
		closed.emit()


func _record(kind: String, card: String, by_player: bool) -> void:
	decisions += 1
	tapped += int(by_player)
	_append(log_path, [Time.get_datetime_string_from_system(), kind, card, "player" if by_player else "auto"],
			"decision log")


# adds one line to a log; a log that cannot be written only warns
func _append(path: String, line: Array, what: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ_WRITE)
	if not file:
		file = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_warning("%s: %s" % [what, error_string(FileAccess.get_open_error())])
		return
	file.seek_end()
	file.store_csv_line(line)


# the rules wait here for a card: play the rally up to the decision, then show the cards
func _ask(kind: String, options: Array, pending: Dictionary, rally: Dictionary, fallback: int) -> int:
	_begin(rally)
	auto_pick = fallback
	asked = kind
	asked_at = pending.at
	asked_lineup = rally.lineup[0]
	if rally.events.is_empty():  # the serve: the ball is in the server's hand
		await _prepare_serve(rally, pending)
		return await _decide(options)
	return await _advance(rally, pending, options)


func _begin(rally: Dictionary) -> void:
	if is_same(rally, playing):
		return
	playing = rally
	shown = 0
	takeoff = Vector3.ZERO
	note_label.text = ""
	mark.visible = false
	for team in 2:
		for id in Rules.ROLES.size():
			var p := _player(team, id)
			var spot: int = rally.lineup[team].find(id)
			if spot >= 0 and not p.visible:  # libero swap
				p.position = _base(team, spot)
			p.visible = spot >= 0
	_place_shadows()


# Plays the touches not yet on screen. "pending" is the touch after the last of them; with "options"
# that last flight carries the decision. Returns the tapped card or -1.
func _advance(rally: Dictionary, pending: Dictionary, options := []) -> int:
	var events: Array = rally.events
	var pick := -1
	if shown == 0:
		if takeoff == Vector3.ZERO:
			await _prepare_serve(rally, events[0])
		await _toss()
	while shown < events.size():
		var e: Dictionary = events[shown]
		var next: Dictionary = events[shown + 1] if shown + 1 < events.size() else pending
		action = e.action
		touch = e
		pass_label.text = ("A PASS" if e.pass == "A" else "ROUGH PASS") if e.has("pass") else ""
		var flight: Array = FLIGHT[action]
		var toucher := _toucher(next)
		var seconds: float = flight[0]
		if toucher and toucher.position.y > 0 and next.action != "block":
			seconds += AIRBORNE  # they must land before they can run
		var from: Vector3 = contact if action in ["serve", "set", "attack"] else e.at
		if action == "block":
			from = _on_block(e, _toucher(e))
		var swings := {}
		var diving: bool = action == "receive" and _toucher(e).animation.begins_with("dive_")
		if diving:
			seconds += RECOVER
		elif action in SWING:
			swings[_toucher(e)] = _smashed(SWING[action], e)
		var moves := _moves(rally, e, next)
		var to: Vector3 = e.to
		if next and next.action in ["set", "attack"]:  # the ball ends on their hands
			to = contact
			swings[toucher] = _smashed(_wind_up(next.action, seconds), next)
		elif next and next.action == "block":  # stuffed on their hands, the rules' own spot is below them
			to = _on_block(next, toucher)
		elif next and next.action == "receive":
			if _is_far(toucher, next.at):
				swings[toucher] = _dive_cues(seconds - DIVE_LEAD, seconds - SWING_LEAD, next.at.x < toucher.position.x)
			else:
				swings[toucher] = _wind_up(next.action, seconds)
		if next and next.action == "attack":
			for id in next.blockers:
				var blocker := _player(1 - next.team, id)
				swings[blocker] = _block_cues(blocker.position, moves[blocker], seconds)
		if not next and e.to.y < 0.5:  # heading for the floor; not so off the net
			_chase(moves, swings, e.to, seconds)
		heading = Vector3(to.x - from.x, 0, to.z - from.z) / seconds * BOUNCE_KEEP
		shown += 1
		var strength := hit_strength(e, game.stats[e.team][e.player])
		_sound(hit_sound(action, strength))  # the flight starts at the contact
		pick = await _fly(from, to, seconds, _arc(from, to, flight[1]), moves, toucher,
				options if shown == events.size() else [], strength, swings)
	return pick


func _show_rally(rally: Dictionary) -> void:
	_begin(rally)
	await _advance(rally, {})
	pass_label.text = ""
	var last: Vector3 = rally.events[-1].to
	if last.y > 0.5:  # stopped by the net: drop to the floor
		var down := Vector3(last.x, 0.1, last.z)
		await _fly(last, down, 0.4, 0.0, {})
		last = down
		heading = Vector3(0, 0, signf(down.z) * NET_REBOUND)
	mark.position = Vector3(last.x, 0.012, last.z)
	mark.visible = true
	var landing := {}  # blockers and attacker still in the air
	for p in players:
		if p.position.y > 0:
			landing[p] = Vector3(p.position.x, 0, p.position.z)
	action = "bounce"
	for hop: Vector2 in BOUNCES:  # the first is long enough for those in the air to come down
		var on := last + heading * hop.y
		await _fly(last, on, hop.y, hop.x, landing)
		last = on
		landing = {}
	action = ""
	touch = {}
	_show_score(rally.points, rally.sets)
	note_label.text = tr("%s\nPoint %s") % [tr(rally.reason), tr(NAMES[rally.winner])]
	_sound("point-4")
	await get_tree().create_timer(1.5).timeout


# everyone takes position and the server holds the ball
func _prepare_serve(rally: Dictionary, serve: Dictionary) -> void:
	var server := _toucher(serve)
	var side := Rules.side(serve.team)
	var moves := _moves(rally, {}, serve)
	takeoff = moves[server]  # behind the end line, already at jump height
	takeoff.x -= side * 2 * HIT.x  # to the side, so the right hand meets the ball on the same path
	var ready := Vector3(takeoff.x, 0, takeoff.z + side * APPROACH)
	moves[server] = ready
	held = ready + Vector3(side * HOLD.x, HOLD.y, -side * HOLD.z)
	# The point SERVE_HEIGHT up on the camera's line of sight to the raised hand. The rules' own point
	# (2.8 m up, straight ahead of the server) shows at the server's chest on this camera.
	var cam := get_viewport().get_camera_3d()
	var hand := takeoff + _reach(serve.team, "serve")
	contact = cam.position.lerp(hand, (cam.position.y - SERVE_HEIGHT) / (cam.position.y - hand.y))
	ball.visible = false
	await _fly(held, held, 1.6, 0.0, moves, server)
	ball.visible = true
	action = "held"
	await _fly(held, held, 0.5, 0.0, {})


# the server tosses, steps in and jumps; the toss ends on the raised hand, where the serve flight starts
func _toss() -> void:
	var serve: Dictionary = playing.events[0]
	var server := _toucher(serve)
	action = "toss"
	var moves := {server: takeoff}
	var team: int = 1 - serve.team
	for spot in 4:  # the receivers take the places of their card before the ball is hit
		var id: int = playing.lineup[team][spot]
		moves[_player(team, id)] = Rules.receive_spot(team, spot, id, serve.formation)
	await _fly(held, contact, TOSS[0], TOSS[1], moves, server, [], 0.0,
			{server: [[0.0, "serve", 0]] + _wind_up("serve", TOSS[0])})


# shows the cards until one is tapped or DECIDE real seconds pass
func _decide(options: Array) -> int:
	choice = -1
	for i in options.size():
		var button := card_face(asked, options[i], asked_at, asked_lineup)
		button.pressed.connect(func():
			choice = i
			_sound("card-4"))
		cards.add_child(button)
	cards.get_parent().visible = true
	_slide_in()
	_dim_to(DIM)
	time_left = DECIDE
	while choice < 0 and time_left > 0:
		clock.queue_redraw()
		await get_tree().process_frame
		time_left -= get_process_delta_time() / Engine.time_scale
	_send_off()
	cards.get_parent().visible = false
	_dim_to(0.0)
	return choice


func _slide_in() -> void:
	if sliding:
		sliding.kill()
	var layer: CanvasLayer = cards.get_parent().get_parent()
	layer.offset.y = SLIDE
	sliding = create_tween()
	sliding.tween_property(layer, "offset:y", 0.0, SLIDE_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


# The applied card (tapped, else the random one) goes up and fades, the others drop back below the
# screen. They move to "leaving" first: the next decision can open before they are gone.
func _send_off() -> void:
	var applied := choice if choice >= 0 else auto_pick
	var shift: Vector2 = cards.get_parent().get_parent().offset
	var buttons := cards.get_children()
	var places := buttons.map(func(b): return b.global_position + shift)  # before the row closes up
	for i in buttons.size():
		var button: Button = buttons[i]
		cards.remove_child(button)
		leaving.add_child(button)
		button.position = places[i]
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tween := button.create_tween().set_parallel()
		if i == applied:
			button.set_meta("lit", true)
			button.queue_redraw()
			tween.tween_property(button, "position:y", places[i].y - RISE, RISE_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tween.tween_property(button, "modulate:a", 0.0, RISE_TIME).set_ease(Tween.EASE_IN)
		else:
			tween.tween_property(button, "position:y", places[i].y + SLIDE, SLIDE_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.chain().tween_callback(button.queue_free)


# a ring that empties clockwise around the seconds left
func _draw_clock() -> void:
	var centre := clock.size / 2
	var radius := CLOCK / 2.0 - 10
	clock.draw_circle(centre, CLOCK / 2.0, INK)
	clock.draw_arc(centre, radius, -PI / 2, -PI / 2 + TAU * clampf(time_left / DECIDE, 0, 1), 64,
			Color("ff7a1a"), 14, true)
	clock.draw_string(clock.get_theme_default_font(), Vector2(0, centre.y + 27), str(ceili(time_left)),
			HORIZONTAL_ALIGNMENT_CENTER, clock.size.x, 76, Color.WHITE)


# The set's arrow on a card, [setter, attacker] in the card's pixels.
static func set_arrow(from: Vector3, card: Dictionary) -> PackedVector2Array:
	return PackedVector2Array([_on_diagram(from.x, from.z, NEAR_HALF), _on_diagram(card.x, card.depth, NEAR_HALF)])


# The ball's path on an attack card, hit point first: the usual course of that attack, not the landing
# the rules will roll. A block-out goes off the block and past the near sideline.
static func attack_path(from: Vector3, card: String) -> PackedVector2Array:
	var side := signf(from.x) if from.x != 0 else 1.0
	var by: Array = {
		"straight": [Vector2(from.x, -6)],
		"cross": [Vector2(-side * 2.9, -5)],
		"feint": [Vector2(from.x * 0.5, -1.8)],
		"long": [Vector2(0, -8)],
		"blockout": [Vector2(from.x, 0), Vector2(side * 4.3, -2.5)],
		"cut": [Vector2(-side * 3.8, -2)],
		"roll": [Vector2(-side * 1.2, -3.6)],
		"seam": [Vector2(side * 1.6, -7.5)],
	}[card]
	var path := PackedVector2Array([_on_diagram(from.x, from.z, BOTH_HALVES)])
	for point: Vector2 in by:
		path.append(_on_diagram(point.x, point.y, BOTH_HALVES))
	return path


# The ball's path on a serve card, server first: the usual course of that serve, not the landing the
# rules will roll. Floats wobble; a sky serve and a side spin swing wide of the straight line.
static func serve_path(from: Vector3, card: String) -> PackedVector2Array:
	var to: Vector2 = {"safe": Vector2(0, -4), "float": Vector2(-2.8, -5), "power": Vector2(-3.2, -8),
			"sky": Vector2(0, -8), "jump_float": Vector2(-1, -6.5), "side_spin": Vector2(-3.5, -3),
			"short": Vector2(-1.5, -1.2)}[card]
	var start := _on_diagram(from.x, from.z, WHOLE_COURT)
	var end := _on_diagram(to.x, to.y, WHOLE_COURT)
	var waves: float = {"float": 3.0, "jump_float": 2.0, "sky": 0.5, "side_spin": 0.5}.get(card, 0.0)
	if waves == 0:
		return PackedVector2Array([start, end])
	var path := PackedVector2Array()
	var across := start.direction_to(end).orthogonal()
	var swing: float = {"float": 12.0, "jump_float": 18.0, "sky": 70.0, "side_spin": -35.0}[card]
	for i in 49:
		var t := i / 48.0
		path.append(start.lerp(end, t) + across * sin(t * TAU * waves) * swing)
	return path


# A dig card's moves: [start, arrow tip] for each defender who is not blocking.
static func dig_moves(lineup: Array, card: Dictionary) -> Array:
	var moves := []
	for spot in 4:
		if card.spots.has(lineup[spot]):
			var from := Rules.SPOTS[spot]
			var to: Vector3 = card.spots[lineup[spot]]
			var tip := from.lerp(Vector2(to.x, to.z), DIG_STRETCH)
			moves.append(PackedVector2Array([_on_diagram(from.x, from.y, DIG_HALF), _on_diagram(tip.x, tip.y, DIG_HALF)]))
	return moves


# A receive card's moves: [where each player waits now, arrow tip toward their place by the card].
# The setter does not receive, so their two points are the same and no arrow shows.
static func receive_moves(lineup: Array, formation: String) -> Array:
	var moves := []
	for spot in 4:
		var from := Rules.receive_spot(0, spot, lineup[spot])
		var tip := from.lerp(Rules.receive_spot(0, spot, lineup[spot], formation), DIG_STRETCH)
		moves.append(PackedVector2Array([_on_diagram(from.x, from.z, DIG_HALF), _on_diagram(tip.x, tip.z, DIG_HALF)]))
	return moves


# A block card's marks: the move's arrow [start, end], then one spot per blocker at the net.
static func block_marks(card: Dictionary) -> PackedVector2Array:
	var x: float = Rules.LANES[card.lane]
	var marks := PackedVector2Array([_on_diagram(0, 4.5, NEAR_HALF), _on_diagram(x, 1.6, NEAR_HALF)])
	for i in card.count:
		marks.append(_on_diagram(Rules.block_spot(0, x, i).x, 0.65, NEAR_HALF))
	return marks


static func _on_diagram(x: float, from_net: float, span: Vector2) -> Vector2:
	return DIAGRAM.position + Vector2((x + 4.5) / 9.0, (from_net - span.x) / (span.y - span.x)) * DIAGRAM.size


# The one card face, for the match and the menu screens. "card" holds the id and what its play is drawn
# from: x and depth for a set, style, lane and count for a block, spots for a dig.
static func card_face(kind: String, card: Dictionary, from: Vector3, lineup: Array, width := CARD.x) -> Button:
	var button := Button.new()
	var title := card_name(kind, card.id)
	if card.has("attacker"):  # in a match two sets can share a name: say who hits
		title = "%s\n%s" % [title, Rules.ROLES[card.attacker]]
	button.accessibility_name = title.replace("\n", " ")  # the name is drawn, not the button's text
	button.set_meta("kind", kind)
	button.custom_minimum_size = CARD * (width / CARD.x)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var play: Callable
	match kind:
		"serve":
			play = _draw_serve.bind(button, card.id, serve_path(from, card.id))
		"set":
			play = _draw_set.bind(button, set_arrow(from, card))
		"attack":
			play = _draw_attack.bind(button, card.id, attack_path(from, card.id))
		"block":
			play = _draw_block.bind(button, card.style, block_marks(card))
		"dig":
			play = _draw_dig.bind(button, dig_moves(lineup, card))
		"receive":
			play = _draw_dig.bind(button, receive_moves(lineup, card.id))
	button.draw.connect(_draw_face.bind(button, kind, title, play))
	return button


# a card on a menu screen: with no rally to read, its play starts from one typical position
static func menu_face(kind: String, id: String, width: float) -> Button:
	var card := {"id": id}
	var from := Vector3.ZERO
	var lineup := [0, 1, 2, 3]
	match kind:
		"serve":
			from = Rules.court(0, 0, 10, 0)
		"set":
			from = Rules.court(0, SETTING.x, SETTING.y, 0)
			card.x = {"quick": 0.5, "open": -3.5, "back": 3.0, "slide": 3.5, "pipe": 0.0}[id]
			card.depth = {"quick": 0.6, "open": 0.8, "back": 3.6, "slide": 0.6, "pipe": 3.6}[id]
		"attack":
			from = Vector3(-3, 0, 1)
		"block":
			card.style = id.get_slice("_", 0)
			card.lane = id.get_slice("_", 1)
			card.count = 2
		"dig":  # one blocker, on the left of the net
			card.spots = Rules.new()._defence(0, lineup, [2], -2.5, id)
	return card_face(kind, card, from, lineup, width)


# puts the court of a match into "world", with nobody on it, and returns its camera
static func menu_court(world: Node) -> Camera3D:
	var built := new()
	built._build_court()
	built._build_camera()
	for node in built.get_children():
		built.remove_child(node)
		world.add_child(node)
	built.ball_lens.free()
	built.leaving.free()
	built.free()
	return world.get_child(-1)


# the name on the card, a long one of two words on two lines
static func card_name(kind: String, id: String) -> String:
	var labels: Dictionary = {"serve": Rules.SERVE_LABELS, "attack": Rules.ATTACK_LABELS}.get(kind, {})
	var words: String = labels.get(id, id.to_upper()).replace("\n", " ").replace("_", " ")
	words = TranslationServer.translate(words, I18n.CARD_CONTEXT)
	return words.replace(" ", "\n") if words.length() > 7 else words


# the font size, at most "size", at which "text" is no wider than "width"
static func fit(font: Font, text: String, size: int, width: float) -> int:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return size if wide <= width else int(size * width / wide)


static func _draw_face(button: Button, kind: String, title: String, play: Callable) -> void:
	var colour: Color = KIND_COLOURS[kind]
	var font := button.get_theme_default_font()
	button.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * (button.size.x / CARD.x))
	var face := StyleBoxFlat.new()
	var lit := button.has_meta("lit") or button.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]
	face.bg_color = Color("ffe9a8") if lit else CREAM
	face.border_color = colour
	face.set_border_width_all(12)
	face.set_corner_radius_all(24)
	face.shadow_color = Color(0, 0, 0, 0.4)
	face.shadow_size = 1
	face.shadow_offset = Vector2(0, 9)
	button.draw_style_box(face, Rect2(Vector2.ZERO, CARD))
	if button.button_pressed:  # the picked card of a toggle
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = Color("ff7a1a")
		ring.set_border_width_all(10)
		ring.set_corner_radius_all(32)
		button.draw_style_box(ring, Rect2(Vector2.ZERO, CARD).grow(10))

	var span: Vector2 = {"serve": WHOLE_COURT, "attack": BOTH_HALVES, "dig": DIG_HALF, "receive": DIG_HALF}.get(kind, NEAR_HALF)
	button.draw_rect(DIAGRAM, Color("d98e4a"))
	for from_net: float in [-3.0, 3.0, 9.0]:  # attack lines and the near end line
		if from_net > span.x and from_net < span.y:
			var line := _on_diagram(0, from_net, span).y
			button.draw_line(Vector2(DIAGRAM.position.x, line), Vector2(DIAGRAM.end.x, line), Color.WHITE, 4)
	button.draw_rect(DIAGRAM, Color.WHITE, false, 4)
	var net := _on_diagram(0, 0, span).y
	button.draw_line(Vector2(DIAGRAM.position.x, net), Vector2(DIAGRAM.end.x, net), INK, 10)
	play.call()

	button.draw_circle(Vector2(34, 34), 49, Color.WHITE)  # the badge sticks out a little over the corner
	button.draw_circle(Vector2(34, 34), 43, colour)
	var letter: String = LETTERS[kind]
	button.draw_string(font, Vector2(-12, 49 if letter.length() > 1 else 54), letter, HORIZONTAL_ALIGNMENT_CENTER, 92,
			44 if letter.length() > 1 else 56, Color.WHITE)
	var lines := title.split("\n")
	for i in lines.size():
		button.draw_string(font, Vector2(84, 65 if lines.size() == 1 else 46 + i * 40), lines[i],
				HORIZONTAL_ALIGNMENT_CENTER, 236,  # short of the border
				fit(font, lines[i], 44 if lines.size() == 1 and lines[i].length() < 8 else 38, 236), INK)
	if button.disabled:
		button.draw_rect(Rect2(0, 192, CARD.x, 40), INK)
		button.draw_string(font, Vector2(0, 223), TranslationServer.translate("LOCKED"), HORIZONTAL_ALIGNMENT_CENTER, CARD.x, 32, Color.WHITE)


static func _draw_set(button: Control, arrow: PackedVector2Array) -> void:
	_draw_arrow(button, arrow[0], arrow[1])
	button.draw_circle(arrow[0], 13, INK)  # setter
	button.draw_circle(arrow[1], 19, Color.WHITE)  # attacker
	_draw_head(button, arrow[0], arrow[1])


# a hard hit is a solid dark arrow; a soft one (feint, long push) a dashed white line to a ring
static func _draw_attack(button: Control, card: String, path: PackedVector2Array) -> void:
	button.draw_circle(path[0], 13, INK)  # the hitter
	var to := path[-1]
	if card in ["feint", "long", "roll"]:
		button.draw_dashed_line(path[0], to, Color.WHITE, 8, 12)
		button.draw_arc(to, 14, 0, TAU, 24, Color.WHITE, 6)
		return
	for i in path.size() - 2:
		button.draw_line(path[i], path[i + 1], INK, 10)
		button.draw_circle(path[i + 1], 9, INK)  # off the block
	_draw_arrow(button, path[-2], to)
	_draw_head(button, path[-2], to)


# soft serves are white and end in a ring (safe dashed, float wavy, sky a high bow), hard ones are dark
# with a head (power straight, jump float wavy, side spin bent, short dashed)
static func _draw_serve(button: Control, card: String, path: PackedVector2Array) -> void:
	button.draw_circle(path[0], 13, INK)  # the server
	match card:
		"safe":
			button.draw_dashed_line(path[0], path[-1], Color.WHITE, 8, 12)
		"float", "sky":
			button.draw_polyline(path, Color.WHITE, 8)
		"power":
			_draw_arrow(button, path[0], path[-1])
		"short":
			button.draw_dashed_line(path[0], path[-1], INK, 8, 12)
		_:
			button.draw_polyline(path, INK, 8)
	if card in ["safe", "float", "sky"]:
		button.draw_arc(path[-1], 14, 0, TAU, 24, Color.WHITE, 6)
	else:
		_draw_head(button, path[-2], path[-1])


# each defender where they stand now, with an arrow to where they go
static func _draw_dig(button: Control, moves: Array) -> void:
	for move: PackedVector2Array in moves:
		button.draw_circle(move[0], 15, Color.WHITE)  # defender
		button.draw_arc(move[0], 15, 0, TAU, 24, INK, 4)
		_draw_arrow(button, move[0], move[1])
		_draw_head(button, move[0], move[1])


# blockers are full discs for a kill block, rings for soft hands
static func _draw_block(button: Control, style: String, marks: PackedVector2Array) -> void:
	_draw_arrow(button, marks[0], marks[1])
	_draw_head(button, marks[0], marks[1])
	for i in range(2, marks.size()):
		button.draw_circle(marks[i], 17, INK if style == "kill" else Color.WHITE)  # blocker
		button.draw_arc(marks[i], 17, 0, TAU, 24, Color.WHITE if style == "kill" else INK, 4)


# the shaft stops where the head starts
static func _draw_arrow(button: Control, from: Vector2, to: Vector2) -> void:
	button.draw_line(from, to - from.direction_to(to) * _head(from, to), INK, 10)


static func _draw_head(button: Control, from: Vector2, to: Vector2) -> void:
	var along := from.direction_to(to)
	var head := _head(from, to)
	if head > 8:  # a flatter triangle cannot be drawn
		button.draw_colored_polygon(PackedVector2Array([to, to - along * head + along.orthogonal() * 16,
				to - along * head - along.orthogonal() * 16]), INK)


static func _head(from: Vector2, to: Vector2) -> float:
	return minf(28, from.distance_to(to))  # a quick's set is short


func _dim_to(target: float) -> void:
	if dimming:  # the next cards can open before the court is back
		dimming.kill()
	dimming = create_tween()
	dimming.tween_method(_set_dim, dim, target, DIM_TIME)


func _set_dim(value: float) -> void:
	dim = value
	for node in court:
		var mat: StandardMaterial3D = node.material_override
		mat.albedo_color = (node.get_meta("color") as Color).darkened(dim)


# Poses everyone for the flight that follows touch "now" and returns where each player runs to
# meet touch "next". Either can be empty (before the serve, after the last touch).
func _moves(rally: Dictionary, now: Dictionary, next: Dictionary) -> Dictionary:
	var moves := {}
	var poses := {}
	var waiting := -1  # the team about to take a serve, or passing: its front-row spikers stand off the net
	if next and next.action == "serve":
		waiting = 1 - next.team
	elif now and now.action == "serve":
		waiting = 1 - now.team
	elif now and now.action == "receive":
		waiting = now.team
	# the receive card holds from the serve to the pass
	var formation: String = (now if now else next).get("formation", "")
	var pulling := []  # spikers who run back as soon as they land
	for team in 2:
		for spot in 4:
			var id: int = rally.lineup[team][spot]
			var p := _player(team, id)
			moves[p] = _base(team, spot)
			if team == waiting:
				var back := Rules.receive_spot(team, spot, id, formation)
				if back != moves[p]:
					pulling.append(p)
				moves[p] = back
			poses[p] = "ready" if now and now.team != team else "idle"
	if now:
		for id in now.blockers:  # stay up while the attack reaches the net
			var p := _player(1 - now.team, id)
			moves[p] = p.position
		if now.action == "receive":  # the others play a motion, see _fly
			poses[_player(now.team, now.player)] = "ready"
		for id in now.get("defence", {}):  # move to what they expect
			moves[_player(1 - now.team, id)] = now.defence[id]
		if now.action == "serve":  # the receiving setter goes to the net once it is hit
			moves[_player(1 - now.team, Rules.SETTER)] = Rules.court(1 - now.team, SETTING.x, SETTING.y, 0)
	if next:
		var side := Rules.side(next.team)
		var p := _player(next.team, next.player)
		if next.action == "receive":  # hands on the ball, standing or diving
			var hand := PASS_HAND
			if _is_far(p, next.at):
				hand = Vector2(-DIVE_HAND.x if next.at.x < p.position.x else DIVE_HAND.x, DIVE_HAND.y)
			moves[p] = _under(next.at, hand)
		elif next.action != "block":  # a blocker is already up there
			moves[p] = Vector3(next.at.x, JUMP.get(next.action, 0.0), next.at.z + side * 0.3)
		if next.action in ["set", "attack"]:
			moves[p].x = _meet(next)
		if next.action == "attack":
			var other: int = 1 - next.team
			for i in next.blockers.size():
				var blocker := _player(other, next.blockers[i])
				moves[blocker] = Rules.block_spot(other, next.block_x, i) + Vector3.UP * JUMP.block
	for p: AnimatedSprite3D in moves:  # come down where you are; walk off on the next flight
		if p.position.y > 0 and moves[p].y == 0 and p != _toucher(next) and p not in pulling:
			moves[p] = Vector3(p.position.x, 0, p.position.z)
	for p: AnimatedSprite3D in poses:
		if p.position.y > 0 and p.animation.begins_with("block_"):
			continue  # the wall stays up until they land, see _fly
		if p.animation.begins_with("dive_"):
			continue  # down on the floor until they get up, see _fly
		p.animation = "%s_%s" % [poses[p], p.get_meta("side")]
	return moves


# from the feet to the ball on a contact frame, on the billboard; both sides swing with the right hand
func _reach(team: int, action: String) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var hit := SET_HIT if action == "set" else HIT
	return cam.basis.x * (Rules.side(team) * hit.x) + cam.basis.y * hit.y


# where the feet go on the floor so that "hand", on the billboard, shows on the ball at "at"
func _under(at: Vector3, hand: Vector2) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var offset := cam.basis.x * hand.x + cam.basis.y * hand.y
	var feet := cam.position.lerp(at, (cam.position.y - offset.y) / (cam.position.y - at.y)) - offset
	return Vector3(feet.x, 0, feet.z)  # exactly on the floor, not a rounding under it


# REQ-06, 07: a ball this far from where the receiver stands as it is hit is dived for
func _is_far(p: AnimatedSprite3D, at: Vector3) -> bool:
	return Vector2(at.x - p.position.x, at.z - p.position.z).length() >= FAR


# the side view is drawn facing right
func _dive_cues(launch: float, stretched: float, mirrored: bool) -> Array:
	return [[launch, "dive", 0, mirrored], [stretched, "dive", 1, mirrored]]


# Sets "contact" for a set or a spike: straight above the rules' spot on the floor, as high as it must be
# to show on the raised hands. Returns the x the player jumps at for that.
func _meet(event: Dictionary) -> float:
	var cam := get_viewport().get_camera_3d()  # at x = 0
	var reach := _reach(event.team, event.action)
	var at: Vector3 = event.at
	var hand := Vector3(0, JUMP[event.action], at.z + Rules.side(event.team) * 0.3) + reach
	var along := (cam.position.z - at.z) / (cam.position.z - hand.z)  # camera to ball, as a share of camera to hand
	contact = Vector3(at.x, lerpf(cam.position.y, hand.y, along), at.z)
	return at.x / along - reach.x


# where the ball shows on a blocker's raised hand: on the camera's line to it, as far out as the rules'
# spot. A blocker is up there from the end of the set's flight until the block's flight starts.
func _on_block(event: Dictionary, blocker: AnimatedSprite3D) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	# the hand on the side a diagonal ball went to, else the right one
	var across: float = event.at.x - blocker.position.x
	var way := signf(across) if absf(across) > 0.1 else Rules.side(event.team)
	var hand := blocker.position + cam.basis.x * (way * BLOCK_HIT.x) + cam.basis.y * BLOCK_HIT.y
	return cam.position.lerp(hand, (cam.position.z - event.at.z) / (cam.position.z - hand.z))


# the frame before the contact as the player leaves the floor, then the contact frame as the ball arrives
func _wind_up(action: String, seconds: float) -> Array:
	var hit: Array = SWING[action][0]
	return [[seconds - JUMP_TIME, hit[1], hit[2] - 1], [seconds - SWING_LEAD, hit[1], hit[2]]]


# a blocker side-steps if the spot lies along the net, waits with hands up and jumps as the flight ends
func _block_cues(from: Vector3, to: Vector3, seconds: float) -> Array:
	var cues := [[0.0, "guard", 0]]
	if absf(to.x - from.x) >= SIDESTEP_MIN:
		var run := _run_timing(from, to, seconds, false)
		for i in ceili(run.y / STEP_TIME):
			cues.append([run.x + i * STEP_TIME, "sidestep", i % MOTIONS.sidestep, to.x < from.x])
		cues.append([run.x + run.y, "guard", 0])
	cues.append_array([[seconds - JUMP_TIME, "block", 0], [seconds - JUMP_TIME / 2, "block", 1]])
	return cues


# A hard spike twists the body. One whose card is not picked yet has none, and twists from the hit on.
func _smashed(cues: Array, event: Dictionary) -> Array:
	if event.action != "attack" or hit_strength(event, game.stats[event.team][event.player]) < HARD:
		return cues
	return cues.map(func(c): return [c[0], "smash" if c[1] == "spike" else c[1]] + c.slice(2))


# shows the last cue that is due; before the first one the player keeps their pose
func _swing(p: AnimatedSprite3D, cues: Array, time: float) -> void:
	var due := cues.filter(func(cue): return cue[0] <= time)
	if due:
		p.animation = "%s_%s" % [due[-1][1], p.get_meta("side")]
		p.frame = due[-1][2]
		p.flip_h = due[-1].size() > 3 and due[-1][3]  # the side view is drawn facing right


# REQ-09, 10: the run cycle while a player is on the move, or the approach of one who then jumps to hit.
# A server moves from the toss on and a passer may move off from the pass: the gait takes over from those frames.
func _gait(p: AnimatedSprite3D, run: Vector2, time: float, far: bool, jumps: bool, rest: String) -> void:
	var motion := p.animation.get_slice("_", 0)
	var tossing := jumps and motion == "serve" and p.frame == 0
	var lifted := motion == "pass" and p.frame == MOTIONS.pass - 1 and time >= LIFT_SHOW
	var waiting := motion == "pass" and p.frame < 2 and action != "receive"  # still on the way to the ball
	var landed := motion == "block" and p.frame == MOTIONS.block - 1  # down, and off to the next spot
	var from := run.x + (TOSS_SHOW if jumps and action == "toss" else 0.0)
	if far and p.position.y == 0 and time > from and time < run.x + run.y - 0.001 \
			and (tossing or lifted or waiting or landed or motion in STANDS or motion in ["run", "approach"]):
		var gait := "approach" if jumps else "run"
		p.animation = "%s_%s" % [gait, p.get_meta("side")]
		p.frame = mini(int((time - from) / (run.x + run.y - from) * MOTIONS.approach), MOTIONS.approach - 1) if jumps \
				else int((time - from) / STRIDE_TIME) % MOTIONS.run
		p.flip_h = false
	elif motion in ["run", "approach"] or lifted and far:  # arrived: not back to the lift
		p.animation = rest


# Sends the nearest standing player on the side the ball is falling toward after it: they dive, too late.
func _chase(moves: Dictionary, swings: Dictionary, spot: Vector3, seconds: float) -> void:
	var to := Vector3(spot.x, 0, spot.z)
	var chaser: AnimatedSprite3D = null
	var gap := INF
	for id in Rules.ROLES.size():
		var p := _player(0 if spot.z > 0 else 1, id)
		var distance := Vector2(p.position.x - to.x, p.position.z - to.z).length()
		if p.visible and p.position.y == 0 and distance < gap:
			chaser = p
			gap = distance
	if chaser:  # one already at the spot stays there, and no farther teammate runs past
		var run := minf(maxf(gap - CHASE_SHORT, 0.15), SPEED * seconds / 1.5) if gap >= CHASE_MIN else 0.0
		moves[chaser] = chaser.position.move_toward(to, run)
		chaser.animation = "ready_" + chaser.get_meta("side")
		if gap >= CHASE_MIN:
			swings[chaser] = _dive_cues(seconds - DIVE_LEAD, seconds, to.x < chaser.position.x)


func _fly(from: Vector3, to: Vector3, seconds: float, arc: float, moves: Dictionary,
		toucher: AnimatedSprite3D = null, options := [], punch := 0.0, swings := {}) -> int:
	var start := {}
	var runs := {}
	var rests := {}  # the pose each stands in when not running
	for p in players:  # whoever dived gets up first
		if p.visible and p.animation.begins_with("dive_"):
			swings[p] = GET_UP.map(func(c): return c + [p.flip_h and c[1] != "idle"]) + swings.get(p, [])
	for p in moves:
		start[p] = p.position
		var posed: bool = p.animation.get_slice("_", 0) in STANDS
		rests[p] = p.animation if posed else "idle_" + p.get_meta("side")
		runs[p] = _run_timing(p.position, moves[p], seconds, p == toucher)
		var cues: Array = swings.get(p, [])
		if cues.any(func(c): return c[1] == "getup"):  # no sliding while down
			runs[p].x = maxf(runs[p].x, GET_UP[-1][0])
			runs[p].y = maxf(minf(runs[p].y, seconds - runs[p].x), 0.01)
		elif cues.any(func(c): return c[1] == "dive"):  # the run ends in the dive, not early
			runs[p].x = maxf(runs[p].x, seconds - runs[p].y)
			runs[p].y = maxf(seconds - runs[p].x, 0.01)
		if p.animation.begins_with("block_") and p.position.y > 0 and moves[p] != p.position:  # lands first
			swings[p] = LANDING + swings.get(p, [])  # then any wind up of their next touch
	var path := func(t: float) -> Vector3: return from.lerp(to, t) + Vector3.UP * arc * 4 * t * (1 - t)
	var step := func(t: float) -> void:
		ball.position = path.call(t)
		shadow.position = Vector3(ball.position.x, 0.02, ball.position.z)
		shadow.visible = ball.visible
		if from != to:  # in flight
			ball.frame = int(t * seconds * SPIN_FPS) % ball.hframes
		for p: AnimatedSprite3D in moves:
			var run: Vector2 = runs[p]
			var at: Vector3 = start[p].lerp(moves[p], smoothstep(run.x, run.x + run.y, t * seconds))
			if start[p] != moves[p]:  # else stay as is, on the floor or held in the air
				at.y = _height(start[p].y, moves[p].y, t * seconds, seconds)
			p.position = at
		for p: AnimatedSprite3D in swings:
			_swing(p, swings[p], t * seconds)
		for p: AnimatedSprite3D in moves:  # after the cues: a run only replaces a still pose
			var jumps: bool = p == toucher and swings.get(p, []).any(func(c): return c[1] in ["serve", "spike", "smash"])
			var far := Vector2(moves[p].x - start[p].x, moves[p].z - start[p].z).length() >= RUN_MIN
			_gait(p, runs[p], t * seconds, far, jumps, rests[p])
		_place_shadows()
		_hide_ball()
		for i in ghosts.size():
			var back := t - (i + 1) * GHOST_LAG / seconds
			var ghost := ghosts[i]
			ghost.visible = punch >= HARD and ball.visible and back > 0 and t < 1
			ghost.position = path.call(maxf(back, 0.0))
			ghost.frame = ball.frame
			ghost.no_depth_test = ball.no_depth_test
			ghost.render_priority = ball.render_priority
	for p: AnimatedSprite3D in swings:  # now: a hit's freeze holds the flight before its first step
		_swing(p, swings[p], 0.0)
	var tween := create_tween()
	tween.tween_method(step, 0.0, 1.0, seconds)
	var pick := -1
	if punch >= HARD:  # a hit's own flight never carries cards
		await _impact(tween, punch, from)
	if not options.is_empty():  # slow motion: the flight lasts as long as the time to decide
		tween.set_speed_scale(seconds / DECIDE)
		pick = await _decide(options)
		tween.set_speed_scale(1.0)
	if tween.is_running():
		await tween.finished
	return pick


# the sound of a contact: a serve, spike or block sounds heavier, and heaviest when it is a hard one
static func hit_sound(touch_action: String, strength: float) -> String:
	if touch_action not in ["serve", "attack", "block"]:
		return "hit-4"
	return "hit-6" if strength >= HARD else "hit-5"


func _sound(name: String) -> void:
	var player := AudioStreamPlayer.new()  # one each, so that sounds overlap
	player.stream = SOUNDS[name]
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
	sounded.emit(name)


# How hard a touch hits; 0 for a receive or a set, which have no card and no block style.
static func hit_strength(event: Dictionary, player: Dictionary) -> float:
	return PUNCH.get(event.get("card", event.get("style", "")), 0.0) * player.power / Rules.SCALE.power[0]


# The contact of a hard hit: lines around it, the picture shakes, the action stops and then crawls.
func _impact(flight: Tween, strength: float, at: Vector3) -> void:
	flight.pause()
	while leaving.get_child_count() > 0:  # a card that ran out its time is still rising: no cards over a hit
		await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	burst.position = cam.unproject_position(at) - burst.pivot_offset
	burst.scale = Vector2.ONE * strength
	burst.visible = true
	blur.material.set_shader_parameter("center", cam.unproject_position(at) / get_viewport().get_visible_rect().size)
	blur.visible = true
	var slow := minf(SLOW_TIME * strength, SLOW_MAX)
	var wave := create_tween().set_ignore_time_scale()
	wave.tween_method(func(t: float):
		burst.material.set_shader_parameter("progress", t)
		blur.material.set_shader_parameter("amount", BLUR * strength * (1 - t) * (1 - t)), 0.0, 1.0, FREEZE * strength + slow)
	var shake := create_tween().set_ignore_time_scale()
	shake.tween_method(func(t: float):
		var reach := SHAKE * strength * (1 - t)
		cam.h_offset = sin(t * 47) * reach
		cam.v_offset = sin(t * 61) * reach, 0.0, 1.0, FREEZE * strength + slow)
	await get_tree().create_timer(FREEZE * strength, true, false, true).timeout
	flight.set_speed_scale(SLOW_SPEED)
	flight.play()
	await get_tree().create_timer(slow, true, false, true).timeout
	flight.set_speed_scale(1.0)
	burst.visible = false
	blur.visible = false
	wave.kill()
	shake.kill()
	cam.h_offset = 0.0
	cam.v_offset = 0.0


# a cloudy ring spreading from the point of contact, "progress" 0 to 1
func _build_burst() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	blur = ColorRect.new()  # under the wave, and under the text's layer, so neither is smeared
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur.visible = false
	var smear := Shader.new()
	smear.code = BLUR_SHADER
	blur.material = ShaderMaterial.new()
	blur.material.shader = smear
	layer.add_child(blur)
	burst = ColorRect.new()
	burst.size = Vector2(WAVE_SIZE, WAVE_SIZE)
	burst.pivot_offset = burst.size / 2
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst.visible = false
	var shader := Shader.new()
	shader.code = WAVE_SHADER
	burst.material = ShaderMaterial.new()
	burst.material.shader = shader
	layer.add_child(burst)


# When a run starts and how long it lasts, in seconds of a flight. Players land before they run and
# stop before they jump. The toucher also stops EARLY, unless even a sprint cannot manage that.
func _run_timing(a: Vector3, b: Vector3, seconds: float, touches: bool) -> Vector2:
	var begin := JUMP_TIME + SETTLE if a.y > 0 and a != b else 0.0
	var end := seconds - (JUMP_TIME + SETTLE if b.y > 0 and a != b else 0.0)
	var distance := Vector2(b.x - a.x, b.z - a.z).length()
	var need := maxf(1.5 * distance / SPEED, sqrt(6 * distance / ACCEL))  # smoothstep's peaks
	var early := seconds - EARLY - SETTLE
	if touches and need / SPRINT <= early - begin:
		end = minf(end, early)
	return Vector2(begin, maxf(minf(need, end - begin), 0.01))


# height "time" seconds into a flight: fall from a at the start, rise to b as the flight ends
func _height(a: float, b: float, time: float, seconds: float) -> float:
	var fallen := minf(time / JUMP_TIME, 1)
	var risen := clampf((time - seconds) / JUMP_TIME + 1, 0, 1)
	return a * (1 - fallen * fallen) + b * risen * (2 - risen)


# Shadows are children of the court, not of the players: a near player is drawn pulled toward the camera.
func _place_shadows() -> void:
	for i in players.size():
		player_shadows[i].position = Vector3(players[i].position.x, 0.02, players[i].position.z)
		player_shadows[i].visible = players[i].visible


# The ball draws over every player unless it is behind one: farther down the court (smaller z), with
# the line from the camera to it running through their upright body. It then slides along that line to
# just behind the player's billboard: same picture, deeper. A billboard leans back and covers more
# screen than the body does, so overlapping it is not enough.
func _hide_ball() -> void:
	var cam := get_viewport().get_camera_3d()
	var seen := cam.to_local(ball.position)  # the camera looks down its -z
	var behind := 0.0  # depth of the deepest player covering the ball
	for p in players:
		if not p.visible or p.position.z <= ball.position.z:
			continue
		var over := lerpf(cam.position.y, ball.position.y,
				(cam.position.z - p.position.z) / (cam.position.z - ball.position.z))  # the line's height there
		if over >= p.position.y + STANDING:
			continue
		var feet := cam.to_local(p.position)
		# where the ball's centre falls on that player's billboard, measured from the feet
		var at := Vector2(seen.x, seen.y) * (feet.z / seen.z) - Vector2(feet.x, feet.y)
		var r := BALL_SIZE / 2
		if absf(at.x) < BODY.x + r and at.y > -r and at.y < BODY.y + r:
			behind = maxf(behind, -cam.to_local(p.global_position).z)
	ball.no_depth_test = behind == 0.0
	ball.render_priority = BALL_BEYOND if ball.position.z < 0 else BALL_BEFORE
	var k := (behind + 0.05) / -seen.z if behind > 0 else 1.0
	ball_lens.position = cam.position * (1 - k)
	ball_lens.scale = Vector3.ONE * k


# raises an arc that would otherwise pass through the net
func _arc(from: Vector3, to: Vector3, arc: float) -> float:
	if from.z * to.z >= 0:
		return arc
	var t := from.z / (from.z - to.z)
	return maxf(arc, (NET_CLEARANCE - lerpf(from.y, to.y, t)) / (4 * t * (1 - t)))


func _player(team: int, id: int) -> AnimatedSprite3D:
	return players[team * Rules.ROLES.size() + id]


func _toucher(event: Dictionary) -> AnimatedSprite3D:
	return _player(event.team, event.player) if event else null


func _base(team: int, spot: int) -> Vector3:
	return Rules.court(team, Rules.SPOTS[spot].x, Rules.SPOTS[spot].y, 0)


func _show_score(points: Array, sets: Array) -> void:
	# on a short screen the score stands narrow in the right corner, beside the far server
	var short := get_viewport().get_visible_rect().size.x > SHORT_SCREEN
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if short else HORIZONTAL_ALIGNMENT_CENTER
	var board := "%s  %d\n%s  %d" if short else "%s  %d : %d  %s"
	var home := tr(NAMES[0])
	var away := tr(NAMES[1])
	var values := [home, points[0], away, points[1]] if short else [home, points[0], points[1], away]
	score_label.text = board % values + "\n" + tr("SETS  %d - %d") % sets


func _build_players() -> void:
	var near := Node3D.new()  # children keep court coordinates in "position"
	near.position = get_viewport().get_camera_3d().position * (1 - NEAR_PULL)
	near.scale = Vector3.ONE * NEAR_PULL
	add_child(near)
	var disc := CylinderMesh.new()  # about one player wide
	disc.top_radius = 0.45
	disc.bottom_radius = 0.45
	disc.height = 0.01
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
			var shade := _mesh(disc, Vector3.ZERO, Color(0, 0, 0, 0.35))
			shade.visible = false
			player_shadows.append(shade)


func _build_frames(sheet: Texture2D) -> SpriteFrames:
	var frames := SpriteFrames.new()
	for row in ROWS.size():
		for col in POSES.size():
			var anim := "%s_%s" % [POSES[col], ROWS[row]]
			frames.add_animation(anim)
			frames.add_frame(anim, _cell(sheet, col, row))
		for i in MOTIONS.size():
			var motion: String = MOTIONS.keys()[i]
			var anim := "%s_%s" % [motion, ROWS[row]]
			frames.add_animation(anim)
			for col in MOTIONS[motion]:
				frames.add_frame(anim, _cell(sheet, col, ROWS.size() * (i + 1) + row))
	return frames


func _cell(sheet: Texture2D, col: int, row: int) -> AtlasTexture:
	var tex := AtlasTexture.new()
	tex.atlas = sheet
	tex.region = Rect2(Vector2(col, row) * FRAME, Vector2(FRAME, FRAME))
	return tex


func _build_ball() -> void:
	ball = Sprite3D.new()
	ball.texture = BALL_SHEET
	ball.hframes = BALL_SHEET.get_width() / BALL_SHEET.get_height()
	ball.pixel_size = BALL_SIZE / BALL_SHEET.get_height()
	ball.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ball.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	ball.no_depth_test = true  # until a player covers it, see _hide_ball
	add_child(ball_lens)
	ball_lens.add_child(ball)
	for i in GHOSTS:
		var ghost: Sprite3D = ball.duplicate()
		ghost.modulate.a = 0.45 * (1.0 - float(i) / GHOSTS)
		ghost.visible = false
		ball_lens.add_child(ghost)
		ghosts.append(ghost)
	var disc := CylinderMesh.new()
	disc.top_radius = BALL_SIZE / 2
	disc.bottom_radius = BALL_SIZE / 2
	disc.height = 0.01
	shadow = _mesh(disc, Vector3.ZERO, Color(0, 0, 0, 0.35))
	mark = _mesh(disc, Vector3.ZERO, Color(0.45, 0.45, 0.48, 0.9))
	mark.visible = false
	ball.visible = false
	shadow.visible = false


func _build_cards() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 16)
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.visible = false
	layer.add_child(column)
	clock = Control.new()
	clock.custom_minimum_size = Vector2(CLOCK, CLOCK)
	clock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	clock.draw.connect(_draw_clock)
	column.add_child(clock)
	cards = HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 8)  # three cards and a badge fit across
	column.add_child(cards)
	add_child(leaving)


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
	for node in court.slice(-4):  # sorted with the ball by priority; the solid ones still hide what is behind
		var mat: StandardMaterial3D = node.material_override
		if mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		mat.render_priority = NET_PRIORITY


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := _mesh(mesh, at, color)
	node.set_meta("color", color)
	court.append(node)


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
