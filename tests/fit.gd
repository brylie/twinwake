# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Compare rendered, articulated cabin occupants to the pressure liner.
const Section := preload("res://game/world/crew_fit.gd")
const Size := Assembly.Size


func measure(section: Section) -> void:
	var radius := 0.0
	var above := 0.0
	var below := 10.0
	var gap := 10.0
	var rows := 10.0
	var worst := ""
	var hatch := INF
	var margin := INF
	var frame := section.vehicle.deck if section.type=="rover" else section.shell
	for suit: Section.Suit in section.crew:
		for node: MeshInstance3D in suit.find_children("*","MeshInstance3D",true,false):
			if not node.mesh or not node.visible: continue
			var pose := frame.global_transform.affine_inverse()*node.global_transform
			for i in range(node.mesh.get_surface_count()):
				var mesh := node.mesh.surface_get_arrays(i)
				var verts: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
				for j in range(verts.size()):
					var local := verts[j]
					if node==suit.cloth:
						var v := Vector3.ZERO
						for k in range(4*j,4*j+4):
							if mesh[Mesh.ARRAY_WEIGHTS][k]>0.0:
								var bone: int = mesh[Mesh.ARRAY_BONES][k]
								v += (suit.rig.get_bone_global_pose(bone)*local)*mesh[Mesh.ARRAY_WEIGHTS][k]
						local = v
					var p := pose*local
					var distance := Vector2(p.x,p.z).length()
					if distance>radius:
						radius = distance
						worst = str(p)
					above = maxf(above,p.y)
					below = minf(below,p.y)
					gap = minf(gap,p.x*signf(suit.position.x))
					if section.seats==4: rows = minf(rows,p.z*signf(suit.position.z))
					if section.type=="habitat" and suit.position.x>0:
						hatch = minf(hatch,Size.HATCH_WIDTH*0.5-absf(p.x-suit.position.x))
					if section.type=="rover":
						margin = minf(margin,0.841-Size.PALLET.z/2.0-p.z)
	print(section.type,"   radius ",radius," ",worst,"    vertical ",below," ... ",above,"   gap ",gap,"   rows ",rows)
	if section.type=="rover":
		print("  Pack to freight ",margin)
		check(gap>0 and margin>0,"Separate riders and clear cargo")
		check(below>=-0.002 and below<0.043,"Boots rest on foot pans")
		return
	if section.type=="habitat":
		print("  Hatch margin ",hatch," above ",Size.HATCH_HEIGHT-above)
		check(hatch>=0.0 and above<Size.HATCH_HEIGHT,"Suited crew fit the actual door frame")
	check(radius<section.bore*0.5,"Boots, helmets and gloves clear the liner")
	check(above<section.clear_height and below>=-0.002,"Floor and roof clear")
	check(gap>0.0 and rows>=0,"No crossing between seats")


func measure_controls(rover: Section.Trail) -> void:
	for seat in range(2):
		var rider := rover.riders[seat]
		var pose := "DRIVE" if rover.driver==seat+1 else "SCAN"
		check(rider.readout.text==pose,"Control assigned to the right seat")
		for i in range(2):
			var glove := rider.gloves[i]
			var grip := rover.grips[2*seat+i]
			var gap := glove.to_global(rider.Glove.HANDLE).distance_to(grip.global_position)
			var up := glove.global_basis.x.dot(grip.global_basis.y)*(-1 if i==0 else 1)
			check(gap<0.003 and up>0.998,"Glove follows the grip with thumb up, error %.1f mm" % (1000*gap))


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Temp view directory")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.change_page()
	await capture("bay")
	click("section:open")
	await capture("fit-command",6)
	var section: Section = game.view.section
	check(section.type=="command" and section.crew.size()==2,"Default section")
	measure(section)
	click("section:cabin")
	await capture("fit-cabin")
	check(section.crew.size()==4,"Four-seat bench")
	measure(section)
	click("fit_top")
	await capture("fit-top")
	click("fit_top")
	await draw_frames()
	click("section:lander")
	await capture("fit-lander")
	measure(section)
	var framing := section.camera.size
	click("section:rover")
	await capture("fit-rover")
	measure(section)
	var empty_height := section.vehicle.deck.position.y
	click("fit_load")
	await capture("fit-freight")
	check(section.camera.size==framing and section.vehicle.deck.position.y<empty_height,"Loaded suspension settles at a fixed scale")
	check(section.vehicle.cargo.visible and Section.Rover.mass(section.parked)==781,"Habitat pallet aboard")
	for direction: float in [-1.0,1.0]:
		section.parked.steer = Section.Rover.LOCK*direction
		for pilot in [1,2]:
			section.vehicle.update(section.level,section.parked,true,false,pilot)
			await draw_frames()
			measure(section)
			measure_controls(section.vehicle)
	click("section:habitat")
	await capture("fit-habitat")
	check(section.camera.size==framing,"Habitat and rover keep the same reference metre")
	measure(section)
	key(KEY_T)
	await capture("fit-floor")
	key(KEY_U)
	await draw_frames(3)
	check(not game.view.section,"Return to build")
	game.queue_free()
	await draw_frames()
	print(shots," fit views: ",failures," failures")
	quit(1 if failures else 0)
