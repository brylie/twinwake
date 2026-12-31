# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Keep native GPU capture working when a desktop window is minimized.
## Only active with the optional "minimized" argument to a visual test.
## Queue the draw after the game's Controls have processed and redrawn.


static func setup(tree: SceneTree) -> void:
	if "minimized" not in OS.get_cmdline_user_args(): return
	# On macOS the native window can reset its flags after _initialize.
	# Reapply them on the first frame, before any suit can capture the mouse.
	minimize(tree.root)
	tree.process_frame.connect(func(): minimize(tree.root),Object.CONNECT_ONE_SHOT)
	RenderingServer.render_loop_enabled = false
	tree.process_frame.connect(func(): defer_draw.call_deferred())


static func minimize(window: Window) -> void:
	# Only scripted root.push_input events belong to a minimized test.
	window.set_flag(Window.FLAG_NO_FOCUS,true)
	DisplayServer.window_set_input_event_callback(Callable())
	window.mode = Window.MODE_MINIMIZED


static func defer_draw() -> void:
	RenderingServer.force_draw.call_deferred(false,1.0/30)
