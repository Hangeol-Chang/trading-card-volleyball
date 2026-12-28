# The app: the lobby, the team screens and the match they start.
extends Node

const Match := preload("res://main.tscn")
const Screen := preload("res://main.gd")  # for the card colours
const SCREENS := {"deck": "DECK", "placement": "PLACEMENT", "players": "PLAYERS"}

var screen := "lobby"  # or a key of SCREENS, or "match"
var court: Node        # the match on screen
var page: Control      # the lobby or team screen on screen
var box: VBoxContainer # its rows


func _ready() -> void:
	get_tree().quit_on_go_back = false  # back leaves a team screen first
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
	if court:
		court.queue_free()
		court = null
	if page:
		remove_child(page)
		page.queue_free()
		page = null
	if to == "match":
		court = Match.instantiate()
		court.closed.connect(show_screen.bind("lobby"), CONNECT_DEFERRED)
		add_child(court)
		return
	_build_page()
	if to == "lobby":
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		_text("TRADING CARD\nVOLLEYBALL", 96)
		_button("MATCH START", show_screen.bind("match"))
		for key: String in ["deck", "placement", "players"]:
			_button({"deck": "DECK EDIT", "placement": "PLAYER PLACEMENT", "players": "PLAYER MANAGEMENT"}[key],
					show_screen.bind(key))
		return
	_button("BACK", show_screen.bind("lobby"))
	_text(SCREENS[to], 80)


func _build_page() -> void:
	page = ColorRect.new()
	page.color = Color("3d6b8c")
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.theme = _theme()
	add_child(page)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 40)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 24)
	scroll.add_child(box)


# plain controls in the look of the cards: cream faces, dark text and frame
func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 44
	for state in ["normal", "hover", "pressed", "disabled"]:
		var face := StyleBoxFlat.new()
		face.bg_color = {"pressed": Color("ffe9a8"), "disabled": Color("c9c6c0")}.get(state, Color("f4f2ee"))
		face.border_color = Screen.INK
		face.set_border_width_all(6)
		face.set_corner_radius_all(20)
		face.set_content_margin_all(20)
		theme.set_stylebox(state, "Button", face)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
			"font_hover_pressed_color", "font_disabled_color"]:
		theme.set_color(color, "Button", Screen.INK)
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
