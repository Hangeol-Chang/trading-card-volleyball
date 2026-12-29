# Volleyball rules and rally simulation. No rendering: a seed fixes the whole match.
# Team 0 is the near team (z > 0), team 1 the far team. Players are indices into ROLES.
extends RefCounted

const ROLES: Array[String] = ["MB", "S", "MB", "OH", "L"]
const SETTER := 1
const LIBERO := 4
const DIAGONAL := ["cross", "cut"]  # attacks across the court
const BACK_ROW := [0, 3]  # rotation indices of positions 1 and 4; 1 and 2 are the front row
const PULL_OFF := 3.2  # metres from the net a front-row spiker waits at, to run up from
const TARGET := 5
const SETS_TO_WIN := 2
# metres a player can cover while that ball is in the air
const REACH := {"serve": 11.0, "attack": 4.5, "block": 6.5}
# metres from the net of the receivers in [front row, back row], by the receive card
const FORMATIONS := {"forward": Vector2(PULL_OFF, 5.0), "back": Vector2(4.5, 7.5)}
# on a serve's ace and rough-pass chance: the card that matches its depth, and the one that does not
const RECEIVE_FITS := 0.7
const RECEIVE_MISSES := 1.4
# base spot of positions 1..4: metres to the team's own right, metres from the net
const SPOTS: Array[Vector2] = [Vector2(2.5, 6), Vector2(2.5, 2), Vector2(-2.5, 2), Vector2(-2.5, 6)]
# outcome odds as relative weights, first placeholders to tune by play. Landing spots are rolled in
# the ranges written where used.
const SERVE_ODDS := {
	"safe": {"net": 0.03, "out": 0.03, "ace": 0.03, "received": 0.91},
	"float": {"net": 0.07, "out": 0.07, "ace": 0.08, "received": 0.78},
	"power": {"net": 0.14, "out": 0.14, "ace": 0.18, "received": 0.54},
	"sky": {"net": 0.02, "out": 0.09, "ace": 0.05, "received": 0.84},
	"jump_float": {"net": 0.09, "out": 0.09, "ace": 0.12, "received": 0.70},
	"side_spin": {"net": 0.11, "out": 0.12, "ace": 0.13, "received": 0.64},
	"short": {"net": 0.12, "out": 0.02, "ace": 0.09, "received": 0.77},
}
const SERVE_LABELS := {"safe": "SAFE", "float": "FLOAT", "power": "POWER", "sky": "SKY",
		"jump_float": "JUMP FLOAT", "side_spin": "SIDE SPIN", "short": "SHORT"}
# "blocked" counts only against a block that guessed the attack's side, see attack_odds
# "out" is set so that attack out ends about 12% of rallies. Higher control lowers it: tune again
# when player stats can grow
const ATTACK_ODDS := {
	"cross": {"net": 0.05, "out": 0.068, "blocked": 0.25, "dug": 0.33, "kill": 0.30},
	"straight": {"net": 0.05, "out": 0.068, "blocked": 0.28, "dug": 0.31, "kill": 0.30},
	"feint": {"net": 0.02, "out": 0.014, "blocked": 0.07, "dug": 0.50, "kill": 0.30},
	"long": {"net": 0.02, "out": 0.054, "blocked": 0.06, "dug": 0.55, "kill": 0.25},
	"blockout": {"net": 0.06, "out": 0.150, "blocked": 0.45, "dug": 0.20, "kill": 0.14},
	"cut": {"net": 0.12, "out": 0.095, "blocked": 0.15, "dug": 0.24, "kill": 0.35},
	"roll": {"net": 0.02, "out": 0.027, "blocked": 0.10, "dug": 0.54, "kill": 0.30},
	"seam": {"net": 0.05, "out": 0.082, "blocked": 0.35, "dug": 0.18, "kill": 0.30},
}
# by the block's style: hands over the net stuff or miss, soft hands touch more and keep it in play
const BLOCK_ODDS := {
	"kill": {"kill": 0.55, "out": 0.30, "touch": 0.15},
	"soft": {"kill": 0.05, "out": 0.10, "touch": 0.85},
}
const BLOCKOUT_ODDS := {  # a block against a block-out attack
	"kill": {"kill": 0.25, "out": 0.65, "touch": 0.10},
	"soft": {"kill": 0.05, "out": 0.30, "touch": 0.65},
}
const ROUGH := {"serve": 0.3, "attack": 0.5, "block": 0.35}  # chance of a rough pass, by the ball received
const ATTACK_LABELS := {"cross": "CROSS", "straight": "STRAIGHT", "feint": "FEINT",
		"long": "LONG\nPUSH", "blockout": "BLOCK\nOUT", "cut": "CUT\nSHOT", "roll": "ROLL\nSHOT",
		"seam": "SEAM\nDRIVE"}
# the attacks each defence expects
const DEFENCES := {"cross": ["cross", "cut"], "straight": ["straight"], "feint": ["feint", "roll"],
		"deep": ["long", "seam"]}
const HAND := 0.54  # metres from a blocker's middle to a raised hand
const LANES := {"left": -2.5, "middle": 0.0, "right": 2.5}  # block directions, court x as on screen

# the away team's level: what it adds to each stat in SCALE, first placeholders to tune by play
const LEVELS := {"easy": -10, "normal": 0, "hard": 10}
# the chance a team wins the rally once its serve is received, to weigh one serve card against another
const SERVE_KEEPS := 0.47  # as measured over simulated matches

# fixed values of each player in ROLES order, before the level: height and reaches in cm, weight
# in kg, the rest 0..100. Height and weight change no result.
const STATS := [
	{"height": 195, "weight": 88, "control": 45, "spike_reach": 335, "block_reach": 325, "agility": 45,
			"power": 60, "balance": 45, "stamina": 50},
	{"height": 183, "weight": 75, "control": 85, "spike_reach": 315, "block_reach": 300, "agility": 65,
			"power": 40, "balance": 65, "stamina": 60},
	{"height": 198, "weight": 92, "control": 40, "spike_reach": 340, "block_reach": 330, "agility": 40,
			"power": 65, "balance": 40, "stamina": 45},
	{"height": 190, "weight": 82, "control": 55, "spike_reach": 330, "block_reach": 315, "agility": 55,
			"power": 75, "balance": 55, "stamina": 65},
	{"height": 175, "weight": 68, "control": 80, "spike_reach": 290, "block_reach": 280, "agility": 85,
			"power": 30, "balance": 80, "stamina": 70},
]
# [average, distance from it that counts in full] of the stats that change results
const SCALE := {"control": [55, 45], "spike_reach": [320, 30], "block_reach": [310, 30], "agility": [55, 45],
		"power": [55, 45], "balance": [55, 45], "stamina": [55, 45]}
const SWING := 0.2  # how much a stat that counts in full moves its odds; less than a right prediction does
const TIRED_AFTER := 16  # touches into a rally when stamina counts in full

# the 3 serve and 3 attack cards each player starts with, in ROLES order. The libero hits neither.
const HANDS := [
	{"serve": ["float", "jump_float", "short"], "attack": ["feint", "seam", "straight"]},
	{"serve": ["safe", "float", "sky"], "attack": ["feint", "long", "roll"]},
	{"serve": ["safe", "side_spin", "jump_float"], "attack": ["straight", "roll", "cut"]},
	{"serve": ["power", "side_spin", "jump_float"], "attack": ["cross", "straight", "blockout"]},
	{},
]

# the set, block and dig cards there are; a team is offered only those in its deck
const DECK_POOL := {"set": ["quick", "open", "back", "slide", "pipe"],
		"block": ["kill_left", "kill_middle", "kill_right", "soft_left", "soft_middle", "soft_right"],
		"dig": ["cross", "straight", "feint", "deep"]}

# a card of the player's team was applied; "by_player" is false for the game's own pick
signal decided(kind: String, card: String, by_player: bool)

# await chooser.call(kind, cards, pending, rally, fallback) -> index of the tapped card, or -1 for none;
# "fallback" is the card applied then.
# "pending" is the touch the decision leads up to. Only the near team asks.
var chooser := Callable()
var rng := RandomNumberGenerator.new()
var stats := [STATS.duplicate(true), STATS.duplicate(true)]  # per team, per player
var hands := [HANDS.duplicate(true), HANDS.duplicate(true)]  # per team, per player: the equipped cards
var decks := [DECK_POOL.duplicate(true), DECK_POOL.duplicate(true)]
var libero := [true, true]
var lineup := [[0, 1, 2, 3], [0, 1, 2, 3]]    # players at positions 1..4 when a set starts
var rotation := [[0, 1, 2, 3], [0, 1, 2, 3]]  # and now
var points := [0, 0]
var sets := [0, 0]
var server := 0  # serving team
var winner := -1
var seen := {}  # per card id, the home team's serve, set and attack picks of this match
# above easy the away team picks by the situation; its stats follow the level
var level := "normal":
	set(value):
		level = value
		stats[1] = STATS.duplicate(true)
		for p: Dictionary in stats[1]:
			for key: String in SCALE:
				p[key] += LEVELS[value]


static func side(team: int) -> float:
	return 1.0 if team == 0 else -1.0


# a point in a team's half, seen from that team facing the net
static func court(team: int, right: float, from_net: float, height: float) -> Vector3:
	return Vector3(side(team) * right, height, side(team) * from_net)


# where a player of the team taking a serve or passing stands: front-row spikers pull off the net. With
# a "formation" the receivers stand by that card. The setter does not receive and keeps their spot.
static func receive_spot(team: int, spot: int, player: int, formation := "") -> Vector3:
	var from_net: float = SPOTS[spot].y
	if player != SETTER:
		if formation:
			from_net = FORMATIONS[formation][int(spot in BACK_ROW)]
		elif not spot in BACK_ROW:
			from_net = PULL_OFF
	return court(team, SPOTS[spot].x, from_net, 0)


# forward is for a short serve, back for every other one
static func receive_factor(serve: String, formation: String) -> float:
	return RECEIVE_FITS if (formation == "forward") == (serve == "short") else RECEIVE_MISSES


# where the i-th blocker (nearest the attack first) jumps, against an attack hit at x "hit_x"
static func block_spot(team: int, hit_x: float, i: int) -> Vector3:
	return Vector3(hit_x - (signf(hit_x) if hit_x != 0 else 1.0) * 1.2 * i, 0, side(team) * 0.45)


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
	rotation = lineup.duplicate(true)
	server = (sets[0] + sets[1]) % 2  # near team serves sets 1 and 3, far team set 2


# Simulates one rally, scores it and returns it for playback; {} once the match is over.
# Each event is one touch of the ball: it leaves "at" and travels to "to".
func play_rally() -> Dictionary:
	if winner >= 0:
		return {}
	var rally := {"events": [], "serving": server, "lineup": [on_court(0), on_court(1)]}
	await _simulate(rally)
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
	var serves: Array = hands[team][server_id].serve.map(func(id): return {"id": id, "label": SERVE_LABELS[id] + "\nSERVE"})
	var serve_card: Dictionary = await _decide(rally, team, "serve", serves,
			{"team": team, "player": server_id, "action": "serve", "at": from}, func(c):
				var o := serve_odds(c.id, stats[team][server_id])
				return (o.ace + SERVE_KEEPS * o.received) / _total(o))
	# the receivers choose before they see where the serve goes
	var formation: String = (await _decide(rally, other, "receive",
			FORMATIONS.keys().map(func(id): return {"id": id, "label": id.to_upper() + "\nRECEIVE"}),
			{"team": team, "player": server_id, "action": "serve", "at": from}, func(c):
				# against any of the server's cards, not the one picked
				return -hands[team][server_id].serve.reduce(func(sum, id):
					return sum + SERVE_ODDS[id].ace * receive_factor(id, c.id), 0.0), func(c):
				return _times(hands[team][server_id].serve.filter(
						func(id): return receive_factor(id, c.id) == RECEIVE_FITS)))).id
	var fit := receive_factor(serve_card.id, formation)
	var odds_of_serve := serve_odds(serve_card.id, stats[team][server_id])
	odds_of_serve.ace *= fit
	var serve: String = _roll(odds_of_serve)
	var to: Vector3
	match serve:
		"net":
			to = court(team, rng.randf_range(-3, 3), 0.05, 1.6)
		"out":
			to = _out(other)
		"ace":
			to = _floor(other, 0.8, 2.5) if serve_card.id == "short" else _floor(other, 3.0, 8.5)
		"received":
			var depth := rng.randf_range(1.0, 2.5) if serve_card.id == "short" else rng.randf_range(3.0, 7.5)
			to = court(other, rng.randf_range(-3.5, 3.5), depth, 0.8)
	_touch(rally, team, server_id, "serve", from, to, {"card": serve_card.id, "formation": formation})
	if serve != "received":
		_end(rally, team if serve == "ace" else other,
				{"net": "Serve into net", "out": "Serve out", "ace": "Serve ace"}[serve])
		return

	team = other
	var waiting := {}
	for spot in 4:
		var p: int = rally.lineup[team][spot]
		waiting[p] = receive_spot(team, spot, p, formation)
	var receiver := _receiver(team, rally.lineup[team], to, REACH.serve, [], 0.0, false, waiting)
	var incoming := "serve"
	while true:
		other = 1 - team
		var lineup_now: Array = rally.lineup[team]
		from = to
		var setter := SETTER
		if receiver == SETTER:
			setter = _pick(lineup_now.filter(func(p): return p != SETTER and p != LIBERO))
		var chance := rough_chance(incoming, stats[team][receiver], rally.events.size())
		if incoming == "serve":
			chance *= fit
		var passed := "rough" if rng.randf() < chance else "A"
		var pass_to := court(team, rng.randf_range(0.0, 1.5), rng.randf_range(0.8, 1.5), 2.3)
		if passed == "rough":
			pass_to = court(team, rng.randf_range(-2.0, 2.0), rng.randf_range(2.0, 3.2), 2.3)
		_touch(rally, team, receiver, "receive", from, pass_to,
				{"pass": passed, "formation": formation if incoming == "serve" else ""})

		var setting := {"team": team, "player": setter, "action": "set", "at": pass_to}
		# the defence commits to a block before it sees the set
		var likely := set_cards(lineup_now, setter, passed, null, decks[team].set, true)  # not the sets offered
		var at_lane := func(l): return likely.filter(func(s): return lane(side(team) * s.x) == l)  # where they go
		var block: Dictionary = await _decide(rally, other, "block", _block_cards(decks[other].block), setting, func(c):
				var o: Dictionary = BLOCK_ODDS[c.style]
				var stuff: float = (o.kill - o.out + o.touch * 0.5) * (1.5 if c.style == "soft" else 1.0)
				return at_lane.call(c.lane).reduce(func(sum, s): return sum + s.share, 0.0) * stuff * (
						1.5 if c.count == 2 else 1.0), func(c):
					return at_lane.call(c.lane).reduce(func(sum, s):
						return sum + s.share * _times([s.id] + attack_cards(hands[team][s.attacker].attack, s.id).map(
								func(a): return a.id)), 0.0))
		var chosen: Dictionary = await _decide(rally, team, "set", set_cards(lineup_now, setter, passed, rng, decks[team].set), setting,
				func(c):
					var ids := attack_cards(hands[team][c.attacker].attack, c.id)
					return ids.reduce(func(sum, a): return sum + _attack_value(a.id, team, c.attacker, rally), 0.0) / ids.size())
		var attacker: int = chosen.attacker
		var hit := court(team, chosen.x, chosen.depth, 2.9)
		_touch(rally, team, setter, "set", pass_to, hit, {"set": chosen.id})

		var guessed: bool = block.lane == lane(hit.x)
		var block_x: float = hit.x if guessed else LANES[block.lane]
		# front-row blockers, nearest to the block's spot first
		var front := [rally.lineup[other][1], rally.lineup[other][2]]
		if absf(court(other, SPOTS[2].x, 0, 0).x - block_x) < absf(court(other, SPOTS[1].x, 0, 0).x - block_x):
			front.reverse()
		var blockers := front.slice(0, block.count)
		var swing := {"team": team, "player": attacker, "action": "attack", "at": hit,
				"blockers": blockers, "block_x": block_x}
		var card: Dictionary = await _decide(rally, team, "attack",
				attack_cards(hands[team][attacker].attack, chosen.id), swing,
				func(c): return _attack_value(c.id, team, attacker, rally))
		var defence: Dictionary = await _decide(rally, other, "dig",
				_three(DEFENCES.keys().filter(func(d): return d in decks[other].dig)).map(func(d): return {"id": d, "label": "EXPECT\n" + d.to_upper(),
						"spots": _defence(other, rally.lineup[other], blockers, hit.x, d)}), swing, func(c):
					# how much of what the hitter can do the defence expects
					return attack_cards(hands[team][attacker].attack, chosen.id).reduce(func(sum, a):
						return sum + (ATTACK_ODDS[a.id].kill if a.id in DEFENCES[c.id] else 0.0), 0.0), func(c):
					return _times(attack_cards(hands[team][attacker].attack, chosen.id).map(func(a): return a.id).filter(
							func(a): return a in DEFENCES[c.id])))
		var spots: Dictionary = defence.spots

		var odds := attack_odds(card.id, guessed, blockers.size(), card.id in DEFENCES[defence.id], block.style)
		var attack: String = _roll(skill_odds(odds, stats[team][attacker], blockers.map(func(p): return stats[other][p]),
				rally.lineup[other].filter(func(p): return p not in blockers).map(func(p): return stats[other][p]),
				rally.events.size()))
		var right := hit.x * side(other)  # the attack's x as the defenders see it
		var aim := _aim(card.id, right)
		var diagonal: bool = card.id in DIAGONAL
		var aim_x := aim.x * side(other)
		match attack:
			"net":  # a diagonal ball has come part of the way across when it meets the net
				var at_net: float = (chosen.depth - 0.05) / (chosen.depth + aim.y)
				to = court(team, (lerpf(hit.x, aim_x, at_net) if diagonal else hit.x) * side(team), 0.05, 1.6)
			"out":
				to = _out(other)
				if diagonal or card.id == "straight":  # out on the side the card aims at
					var wide := absf(to.x) > 4.5
					to.x = absf(to.x if wide else aim_x) * signf(aim_x)
			"blocked":  # no further across than the blocker's inner hand
				to = court(other, (move_toward(hit.x, aim_x, HAND) if diagonal else hit.x) * side(other), 0.15, 2.75)
			"dug":
				to = court(other, aim.x, aim.y, 0.8)
			"kill":
				to = court(other, aim.x, aim.y, 0.1)
		_touch(rally, team, attacker, "attack", hit, to,
				{"blockers": blockers, "block_x": block_x, "defence": spots, "card": card.id})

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
				incoming = "attack"
				receiver = _receiver(other, rally.lineup[other], to, REACH.attack, blockers, block_x, true, spots)
			"blocked":
				from = to
				var result: String = _roll(block_odds((BLOCKOUT_ODDS if card.id == "blockout" else BLOCK_ODDS)[block.style],
						stats[other][blockers[0]]))
				match result:
					"kill":
						to = court(team, hit.x * side(team), rng.randf_range(0.8, 2.5), 0.1)
					"out":
						to = court(other, signf(right) * rng.randf_range(4.9, 5.6), rng.randf_range(1.0, 5.0), 0.1)
					"touch":
						to = court(other, rng.randf_range(-3.5, 3.5), rng.randf_range(3.0, 7.0), 0.8)
				_touch(rally, other, blockers[0], "block", from, to, {"style": block.style})
				if result != "touch":
					_end(rally, other if result == "kill" else team, "Blocked" if result == "kill" else "Block out")
					return
				# the blocker may play it again
				incoming = "block"
				receiver = _receiver(other, rally.lineup[other], to, REACH.block, blockers, block_x, false, spots)
		team = other


# Applies one of the cards: the player's tap for the near team, else a random one. The random pick is
# always rolled, so a seed and the same taps give the same match. Above easy the away team leans to the
# cards "value" rates higher; "value" must not read the other team's card of this touch. On hard it also
# leans to a card by the number of earlier home picks "answers" says it answers.
func _decide(rally: Dictionary, team: int, kind: String, cards: Array, pending: Dictionary,
		value: Callable, answers := Callable()) -> Dictionary:
	var fallback: int
	if team == 1 and level != "easy":
		var habits := cards.map(answers) if level == "hard" and answers.is_valid() else []
		fallback = _lean(cards.map(value), habits)
	else:
		fallback = rng.randi_range(0, cards.size() - 1)
	var tapped := -1
	if team == 0 and cards.size() > 1 and chooser.is_valid():
		tapped = await chooser.call(kind, cards, pending, rally, fallback)
	var card: Dictionary = cards[tapped if tapped >= 0 else fallback]
	if team == 0:
		decided.emit(kind, card.id, tapped >= 0)
	return card


# a random index; the better a value ranks, the likelier: 1, 4, 9 from worst to best, equal for equals.
# "habits" multiplies each by 1 plus its count.
func _lean(values: Array, habits := []) -> int:
	var weights := PackedFloat32Array(values.map(
			func(v): return pow(1 + values.filter(func(w): return w < v).size(), 2)))
	for i in habits.size():
		weights[i] *= 1 + habits[i]
	return rng.rand_weighted(weights)


# how often the home team has picked these cards. Only a touch already made is counted, so no pick is
# read before it is shown.
func _times(cards: Array) -> int:
	return cards.reduce(func(sum, id): return sum + seen.get(id, 0), 0)


# what an attack card is worth to the hitter, not knowing the block or the defence
func _attack_value(card: String, team: int, hitter: int, rally: Dictionary) -> float:
	var them: Array = rally.lineup[1 - team].map(func(p): return stats[1 - team][p])
	var odds := attack_odds(card, true, 1, false)
	odds.blocked /= LANES.size()  # the block has to guess the side
	odds = skill_odds(odds, stats[team][hitter], [them[1], them[2]], [them[0], them[3]], rally.events.size())
	var after: Dictionary = (BLOCKOUT_ODDS if card == "blockout" else BLOCK_ODDS).kill
	return (odds.kill - odds.net - odds.out + odds.blocked * (after.out - after.kill)) / _total(odds)


static func _total(odds: Dictionary) -> float:
	return odds.values().reduce(func(sum, v): return sum + v)


# one card per player who may attack: not the one setting, not the libero
# With "roll", an A pass may also turn a middle's quick into a slide and the left back's attack into a pipe.
# Only sets in the "deck" are offered; if none of them fits, every player gets their usual one.
# With "both", a player who may get either of two sets is listed once per set, with half a "share" each.
static func set_cards(lineup: Array, setter: int, passed: String, roll: RandomNumberGenerator = null,
		deck: Array = DECK_POOL.set, both := false) -> Array:
	var cards := []
	for spot in 4:
		var p: int = lineup[spot]
		if p == setter or p == LIBERO:
			continue
		var kind := "back" if spot in BACK_ROW else ("quick" if ROLES[p] == "MB" and passed == "A" else "open")
		var kinds := [kind]  # what this player can be set, the preferred one first
		if passed == "A" and (kind == "quick" or spot == 3):
			kinds = ["quick", "slide"] if kind == "quick" else ["back", "pipe"]
			if roll and roll.randf() < 0.5:
				kinds.reverse()
		kinds = kinds.filter(func(k): return k in deck)
		if kinds.is_empty():
			continue
		if not both:
			kinds = [kinds[0]]
		for k: String in kinds:
			var x: float = {"quick": SPOTS[spot].x * 0.4, "slide": 3.2, "pipe": 0.0}.get(k, SPOTS[spot].x)
			cards.append({"id": k, "attacker": p, "x": x, "share": 1.0 / kinds.size(),
					"depth": {"quick": 0.6, "slide": 0.6, "open": 0.8, "back": 3.6, "pipe": 3.6}[k],
					"label": "%s\n%s" % [k.to_upper(), ROLES[p]]})
	return cards if not cards.is_empty() else set_cards(lineup, setter, passed)


static func lane(x: float) -> String:
	return "left" if x < -1.5 else ("right" if x > 1.5 else "middle")


static func attack_odds(card: String, guessed: bool, blockers: int, read: bool, style := "kill") -> Dictionary:
	var odds: Dictionary = ATTACK_ODDS[card].duplicate()
	if style == "soft":
		odds.blocked *= 1.5
	if not guessed:
		odds.blocked = 0.0
	elif blockers == 2:
		odds.blocked *= 1.5
	if read:  # the defence expected this attack
		odds.dug *= 2.0
		odds.kill *= 0.4
	return odds


# the factor a stat puts on odds: 1 for an average player
static func skill(player: Dictionary, key: String) -> float:
	return 1.0 + SWING * clampf(float(player[key] - SCALE[key][0]) / SCALE[key][1], -1.0, 1.0)


# the factor on a player's mistakes late in a long rally
static func fatigue(player: Dictionary, touches: int) -> float:
	return 1.0 - (skill(player, "stamina") - 1.0) * minf(float(touches) / TIRED_AFTER, 1.0)


static func serve_odds(card: String, server: Dictionary) -> Dictionary:
	var odds: Dictionary = SERVE_ODDS[card].duplicate()
	odds.ace *= skill(server, "power")
	odds.net /= skill(server, "control")
	odds.out /= skill(server, "control")
	return odds


static func rough_chance(incoming: String, passer: Dictionary, touches: int) -> float:
	return ROUGH[incoming] * fatigue(passer, touches) / (skill(passer, "control") * skill(passer, "balance"))


# "odds" from attack_odds, moved by the stats of the hitter, the blockers and the other defenders
static func skill_odds(odds: Dictionary, hitter: Dictionary, blockers: Array, defenders: Array,
		touches: int) -> Dictionary:
	var moved := odds.duplicate()
	var wall: float = blockers.map(func(p): return skill(p, "block_reach")).max()
	var cover := 0.0
	for p: Dictionary in defenders:
		cover += skill(p, "agility") / defenders.size()
	var errors := fatigue(hitter, touches) / skill(hitter, "control")
	moved.net *= errors
	moved.out *= errors
	moved.blocked *= wall / skill(hitter, "spike_reach")
	moved.dug *= cover
	moved.kill *= skill(hitter, "power")
	return moved


static func block_odds(odds: Dictionary, blocker: Dictionary) -> Dictionary:
	var moved := odds.duplicate()
	moved.kill *= skill(blocker, "block_reach")
	return moved


# one card per direction the deck can block
func _block_cards(deck: Array) -> Array:
	var cards := []
	for d: String in LANES:
		var count := rng.randi_range(1, 2)
		var style: String = _pick(BLOCK_ODDS.keys())
		var styles := BLOCK_ODDS.keys().filter(func(s): return "%s_%s" % [s, d] in deck)
		if styles.is_empty():
			continue
		if style not in styles:
			style = styles[0]
		cards.append({"id": "%s_%s" % [style, d], "lane": d, "style": style, "count": count,
				"label": "%s BLOCK\n%s x%d" % [style.to_upper(), d.to_upper(), count]})
	return cards


# three of them at random, in their own order
func _three(from: Array) -> Array:
	var ids := from.duplicate()
	while ids.size() > 3:
		ids.remove_at(rng.randi_range(0, ids.size() - 1))
	return ids


# the equipped attacks that fit the set: a quick is too fast to turn cross or cut. A hand of 3 different
# cards always has one that fits.
static func attack_cards(hand: Array, set_kind: String) -> Array:
	var ids := hand.filter(func(id): return set_kind != "quick" or id not in ["cross", "cut"])
	return ids.map(func(id): return {"id": id, "label": ATTACK_LABELS[id]})


# where an attack comes down, as (the defenders' right, metres from the net); "right" is the hitter's x
func _aim(card: String, right: float) -> Vector2:
	var near := signf(right) if right != 0 else 1.0
	match card:
		"straight":
			return Vector2(right + rng.randf_range(-0.5, 0.5), rng.randf_range(3.5, 8.0))
		"cross":
			return Vector2(-near * rng.randf_range(2.0, 3.8), rng.randf_range(3.0, 7.0))
		"feint":
			return Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(1.0, 2.2))
		"long":
			return Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(7.0, 8.5))
		"cut":
			return Vector2(-near * rng.randf_range(3.0, 4.2), rng.randf_range(1.5, 3.0))
		"roll":
			return Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(3.0, 4.5))
		"seam":
			return Vector2(near * rng.randf_range(0.0, 1.5), rng.randf_range(6.0, 8.0))
	return Vector2(near * rng.randf_range(2.5, 3.8), rng.randf_range(3.0, 6.0))


# where the players who are not blocking stand for the attack, by what they expect
func _defence(team: int, lineup: Array, blockers: Array, hit_x: float, expect: String) -> Dictionary:
	var line := signf(hit_x * side(team)) if hit_x != 0 else 1.0
	var spots := {}
	for i in 4:
		if lineup[i] in blockers:
			continue
		var at := SPOTS[i]
		match expect:
			"straight":
				at.x += line * 1.2
			"cross":
				at.x -= line * 1.2
			"feint":
				at.y = maxf(at.y - 2.0, 1.5)
			"deep":
				at.y += 1.5
		spots[lineup[i]] = court(team, at.x, at.y, 0)
	return spots


# Who plays a ball coming down at "to": the nearest non-setter, counting from where the team stands
# when the ball is hit ("spots" for those who moved to defend or to receive a serve). The setter takes it only if no one else can get there. A dig leaves
# out the players who are blocking.
func _receiver(team: int, lineup: Array, to: Vector3, reach: float, blockers := [], hit_x := 0.0,
		dig := false, spots := {}) -> int:
	var gaps := {}
	for i in 4:
		var block := blockers.find(lineup[i])
		if dig and block >= 0:
			continue
		var at: Vector3 = spots.get(lineup[i], court(team, SPOTS[i].x, SPOTS[i].y, 0))
		if block >= 0:
			at = block_spot(team, hit_x, block)
		gaps[lineup[i]] = Vector2(at.x - to.x, at.z - to.z).length()
	var best := -1
	for p: int in gaps:
		if p != SETTER and (best < 0 or gaps[p] < gaps[best]):
			best = p
	if gaps[best] > reach and gaps.get(SETTER, INF) <= reach:
		return SETTER
	return best


func _touch(rally: Dictionary, team: int, player: int, action: String, at: Vector3, to: Vector3,
		extra := {}) -> void:
	var event := {"team": team, "player": player, "action": action, "at": at, "to": to, "blockers": []}
	event.merge(extra, true)
	rally.events.append(event)
	var card: String = extra.get("card", extra.get("set", ""))
	if team == 0 and card:
		seen[card] = seen.get(card, 0) + 1


func _end(rally: Dictionary, team: int, reason: String) -> void:
	rally.winner = team
	rally.reason = reason


func _roll(table: Dictionary) -> Variant:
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
