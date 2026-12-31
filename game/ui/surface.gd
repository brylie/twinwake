# SPDX-License-Identifier: Apache-2.0
extends Control
## Small shared drawing and input vocabulary for the three full-screen views.
const Effects := preload("res://game/ui/effects.gd")
const Link := preload("res://game/net/link.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Art := preload("res://game/ui/art.gd")
const BG := Color("081222")
const PANEL := Color("101f34")
const FIELD := Color("172e47")
const EDGE := Color("2a425b")
const PAPER := Color("f6f4ea")
const MUTED := Color("9bb3c9")
const GOLD := Color("ffbf54")
const SEA := Color("57e3cd")
const RED := Color("ff8d78")
const SKY := Color("86cffe")

var build_version: String = ProjectSettings.get_setting("application/config/version")
var effects: Effects
var link: Link
var regions: Dictionary = {}
var pressed_id := ""
var focus_id := ""
var font: Font = ThemeDB.fallback_font
var heavy := FontVariation.new()
var clock := 0.0
var tip := ""


func _ready() -> void:
	if link.state.get("phase") == "flight":
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		size = Vector2(1280, 800)
		set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	heavy.base_font = font
	heavy.variation_embolden = 0.65
	clock = Time.get_ticks_msec() / 1000.0


static func toggle_fullscreen(window: Window) -> void:
	window.mode = Window.MODE_WINDOWED if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN] else Window.MODE_FULLSCREEN


func _process(delta: float) -> void:
	# Pose interpolation and camera damping use rendered time. This also
	# keeps playback smooth when capturing fixed-rate game frames.
	clock += delta
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if hit(get_local_mouse_position()) != "" else CURSOR_ARROW
	queue_redraw()


func begin(clear: bool = true) -> void:
	regions.clear()
	tip = ""
	if clear:
		draw_rect(Rect2(-position, get_parent_control().size), BG)


func box(rect: Rect2, color: Color, radius: int = 9, border: Color = Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border.a:
		style.set_border_width_all(1)
		style.border_color = border
	draw_style_box(style, rect)


func label(x: float, y: float, text: String, size_px: int = 16, color: Color = PAPER,
		bold: bool = false, width: float = -1, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(heavy if bold else font, Vector2(x, y), text, align, width, size_px, color)


func centered(rect: Rect2, text: String, px: int = 16, color: Color = PAPER, bold: bool = true) -> void:
	label(rect.position.x, rect.get_center().y + px * 0.34, text, px, color, bold, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func wrap_lines(copy: String, width: float, px: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var row := ""
	for word: String in copy.split(" "):
		var next := word if row=="" else row+" "+word
		if row!="" and font.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:
			lines.append(row)
			row = word
		else:
			row = next
	lines.append(row)
	return lines


func paragraph(x: float, y: float, width: float, copy: String, px: int = 16, tint: Color = PAPER, step: float = 22.0) -> float:
	for row in wrap_lines(copy,width,px):
		if row!="": label(x,y,row,px,tint)
		y += step
	return y


func line(x1: float, y1: float, x2: float, y2: float, color: Color = EDGE, thickness: float = 1.0) -> void:
	draw_line(Vector2(x1, y1), Vector2(x2, y2), color, thickness, true)


func hot(id: String, rect: Rect2, hint: String = "") -> bool:
	regions[id] = rect
	var hover := rect.has_point(get_local_mouse_position())
	if hover and hint != "":
		tip = hint
	return hover or focus_id == id


func button(id: String, rect: Rect2, text: String, accent: Color = FIELD,
		enabled: bool = true, px: int = 16, hint: String = "") -> void:
	if not enabled and hint != "" and rect.has_point(get_local_mouse_position()):
		tip = hint
	var hover := enabled and hot(id, rect, hint)
	var fill := accent if enabled else Color("14253a")
	var text_color := BG if accent.get_luminance() > 0.4 else PAPER
	if hover:
		fill = fill.lightened(0.13) if pressed_id != id else fill.darkened(0.14)
	var border := PAPER if hover else (EDGE if accent == FIELD else Color.TRANSPARENT)
	box(rect, fill, 8, border)
	centered(rect, text, px, text_color if enabled else Color("768ca1"))


func hit(pos: Vector2) -> String:
	var keys := regions.keys()
	for i in range(keys.size() - 1, -1, -1):
		if regions[keys[i]].has_point(pos):
			return keys[i]
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		focus_id = ""
		var target := hit(event.position)
		if event.pressed:
			pressed_id = target
		else:
			if pressed_id != "" and pressed_id == target:
				activate(target)
			pressed_id = ""
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_F8 and not event.echo:
		activate("audio")
	elif event.keycode == KEY_TAB and not regions.is_empty():
		var keys := regions.keys()
		focus_id = keys[posmod(keys.find(focus_id) + (-1 if event.shift_pressed else 1), keys.size())]
	elif event.keycode == KEY_ENTER and focus_id in regions:
		activate(focus_id)
	else:
		key(event.keycode, event.echo)
	get_viewport().set_input_as_handled()


func activate(id: String) -> void:
	if id == "audio":
		effects.toggle()
		effects.click()
	else:
		effects.click()
		press(id)


func sound_button(x: float, y: float) -> void:
	button("audio", Rect2(x, y, 122, 34), "Sound on" if effects.enabled else "Sound off", FIELD, true, 14, "Toggle local sound effects with F8.")


func press(_id: String) -> void:
	pass


func key(_code: Key, _echo: bool) -> void:
	pass


func header(page: String, title: String = "Twinwake", subtitle: String = "") -> void:
	var s := link.state
	Art.logo(self, Vector2(48, 39))
	if subtitle.is_empty():
		label(78, 48, title, 26, PAPER, true)
	else:
		label(78, 37, title, 21, PAPER, true)
		label(78, 57, subtitle, 12, SKY, true)
	line(232, 24, 232, 55)
	label(256, 46, page, 19, MUTED, true)
	button("campus",Rect2(461,19,161,41),"Campus    K",FIELD,true,15,"Mission control, technology, rover lab, life support and the host LAN address.")
	for i in range(2):
		var x := 660.0 + 157.0 * i
		var active: bool = i + 1 in s.crew
		var color := GOLD if i == 0 else SEA
		draw_circle(Vector2(x, 40), 5, color if active else EDGE, true, -1, true)
		var who := "Host" if i == 0 else "Guest"
		if i + 1 == link.seat:
			who += " · You"
		if not active:
			who = "Seat open"
		label(x + 13, 45, who, 15, color if active else MUTED, true)
	button("pass", Rect2(972, 19, 170, 41), "Pass pilot seat" if s.pilot == link.seat else "Crewmate pilots", FIELD, s.crew.size() == 2 and s.pilot == link.seat, 15)
	button("leave", Rect2(1154, 19, 98, 41), "Leave", FIELD, true, 15)
	line(28, 79, 1252, 79)


func footer(fallback: String) -> void:
	line(28, 750, 1252, 750)
	sound_button(956, 758)
	var recent := link.notice != "" and Time.get_ticks_msec() - link.notice_at < 4800
	label(31, 781, link.notice if recent else (tip if tip != "" else fallback), 15, GOLD if recent else MUTED, false, 910)
	var lunar: bool = link.state.get("lunar_start",false)
	var status := "Lunar save   ·   LAN %d" % Link.PROTOCOL if lunar else "v%s   ·   LAN %d" % [build_version, Link.PROTOCOL]
	label(1080, 781, status, 14, SEA if lunar else MUTED, lunar, 170, HORIZONTAL_ALIGNMENT_RIGHT)
