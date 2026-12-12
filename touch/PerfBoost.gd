extends Node

# Pengatur performa untuk HP lemah (dipasang sebagai autoload).
const CFG_PATH := "user://perf_cfg.cfg"
const SCALES := [1.0, 0.8, 0.6, 0.5]
const MAX_LIGHTS := 4          # jumlah lampu jalan yang boleh menyala sekaligus
const LIGHT_RANGE := 28.0      # lampu lebih jauh dari ini dimatikan
const CITY_FAR := 40.0         # jarak pandang di kota (meter)
const OTHER_FAR := 70.0        # jarak pandang di scene lain

var render_scale := 0.6
var last_scene: Node = null
var lights: Array = []
var timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		render_scale = float(cfg.get_value("perf", "render_scale", 0.6))
	_apply_scale()

func cycle_scale() -> void:
	var idx := 0
	for i in SCALES.size():
		if is_equal_approx(SCALES[i], render_scale):
			idx = i
	render_scale = SCALES[(idx + 1) % SCALES.size()]
	_apply_scale()
	var cfg := ConfigFile.new()
	cfg.set_value("perf", "render_scale", render_scale)
	cfg.save(CFG_PATH)

func _apply_scale() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = render_scale

func _process(delta: float) -> void:
	timer += delta
	if timer < 0.3:
		return
	timer = 0.0
	var cs := get_tree().current_scene
	if cs == null:
		return
	if cs != last_scene:
		last_scene = cs
		lights.clear()
		call_deferred("_setup_scene", cs)
		return
	_cull_lights()

func _setup_scene(cs: Node) -> void:
	if not is_instance_valid(cs):
		return
	var is_city := "city" in (cs.name + " " + cs.scene_file_path).to_lower()
	_apply_scale()

	# jarak pandang kecil
	var far_val := CITY_FAR if is_city else OTHER_FAR
	for c in cs.find_children("*", "Camera3D", true, false):
		c.far = far_val

	# kabut menutupi batas jarak pandang di kota
	if is_city:
		for we in cs.find_children("*", "WorldEnvironment", true, false):
			var env: Environment = we.environment
			if env != null:
				env.fog_enabled = true
				env.fog_light_color = Color(0.03, 0.04, 0.07, 1)
				env.fog_density = 0.03

	# kumpulkan lampu selain senter pemain
	var found: Array = []
	for l in cs.find_children("*", "Light3D", true, false):
		if l is DirectionalLight3D:
			continue
		if "flashlight" in String(l.name).to_lower():
			continue
		var skip := false
		var n: Node = l
		while n != null and n != cs:
			if String(n.name) == "Player" or String(n.name) == "Player_home" or n.is_in_group("touch_player"):
				skip = true
				break
			n = n.get_parent()
		if not skip:
			found.append(l)
	# hanya scene dengan banyak lampu (kota) yang diatur
	if found.size() > 8:
		lights = found

func _cull_lights() -> void:
	if lights.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var pos := cam.global_position
	var arr: Array = []
	for l in lights:
		if is_instance_valid(l):
			arr.append([pos.distance_squared_to(l.global_position), l])
	arr.sort_custom(func(a, b): return a[0] < b[0])
	var i := 0
	for e in arr:
		var l: Light3D = e[1]
		var want: bool = i < MAX_LIGHTS and float(e[0]) < LIGHT_RANGE * LIGHT_RANGE
		if l.visible != want:
			l.visible = want
		i += 1
