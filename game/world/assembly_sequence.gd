# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Rigid preassembled parts. A hinge is specified in the part's local
## metres. Travel is measured in its parent's axes. Re-evaluating the
## same progress always gives the same pose, including for a new guest.
const Work := preload("res://game/model/fieldwork.gd")
const FRAME := 0
const LEFT := 1
const RIGHT := 2
const FINISH := 3
const COMPLETE := Vector4.ONE
const RAISE := 3.40
const RACK_UP := 0.54
const LIFT_UP := 0.85
const STOWED_RISE := 0.14
const BANK_PITCH := 0.36
var parts: Array[Node3D] = []
var keys: Array[Dictionary] = []
var last := Vector4(-1,-1,-1,-1)


static func progress(e: Dictionary, kind: String, time: float) -> Vector4:
	if e.project!=kind: return COMPLETE
	if e.get("phase")=="build":
		if e.build.stage in ["plan","pave","anchor"]: return Vector4.ZERO
		var frame := clampf((time-e.build.get("raised_at",time-RAISE))/RAISE,0.0,1.0)
		var stage := Vector4(frame,0,0,0)
		for i in 2:
			var fitted: float = e.build.courses[i]+e.build.feed[i]
			stage[LEFT+i] = minf(frame,fitted/Work.STOPS)
		return stage
	if e.get("phase")=="commission":
		return Vector4(1,1,1,clampf((time-e.placed)/3.12,0,1))
	return COMPLETE


func mount(node: Node3D, channel: int, start: float, stop: float, travel: Vector3=Vector3.ZERO,
		axis: Vector3=Vector3.UP, radians: float=0.0, pin: Vector3=Vector3.ZERO) -> void:
	parts.append(node)
	keys.append({"target":node.transform,"channel":channel,"start":start,"stop":stop,
		"travel":travel,"axis":axis,"sweep":radians,"pin":pin})


func track(node: Node3D, index: int, total: int, thickness: float) -> void:
	# Pre-curved sectors ride on two concentric tracks. Nest them at the
	# rear, outermost first. The crew can advance either side separately.
	var half := total/2
	var right := index<half
	var n := index if right else total-index-1
	var slot := n*Work.STOPS/half
	# Divide eight panels as 3, 3, 2 and six panes as 2, 2, 2.
	var rank := n-ceili(float(half)*slot/Work.STOPS)
	var pitch := TAU/total
	var sweep := (half-n-1)*pitch*(1.0 if right else -1.0)
	var centre := Basis(Vector3.UP,(index+0.5)*pitch)*Vector3.BACK
	var separation := (centre+Vector3.UP)*thickness*(half-n)
	mount(node,RIGHT if right else LEFT,(slot+0.05+rank*0.069)/Work.STOPS,
		(slot+0.665+0.071*rank)/Work.STOPS,separation)
	keys[-1].track = sweep


func lift_track(node: Node3D, index: int, band: int, spacing: float) -> void:
	# A station pallet holds three nested banks of four sectors on
	# each side. The scissor towers raise the upper banks before the
	# feed screws can fan them out round the cylinder.
	var rank := index%4
	var angle := index*PI/4
	var radius := Basis(Vector3.UP,angle)*Vector3.BACK
	var offset := radius*(BANK_PITCH/4.0)
	mount(node,RIGHT if index<4 else LEFT,band/3.0,band/3.0+0.295,offset*(4-rank))
	var k: Dictionary = keys[-1]
	k.track = (2-rank)*PI/4.0
	k.lift = Vector3.DOWN*(spacing-STOWED_RISE)*band
	k.stack = offset*(band*4)


static func on_track(k: Dictionary, frame: float, age: float) -> Transform3D:
	var final: Transform3D = k.target
	var t := clampf((age-k.start)/(k.stop-k.start),0.0,1.0)
	var rail := Basis(Vector3.UP,k.track*(1.0-smoothstep(0.0,0.78,t)))
	var gap: Vector3 = k.travel*(1.0-smoothstep(0.78,1.0,t))
	var rise := Vector3.DOWN*0.44*(1.0-smoothstep(RACK_UP,1.0,frame))
	if "lift" in k:
		rise = k.lift*(1.0-smoothstep(0.0,LIFT_UP,frame))
		gap += k.stack*(1.0-smoothstep(LIFT_UP,1.0,frame))
	# The slides settle inward only after reaching their own bay.
	var at := rail*(final.origin+gap)+rise
	return Transform3D(rail*final.basis,at)


func show_at(stages: Vector4) -> void:
	if stages==last: return
	last = stages
	for i in parts.size():
		var k: Dictionary = keys[i]
		var t := stages[k.channel]
		var node := parts[i]
		if "track" in k:
			node.visible = stages.x>(0.0 if "lift" in k else RACK_UP)
			if node.visible: node.transform = on_track(k,stages.x,t)
			continue
		node.visible = t>k.start
		if not node.visible: continue
		var target: Transform3D = k.target
		var rest := 1.0-smoothstep(k.start,k.stop,t)
		var basis := target.basis*Basis(k.axis,k.sweep*rest)
		node.transform = Transform3D(basis,target*k.pin-basis*k.pin+k.travel*rest)


func present(fraction: float) -> void:
	show_at(Vector4.ONE*fraction)
