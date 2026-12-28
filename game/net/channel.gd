# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Bounded, newline-delimited JSON over a non-blocking TCP stream.
const LIMIT := 65536
const TIMEOUT_MS := 8000

var socket: StreamPeerTCP
var pending := PackedByteArray()
var incoming := PackedByteArray()
var messages: Array[Dictionary] = []
var last_rx := Time.get_ticks_msec()
var last_tx := Time.get_ticks_msec()
var error := ""
var connected := false


func _init(peer: StreamPeerTCP) -> void:
	socket = peer


func send(message: Dictionary) -> void:
	var bytes := (JSON.stringify(message, "", false, true) + "\n").to_utf8_buffer()
	if bytes.size() > LIMIT or pending.size() + bytes.size() > LIMIT * 4:
		error = "Connection too slow. Rejoin to refresh."
		return
	pending.append_array(bytes)
	flush()


func flush() -> void:
	if not connected or pending.is_empty():
		return
	var result := socket.put_partial_data(pending)
	if result[0] != OK:
		error = "Connection interrupted."
	elif result[1] > 0:
		last_tx = Time.get_ticks_msec()
		pending = pending.slice(result[1])


func poll() -> void:
	socket.poll()
	var status := socket.get_status()
	if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
		error = "Connection closed. Check the host address and rejoin."
		return
	if status == StreamPeerTCP.STATUS_CONNECTED:
		if not connected:
			connected = true
			socket.set_no_delay(true)
		flush()
		if error.is_empty():
			read_messages()
	# A long local frame can leave a healthy peer's heartbeat waiting
	# in the socket. Only complete messages count as evidence of life.
	if error.is_empty() and Time.get_ticks_msec() - last_rx > TIMEOUT_MS:
		error = "Connection timed out. Check the address and rejoin."


func read_messages() -> void:
	var available := mini(socket.get_available_bytes(), LIMIT)
	if available <= 0:
		return
	var result := socket.get_partial_data(available)
	if result[0] != OK:
		error = "Could not read the connection."
		return
	incoming.append_array(result[1])
	var offset := 0
	var end := incoming.find(10)
	while end >= 0:
		var json := JSON.new()
		if end - offset > LIMIT or messages.size() >= 128 or json.parse(incoming.slice(offset, end).get_string_from_utf8()) != OK or not json.data is Dictionary:
			error = "Invalid message from peer."
			return
		messages.append(json.data)
		last_rx = Time.get_ticks_msec()
		offset = end + 1
		end = incoming.find(10, offset)
	if offset:
		incoming = incoming.slice(offset)
	if incoming.size() > LIMIT:
		error = "Message too large."


func close() -> void:
	socket.disconnect_from_host()
