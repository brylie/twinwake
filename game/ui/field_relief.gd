# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## North-up shaded relief, sampled from the same field as the wheels.
## Cache powers of two around Lark so moving the map never resamples
## the whole landscape in one frame.
const Ground := preload("res://game/model/lunar_ground.gd")
const SIZE := 129
const HALF := 64
const LOW := Color("102437")
const HIGH := Color("476677")
var charts := {}
var extent := 0.0
var row := 0
var samples := PackedFloat32Array()
var ink: Image


func prepare(ground: Ground, metres: float) -> void:
	if charts.has(metres): return
	if extent!=metres:
		extent = metres
		row = 0
		samples.resize(SIZE*SIZE)
		ink = Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	var spacing := extent/HALF
	for z in range(row,mini(SIZE,row+4)):
		for x in SIZE:
			samples[z*SIZE+x] = ground.sample_at((x-HALF)*spacing,(z-HALF)*spacing).x
		if z>0: shade(z-1,spacing)
		row = z+1
	if row==SIZE:
		shade(SIZE-1,spacing)
		charts[extent] = ImageTexture.create_from_image(ink)


func shade(z: int, step: float) -> void:
	for x in SIZE:
		var i := z*SIZE+x
		var dx := samples[i+int(x<SIZE-1)]-samples[i-int(x>0)]
		var dz := samples[i+SIZE*int(z<SIZE-1)]-samples[i-SIZE*int(z>0)]
		var sun := clampf((dx+dz)/(step*0.56),-0.8,0.8)
		var value := clampf(0.39+0.013*samples[i]+sun*0.72,0.0,1.0)
		ink.set_pixel(x,z,LOW.lerp(HIGH,value))


func draw(v, centre: Vector2, radius: float, pixels: float) -> void:
	if not v.scene.operations.site: return
	var span := Ground.RADIO_RANGE
	while span<radius: span *= 2.0
	prepare(v.scene.operations.site.ground,span)
	if span not in charts:
		if span*0.5 not in charts: return
		span *= 0.5
	var rim := PackedVector2Array()
	var uvs := PackedVector2Array()
	var coverage := minf(radius,span)
	for i in 72:
		var unit := Vector2.from_angle(TAU*i/72.0)
		rim.append(centre+unit*(pixels*coverage/radius))
		uvs.append(Vector2.ONE*0.5+unit*(HALF*coverage/(SIZE*span)))
	v.draw_colored_polygon(rim,Color.WHITE,uvs,charts[span])
