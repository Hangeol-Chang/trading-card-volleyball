# The app: the lobby, the team screens and the match they start.
extends Node

const Match := preload("res://main.tscn")
const Screen := preload("res://main.gd")  # for the card colours
const Rules := preload("res://match.gd")
const Team := preload("res://team.gd")
const PLAYERS: Array[String] = ["MB 1", "S", "MB 2", "OH", "L"]  # in Rules.ROLES order
const POSITIONS: Array[String] = ["RIGHT BACK", "RIGHT FRONT", "LEFT FRONT", "LEFT BACK"]
const ROLE_NAMES := {"MB": "MIDDLE BLOCKER", "S": "SETTER", "OH": "OUTSIDE HITTER", "L": "LIBERO"}
const SCREENS := {"deck": "DECK EDIT", "placement": "PLACEMENT", "players": "PLAYERS"}
# the menu entries of the lobby, and the card colour of each
const MENU := {"deck": ["DECK\nEDIT", "set"], "placement": ["PLAYER\nPLACEMENT", "block"],
		"players": ["PLAYER\nMANAGEMENT", "attack"]}
const CARD_WIDTH := 290.0  # three in a row, inside the deck panel
const ACCENT := Color("ff7a1a")
# a locked card is greyed out
const GREY := """
shader_type canvas_item;

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.299, 0.587, 0.114))), 0.6);
}
"""

var screen := "lobby"  # or a key of SCREENS, or "match"
var court: Node        # the match on screen
var page: Control      # the lobby or team screen on screen
var box: VBoxContainer # its rows
var toast: Label       # the broken deck rule, over the bottom of the screen
var save_path := "user://team.json"
var team: Team
var player := 0  # the one open on the management screen
var slot := []   # [kind, index] of the equipped card being replaced
var broken := "" # the deck rule the last change would have broken


func _ready() -> void:
	get_tree().quit_on_go_back = false  # back leaves a team screen first
	team = Team.load_from(save_path)
	show_screen("lobby")


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if screen in SCREENS:
		show_screen("lobby")
	else:
		get_tree().quit()


func show_screen(to: String) -> void:
	screen = to
	slot = []
	broken = ""
	if court:
		court.queue_free()
		court = null
	if page:
		remove_child(page)
		page.queue_free()
		page = null
	if to == "match":
		court = Match.instantiate()
		team.apply(court.game)
		court.closed.connect(show_screen.bind("lobby"), CONNECT_DEFERRED)
		add_child(court)
		return
	_build_page()
	_fill()


# rebuilds the rows of the page, which keeps its scroll position
func _fill() -> void:
	for row in box.get_children():
		box.remove_child(row)
		row.queue_free()
	toast.text = broken
	toast.visible = broken != ""
	if screen == "lobby":
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		var title := _text("TRADING CARD\nVOLLEYBALL", 102)
		title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
		title.add_theme_constant_override("shadow_offset_x", 6)
		title.add_theme_constant_override("shadow_offset_y", 6)
		_space(330)
		var start := _button("MATCH START", show_screen.bind("match"))
		start.custom_minimum_size.y = 180
		start.add_theme_font_size_override("font_size", 66)
		for state in ["normal", "hover"]:
			start.add_theme_stylebox_override(state, page.theme.get_stylebox("pressed", "Button"))
		var levels := _grid(Rules.LEVELS.size())
		for key: String in Rules.LEVELS:
			var level := _button(key.to_upper(), _change.bind(func(): team.level = key), levels)
			level.toggle_mode = true
			level.button_pressed = key == team.level
		_space(60)
		var entries := _grid(MENU.size())
		for key: String in MENU:
			var entry := _button(MENU[key][0], show_screen.bind(key), entries)
			entry.custom_minimum_size = Screen.CARD * (CARD_WIDTH / Screen.CARD.x)
			entry.add_theme_font_size_override("font_size", 34)
			for state in ["normal", "hover", "pressed"]:
				var face: StyleBoxFlat = page.theme.get_stylebox(state, "Button").duplicate()
				face.border_color = Screen.KIND_COLOURS[MENU[key][1]]
				face.set_border_width_all(12)
				entry.add_theme_stylebox_override(state, face)
		return
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_button("BACK", show_screen.bind("lobby")).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_text(SCREENS[screen], 78)
	if screen == "placement":
		_fill_placement()
	elif screen == "players":
		_fill_players()
	else:
		_fill_deck()


func _fill_placement() -> void:
	_text("NET")
	var grid := _grid(2)
	var spots := team.lineup()
	for spot: int in [2, 1, 3, 0]:  # as seen from behind the team
		var first := "\nSERVES FIRST" if spot == 0 else ""
		var cell := _button("%s\n%s%s" % [POSITIONS[spot], PLAYERS[spots[spot]], first],
				_change.bind(func(): team.setter = spot), grid)
		cell.custom_minimum_size.y = 260
	_text("Tap a position to put the setter there")
	_button("SWAP MIDDLE BLOCKERS", _change.bind(func(): team.swapped = not team.swapped))
	_button("LIBERO: %s" % ("ON" if team.libero else "OFF"), _change.bind(func(): team.libero = not team.libero))
	if team.libero:
		_text("The libero plays for a middle blocker in the back row")


func _fill_players() -> void:
	var list := _grid(5)
	for id in PLAYERS.size():
		var button := _button(PLAYERS[id], _open.bind(id), list)
		button.toggle_mode = true
		button.button_pressed = id == player
	var role: String = Rules.ROLES[player]
	_text(ROLE_NAMES[role], 64)
	var stats := _grid(2)
	for key: String in Rules.STATS[player]:
		var unit: String = {"height": " cm", "spike_reach": " cm", "block_reach": " cm", "weight": " kg"}.get(key, "")
		_text("%s  %d%s" % [key.to_upper().replace("_", " "), Rules.STATS[player][key], unit], 36, stats)
	for kind: String in team.hands[player]:  # the libero has none
		_text("%s CARDS" % kind.to_upper())
		var row := _grid(Team.HAND)
		for i in Team.HAND:
			var button := _card(kind, team.hands[player][kind][i], _pick_slot.bind([kind, i]), row)
			button.toggle_mode = true
			button.button_pressed = slot == [kind, i]
		if slot and slot[0] == kind:
			_text("Replace with")
			var others := _grid(Team.HAND)
			for card: String in (Rules.SERVE_ODDS if kind == "serve" else Rules.ATTACK_ODDS):
				if card not in team.hands[player][kind]:
					_card(kind, card, _equip.bind(card), others)


func _open(id: int) -> void:
	player = id
	slot = []
	_fill()


func _pick_slot(picked: Array) -> void:
	slot = [] if slot == picked else picked
	_fill()


func _equip(card: String) -> void:
	_change(func():
		team.equip(player, slot[0], slot[1], card)
		slot = [])


func _fill_deck() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box_style(Screen.CREAM, Screen.INK, 9, 30, 33))
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(panel)
	var mine := VBoxContainer.new()
	mine.add_theme_constant_override("separation", 24)
	panel.add_child(mine)
	for kind: String in Rules.DECK_POOL:
		var header := HBoxContainer.new()
		mine.add_child(header)
		var chip := _text("MY %s" % kind.to_upper(), 39, header)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF
		chip.add_theme_color_override("font_color", Screen.KIND_COLOURS[kind])
		chip.add_theme_stylebox_override("normal", _box_style(Color.WHITE, Color.WHITE, 0, 0, 12))
		var count := _text("%d/%d (min %d)" % [team.deck[kind].size(), Team.DECK_MAX, Team.DECK_MIN], 39, header)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var slots := _grid(3, mine)
		for card: String in team.deck[kind]:
			_deck_card(kind, card, slots)
		for i in Team.DECK_MAX - team.deck[kind].size():
			_empty_slot(slots)
	_text("COLLECTION - tap to add", 39)
	var collection := _grid(3)
	for kind: String in Rules.DECK_POOL:
		for card: String in Rules.DECK_POOL[kind]:
			if card not in team.deck[kind]:
				_deck_card(kind, card, collection)
	_text("SERVE RECEIVE 2/2", 39)
	var receive := _grid(3)
	var grey := ShaderMaterial.new()
	grey.shader = Shader.new()
	grey.shader.code = GREY
	for card: String in Rules.FORMATIONS:
		var locked := _card("receive", card, func(): pass, receive)
		locked.disabled = true
		locked.material = grey
	_space(120)  # the last row clears the rule shown at the bottom


func _deck_card(kind: String, card: String, to: Node) -> void:
	_card(kind, card, _change.bind(func(): broken = team.toggle(kind, card)), to)


func _empty_slot(to: Node) -> void:
	var slot_box := Control.new()
	slot_box.custom_minimum_size = Screen.CARD * (CARD_WIDTH / Screen.CARD.x)
	slot_box.mouse_filter = Control.MOUSE_FILTER_PASS
	slot_box.draw.connect(func():
		var faded := Color(Screen.INK, 0.45)
		var end := slot_box.size
		var corners := [Vector2.ZERO, Vector2(end.x, 0), end, Vector2(0, end.y)]
		for i in 4:
			slot_box.draw_dashed_line(corners[i], corners[(i + 1) % 4], faded, 6, 18)
		slot_box.draw_string(slot_box.get_theme_default_font(), Vector2(0, end.y / 2 + 20), "+",
				HORIZONTAL_ALIGNMENT_CENTER, end.x, 60, faded))
	to.add_child(slot_box)


# a card with the face it has in a match
func _card(kind: String, card: String, pressed: Callable, to: Node) -> Button:
	var button: Button = Screen.menu_face(kind, card, CARD_WIDTH)
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.pressed.connect(pressed, CONNECT_DEFERRED)
	to.add_child(button)
	return button


# every change of the setup is saved at once
func _change(change: Callable) -> void:
	change.call()
	team.save(save_path)
	_fill()


func _grid(columns: int, to: Node = null) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# full width even with few cards, so a short row starts at the left
	grid.custom_minimum_size.x = CARD_WIDTH * 3 + 48
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 30)
	(to if to else box).add_child(grid)
	return grid


func _space(height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	box.add_child(gap)


func _build_page() -> void:
	page = ColorRect.new()
	page.color = Color("c98a4b")  # the boards of a gym floor
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.theme = _theme()
	page.draw.connect(func():
		for x in range(132, int(page.size.x), 138):
			page.draw_rect(Rect2(x, 0, 6, page.size.y), Color("bd7f42")))
	add_child(page)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var margin := MarginContainer.new()  # inside the scroll, so a badge is never cut off at its edge
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	scroll.add_child(margin)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 30)
	margin.add_child(box)
	toast = _text("", 36, page)
	toast.add_theme_color_override("font_color", Color.WHITE)
	toast.add_theme_stylebox_override("normal", _box_style(Color("c62828"), Color("c62828"), 0, 24, 30))
	toast.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 40)
	toast.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _box_style(fill: Color, edge: Color, border: int, radius: int, padding: int) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = fill
	face.border_color = edge
	face.set_border_width_all(border)
	face.set_corner_radius_all(radius)
	face.set_content_margin_all(padding)
	return face


# the wooden gym style: cream faces with a dark frame and a drop shadow, orange when picked
func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 45
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill: Color = {"pressed": ACCENT, "hover_pressed": ACCENT, "disabled": Color("c9c6c0")}.get(state, Screen.CREAM)
		var face := _box_style(fill, Screen.INK, 9, 24, 24)
		face.shadow_color = Color(0, 0, 0, 0.4)
		face.shadow_size = 1
		face.shadow_offset = Vector2(0, 12)
		theme.set_stylebox(state, "Button", face)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
			"font_hover_pressed_color", "font_disabled_color"]:
		theme.set_color(color, "Button", Screen.INK)
	theme.set_color("font_color", "Label", Screen.INK)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	return theme


func _text(text: String, size := 44, to: Node = null) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", size)
	(to if to else box).add_child(label)
	return label


func _button(text: String, pressed: Callable, to: Node = null) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 140
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS  # a drag on a button still scrolls
	button.pressed.connect(pressed, CONNECT_DEFERRED)  # a press may rebuild the screen
	(to if to else box).add_child(button)
	return button
