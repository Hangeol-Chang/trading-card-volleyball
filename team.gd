# The player's saved setup: the starting line-up, who plays it, the libero, the equipped cards, the deck
# and the level of the opponent. A match sees only its five places (Rules.ROLES); the squad is filled into
# them from the eight players of the roster.
extends RefCounted

const Rules := preload("res://match.gd")
const DECK_MIN := 3
const DECK_MAX := 5
const HAND := 3
# the roster: the five of Rules.ROLES, then the bench
const ROLES: Array[String] = ["MB", "S", "MB", "OH", "L", "OH", "S", "MB"]
const BENCH_STATS := [  # as Rules.STATS, for the roster from BENCH on
	{"height": 187, "weight": 79, "control": 50, "spike_reach": 325, "block_reach": 310, "agility": 60,
			"power": 65, "balance": 50, "stamina": 55},
	{"height": 180, "weight": 72, "control": 70, "spike_reach": 305, "block_reach": 295, "agility": 60,
			"power": 35, "balance": 55, "stamina": 50},
	{"height": 193, "weight": 86, "control": 35, "spike_reach": 330, "block_reach": 320, "agility": 35,
			"power": 55, "balance": 40, "stamina": 55},
]
const BENCH := 5  # the first bench player of the roster

var setter := Rules.SETTER  # the setter's rotation index; 0 is position 1, which serves first
var swapped := false        # the middle blockers have changed places
var libero := true
var squad: Array = [0, 1, 2, 3]  # the roster player in each place of Rules.ROLES but the libero's
var hands: Array = default_hands()  # per roster player
var deck: Dictionary = default_deck()
var level := "normal"


static func default_deck() -> Dictionary:
	var cards: Dictionary = Rules.DECK_POOL.duplicate(true)
	cards.block.erase("soft_middle")  # six block cards, and a deck takes five
	return cards


# the bench starts with the cards of the starter of the same role
static func default_hands() -> Array:
	return (Rules.HANDS + [Rules.HANDS[3], Rules.HANDS[1], Rules.HANDS[0]]).duplicate(true)


static func stats(player: int) -> Dictionary:
	return Rules.STATS[player] if player < BENCH else BENCH_STATS[player - BENCH]


# Exchanges a bench player with a court player of the same role; anything else changes nothing.
func substitute(player: int, on_court: int) -> void:
	var place := squad.find(on_court)
	if place >= 0 and player != Rules.LIBERO and player not in squad and ROLES[player] == ROLES[on_court]:
		squad[place] = player


# the places at positions 1..4: the outside hitter diagonal to the setter, the middle blockers in between
func lineup() -> Array:
	var spots := [0, 0, 0, 0]
	spots[setter] = Rules.SETTER
	spots[(setter + 2) % 4] = 3
	spots[(setter + 1) % 4] = 0 if swapped else 2
	spots[(setter + 3) % 4] = 2 if swapped else 0
	return spots


# Turns the starting line-up; the default is one side-out of a match, which brings position 2 to serve.
func turn(steps := 3) -> void:
	setter = (setter + steps) % 4


# The court player of place "player", dragged onto position "to": the line-up turns so that they land
# there, but two middle blockers change places.
func drag(player: int, to: int) -> void:
	var spots := lineup()
	if Rules.ROLES[player] == "MB" and Rules.ROLES[spots[to]] == "MB":
		if spots[to] != player:
			swapped = not swapped
	else:
		turn((to - spots.find(player) + 4) % 4)


# Puts the player in an equipped slot; a card already equipped is refused.
func equip(player: int, kind: String, slot: int, card: String) -> void:
	if card not in hands[player][kind]:
		hands[player][kind][slot] = card


# Adds the card to the deck or takes it out. Returns the broken rule, "" if the deck changed.
func toggle(kind: String, card: String) -> String:
	var cards: Array = deck[kind]
	if card in cards:
		if cards.size() <= DECK_MIN:
			return tr("A deck needs at least %d %s cards") % [DECK_MIN, tr(kind)]
		cards.erase(card)
	elif cards.size() >= DECK_MAX:
		return tr("A deck holds at most %d %s cards") % [DECK_MAX, tr(kind)]
	else:
		cards.append(card)
	return ""


# gives a match this setup: the home team and the away team's level
func apply(game: Rules) -> void:
	game.lineup[0] = lineup()
	game.rotation[0] = lineup()
	game.libero[0] = libero
	for place in squad.size():
		game.stats[0][place] = stats(squad[place]).duplicate()
		game.hands[0][place] = hands[squad[place]].duplicate(true)
	game.hands[0][Rules.LIBERO] = {}
	game.decks[0] = deck.duplicate(true)
	game.level = level


func save(path: String) -> void:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		push_warning("team save: %s" % error_string(FileAccess.get_open_error()))
		return
	# "hands" holds the first five only, as before the bench, so that an older build still reads the team
	file.store_string(JSON.stringify({"setter": setter, "swapped": swapped, "libero": libero,
			"hands": hands.slice(0, BENCH), "bench": hands.slice(BENCH), "squad": squad, "deck": deck,
			"level": level}))
	file.close()
	var error := DirAccess.rename_absolute(path + ".tmp", path)  # a half-written save never replaces a good one
	if error:
		push_warning("team save: %s" % error_string(error))


# the saved setup, or the default one if the save is missing, unreadable or breaks a rule. The level is
# read on its own: a bad one does not cost the team, nor the other way round.
static func load_from(path: String) -> RefCounted:
	var team: RefCounted = new()
	var json := JSON.new()  # unlike JSON.parse_string, quiet about a broken file
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK:
		return team
	if json.data is Dictionary and json.data.get("level") in Rules.LEVELS:
		team.level = json.data.level
	if not _valid(json.data):
		return team
	var data: Dictionary = json.data
	team.setter = int(data.setter)
	team.swapped = data.swapped
	team.libero = data.libero
	team.hands = data.hands + data.get("bench", default_hands().slice(BENCH))
	team.squad = data.get("squad", team.squad).map(func(player): return int(player))
	team.deck = data.deck
	return team


static func _valid(data: Variant) -> bool:
	if not (data is Dictionary and data.get("setter") is float and data.get("swapped") is bool
			and data.get("libero") is bool and data.get("hands") is Array and data.get("deck") is Dictionary):
		return false
	if data.setter not in [0.0, 1.0, 2.0, 3.0] or data.hands.size() != BENCH:
		return false
	# a save from before the bench has neither "bench" nor "squad"
	var bench: Variant = data.get("bench", default_hands().slice(BENCH))
	if not (bench is Array and bench.size() == ROLES.size() - BENCH and _squad(data.get("squad", [0.0, 1.0, 2.0, 3.0]))):
		return false
	var hands_of: Array = data.hands + bench
	for player in ROLES.size():
		var hand: Variant = hands_of[player]
		if player == Rules.LIBERO:
			if not (hand is Dictionary and hand.is_empty()):
				return false
		elif not (hand is Dictionary and hand.size() == 2
				and _cards(hand.get("serve"), Rules.SERVE_ODDS.keys(), HAND, HAND)
				and _cards(hand.get("attack"), Rules.ATTACK_ODDS.keys(), HAND, HAND)):
			return false
	return data.deck.size() == Rules.DECK_POOL.size() and Rules.DECK_POOL.keys().all(
			func(kind): return _cards(data.deck.get(kind), Rules.DECK_POOL[kind], DECK_MIN, DECK_MAX))


# one player of its role in each place, and none twice: the two middle blocker places share a role
static func _squad(squad: Variant) -> bool:
	if not (squad is Array and squad.size() == 4):
		return false
	for place in 4:
		var player: Variant = squad[place]
		if not (player is float and player >= 0 and player < ROLES.size() and player == int(player)
				and ROLES[int(player)] == Rules.ROLES[place] and squad.count(player) == 1):
			return false
	return true


# "least" to "most" different cards, all from the pool
static func _cards(cards: Variant, pool: Array, least: int, most: int) -> bool:
	if not (cards is Array and cards.size() >= least and cards.size() <= most):
		return false
	var seen := {}
	for card: Variant in cards:
		if not (card is String and card in pool) or seen.has(card):
			return false
		seen[card] = true
	return true
