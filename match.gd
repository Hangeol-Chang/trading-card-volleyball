# Volleyball rules and rally simulation. No rendering: a seed fixes the whole match.
# Team 0 is the near team (z > 0), team 1 the far team. Players are indices into ROLES.
extends RefCounted

const ROLES: Array[String] = ["MB", "S", "MB", "OH", "L"]
const SETTER := 1
const LIBERO := 4
const BACK_ROW := [0, 3]  # rotation indices of positions 1 and 4; 1 and 2 are the front row
const TARGET := 5
const SETS_TO_WIN := 2
# base spot of positions 1..4: metres to the team's own right, metres from the net
const SPOTS: Array[Vector2] = [Vector2(2.5, 6), Vector2(2.5, 2), Vector2(-2.5, 2), Vector2(-2.5, 6)]
# outcome odds as relative weights; E03 replaces these picks with card choices. Who receives, sets,
# attacks or digs is picked evenly, and landing spots are rolled in the ranges written where used.
const ODDS := {
	"serve": {"net": 0.08, "out": 0.08, "ace": 0.09, "received": 0.75},
	"attack": {"net": 0.06, "out": 0.08, "blocked": 0.25, "dug": 0.33, "kill": 0.28},
	"block": {"kill": 0.35, "out": 0.25, "touch": 0.40},
	"blockers": {1: 0.5, 2: 0.5},
}

var rng := RandomNumberGenerator.new()
var libero := [true, true]
var rotation := [[0, 1, 2, 3], [0, 1, 2, 3]]  # players at positions 1..4
var points := [0, 0]
var sets := [0, 0]
var server := 0  # serving team
var winner := -1


static func side(team: int) -> float:
	return 1.0 if team == 0 else -1.0


# a point in a team's half, seen from that team facing the net
static func court(team: int, right: float, from_net: float, height: float) -> Vector3:
	return Vector3(side(team) * right, height, side(team) * from_net)


func on_court(team: int) -> Array:
	var lineup := []
	for i in 4:
		var p: int = rotation[team][i]
		var serves := team == server and i == 0
		if libero[team] and ROLES[p] == "MB" and i in BACK_ROW and not serves:
			p = LIBERO
		lineup.append(p)
	return lineup


func point_to(team: int) -> void:
	if winner >= 0:
		return
	if team != server:  # side-out: rotate clockwise and serve
		rotation[team].push_back(rotation[team].pop_front())
		server = team
	points[team] += 1
	if points[team] < TARGET or points[team] - points[1 - team] < 2:
		return
	sets[team] += 1
	if sets[team] == SETS_TO_WIN:
		winner = team
		return
	points = [0, 0]
	rotation = [[0, 1, 2, 3], [0, 1, 2, 3]]
	server = (sets[0] + sets[1]) % 2  # near team serves sets 1 and 3, far team set 2


# Simulates one rally, scores it and returns it for playback; {} once the match is over.
# Each event is one touch of the ball: it leaves "at" and travels to "to".
func play_rally() -> Dictionary:
	if winner >= 0:
		return {}
	var rally := {"events": [], "serving": server, "lineup": [on_court(0), on_court(1)]}
	_simulate(rally)
	rally.points = points.duplicate()
	rally.points[rally.winner] += 1
	point_to(rally.winner)
	rally.sets = sets.duplicate()
	return rally


func _simulate(rally: Dictionary) -> void:
	var team: int = rally.serving
	var other := 1 - team
	var from := court(team, 2.5, 9.8, 2.8)
	var server_id: int = rally.lineup[team][0]
	var serve: String = _roll("serve")
	var to: Vector3
	match serve:
		"net":
			to = court(team, rng.randf_range(-3, 3), 0.05, 1.6)
		"out":
			to = _out(other)
		"ace":
			to = _floor(other, 3.0, 8.5)
		"received":
			to = court(other, rng.randf_range(-3.5, 3.5), rng.randf_range(3.0, 7.5), 0.8)
	_touch(rally, team, server_id, "serve", from, to)
	if serve != "received":
		_end(rally, team if serve == "ace" else other,
				{"net": "Serve into net", "out": "Serve out", "ace": "Serve ace"}[serve])
		return

	team = other
	var receiver: int = _pick(rally.lineup[team])
	while true:
		other = 1 - team
		var lineup: Array = rally.lineup[team]
		from = to
		var setter := SETTER
		if receiver == SETTER:
			setter = _pick(lineup.filter(func(p): return p != SETTER and p != LIBERO))
		var pass_to := court(team, rng.randf_range(0.0, 1.5), rng.randf_range(0.8, 1.5), 2.3)
		_touch(rally, team, receiver, "receive", from, pass_to)

		var attacker: int = _pick(lineup.filter(func(p): return p != setter and p != LIBERO))
		var spot := lineup.find(attacker)
		var hit := court(team, SPOTS[spot].x, 3.6 if spot in BACK_ROW else 0.8, 2.9)
		_touch(rally, team, setter, "set", pass_to, hit)

		# front-row blockers, nearest to the attack first
		var front := [rally.lineup[other][1], rally.lineup[other][2]]
		if hit.x * side(other) < 0:
			front.reverse()
		var blockers := front.slice(0, _roll("blockers"))
		var attack: String = _roll("attack")
		var right := hit.x * side(other)  # the attack's x as the defenders see it
		match attack:
			"net":
				to = court(team, hit.x * side(team), 0.05, 1.6)
			"out":
				to = _out(other)
			"blocked":
				to = court(other, right, 0.15, 2.75)
			"dug":
				to = court(other, rng.randf_range(-3.5, 3.5), rng.randf_range(3.5, 8.0), 0.8)
			"kill":
				to = _floor(other, 3.0, 8.5)
		_touch(rally, team, attacker, "attack", hit, to, blockers)

		match attack:
			"net":
				_end(rally, other, "Attack into net")
				return
			"out":
				_end(rally, other, "Attack out")
				return
			"kill":
				_end(rally, team, "Attack landed")
				return
			"dug":  # blockers are at the net, so someone else digs
				receiver = _pick(rally.lineup[other].filter(func(p): return p not in blockers))
			"blocked":
				from = to
				var block: String = _roll("block")
				match block:
					"kill":
						to = court(team, hit.x * side(team), rng.randf_range(0.8, 2.5), 0.1)
					"out":
						to = court(other, signf(right) * rng.randf_range(4.9, 5.6), rng.randf_range(1.0, 5.0), 0.1)
					"touch":
						to = court(other, rng.randf_range(-3.5, 3.5), rng.randf_range(3.0, 7.0), 0.8)
				_touch(rally, other, blockers[0], "block", from, to)
				if block != "touch":
					_end(rally, other if block == "kill" else team, "Blocked" if block == "kill" else "Block out")
					return
				receiver = _pick(rally.lineup[other])  # the blocker may play it again
		team = other


func _touch(rally: Dictionary, team: int, player: int, action: String, at: Vector3, to: Vector3,
		blockers := []) -> void:
	rally.events.append({"team": team, "player": player, "action": action, "at": at, "to": to,
			"blockers": blockers})


func _end(rally: Dictionary, team: int, reason: String) -> void:
	rally.winner = team
	rally.reason = reason


func _roll(what: String) -> Variant:
	var table: Dictionary = ODDS[what]
	return table.keys()[rng.rand_weighted(PackedFloat32Array(table.values()))]


func _pick(from: Array) -> Variant:
	return from[rng.randi_range(0, from.size() - 1)]


func _floor(team: int, near: float, far: float) -> Vector3:
	return court(team, rng.randf_range(-4.0, 4.0), rng.randf_range(near, far), 0.1)


func _out(team: int) -> Vector3:
	if rng.randf() < 0.5:  # long
		return court(team, rng.randf_range(-4.0, 4.0), rng.randf_range(9.5, 10.5), 0.1)
	var wide := rng.randf_range(4.8, 5.0) * (1 if rng.randf() < 0.5 else -1)
	return court(team, wide, rng.randf_range(3.0, 8.0), 0.1)
