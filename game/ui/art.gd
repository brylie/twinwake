# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Original flat-shaded silhouettes, drawn in local coordinates.
const Assembly := preload("res://game/model/assembly.gd")
const SNOW := Color("f5f2e7")
const SILVER := Color("b1c9d6")
const SHADOW := Color("617f9a")
const INK := Color("12233a")
const GOLD := Color("ffbe52")
const CORAL := Color("ef694a")
const SEA := Color("4cdecd")


static func stars(c: CanvasItem, box: Rect2, count: int, seed_id: int = 414, clear: Rect2 = Rect2()) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id
	for i in range(count):
		var p := box.position + box.size * Vector2(rng.randf(), rng.randf())
		var strength := rng.randf()
		if clear.has_point(p):
			continue
		var tint := Color(Color("bfe2ff"), 0.18 + 0.7 * strength)
		if i % 36 == 0:
			c.draw_line(p - Vector2(4, 0), p + Vector2(4, 0), tint, 1.0, true)
			c.draw_line(p - Vector2(0, 4), p + Vector2(0, 4), tint, 1.0, true)
		c.draw_circle(p, 0.45 + strength * 0.95, tint, true, -1.0, true)


static func logo(c: CanvasItem, p: Vector2, scale: float = 1.0) -> void:
	c.draw_set_transform(p, -0.5, Vector2.ONE * scale)
	c.draw_arc(Vector2.ZERO, 16, -1.5, 3.2, 48, SEA, 2.7, true)
	c.draw_arc(Vector2.ZERO, 10, -1.5, 3.2, 48, GOLD, 2.7, true)
	c.draw_circle(Vector2(0, -16), 3.6, SNOW, true, -1, true)
	c.draw_colored_polygon(PackedVector2Array([Vector2(-20, 0), Vector2(-14, -15), Vector2(-8, 0), Vector2(-14, -3)]), GOLD)
	c.draw_set_transform(Vector2.ZERO)


static func moon(c: CanvasItem, p: Vector2, r: float) -> void:
	c.draw_circle(p, r, Color("b9b3d2"), true, -1.0, true)
	var shadow := PackedVector2Array()
	for i in range(65):
		var a := PI * i / 64.0 - 0.55
		shadow.append(p + r * Vector2(cos(a), sin(a)))
	for i in range(65):
		var a := PI * (64.0 - i) / 64.0
		shadow.append(p + r * Vector2(cos(a), 0.35 * sin(a)).rotated(-0.55))
	c.draw_colored_polygon(shadow, Color("726f99"))
	var spots := [Vector3(-0.47, -0.25, 0.22), Vector3(0.13, -0.62, 0.13),
		Vector3(0.27, 0.38, 0.23), Vector3(0.63, -0.22, 0.1),
		Vector3(-0.16, 0.28, 0.1), Vector3(-0.31, -0.55, 0.06),
		Vector3(-0.48, 0.6, 0.09), Vector3(0.56, 0.55, 0.07)]
	if r > 12:
		for spot: Vector3 in spots:
			var center := p + Vector2(spot.x, spot.y) * r
			c.draw_circle(center, r * spot.z, Color("29245344"), true, -1, true)
			c.draw_arc(center, r * spot.z, 0.5, 2.8, 24, Color("ffffff44"), maxf(1, r * 0.02), true)
	c.draw_arc(p, r, -3.2, -0.65, 68, Color("f6e8ed"), maxf(1.0, r * 0.04), true)


static func planet(c: CanvasItem, p: Vector2, r: float) -> void:
	for i in range(6, 0, -1):
		c.draw_circle(p, r * (1.0 + 0.018 * i), Color("57baef12"), true, -1.0, true)
	c.draw_circle(p, r, Color("2562a2"), true, -1, true)
	# Curved latitude bands, interrupted by drifting cloud banks.
	var rng := RandomNumberGenerator.new()
	rng.seed = 988
	for i in range(44):
		var y := (float(i) / 44.0) * 1.94 - 0.97
		var extent := sqrt(1.0 - y * y) * 0.96
		var left := rng.randf_range(-extent, extent * 0.25)
		var right := rng.randf_range(left + 0.04, extent)
		var points := PackedVector2Array()
		for j in range(21):
			var x := lerpf(left, right, j / 20.0)
			var dy := y + 0.08 * (1.0 - x * x - y * y)
			points.append(p + r * Vector2(x, dy).rotated(-0.27))
		var color := Color("75e4e575") if i % 3 else Color("def9ef9a")
		c.draw_polyline(points, color, maxf(1.0, r * rng.randf_range(0.009, 0.041)), true)
	c.draw_arc(p, r, -PI, -0.1, 150, Color("75e4ed"), maxf(1.3, r * 0.018), true)
	c.draw_arc(p, r * 1.012, -2.6, -0.7, 120, Color("e6ffff"), maxf(1.0, r * 0.006), true)


static func part(c: CanvasItem, kind: String, rect: Rect2, accent: Color = CORAL, profile: String="ogive") -> void:
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	var mid := x + w * 0.5
	var base := y + h
	if kind == "nose":
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in range(17):
			var f := i / 16.0
			var dx := Assembly.nose_radius(profile,f)*w*0.5
			left.append(Vector2(mid - dx, y + h * f))
			right.append(Vector2(mid + dx, y + h * f))
		left.append(Vector2(mid, base))
		right.append(Vector2(mid, base))
		c.draw_colored_polygon(left, accent)
		c.draw_colored_polygon(right, accent.darkened(0.28))
		c.draw_rect(Rect2(x, base - h * 0.1, w, h * 0.1), GOLD)
	elif kind == "command":
		c.draw_colored_polygon(PackedVector2Array([Vector2(x + w * 0.05, y), Vector2(x + w * 0.95, y),
			Vector2(x + w, base), Vector2(x, base)]), SNOW)
		c.draw_rect(Rect2(x + w * 0.76, y, w * 0.18, h), SILVER)
		c.draw_rect(Rect2(x, base - h * 0.14, w, h * 0.14), SHADOW)
		var window := Vector2(mid - w * 0.03, y + h * 0.43)
		c.draw_circle(window, w * 0.265, SHADOW, true, -1, true)
		c.draw_circle(window, w * 0.22, INK, true, -1, true)
		c.draw_circle(window, w * 0.165, Color("3096ad"), true, -1, true)
		c.draw_arc(window, w * 0.126, 3.4, 4.9, 15, Color("adf9ff"), maxf(1.0, w * 0.038), true)
	elif kind == "tank":
		c.draw_rect(rect, SNOW)
		c.draw_rect(Rect2(x, y, w * 0.10, h), SILVER)
		c.draw_rect(Rect2(x + w * 0.70, y, w * 0.3, h), SILVER)
		c.draw_rect(Rect2(x + w * 0.89, y, w * 0.11, h), SHADOW)
		c.draw_rect(Rect2(x + w * 0.16, y, w * 0.04, h), Color.WHITE)
		var band := minf(w * 0.13, h * 0.16)
		for dy: float in [0.0, h - band]:
			c.draw_rect(Rect2(x, y + dy, w, band), accent)
			c.draw_rect(Rect2(x + w * 0.70, y + dy, w * 0.3, band), Color("0d22442d"))
		if w > 26 and h > 32:
			var small := minf(h * 0.20, w * 0.22)
			c.draw_rect(Rect2(mid - small * 0.6, y + h * 0.5 - small * 0.5, small, small), INK)
			c.draw_rect(Rect2(mid - small * 0.4, y + h * 0.5 - small * 0.3, small * 0.6, small * 0.26), SEA)
	elif kind == "decoupler":
		c.draw_rect(rect, INK)
		for i in range(7):
			var dx := w / 7.0
			var start := x + dx * i
			c.draw_colored_polygon(PackedVector2Array([Vector2(start, base), Vector2(start + dx * 0.36, y),
				Vector2(start + dx * 0.94, y), Vector2(start + dx * 0.58, base)]), GOLD)
		c.draw_rect(Rect2(x, y, w, h * 0.16), SILVER)
		c.draw_rect(Rect2(x, base - h * 0.16, w, h * 0.16), SHADOW)
	else:
		c.draw_rect(Rect2(x, y, w, h * 0.26), SHADOW)
		c.draw_rect(Rect2(x + w * 0.1, y + h * 0.22, w * 0.8, h * 0.22), GOLD)
		c.draw_colored_polygon(PackedVector2Array([Vector2(x + w * 0.24, y + h * 0.4),
			Vector2(x + w * 0.76, y + h * 0.4), Vector2(x + w * 0.92, base), Vector2(x + w * 0.08, base)]), SHADOW)
		c.draw_rect(Rect2(x + w * 0.08, base - h * 0.15, w * 0.84, h * 0.15), SILVER)
		c.draw_rect(Rect2(x + w * 0.28, y + h * 0.42, w * 0.1, h * 0.42), SILVER)


static func equipment(c: CanvasItem, kind: String, p: Vector2) -> void:
	match kind:
		"radial":
			for x: float in [-7.0, 7.0]:
				part(c, "tank", Rect2(p + Vector2(x - 4.5, -6), Vector2(9, 15)))
				part(c, "nose", Rect2(p + Vector2(x - 4.5, -13), Vector2(9, 7)))
				part(c, "engine", Rect2(p + Vector2(x - 4.5, 9), Vector2(9, 4)))
			c.draw_rect(Rect2(p - Vector2(3, 4), Vector2(6, 8)), GOLD)
		"chute":
			for x: float in [-10.0, 0.0, 10.0]:
				c.draw_line(p + Vector2(x, -2), p + Vector2(0, 10), SILVER, 1.2, true)
			c.draw_arc(p + Vector2(0, -1), 9, PI, TAU, 30, CORAL, 4, true)
			c.draw_line(p + Vector2(-10, -2), p + Vector2(10, -2), SNOW, 2, true)
			c.draw_circle(p + Vector2(0, 9), 3, GOLD)
		"shield":
			c.draw_arc(p - Vector2(0, 16), 21, 1.0, 2.14, 24, CORAL, 5, true)
			c.draw_line(p + Vector2(-12, -3), p + Vector2(12, -3), SILVER, 4, true)
		"mapper":
			c.draw_arc(p + Vector2(0, -6), 11, 0.35, PI - 0.35, 18, SILVER, 3, true)
			c.draw_line(p + Vector2(0, -6), p + Vector2(0, 10), SEA, 2, true)
			c.draw_line(p + Vector2(-7, 11), p + Vector2(7, 11), SILVER, 2, true)
			c.draw_circle(p + Vector2(0, -8), 3, GOLD, true, -1, true)
		"gravity":
			c.draw_circle(p, 10, SILVER, false, 1.6, true)
			c.draw_circle(p, 5, SEA, true, -1.0, true)
			c.draw_arc(p, 13, -2.0, 0.4, 30, SEA, 1.5, true)
		"light":
			c.draw_circle(p, 6, GOLD, true, -1, true)
			for i in range(8):
				var r := Vector2.from_angle(i * PI / 4.0)
				c.draw_line(p + r * 8, p + r * 12, GOLD, 2, true)
		"radio":
			c.draw_arc(p+Vector2(-4,4),9,-PI*0.02,PI*0.52,24,SILVER,3,true)
			for i in [6,10]:
				c.draw_arc(p,i,-1.7,0.07,18,SEA,1.7,true)
			c.draw_line(p-Vector2(7,-7),p+Vector2(2,-2),SNOW,2.2,true)
			c.draw_circle(p+Vector2(2,-2),2,GOLD,true,-1,true)
		"solar":
			c.draw_rect(Rect2(p-Vector2(13,1),Vector2(26,2)),SILVER)
			for x: int in [-12,3]:
				c.draw_rect(Rect2(p+Vector2(x,-8),Vector2(9,16)),Color("3474ac"))
				for j in range(3):
					c.draw_line(p+Vector2(x,-5+j*5),p+Vector2(x+9,-5+j*5),SEA,1)
			c.draw_rect(Rect2(p-Vector2(2,4),Vector2(4,8)),GOLD)
		"bay":
			c.draw_rect(Rect2(p-Vector2(10,9),Vector2(20,18)),SILVER)
			c.draw_rect(Rect2(p-Vector2(7,7),Vector2(14,14)),INK)
			c.draw_rect(Rect2(p-Vector2(5,5),Vector2(10,10)),GOLD)
			c.draw_line(p+Vector2(0,-5),p+Vector2(0,5),SHADOW,2)
		"arm":
			c.draw_polyline(PackedVector2Array([p+Vector2(-9,9),p+Vector2(-4,-8),p+Vector2(8,-1)]),SNOW,4,true)
			c.draw_circle(p+Vector2(-4,-8),4,GOLD,true,-1,true)
			c.draw_arc(p+Vector2(8,3),4,2.5,6.8,20,SEA,2,true)
		"port":
			c.draw_circle(p,10,SILVER,false,3,true)
			c.draw_circle(p,5,SEA,false,1.5,true)
			for i in range(3):
				c.draw_circle(p+Vector2.from_angle(i*TAU/3.0)*10,2.3,GOLD,true,-1,true)
		"cabin":
			for x in [-6,6]:
				c.draw_circle(p+Vector2(x,-5),4.4,SNOW,true,-1,true)
				c.draw_rect(Rect2(p+Vector2(x-4,1),Vector2(8,8)),SEA)
		"lander":
			for i in [-1,1]:
				c.draw_line(p+Vector2(i*5,1),p+Vector2(i*11,10),SILVER,2,true)
				c.draw_line(p+Vector2(i*7,10),p+Vector2(i*14,10),GOLD,3,true)
			c.draw_circle(p+Vector2(0,-4),8,SNOW,true,-1,true)
			c.draw_rect(Rect2(p-Vector2(9,2),Vector2(18,7)),GOLD)
			c.draw_rect(Rect2(p-Vector2(5,9),Vector2(10,5)),INK)
