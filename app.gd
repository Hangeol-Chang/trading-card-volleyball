# The app: the lobby, the team screens and the match they start.
extends Node

const Match := preload("res://main.tscn")
const Screen := preload("res://main.gd")  # for the card colours
const Rules := preload("res://match.gd")
const Team := preload("res://team.gd")
const I18n := preload("res://i18n.gd")
const MUSIC := [preload("res://sounds/bgm-3.wav"), preload("res://sounds/bgm-4.wav")]
const NAMES: Array[String] = ["KANG TAEO", "SEO YUJIN", "BAEK DOHA", "HAN JIWOO", "YOON SORA",
		"NAM HARU", "MOON RIO", "CHOI BOM"]  # in Team.ROLES order
const AXES: Array[String] = ["CONTROL", "POWER", "AGILITY", "BALANCE", "STAMINA", "JUMP"]  # clockwise from the top
const FIGURE := Rect2(15, 14, 19, 30)  # the standing player, seen from the front, on a team sheet
const POSITIONS: Array[String] = ["RIGHT BACK", "RIGHT FRONT", "LEFT FRONT", "LEFT BACK"]
const ROLE_NAMES := {"MB": "MIDDLE BLOCKER", "S": "SETTER", "OH": "OUTSIDE HITTER", "L": "LIBERO"}
const SCREENS := {"deck": "DECK EDIT", "placement": "PLACEMENT", "players": "PLAYERS",
		"player": "PLAYER"}  # "player" is opened from the placement screen
# the menu entries of the lobby, and the card colour of each
const MENU := {"deck": ["DECK\nEDIT", "set"], "placement": ["PLAYER\nPLACEMENT", "block"],
		"players": ["PLAYER\nMANAGEMENT", "attack"]}
const CARD_WIDTH := 290.0  # three in a row, inside the deck panel
const CHIP := Vector2(165, 270)  # four on the bench and one libero in a row
const ACCENT := Color("ff7a1a")
const MATCH_VIEW := Vector2i(1080, 2400)  # the picture of the match, which the placement court is cut from
# a locked card is greyed out
const GREY := """
shader_type canvas_item;

uniform float amount = 0.6;

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.299, 0.587, 0.114))), amount);
}
"""

var screen := "lobby"  # or a key of SCREENS, or "match"
var court: Node        # the match on screen
var page: Control      # the lobby or team screen on screen
var box: VBoxContainer # its rows
var toast: Label       # the broken deck rule, over the bottom of the screen
var save_path := "user://team.json"
var settings_path := "user://settings.cfg"
var settings := ConfigFile.new()
var music := AudioStreamPlayer.new()
var team: Team
var player := 0  # the one open on the player or management screen
var swap: Control      # the window that replaces an equipped card, over the page
var rows: Array = []   # the sideways rows of the page, top to bottom
var targets: Array = []  # [control, zone, id] of every player and area of the placement screen
var drop: Control      # the accepting target under the dragged player
var outline: Control   # draws round it
var broken := "" # the deck rule the last change would have broken


func _ready() -> void:
	get_tree().quit_on_go_back = false  # back leaves a team screen first
	I18n.install()
	settings.load(settings_path)  # none yet, or unreadable: the defaults
	I18n.use(I18n.pick(str(settings.get_value("app", "language", "")), OS.get_locale_language()))
	team = Team.load_from(save_path)
	AudioServer.set_bus_mute(0, not _sound_on())  # the master bus: music and effects together
	add_child(music)
	_play_music()
	show_screen("lobby")


func _notification(what: int) -> void:
	if what in [NOTIFICATION_DRAG_BEGIN, NOTIFICATION_DRAG_END]:
		_show_targets(get_viewport().gui_get_drag_data() if what == NOTIFICATION_DRAG_BEGIN else null)
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if swap:
		_close_swap()
	elif screen in SCREENS:
		show_screen(_back())
	else:
		get_tree().quit()


func _back() -> String:
	return "placement" if screen == "player" else "lobby"


func show_screen(to: String) -> void:
	screen = to
	swap = null  # goes with the page
	rows = []
	targets = []
	drop = null
	broken = ""
	if court:
		court.queue_free()
		court = null
	if page:
		remove_child(page)
		page.queue_free()
		page = null
	if to == "match":
		_play_music()
		court = Match.instantiate()
		team.apply(court.game)
		court.closed.connect(show_screen.bind("lobby"), CONNECT_DEFERRED)
		add_child(court)
		return
	_build_page()
	_fill()


# rebuilds the rows of the page, which keeps its scroll position
func _fill() -> void:
	var scrolled := rows.map(func(row): return row.scroll_horizontal)
	rows = []
	targets = []
	drop = null
	for row in box.get_children():
		box.remove_child(row)
		row.queue_free()
	toast.text = broken
	toast.visible = broken != ""
	if screen == "lobby":
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		var title := _title("TRADING CARD\nVOLLEYBALL", 102)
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
		var languages := _grid(I18n.LOCALES.size())
		for code: String in I18n.LOCALES:
			var language := _button(I18n.LOCALES[code], _set_language.bind(code), languages)
			language.toggle_mode = true
			language.button_pressed = code == TranslationServer.get_locale()
		_button("SOUND ON" if _sound_on() else "SOUND OFF", _toggle_sound)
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
	_button("BACK", show_screen.bind(_back())).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title(SCREENS[screen], 78)
	if screen == "placement":
		_fill_placement()
	elif screen == "players":
		_fill_players()
	elif screen == "player":
		_fill_player()
	else:
		_fill_deck()
	for i in mini(scrolled.size(), rows.size()):  # once the row has its width
		var row: ScrollContainer = rows[i]
		row.sort_children.connect(func(): row.scroll_horizontal = scrolled[i], CONNECT_ONE_SHOT)


func _set_language(code: String) -> void:
	I18n.use(code)
	_keep("language", code)
	_fill()


func _play_music() -> void:
	music.stream = MUSIC.pick_random()
	music.play()


func _sound_on() -> bool:
	return str(settings.get_value("app", "sound", true)) != "false"


func _toggle_sound() -> void:
	var on := not _sound_on()
	AudioServer.set_bus_mute(0, not on)
	_keep("sound", on)
	_fill()


func _keep(key: String, value: Variant) -> void:
	settings.set_value("app", key, value)
	var error := settings.save(settings_path)
	if error:
		push_warning("settings save: %s" % error_string(error))


func _fill_placement() -> void:
	_fill_court()
	_button("ROT", _change.bind(team.turn))
	var zones := HBoxContainer.new()
	zones.add_theme_constant_override("separation", 24)
	box.add_child(zones)
	var area := _zone("LIBERO", "libero", ACCENT, zones)
	var bench := _zone("BENCH", "bench", Screen.INK, zones)
	bench.get_parent().get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in range(Team.BENCH, NAMES.size()) + range(Team.BENCH - 1):  # the substitutes first
		if id not in team.squad:
			_chip(id, "bench", bench)
	if team.libero:
		_chip(Rules.LIBERO, "libero", area)
	else:
		_chip(Rules.LIBERO, "bench", bench)
		var empty := _text("EMPTY", 33, area)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size = CHIP
	_text("Drag to change places. Tap to see the player.", 33)


# the near half of the match's court, seen by its camera, with the starting line-up on it
func _fill_court() -> void:
	var holder := Control.new()
	box.add_child(holder)
	var view := Control.new()  # as wide as the match, so over the margins of the page
	view.clip_contents = true
	view.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_child(view)
	var window := SubViewportContainer.new()
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(window)
	var world := SubViewport.new()
	world.size = MATCH_VIEW
	world.own_world_3d = true
	window.add_child(world)
	var camera := Screen.menu_court(world)
	var top := camera.unproject_position(Vector3(0, 3.2, 0)).y  # just over the net
	var height := camera.unproject_position(Vector3(0, 0, 9.5)).y - top  # just behind the end line
	window.position.y = -top
	holder.custom_minimum_size.y = height
	view.set_anchors_preset(Control.PRESET_CENTER_TOP)
	view.offset_left = -MATCH_VIEW.x / 2.0
	view.offset_right = MATCH_VIEW.x / 2.0
	view.offset_bottom = height
	var spots := team.lineup().map(func(place): return team.squad[place])
	for spot: int in [1, 2, 0, 3]:  # the far row first, so the near one draws over it
		var at := Rules.court(0, Rules.SPOTS[spot].x, Rules.SPOTS[spot].y, 0)
		var feet := camera.unproject_position(at)
		var metre := camera.unproject_position(at + Vector3.RIGHT).x - feet.x  # pixels, at this depth
		_court_player(spots[spot], spot, feet - Vector2(0, top), Screen.PIXEL_SIZE * metre, view)


# a player on the court seen from behind, with the name and role under the feet; "scale" is screen
# pixels per sprite pixel
func _court_player(id: int, spot: int, feet: Vector2, scale: float, to: Node) -> void:
	var button := Button.new()
	button.accessibility_name = "%s, %s%s" % [tr(NAMES[id]), tr(POSITIONS[spot]), ", " + tr("SERVE 1st") if spot == 0 else ""]
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var size := FIGURE.size * scale
	button.position = feet - Vector2(150, size.y)
	button.size = Vector2(300, size.y + 150)
	button.pressed.connect(_show_player.bind(id), CONNECT_DEFERRED)
	to.add_child(button)
	var back := _picture(id)
	back.region.position.y += Screen.FRAME  # the sheet's second row
	var picture := _image(back, size, button)
	picture.position = Vector2(150 - size.x / 2, 0)
	picture.size = size
	var tags := VBoxContainer.new()
	tags.position.y = size.y
	tags.size.x = 300
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(tags)
	_tag("%s\n%s" % [tr(NAMES[id]), Team.ROLES[id]], Color(Screen.INK, 0.85), Color.WHITE, tags)
	if spot == 0:
		_tag("SERVE 1st", Color("ffd23f"), Screen.INK, tags)
	_draggable(button, "court", id)
	for part: CanvasItem in button.find_children("*", "CanvasItem", true, false):
		part.use_parent_material = true
	targets.append([button, "court", id])


func _tag(text: String, fill: Color, color: Color, to: Node) -> void:
	var tag := _text(text, 30, to)
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tag.add_theme_color_override("font_color", color)
	tag.add_theme_stylebox_override("normal", _box_style(fill, fill, 0, 12, 6))


# a framed, labelled place off the court; returns the row for its players
func _zone(title: String, zone: String, edge: Color, to: Node) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box_style(Color(edge, 0.25), edge, 9, 30, 24))
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	to.add_child(panel)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(lines)
	var label := _text(title, 39, lines)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.use_parent_material = true  # not the players: each has its own
	lines.use_parent_material = true
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	lines.add_child(row)
	_draggable(panel, zone)
	targets.append([panel, zone, -1])
	return row


# a player off the court
func _chip(id: int, zone: String, to: Node) -> void:
	var chip := _button("%s\n%s" % [tr(NAMES[id]).get_slice(" ", 1), Team.ROLES[id]], _show_player.bind(id), to)
	chip.accessibility_name = tr(NAMES[id])
	chip.mouse_filter = Control.MOUSE_FILTER_STOP  # a drag here moves the player, not the page
	chip.icon = _picture(id)
	chip.expand_icon = true
	chip.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	chip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.custom_minimum_size = CHIP
	chip.add_theme_font_size_override("font_size", 30)
	_draggable(chip, zone, id)
	chip.set_meta("area", to.get_parent().get_parent())
	targets.append([chip, zone, id])


# While a player is dragged, the players and areas that refuse it lose their colour; null ends that.
func _show_targets(data: Variant) -> void:
	drop = null
	var grey := _grey() if data != null else null
	if grey:
		grey.set_shader_parameter("amount", 0.9)  # the dark kits show little colour to lose
	for target: Array in targets:
		target[0].material = grey if grey and not _accepts(data, target[1], target[2]) else null
	if outline:
		outline.queue_redraw()


func _grey() -> ShaderMaterial:
	var grey := ShaderMaterial.new()
	grey.shader = Shader.new()
	grey.shader.code = GREY
	return grey


# the input comes before the drag asks the control under it, so a pointer over nothing leaves no outline
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and outline:
		drop = null
		outline.queue_redraw()


# Drag and drop of players: "zone" is "court", "libero" or "bench", and "id" the player on the control,
# -1 for a zone itself. A drag carries [zone, id] of where it started.
func _draggable(control: Control, zone: String, id := -1) -> void:
	control.set_drag_forwarding(
			func(_at):
				if id < 0:
					return null
				var ghost := Control.new()
				var size := FIGURE.size * 7
				var picture := _image(_picture(id), size, ghost)
				picture.position = -size / 2
				picture.size = size
				control.set_drag_preview(ghost)
				return [zone, id],
			func(_at, data):
				var ok := _accepts(data, zone, id)
				if ok:  # a chip off the court stands for its area
					drop = control if zone == "court" else control.get_meta("area", control)
					outline.queue_redraw()
				return ok,
			func(_at, data): _drop.call_deferred(data, zone, id))  # deferred: it rebuilds the screen


# Court players move among themselves and make way for a bench player of their role; the libero moves
# between the libero area and the bench.
func _accepts(data: Variant, zone: String, id: int) -> bool:
	if not data is Array:
		return false
	match zone:
		"court":
			if data[0] == "bench":  # the libero's role is no court role
				return id >= 0 and Team.ROLES[data[1]] == Team.ROLES[id]
			return data[0] == "court" and data[1] != id
		"libero":
			return data == ["bench", Rules.LIBERO]
	return data == ["libero", Rules.LIBERO]


func _drop(data: Array, zone: String, id: int) -> void:
	if zone != "court":
		_change(func(): team.libero = zone == "libero")
	elif data[0] == "bench":
		_change(team.substitute.bind(data[1], id))
	else:
		_change(team.drag.bind(team.squad.find(data[1]), team.lineup().find(team.squad.find(id))))


func _show_player(id: int) -> void:
	player = id
	show_screen("player")


func _fill_players() -> void:
	var list := _row()
	for id in NAMES.size():
		var chip := _button(tr(NAMES[id]).get_slice(" ", 1), _open.bind(id), list)
		chip.accessibility_name = tr(NAMES[id])
		chip.toggle_mode = true
		chip.button_pressed = id == player
		chip.icon = _picture(id)
		chip.expand_icon = true
		chip.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		chip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chip.custom_minimum_size = Vector2(230, 260)
		chip.add_theme_font_size_override("font_size", 30)
	_fill_player()


# the panel of the open player and their equipped cards
func _fill_player() -> void:
	_fill_panel()
	for kind: String in team.hands[player]:  # the libero has none
		_text(tr("%s CARDS" % kind.to_upper()))
		var row := _grid(Team.HAND)
		for i in Team.HAND:
			_card(kind, team.hands[player][kind][i], _open_swap.bind(kind, i), row)
	if player == Rules.LIBERO:
		_text("The libero does not serve or attack.", 36)


# the picture on the left; name, role, body numbers and the stat hexagon on the right
func _fill_panel() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	_image(_picture(player), FIGURE.size * 15, row)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(facts)
	var stats := Team.stats(player)
	for line: Array in [[NAMES[player], 54], [ROLE_NAMES[Team.ROLES[player]], 36],
			[tr("HEIGHT %d cm · %d kg") % [stats.height, stats.weight], 33],
			[tr("SPIKE %d · BLOCK %d cm") % [stats.spike_reach, stats.block_reach], 33]]:
		_text(line[0], line[1], facts).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hexagon(hex_values(stats), facts)


func _image(texture: Texture2D, size: Vector2, to: Node) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to.add_child(picture)
	return picture


func _picture(id: int) -> AtlasTexture:
	var picture := AtlasTexture.new()
	picture.atlas = Screen.SHEETS[0][int(id == Rules.LIBERO)]
	picture.region = FIGURE
	return picture


# the stats on the axes of AXES; jump is the spike reach, 280..360 cm as 0..100
static func hex_values(stats: Dictionary) -> Array:
	var jump := clampi(roundi(remap(stats.spike_reach, 280, 360, 0, 100)), 0, 100)
	return [stats.control, stats.power, stats.agility, stats.balance, stats.stamina, jump]


func _hexagon(values: Array, to: Node) -> void:
	var graph := Control.new()
	graph.custom_minimum_size.y = 520
	graph.mouse_filter = Control.MOUSE_FILTER_PASS
	graph.accessibility_name = ", ".join(range(AXES.size()).map(func(i): return "%s %d" % [tr(AXES[i]), values[i]]))
	graph.draw.connect(func():
		var centre := graph.size / 2
		var radius := minf(graph.size.x * 0.29, graph.size.y * 0.31)  # leaves room for the labels
		var ring := func(shares: Array) -> PackedVector2Array:
			return PackedVector2Array(range(AXES.size()).map(
					func(i): return centre + Vector2.UP.rotated(TAU * i / AXES.size()) * radius * shares[i]))
		for share: float in [1.0 / 3, 2.0 / 3, 1.0]:
			var web: PackedVector2Array = ring.call(range(AXES.size()).map(func(_i): return share))
			web.append(web[0])
			graph.draw_polyline(web, Color(Screen.INK, 0.3), 3)
		var shape: PackedVector2Array = ring.call(values.map(func(v): return maxf(v, 1) / 100.0))
		graph.draw_colored_polygon(shape, Color(ACCENT, 0.6))
		shape.append(shape[0])
		graph.draw_polyline(shape, Screen.INK, 6)
		var font := graph.get_theme_default_font()
		var spots: PackedVector2Array = ring.call(range(AXES.size()).map(func(_i): return 1.4))
		for i in AXES.size():
			for line: Array in [[tr(AXES[i]), -4], ["%d" % values[i], 30]]:
				graph.draw_string(font, spots[i] + Vector2(-100, line[1]), line[0], HORIZONTAL_ALIGNMENT_CENTER,
						200, Screen.fit(font, line[0], 30, 200), Screen.INK))
	to.add_child(graph)


func _open(id: int) -> void:
	player = id
	_fill()


# a window over the page: the card, and below a two-way arrow the cards that can replace it
func _open_swap(kind: String, slot: int) -> void:
	_close_swap()
	swap = Control.new()
	swap.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_child(swap)
	var outside := Button.new()
	outside.accessibility_name = tr("CLOSE")
	outside.set_anchors_preset(Control.PRESET_FULL_RECT)
	for state in ["normal", "hover", "pressed"]:
		var dim := StyleBoxFlat.new()
		dim.bg_color = Color(0, 0, 0, 0.6)
		outside.add_theme_stylebox_override(state, dim)
	outside.pressed.connect(_close_swap, CONNECT_DEFERRED)
	swap.add_child(outside)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box_style(page.color, Screen.INK, 9, 30, 24))
	panel.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE, Control.PRESET_MODE_MINSIZE, 40)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	swap.add_child(panel)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 24)
	panel.add_child(lines)
	var card := _card(kind, team.hands[player][kind][slot], func(): pass, lines)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var arrow := Control.new()  # drawn: the font has no two-way arrow
	arrow.custom_minimum_size.y = 120
	arrow.draw.connect(func():
		var x := arrow.size.x / 2
		for end: Array in [[x - 30, 10.0, 1], [x + 30, 110.0, -1]]:
			arrow.draw_line(Vector2(end[0], 10), Vector2(end[0], 110), Screen.INK, 12)
			arrow.draw_colored_polygon(PackedVector2Array([Vector2(end[0], end[1]),
					Vector2(end[0] - 26, end[1] + end[2] * 34), Vector2(end[0] + 26, end[1] + end[2] * 34)]), Screen.INK))
	lines.add_child(arrow)
	var others := _row(lines)
	for other: String in (Rules.SERVE_ODDS if kind == "serve" else Rules.ATTACK_ODDS):
		if other not in team.hands[player][kind]:
			_card(kind, other, _equip.bind(kind, slot, other), others)


func _close_swap() -> void:
	if not swap:
		return
	rows = rows.filter(func(row): return not swap.is_ancestor_of(row))
	swap.get_parent().remove_child(swap)
	swap.queue_free()
	swap = null


func _equip(kind: String, slot: int, card: String) -> void:
	_close_swap()
	_change(team.equip.bind(player, kind, slot, card))


func _fill_deck() -> void:
	for kind: String in Rules.DECK_POOL:
		var header := HBoxContainer.new()
		box.add_child(header)
		var chip := _text(tr("MY %s" % kind.to_upper()), 39, header)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF
		chip.add_theme_color_override("font_color", Screen.KIND_COLOURS[kind])
		chip.add_theme_stylebox_override("normal", _box_style(Color.WHITE, Color.WHITE, 0, 0, 12))
		var count := _text(tr("%d/%d (min %d)") % [team.deck[kind].size(), Team.DECK_MAX, Team.DECK_MIN], 39, header)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var slots := _row()
		for card: String in team.deck[kind]:
			_deck_card(kind, card, slots)
		for i in Team.DECK_MAX - team.deck[kind].size():
			_empty_slot(slots)
		var others := _row()
		others.custom_minimum_size.y = Screen.CARD.y * (CARD_WIDTH / Screen.CARD.x)  # stays when empty
		for card: String in Rules.DECK_POOL[kind]:
			if card not in team.deck[kind]:
				_deck_card(kind, card, others)
	_text("SERVE RECEIVE 2/2", 39)
	var receive := _grid(3)
	var grey := _grey()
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


# a row that scrolls sideways when it is wider than the screen; returns what holds its items
func _row(to: Node = null) -> HBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.scroll_deadzone = get_tree().root.gui_drag_threshold  # a shaky tap stays a tap
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS  # a vertical drag scrolls the page
	(to if to else box).add_child(scroll)
	rows.append(scroll)
	var margin := MarginContainer.new()  # room for the badges and shadows, which the scroll would cut off
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	scroll.add_child(margin)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)
	return row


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
	scroll.scroll_deadzone = get_tree().root.gui_drag_threshold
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
	outline = Control.new()
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.set_anchors_preset(Control.PRESET_FULL_RECT)
	outline.draw.connect(func():
		if drop:
			outline.draw_style_box(_box_style(Color.TRANSPARENT, Color.WHITE, 9, 36, 0), drop.get_global_rect().grow(12)))
	page.add_child(outline)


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


# a large heading, in the title font of the language, smaller if a line would not fit the page
func _title(text: String, size: int) -> Label:
	var label := _text(text, size)
	var face := I18n.title_font(TranslationServer.get_locale())
	if face:
		label.add_theme_font_override("font", face)
		for line in tr(text).split("\n"):
			size = Screen.fit(face, line, size, MATCH_VIEW.x - 100)  # the page's margins, and the slant
		label.add_theme_font_size_override("font_size", size)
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
