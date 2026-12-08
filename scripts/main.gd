extends Node3D
## Sets up input, world, track, critters (player + rivals), camera, HUD and the race loop.

const LAPS := 3
const KILL_Y := -14.0
const N_RIVALS := 3

enum State { COUNTDOWN, RACING, FINISHED }

class Racer:
	var critter: Critter
	var ai: RivalAI
	var passed := 0          # checkpoints passed in total
	var next_cp := 1
	var last_cp := 0
	var lap := 1
	var lap_start := 0.0
	var finished := false
	var finish_time := 0.0
	var score := 0.0
	var prev_pos := Vector3.ZERO
	var pad_cool := 0.0

var level: Level
var critter: Critter          # the player
var player: Racer
var racers: Array[Racer] = []
var cam: ChaseCamera
var sfx: Sfx
var hud: Hud

var state := State.COUNTDOWN
var countdown := 3.0
var last_count := 4
var race_time := 0.0
var best_lap := INF
var finish_order: Array[Racer] = []

# start grid: player starts at the back so there's someone to chase
const GRID := [Vector3(3.5, 0.2, -26), Vector3(-3.5, 0.2, -26), Vector3(3.5, 0.2, -33), Vector3(-3.5, 0.2, -33)]
const RIVALS := [
	{"name": "Bramble", "fur": Color(0.85, 0.45, 0.2), "belly": Color(1.0, 0.9, 0.75), "suit": Color(0.3, 0.6, 0.25), "scarf": Color(0.95, 0.85, 0.2), "skill": 0.9, "lane": -2.5, "aggr": 0.5},
	{"name": "Plum", "fur": Color(0.55, 0.35, 0.75), "belly": Color(0.95, 0.88, 0.95), "suit": Color(0.85, 0.3, 0.45), "scarf": Color(0.3, 0.8, 0.9), "skill": 0.7, "lane": 2.5, "aggr": 0.75},
	{"name": "Soot", "fur": Color(0.3, 0.3, 0.34), "belly": Color(0.8, 0.8, 0.75), "suit": Color(0.9, 0.55, 0.15), "scarf": Color(0.9, 0.9, 0.9), "skill": 0.55, "lane": 0.0, "aggr": 0.6},
]

func _ready() -> void:
	_setup_input()
	_setup_world()
	level = Level.new()
	add_child(level)
	level.build()

	var tongue_targets: Array = []
	tongue_targets.append_array(level.posts)

	critter = Critter.new()
	critter.is_player = true
	critter.display_name = "You"
	critter.collision_layer = 2
	critter.collision_mask = 1
	add_child(critter)
	player = Racer.new()
	player.critter = critter
	racers.append(player)
	tongue_targets.append(critter)

	for i in N_RIVALS:
		var d: Dictionary = RIVALS[i]
		var rc := Critter.new()
		rc.display_name = d.name
		rc.collision_layer = 2
		rc.collision_mask = 1
		rc.max_speed *= lerpf(0.94, 1.0, d.skill)
		rc.run_speed *= lerpf(0.94, 1.0, d.skill)
		rc.colors = d
		add_child(rc)
		var ai := RivalAI.new()
		ai.c = rc
		ai.skill = d.skill
		ai.lane = d.lane
		ai.aggression = d.aggr
		add_child(ai)
		var r := Racer.new()
		r.critter = rc
		r.ai = ai
		racers.append(r)
		tongue_targets.append(rc)

	for r in racers:
		r.critter.tongue_targets = tongue_targets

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
	critter.tongue_fired.connect(func(): sfx.play("throw", -6.0))
	critter.tongue_yanked.connect(_on_yank)
	critter.tongue_latched.connect(_on_latched)
	critter.swing_released.connect(_on_swing_released)
	critter.got_yanked.connect(func(): hud.popup("YANKED!", Color(1, 0.4, 0.4)))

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
	state = State.COUNTDOWN
	countdown = 3.0
	last_count = 4
	race_time = 0.0
	finish_order.clear()
	for i in racers.size():
		var r := racers[i]
		r.passed = 0
		r.next_cp = 1
		r.last_cp = 0
		r.lap = 1
		r.lap_start = 0.0
		r.finished = false
		var spot: Vector3 = GRID[3] if i == 0 else GRID[i - 1]
		r.critter.reset_to(spot, 0.0)
		r.prev_pos = spot
		r.critter.control_enabled = false
		if r.ai:
			r.ai.next_cp = 1
			r.ai.want_respawn = false
			r.ai.race_t = 0.0
	if cam.target == null:
		cam.attach(critter)
	else:
		cam.snap()
	hud.show_center("3", Color.WHITE)
	hud.set_lap(1, LAPS)

func _racer_of(c: Critter) -> Racer:
	for r in racers:
		if r.critter == c:
			return r
	return null

func _respawn(r: Racer) -> void:
	var cp: Dictionary = level.checkpoints[r.last_cp]
	var lateral := Vector3(cos(cp.yaw), 0, -sin(cp.yaw)) * (0.0 if r == player else randf_range(-3, 3))
	r.critter.reset_to(cp.pos + lateral, cp.yaw)
	r.prev_pos = r.critter.global_position
	r.critter.speed = r.critter.max_speed * 0.5  # rolling restart keeps the flow going
	if r == player:
		print("RESPAWN at cp %d" % r.last_cp)
		cam.snap()
		sfx.play("fall", -6.0)

func _on_checkpoint(idx: int, c: Critter) -> void:
	var r := _racer_of(c)
	if r == null or state == State.COUNTDOWN or r.finished or idx != r.next_cp:
		return
	r.last_cp = idx
	r.passed += 1
	r.next_cp = (idx + 1) % level.checkpoints.size()
	if r.ai:
		r.ai.next_cp = r.next_cp
	if idx != 0:
		if r == player:
			sfx.play("check", -12.0)
		return
	var t := race_time - r.lap_start
	r.lap_start = race_time
	if r.lap >= LAPS:
		r.finished = true
		r.finish_time = race_time
		finish_order.append(r)
		if r == player:
			state = State.FINISHED
			sfx.play("go", -4.0)
			hud.show_center("%s PLACE!\n%s\nR to race again" % [_ordinal(finish_order.size()), Hud.fmt(race_time)], Color(1, 0.9, 0.3))
		r.critter.control_enabled = false
		return
	r.lap += 1
	if r == player:
		print("LAP %d: %s" % [r.lap - 1, Hud.fmt(t)])
		var is_best := t < best_lap
		best_lap = minf(best_lap, t)
		hud.set_last_lap(t, best_lap)
		hud.set_lap(r.lap, LAPS)
		sfx.play("check", -4.0, 1.2)
		hud.popup(("NEW BEST LAP " if is_best else "LAP ") + Hud.fmt(t), Color(0.6, 1, 0.6))

func _ordinal(n: int) -> String:
	return ["1ST", "2ND", "3RD", "4TH", "5TH"][clampi(n - 1, 0, 4)]

func _on_yank(target: Node3D) -> void:
	sfx.play("kick", -2.0, 1.3)
	hud.popup("YANKED %s!" % (target as Critter).display_name.to_upper(), Color(1, 0.6, 0.75))
	cam.shake = maxf(cam.shake, 0.3)

func _on_latched() -> void:
	sfx.play("check", -8.0, 0.8)
	hud.popup("HOLD TO SWING", Color(1, 0.6, 0.75))

func _on_swing_released() -> void:
	sfx.play("kick", -4.0, 0.8)
	hud.popup("SLINGSHOT!", Color(1, 0.6, 0.75))

func _on_exhausted() -> void:
	sfx.play("bonk", -10.0, 0.6)
	hud.popup("OUT OF BREATH", Color(1, 0.5, 0.4))

func _on_bonk(_s: float) -> void:
	sfx.play("bonk", -4.0)
	if critter.stun_time <= 0.0:
		hud.popup("BONK!", Color(1, 0.4, 0.4))

func _on_wall_kick(boosted: bool) -> void:
	sfx.play("kick", -4.0, 1.0 + 0.08 * (critter.kick_count - 1))
	var txt := "BOOST KICK!" if boosted else "WALL KICK!"
	if critter.kick_count > 1:
		txt += "  x%d" % critter.kick_count
	hud.popup(txt, Color(1, 0.7, 0.2) if boosted else Color(0.7, 0.9, 1))

func _update_scores() -> void:
	for r in racers:
		var nxt: Vector3 = level.checkpoints[r.next_cp].pos
		var prv: Vector3 = level.checkpoints[r.last_cp].pos
		var seg := maxf(prv.distance_to(nxt), 1.0)
		var frac := clampf(1.0 - r.critter.global_position.distance_to(nxt) / (seg + 30.0), 0.0, 0.99)
		r.score = r.passed + frac
		if r.finished:
			r.score = 1000.0 - finish_order.find(r)

func _position_of(who: Racer) -> int:
	var pos := 1
	for r in racers:
		if r != who and r.score > who.score:
			pos += 1
	return pos

func _separate_critters() -> void:
	# light bumping so critters don't overlap; the heavier-faster one shoves
	for i in racers.size():
		for j in range(i + 1, racers.size()):
			var a := racers[i].critter
			var b := racers[j].critter
			var d := b.global_position - a.global_position
			if absf(d.y) > 2.0:
				continue
			d.y = 0.0
			var l := d.length()
			if l < 2.0 and l > 0.01:
				var push := d / l * (2.0 - l) * 0.5
				a.global_position -= push
				b.global_position += push

func _physics_process(delta: float) -> void:
	for r in racers:
		var c := r.critter
		var p := c.global_position
		# checkpoint: did we cross the next checkpoint's plane this tick?
		var cp: Dictionary = level.checkpoints[r.next_cp]
		var center: Vector3 = cp.center
		var fwd := Vector3(-sin(cp.yaw), 0, -cos(cp.yaw))
		var right := Vector3(cos(cp.yaw), 0, -sin(cp.yaw))
		var s0 := (r.prev_pos - center).dot(fwd)
		var s1 := (p - center).dot(fwd)
		if s0 < 0.0 and s1 >= 0.0 and absf((p - center).dot(right)) < Level.W * 0.5 + 2.0 and p.y > center.y - 4.0 and p.y < center.y + 14.0:
			_on_checkpoint(r.next_cp, c)
		r.prev_pos = p
		r.pad_cool -= delta
		if r.pad_cool <= 0.0 and c.grounded and level.on_floor_boost(p):
			r.pad_cool = 0.5
			c.give_boost(c.floor_boost_time, c.max_speed * 1.25)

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
					for r in racers:
						r.critter.control_enabled = true
		State.RACING, State.FINISHED:
			race_time += delta if state == State.RACING else 0.0
			if state == State.RACING and Input.is_action_just_pressed("respawn"):
				_respawn(player)

	if state != State.COUNTDOWN:
		for r in racers:
			if r.critter.global_position.y < KILL_Y or (r.ai and r.ai.want_respawn):
				if r.ai:
					r.ai.want_respawn = false
				_respawn(r)
		_separate_critters()

	_update_scores()
	hud.set_position_rank(_position_of(player), racers.size())
	hud.set_time(race_time if state != State.COUNTDOWN else 0.0, race_time - player.lap_start if state == State.RACING else 0.0)
	hud.set_speed(critter.speed, critter.max_speed, critter.boost_time > 0.0)
	hud.set_stamina(critter.stamina, critter.is_exhausted, critter.sprinting)
	hud.set_cling(critter.cling_time / critter.wall_cling_time if critter.is_clinging() else 0.0, critter.cling_boost)
	sfx.set_wind(absf(critter.speed) / critter.boost_max_speed)
