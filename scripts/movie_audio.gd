# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Mix only this game's mechanical samples on the 30 fps movie clock.
## A slower GPU or a cut in the coast never shifts a ratchet or clamp.
## No device recording or system audio required.
const Effects := preload("res://game/ui/effects.gd")
const SAMPLES := Effects.HZ/30
var sound: Effects
var loops := {}
var hits := {}
var pcm := PackedByteArray()


func listen(player: Effects) -> void:
	sound = player
	sound.struck.connect(struck)
	for channel: AudioStreamPlayer in [sound.engine,sound.motor,sound.flow]:
		loops[channel] = {"sample":0.0,"level":0.0}


func struck(channel: AudioStreamPlayer) -> void:
	hits[channel] = {"bytes":channel.stream.data,"sample":0,"level":db_to_linear(channel.volume_db)}


func cut() -> void:
	hits.clear()
	sound.previous = {}


func mix_loop(track: PackedFloat32Array, channel: AudioStreamPlayer) -> void:
	var cursor: Dictionary = loops[channel]
	var volume: float = cursor.level
	var level := db_to_linear(channel.volume_db) if channel.playing else 0.0
	if volume==0.0 and level==0.0: return
	var bytes: PackedByteArray = channel.stream.data
	var length := bytes.size()/2
	var p: float = cursor.sample
	var speed := channel.pitch_scale
	for i in range(SAMPLES):
		var a := int(p)
		var b := (a+1)%length
		var signal_at := lerpf(bytes.decode_s16(a*2),bytes.decode_s16(b*2),p-a)
		track[i] += signal_at*lerpf(volume,level,float(i)/SAMPLES)
		p += speed
		if p>=length: p -= length
	cursor.sample = p if level>0.0 else 0.0
	cursor.level = level


func append(state: Dictionary, seat: int=0) -> void:
	sound.observe(state,seat)
	var track := PackedFloat32Array()
	track.resize(SAMPLES)
	for channel: AudioStreamPlayer in loops:
		mix_loop(track,channel)
	for channel: AudioStreamPlayer in hits.keys():
		var hit: Dictionary = hits[channel]
		var bytes: PackedByteArray = hit.bytes
		var n := mini(SAMPLES,bytes.size()/2-hit.sample)
		for i in range(n):
			track[i] += bytes.decode_s16((i+hit.sample)*2)*hit.level
		hit.sample += n
		if hit.sample*2>=bytes.size(): hits.erase(channel)
	var block := PackedByteArray()
	block.resize(SAMPLES*2)
	for i in range(SAMPLES):
		block.encode_s16(i*2,roundi(clampf(2.35*track[i],-32767,32767)))
	pcm.append_array(block)


func save(directory: String, frames: int) -> bool:
	if pcm.size()!=frames*SAMPLES*2: return false
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = Effects.HZ
	wav.data = pcm
	return wav.save_to_wav(directory.path_join("game.wav"))==OK
