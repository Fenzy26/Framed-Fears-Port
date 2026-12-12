extends CanvasLayer

var ui: Control
var joy_touch_id := -1
var joy_origin := Vector2(240, 830)
var joy_current := Vector2(240, 830)
var joy_vec := Vector2.ZERO
const JOY_RADIUS := 130.0

var look_touch_id := -1
var btn_touches := {}

var sprint_toggled := false
var zoom_toggled := false
var warning_next_scene := "res://Scenes/bar_scene.tscn"
var warning_skipping := false

func _ready():
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_on_draw)
	add_child(ui)

func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _is_credits_scene():
			_go_back_to_menu()
		elif _in_gameplay():
			Input.action_press("escape")
			Input.action_release("escape")
			_reset_controls()

func _scene_tag() -> String:
	var cs = get_tree().current_scene
	if cs == null:
		return ""
	return (cs.name + " " + cs.scene_file_path).to_lower()

func _is_warning_scene() -> bool:
	return "warning" in _scene_tag()

func _is_credits_scene() -> bool:
	return "credit" in _scene_tag()

func _get_player() -> Node:
	var cs = get_tree().current_scene
	if cs == null:
		return null
	var p = cs.find_child("Player", true, false)
	if is_instance_valid(p):
		return p
	p = cs.find_child("Player_home", true, false)
	if is_instance_valid(p):
		return p
	return null

func _in_gameplay() -> bool:
	var cs = get_tree().current_scene
	if cs == null:
		return false
	var tag = _scene_tag()
	if "menu" in tag or "warning" in tag or "credit" in tag:
		return false
	return is_instance_valid(_get_player())

func _is_settings_open() -> bool:
	if has_node("/root/setting_script"):
		var s = get_node("/root/setting_script")
		if "is_in_settings" in s:
			return s.is_in_settings
	return false

func _get_rects() -> Dictionary:
	var w: float = max(ui.size.x, 1920.0)
	var h: float = max(ui.size.y, 1080.0)
	return {
		"run": Rect2(90, h - 490, 145, 80),
		"flash": Rect2(255, h - 490, 155, 80),
		"aim": Rect2(w - 220, h - 220, 175, 175),
		"snap": Rect2(w - 420, h - 215, 165, 160),
		"use": Rect2(w - 215, h - 415, 165, 145),
		"jump": Rect2(w - 410, h - 400, 165, 135),
		"esc": Rect2(w - 125, 30, 95, 80),
		"back": Rect2(40, 40, 230, 85)
	}

func _process(_delta):
	var h: float = max(ui.size.y, 1080.0)
	if joy_touch_id == -1:
		joy_origin = Vector2(240, h - 240)
		joy_current = joy_origin

	if not _is_warning_scene():
		warning_skipping = false

	var player = _get_player()
	if is_instance_valid(player) and "is_zooming" in player:
		if zoom_toggled and not player.is_zooming:
			zoom_toggled = false
			Input.action_release("zoom")

	ui.queue_redraw()

func _go_back_to_menu():
	_reset_controls()
	if has_node("/root/SceneTransition"):
		get_node("/root/SceneTransition").change_scene_to_file("res://Scenes/main_menu.tscn")
	else:
		get_tree().change_scene_to_file("res://Scenes/main_menu.tscn")

func _trigger_warning_skip():
	if warning_skipping:
		return
	warning_skipping = true
	var err := get_tree().change_scene_to_file(warning_next_scene)
	if err != OK:
		push_error("Gagal pindah scene: %s (kode %d)" % [warning_next_scene, err])
	# kalau pindah scene gagal, buka kunci lagi supaya ketukan berikutnya tetap jalan
	await get_tree().create_timer(1.5).timeout
	warning_skipping = false

func _input(event):
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return

	var local_ev = ui.make_input_local(event)
	var pos: Vector2 = local_ev.position
	var rects := _get_rects()

	if _is_credits_scene():
		if event is InputEventScreenTouch and event.pressed:
			if rects["back"].grow(20.0).has_point(pos):
				_go_back_to_menu()
		return

	if _is_warning_scene():
		if event is InputEventScreenTouch and event.pressed:
			_trigger_warning_skip()
		return

	if not _in_gameplay():
		return

	var idx: int = event.index
	var w: float = max(ui.size.x, 1920.0)

	if event is InputEventScreenTouch:
		if event.pressed:
			if rects["esc"].grow(12.0).has_point(pos):
				Input.action_press("escape")
				Input.action_release("escape")
				_reset_controls()
				return

			if _is_settings_open():
				return

			for btn_name in ["run", "flash", "aim", "snap", "use", "jump"]:
				if rects[btn_name].grow(14.0).has_point(pos):
					btn_touches[idx] = btn_name
					_on_button_down(btn_name)
					return

			if pos.x < w * 0.42 and joy_touch_id == -1:
				joy_touch_id = idx
				joy_origin = pos
				joy_current = pos
				_update_joystick()
			elif pos.x >= w * 0.42 and look_touch_id == -1:
				look_touch_id = idx
		else:
			if btn_touches.has(idx):
				var bname: String = btn_touches[idx]
				btn_touches.erase(idx)
				_on_button_up(bname)
			elif idx == joy_touch_id:
				joy_touch_id = -1
				joy_vec = Vector2.ZERO
				_apply_move_actions()
			elif idx == look_touch_id:
				look_touch_id = -1

	elif event is InputEventScreenDrag:
		if idx == joy_touch_id:
			joy_current = pos
			_update_joystick()
		elif idx == look_touch_id and not _is_settings_open():
			var pl = _get_player()
			if is_instance_valid(pl) and pl.has_method("touch_look"):
				pl.touch_look(event.relative * 1.4)

func _on_button_down(btn_name: String):
	match btn_name:
		"run":
			sprint_toggled = not sprint_toggled
			if sprint_toggled:
				Input.action_press("sprint")
			else:
				Input.action_release("sprint")
		"flash":
			Input.action_press("flashlight")
			Input.action_release("flashlight")
		"aim":
			zoom_toggled = not zoom_toggled
			if zoom_toggled:
				Input.action_press("zoom")
			else:
				Input.action_release("zoom")
		"snap":
			Input.action_press("screenshot")
			Input.action_release("screenshot")
		"use":
			Input.action_press("interact")
		"jump":
			Input.action_press("jump")
			Input.action_press("Space")

func _on_button_up(btn_name: String):
	match btn_name:
		"use":
			Input.action_release("interact")
		"jump":
			Input.action_release("jump")
			Input.action_release("Space")

func _update_joystick():
	var diff := joy_current - joy_origin
	if diff.length() > JOY_RADIUS:
		diff = diff.normalized() * JOY_RADIUS
		joy_current = joy_origin + diff
	joy_vec = diff / JOY_RADIUS
	if joy_vec.length() < 0.15:
		joy_vec = Vector2.ZERO
	_apply_move_actions()

func _apply_move_actions():
	if joy_vec.x < -0.15:
		Input.action_press("left", -joy_vec.x)
	else:
		Input.action_release("left")

	if joy_vec.x > 0.15:
		Input.action_press("right", joy_vec.x)
	else:
		Input.action_release("right")

	if joy_vec.y < -0.15:
		Input.action_press("forward", -joy_vec.y)
	else:
		Input.action_release("forward")

	if joy_vec.y > 0.15:
		Input.action_press("backward", joy_vec.y)
	else:
		Input.action_release("backward")

func _reset_controls():
	joy_touch_id = -1
	look_touch_id = -1
	btn_touches.clear()
	joy_vec = Vector2.ZERO
	sprint_toggled = false
	zoom_toggled = false
	for act in ["left", "right", "forward", "backward", "sprint", "zoom", "interact", "jump", "Space"]:
		Input.action_release(act)

func _on_draw():
	var font = ThemeDB.fallback_font
	var rects := _get_rects()
	var w: float = max(ui.size.x, 1920.0)
	var h: float = max(ui.size.y, 1080.0)

	if _is_credits_scene():
		_draw_btn(font, rects["back"], "< KEMBALI", true, Color(0.15, 0.15, 0.15, 0.85))
		return

	if _is_warning_scene():
		ui.draw_string(font, Vector2(w * 0.5 - 230.0, h - 85.0), "[ KETUK LAYAR UNTUK LANJUT ]", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 1, 1, 0.85))
		return

	if not _in_gameplay():
		return

	var rp: Rect2 = rects["esc"]
	ui.draw_rect(rp, Color(0.08, 0.08, 0.08, 0.55), true)
	ui.draw_rect(rp, Color(1, 1, 1, 0.75), false, 2.0)
	ui.draw_string(font, rp.position + Vector2(33, 52), "||", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(1, 1, 1, 0.95))

	if _is_settings_open():
		return

	ui.draw_circle(joy_origin, JOY_RADIUS, Color(0.1, 0.1, 0.1, 0.32))
	ui.draw_arc(joy_origin, JOY_RADIUS, 0, TAU, 36, Color(1, 1, 1, 0.55), 3.0)
	ui.draw_circle(joy_current, 50.0, Color(1, 1, 1, 0.48))

	var player = _get_player()
	var flash_on: bool = is_instance_valid(player) and ("flash_is_on" in player) and player.flash_is_on
	var can_interact: bool = is_instance_valid(player) and ("interact" in player) and is_instance_valid(player.interact) and player.interact.visible

	_draw_btn(font, rects["run"], "LARI", sprint_toggled, Color(0.95, 0.7, 0.15, 0.55))
	_draw_btn(font, rects["flash"], "SENTER", flash_on, Color(0.3, 0.85, 1.0, 0.55))
	_draw_btn(font, rects["aim"], "BIDIK", zoom_toggled, Color(0.25, 0.9, 0.45, 0.55))
	_draw_btn(font, rects["use"], "AMBIL", can_interact, Color(0.95, 0.85, 0.25, 0.6))
	_draw_btn(font, rects["jump"], "LOMPAT", btn_touches.values().has("jump"), Color(1, 1, 1, 0.45))

	if zoom_toggled:
		_draw_btn(font, rects["snap"], "FOTO", btn_touches.values().has("snap"), Color(1.0, 0.35, 0.35, 0.7))

func _draw_btn(font: Font, r: Rect2, label: String, active: bool, active_col: Color):
	var bg = active_col if active else Color(0.08, 0.08, 0.08, 0.42)
	var border = Color(1, 1, 1, 0.95) if active else Color(1, 1, 1, 0.55)
	ui.draw_rect(r, bg, true)
	ui.draw_rect(r, border, false, 2.5)
	var tx = r.position.x + (r.size.x * 0.5) - (label.length() * 8.5)
	var ty = r.position.y + (r.size.y * 0.5) + 10.0
	ui.draw_string(font, Vector2(tx, ty), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(1, 1, 1, 0.95))
