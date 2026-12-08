extends Node
## Headless test pilot: drives the track with waypoints, jumps at gaps and wall-kicks
## at corners, printing what happens. Run: godot --headless --path . -- --bot

var c: Critter
# Corner waypoints sit *behind* the corner walls so the bot runs into them and kicks.
var wp := [Vector2(0, -175), Vector2(160, -157), Vector2(140, 20), Vector2(-20, 1)]
var wi := 0
var t := 0.0
var log_t := 0.0
var jump_hold := 0.0
var was_clinging := false
var events: Array[String] = []

# jump zones: [x0, x1, z0, z1]
var jump_zones := [
	[-7, 7, -82, -79],      # top of A ramp
	[-7, 7, -153, -150],    # before corner 1 wall
	[48, 52, -164, -150],   # gap 52..64
	[91, 94, -164, -150],   # C ramp top
	[133, 136, -164, -150], # before east wall
	[133, 147, -43, -40],   # D pit
	[133, 147, -8, -5],     # before south wall
	[78, 81, -6, 8],        # E ramp top
	[4, 7, -6, 8],          # before west wall
]

func _ready() -> void:
	process_physics_priority = -10

func _physics_process(delta: float) -> void:
	if c == null:
		return
	t += delta
	jump_hold -= delta
	if jump_hold <= 0.0:
		Input.action_release("jump")
	if not c.control_enabled:
		return
	Input.action_press("accelerate")
	var p := Vector2(c.global_position.x, c.global_position.z)
	var target: Vector2 = wp[wi]
	var to := target - p
	var want := atan2(-to.x, -to.y)
	var diff := wrapf(want - c.heading, -PI, PI)
	var steer := clampf(diff * 2.5, -1.0, 1.0)
	if c.is_clinging():
		steer = -1.0  # clockwise track: always kick to the right
		if not was_clinging:
			events.append("t=%.2f CLING at (%.0f,%.0f) in_spd=%.1f boostwall=%s" % [t, p.x, p.y, c.cling_speed, c.cling_boost])
		if c.cling_time < c.wall_cling_time - 0.05 and jump_hold <= 0.0 and not Input.is_action_pressed("jump"):
			_jump()
	elif was_clinging:
		events.append("t=%.2f left wall: spd=%.1f head=%.0f" % [t, c.speed, rad_to_deg(c.heading)])
		wi = (wi + 1) % wp.size()
	was_clinging = c.is_clinging()
	_set_steer(steer)
	if c.grounded and jump_hold <= -0.3:
		for z in jump_zones:
			if p.x >= z[0] and p.x <= z[1] and p.y >= z[2] and p.y <= z[3]:
				_jump()
				events.append("t=%.2f jump at (%.0f,%.0f) spd=%.1f" % [t, p.x, p.y, c.speed])
				break
	log_t += delta
	if log_t > 1.0:
		log_t = 0.0
		print("t=%5.1f pos=(%6.1f,%5.1f,%6.1f) spd=%5.1f head=%5.0f grounded=%s boost=%.1f" % [t, c.global_position.x, c.global_position.y, c.global_position.z, c.speed, rad_to_deg(c.heading), c.grounded, c.boost_time])
		for e in events:
			print("   ", e)
		events.clear()

var shot_times := [1.0, 4.5, 5.3, 6.95, 7.24, 7.6, 9.6, 14.95, 17.0]
var shot_i := 0

func _process(_d: float) -> void:
	if not "--shots" in OS.get_cmdline_user_args():
		return
	if shot_i < shot_times.size() and t >= shot_times[shot_i]:
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/shots/shot_%02d.png" % shot_i)
		shot_i += 1

func _jump() -> void:
	Input.action_press("jump")
	jump_hold = 0.35

func _set_steer(s: float) -> void:
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if s > 0.01:
		Input.action_press("steer_left", s)
	elif s < -0.01:
		Input.action_press("steer_right", -s)
