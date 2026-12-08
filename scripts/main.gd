extends Node3D
## Sets up input, world, track, critter, camera, HUD and the race loop.

const LAPS := 3
const KILL_Y := -14.0

enum State { COUNTDOWN, RACING, FINISHED }

var level: Level
var critter: Critter
var cam: ChaseCamera
var sfx: Sfx
var hud: Hud

var state := State.COUNTDOWN
var countdown := 3.0
var last_count := 4
var race_time := 0.0
var lap := 1
var lap_start := 0.0
var lap_times: Array[float] = []
var best_lap := INF
var next_cp := 1
var last_cp := 0
var respawning := 0.0
var throw_cooldown := 0.0
const THROW_COOLDOWN := 0.8

func _ready() -> void:
	_setup_input()
	_setup_world()
	level = Level.new()
	add_child(level)
	level.build()
	level.checkpoint_hit.connect(_on_checkpoint)
	level.floor_boost_hit.connect(func(): critter.give_boost(critter.floor_boost_time, critter.max_speed * 1.25))

	critter = Critter.new()
	add_child(critter)
	sfx = Sfx.new()
	add_child(sfx)
	cam = ChaseCamera.new()
	add_child(cam)
	cam.make_current()
	hud = Hud.new()
	add_child(hud)

	critter.jumped.connect(func(): sfx.play("jump", -6.0))
	critter.landed.connect(func(i: float): sfx.play("land", lerpf(-14.0, 0.0, i), 1.0 - i * 0.2))
	critter.footstep.connect(func(a: float): sfx.play("step", lerpf(-18.0, -6.0, a)))
	critter.bonked.connect(_on_bonk)
	critter.boosted.connect(func(): sfx.play("boost", -4.0))
	critter.wall_kicked.connect(_on_wall_kick)
	critter.exhausted.connect(_on_exhausted)
	critter.blast_jumped.connect(_on_blast_jump)

	_restart()
	if "--bot" in OS.get_cmdline_user_args():
		var bot: Node = load("res://tests/bot.gd").new()
		bot.set("c", critter)
		add_child(bot)

func _setup_input() -> void:
	_action("accelerate", [KEY_W, KEY_UP], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_action("sprint", [KEY_SHIFT, KEY_L], [JOY_BUTTON_X], [])
	_action("throw", [KEY_E, KEY_J], [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER], [])
	_action("brake", [KEY_S, KEY_DOWN], [JOY_BUTTON_B], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_action("steer_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("steer_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_action("jump", [KEY_SPACE, KEY_K], [JOY_BUTTON_A], [])
	_action("restart", [KEY_R], [JOY_BUTTON_BACK], [])
	_action("respawn", [KEY_T], [JOY_BUTTON_Y], [])
	_action("quit", [KEY_ESCAPE], [], [])
	_action("toggle_help", [KEY_F1, KEY_H], [], [])

func _action(name: String, keys: Array, buttons: Array, axes: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(name, e)
	for b in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(name, e)
	for a in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		InputMap.action_add_event(name, e)

func _setup_world() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.30, 0.55, 0.92)
	sm.sky_horizon_color = Color(0.78, 0.88, 0.98)
	sm.ground_horizon_color = Color(0.78, 0.88, 0.98)
	sm.ground_bottom_color = Color(0.25, 0.45, 0.70)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.85, 0.97)
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.0
	env.ssao_enabled = true
	env.ssao_intensity = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	add_child(sun)

func _restart() -> void:
	for n in get_children():
		if n is BurstPod:
			n.queue_free()
	state = State.COUNTDOWN
	countdown = 3.0
	last_count = 4
	race_time = 0.0
	lap = 1
	lap_start = 0.0
	lap_times.clear()
	next_cp = 1
	last_cp = 0
	var cp: Dictionary = level.checkpoints[0]
	critter.reset_to(cp.pos, cp.yaw)
	critter.control_enabled = false
	if cam.target == null:
		cam.attach(critter)
	else:
		cam.snap()
	hud.show_center("3", Color.WHITE)
	hud.set_lap(lap, LAPS)

func _respawn() -> void:
	print("RESPAWN at cp %d from %s" % [last_cp, critter.global_position])
	var cp: Dictionary = level.checkpoints[last_cp]
	critter.reset_to(cp.pos, cp.yaw)
	critter.speed = critter.max_speed * 0.5  # rolling restart keeps the flow going
	cam.snap()
	sfx.play("fall", -6.0)

func _on_checkpoint(idx: int) -> void:
	if state != State.RACING or idx != next_cp:
		return
	last_cp = idx
	next_cp = (idx + 1) % level.checkpoints.size()
	if idx == 0:
		var t := race_time - lap_start
		lap_times.append(t)
		lap_start = race_time
		var is_best := t < best_lap
		best_lap = minf(best_lap, t)
		hud.set_last_lap(t, best_lap)
		print("LAP %d: %s" % [lap, Hud.fmt(t)])
		if lap >= LAPS:
			state = State.FINISHED
			critter.control_enabled = false
			sfx.play("go", -4.0)
			hud.show_center("FINISH!\n%s\nR to race again" % Hud.fmt(race_time), Color(1, 0.9, 0.3))
		else:
			lap += 1
			hud.set_lap(lap, LAPS)
			sfx.play("check", -4.0, 1.2)
			hud.popup(("NEW BEST LAP " if is_best else "LAP ") + Hud.fmt(t), Color(0.6, 1, 0.6))
	else:
		sfx.play("check", -12.0)

func _throw_pod() -> void:
	throw_cooldown = THROW_COOLDOWN
	var pod := BurstPod.new()
	pod.critter = critter
	add_child(pod)
	# Aim so the pod always lands in FLIGHT_TIME, at the spot we'll reach right
	# around when it bursts: throw, run, jump as you reach it.
	var f := critter.forward()
	var spd := maxf(critter.speed, 0.0)
	var start := critter.global_position + Vector3.UP * 3.2 + f * 0.8
	var target := critter.global_position + f * maxf(spd * (BurstPod.FLIGHT_TIME + BurstPod.FUSE_AFTER_LANDING) - 1.0, 6.0)
	var ground_y := critter.global_position.y
	var q := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 8.0, target + Vector3.DOWN * 12.0)
	q.exclude = [critter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		ground_y = hit.position.y
	target.y = ground_y + 0.5
	var t := BurstPod.FLIGHT_TIME
	var v := (target - start) / t
	v.y = (target.y - start.y + 0.5 * BurstPod.GRAVITY * t * t) / t
	pod.global_position = start
	pod.vel = v
	pod.burst.connect(_on_pod_burst)
	sfx.play("throw", -8.0)
	critter.visual.throw_anim()

func _on_pod_burst(p: Vector3) -> void:
	sfx.play("pop", -2.0)
	var d := critter.global_position.distance_to(p)
	cam.shake = maxf(cam.shake, clampf(0.6 - d * 0.02, 0.0, 0.6))

func _on_exhausted() -> void:
	sfx.play("bonk", -10.0, 0.6)
	hud.popup("OUT OF BREATH", Color(1, 0.5, 0.4))

func _on_blast_jump() -> void:
	sfx.play("kick", -2.0, 0.7)
	hud.popup("BLAST JUMP!", Color(1, 0.55, 1))
	cam.shake = maxf(cam.shake, 0.5)

func _on_bonk(_s: float) -> void:
	sfx.play("bonk", -4.0)
	hud.popup("BONK!", Color(1, 0.4, 0.4))

func _on_wall_kick(boosted: bool) -> void:
	sfx.play("kick", -4.0, 1.0 + 0.08 * (critter.kick_count - 1))
	var txt := "BOOST KICK!" if boosted else "WALL KICK!"
	if critter.kick_count > 1:
		txt += "  x%d" % critter.kick_count
	hud.popup(txt, Color(1, 0.7, 0.2) if boosted else Color(0.7, 0.9, 1))

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("quit"):
		get_tree().quit()
	if Input.is_action_just_pressed("restart"):
		_restart()
	if Input.is_action_just_pressed("toggle_help"):
		hud.toggle_help()

	match state:
		State.COUNTDOWN:
			countdown -= delta
			var c := int(ceil(countdown))
			if c != last_count:
				last_count = c
				if c > 0:
					sfx.play("beep", -6.0)
					hud.show_center(str(c), Color.WHITE)
				else:
					sfx.play("go", -4.0)
					hud.show_center("GO!", Color(0.5, 1.0, 0.5), 0.8)
					state = State.RACING
					critter.control_enabled = true
		State.RACING:
			race_time += delta
			throw_cooldown -= delta
			if Input.is_action_just_pressed("throw") and throw_cooldown <= 0.0:
				_throw_pod()
			if Input.is_action_just_pressed("respawn"):
				_respawn()

	if critter.global_position.y < KILL_Y and state != State.COUNTDOWN:
		_respawn()

	hud.set_time(race_time if state != State.COUNTDOWN else 0.0, race_time - lap_start if state == State.RACING else 0.0)
	hud.set_speed(critter.speed, critter.max_speed, critter.boost_time > 0.0)
	hud.set_stamina(critter.stamina, critter.is_exhausted, critter.sprinting)
	hud.set_cling(critter.cling_time / critter.wall_cling_time if critter.is_clinging() else 0.0, critter.cling_boost)
	sfx.set_wind(absf(critter.speed) / critter.boost_max_speed)
