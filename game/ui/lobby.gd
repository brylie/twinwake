# SPDX-License-Identifier: Apache-2.0
extends "res://game/ui/surface.gd"

const Studio := preload("res://game/world/studio.gd")

var hero := Studio.new()
var ip := LineEdit.new()
var example := Assembly.starter()


func _ready() -> void:
	super()
	add_child(hero)
	hero.setup(Vector2i(418, 472), false)
	hero.show_design(example, example.parts.size())
	hero.camera.position = Vector3(0, 0, 34)
	hero.camera.look_at(Vector3.ZERO, Vector3.UP)
	ip.position = Vector2(100, 574)
	ip.size = Vector2(250, 50)
	ip.text = link.address if link.address.is_valid_ip_address() else "127.0.0.1"
	ip.placeholder_text = "Host IP address"
	ip.select_all_on_focus = true
	ip.add_theme_font_size_override("font_size", 18)
	ip.add_theme_color_override("font_color", PAPER)
	for state: String in ["normal", "focus", "read_only"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.set_border_width_all(1)
		style.border_color = SEA if state == "focus" else EDGE
		style.bg_color = PANEL
		style.content_margin_left = 16
		ip.add_theme_stylebox_override(state, style)
	ip.text_submitted.connect(func(_text: String) -> void: press("join"))
	add_child(ip)


func mode(id: String, y: float, title: String, note: String, hint: String) -> void:
	var enabled := link.seat==0
	var program := id=="host"
	button(id,Rect2(100,y,398,78),"",GOLD if program else FIELD,enabled,18,hint)
	var ink := (BG if program else PAPER) if enabled else MUTED
	label(121,y+32,title,20,ink,true)
	label(121,y+57,note,15,SEA if enabled and not program else ink)
	label(462,y+48,"›",28,ink,true)


func _draw() -> void:
	begin()
	Art.stars(self, Rect2(0, 0, 1280, 800), 250, 414, Rect2(75, 64, 465, 590))
	Art.planet(self, Vector2(1100, 1210), 693)
	# The flight path rises from the limb of Ardin to a distant moon.
	var points := PackedVector2Array()
	for i in range(161):
		var t := i / 160.0
		points.append(Vector2(610, 888).bezier_interpolate(Vector2(470, 546), Vector2(876, 60), Vector2(1115, 151), t))
	draw_polyline(points, Color("7ca6cb88"), 1.5, true)
	Art.moon(self, Vector2(1096, 148), 66)
	draw_arc(Vector2(1096, 148), 92, -0.5, 4.9, 100, Color("97b6d485"), 1.5, true)
	draw_circle(Vector2(1096, 56), 5, SEA, true, -1, true)
	label(1004, 275, "ORU   /   MOON", 14, MUTED, true)
	var pos := Vector2(765, 387 + sin(clock * 1.3) * 3)
	hero.craft.basis = Basis(Vector3.BACK, -0.62) * Basis(Vector3.RIGHT, 0.2) * Basis(Vector3.UP, clock * 0.3)
	hero.craft.fire(0.92, clock, 0.26)
	draw_texture_rect(hero.get_texture(), Rect2(pos - Vector2(209, 236), Vector2(418, 472)), false)
	Art.logo(self, Vector2(120, 110), 1.25)
	label(160, 117, "COOPERATIVE SPACE PROGRAM", 16, SEA, true)
	label(93, 229, "Twinwake", 84, PAPER, true)
	label(101, 287, "Build one rocket. Fly it together.", 24, PAPER, true)
	mode("host",331,"Host a program","Fly missions and unlock parts.","Start with one pod or continue your program. Play solo or invite a crewmate.")
	mode("free",421,"Free flight","Sandbox with all parts available.","Design and launch freely. Sandbox flights earn no mission awards.")
	line(100,524,498,524,EDGE)
	label(100,553,"JOIN A CREWMATE",14,MUTED,true)
	button("join", Rect2(362, 574, 136, 50), "Join" if link.seat == 0 else "Cancel", SEA, true, 18)
	label(100,657,"Use the host’s LAN address on the same network.",16,MUTED)
	if link.notice != "":
		label(100,689,link.notice,16,GOLD,true,610)
	elif tip!="":
		paragraph(100,686,410,tip,14,SEA,19)
	sound_button(376, 728)
	label(100, 751, "v%s    /    Protocol %d" % [build_version, Link.PROTOCOL], 14, MUTED)


func press(id: String) -> void:
	if id in ["host","free"]:
		if link.host(Link.PORT, "*", "user://", false, id == "host"):
			link.show_campus = id=="host"
	elif id=="join" and link.seat == 0:
		link.join(ip.text)
	elif id=="join":
		link.stop("Connection canceled.")
