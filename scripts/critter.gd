extends CharacterBody3D
class_name Critter
## The ridden critter. All movement is driven by a scalar `speed` along a `heading`
## yaw, which is what gives it a weighty, momentum-based "mount" feel:
##  - it builds up speed gradually and keeps it through jumps,
##  - it turns wide at speed (you can't just pivot),
##  - kicking off a wall while airborne redirects all that momentum instead of losing it.

signal jumped
signal landed(impact: float)
signal wall_kicked(boosted: bool)
signal bonked(strength: float)
signal boosted
signal footstep(strength: float)
signal exhausted
signal blast_jumped

# --- Sprint / stamina ----------------------------------------------------------
## Normally the critter runs upright on its hind legs. Holding sprint drops it onto
## all fours: faster, but it burns stamina. Fully draining it means a slow refill.
@export var run_speed := 22.0           # top speed on two legs
@export var sprint_accel_mult := 1.35
@export var stamina_drain := 0.30       # per second while sprinting
@export var stamina_regen := 0.30       # per second, after a short delay
@export var stamina_regen_exhausted := 0.13
@export var stamina_regen_delay := 0.5

# --- Ground movement ---------------------------------------------------------
@export var max_speed := 31.0          # top speed sprinting on all fours
@export var boost_max_speed := 46.0
@export var accel := 20.0          # acceleration from standstill (m/s^2)
@export var brake_decel := 38.0
@export var coast_drag := 5.0
@export var reverse_max := 7.0
@export var turn_rate_slow := 2.8  # rad/s when slow
@export var turn_rate_fast := 1.35 # rad/s at top speed
@export var turn_scrub := 0.22     # fraction of speed per second lost when steering hard at speed
@export var steer_response := 7.0  # how fast steering input ramps (weight!)

# --- Air ---------------------------------------------------------------------
@export var gravity := 34.0
@export var fall_gravity_mult := 1.4
@export var jump_release_mult := 2.4
@export var jump_velocity := 13.0
@export var air_steer_factor := 0.3
@export var air_drag := 0.6
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.16

# --- Walls -------------------------------------------------------------------
@export var wall_cling_time := 0.30   # window to press jump after slamming into a wall mid-air
@export var wall_kick_up := 12.0
@export var wall_kick_keep := 1.04    # speed multiplier on a wall kick (keeps momentum!)
@export var wall_kick_min_speed := 16.0
@export var wall_boost_time := 1.6
@export var floor_boost_time := 1.0

var speed := 0.0
var heading := 0.0
var steer := 0.0                 # smoothed steering (-1..1, + = left)
var control_enabled := false
var grounded := false
var coyote := 0.0
var jump_buf := 0.0
var jump_held := false
var boost_time := 0.0
var air_time := 0.0

var cling_time := 0.0
var cling_normal := Vector3.ZERO
var cling_in_dir := Vector3.FORWARD
var cling_speed := 0.0
var cling_boost := false
var cling_cooldown := 0.0
var kick_count := 0               # chained wall kicks (for fun HUD feedback)

var floor_boost_cooldown := 0.0

var stamina := 1.0
var is_exhausted := false
var sprinting := false
var regen_wait := 0.0

var visual: CritterVisual

func _ready() -> void:
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.6
	floor_constant_speed = true
	wall_min_slide_angle = deg_to_rad(5.0)
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.0
	cap.height = 2.6
	shape.shape = cap
	shape.position.y = 1.3
	add_child(shape)
	visual = CritterVisual.new()
	visual.critter = self
	add_child(visual)

func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))

func current_max() -> float:
	if boost_time > 0.0:
		return boost_max_speed
	if sprinting:
		return max_speed
	return run_speed * (0.9 if is_exhausted else 1.0)

func is_clinging() -> bool:
	return cling_time > 0.0

func reset_to(pos: Vector3, yaw: float) -> void:
	global_position = pos
	heading = yaw
	speed = 0.0
	velocity = Vector3.ZERO
	cling_time = 0.0
	boost_time = 0.0
	steer = 0.0
	stamina = 1.0
	is_exhausted = false
	sprinting = false
	reset_physics_interpolation()
	if visual:
		visual.snap_to_heading()

func give_boost(duration: float, min_speed: float) -> void:
	boost_time = max(boost_time, duration)
	speed = max(speed, min_speed)
	boosted.emit()

func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var brake := 0.0
	var steer_raw := 0.0
	var sprint_held := false
	if control_enabled:
		sprint_held = Input.is_action_pressed("sprint")
		throttle = Input.get_action_strength("accelerate")
		brake = Input.get_action_strength("brake")
		steer_raw = Input.get_axis("steer_right", "steer_left")
		if Input.is_action_just_pressed("jump"):
			jump_buf = jump_buffer_time
		jump_held = Input.is_action_pressed("jump")
	else:
		jump_held = false
		brake = 0.5  # rein in the critter when we don't have control (finish line)

	jump_buf = max(jump_buf - delta, 0.0)
	coyote = max(coyote - delta, 0.0)
	boost_time = max(boost_time - delta, 0.0)
	cling_cooldown = max(cling_cooldown - delta, 0.0)
	floor_boost_cooldown = max(floor_boost_cooldown - delta, 0.0)

	steer = move_toward(steer, steer_raw, steer_response * delta)
	_update_stamina(delta, sprint_held, throttle)

	# ---------------------------------------------------------------- wall cling
	if cling_time > 0.0:
		cling_time -= delta
		velocity = Vector3(0.0, max(velocity.y - gravity * 0.35 * delta, -3.0), 0.0)
		if jump_buf > 0.0:
			_wall_kick(steer_raw)
		elif cling_time <= 0.0:
			# Missed the timing: fall off the wall, most momentum gone.
			var out := cling_in_dir.bounce(cling_normal).normalized()
			heading = atan2(-out.x, -out.z)
			speed = cling_speed * 0.3
			velocity = forward() * speed + Vector3.UP * velocity.y
		move_and_slide()
		return

	# ---------------------------------------------------------------- speed
	var cur_max := current_max()
	if grounded:
		if throttle > 0.0:
			if speed < 0.0:
				speed = move_toward(speed, 0.0, brake_decel * throttle * delta)
			else:
				var t := clampf(1.12 - speed / cur_max, 0.12, 1.0)
				var mult := 1.6 if boost_time > 0.0 else (sprint_accel_mult if sprinting else 1.0)
				speed += accel * t * throttle * mult * delta
		if brake > 0.0:
			if speed > 0.5 or not control_enabled:
				speed = move_toward(speed, 0.0, brake_decel * brake * delta)
			elif throttle <= 0.0:
				speed = move_toward(speed, -reverse_max, accel * 0.5 * brake * delta)
		if throttle <= 0.0 and brake <= 0.0:
			speed = move_toward(speed, 0.0, coast_drag * delta)
		if speed > cur_max:
			# dropping out of a sprint/boost bleeds speed off gradually, not instantly
			speed = move_toward(speed, cur_max, (14.0 if speed > max_speed else 6.0) * delta)
		# steering scrubs a bit of speed at high speed: makes turns feel heavy
		var sf := clampf(speed / max_speed, 0.0, 1.0)
		speed -= absf(steer) * turn_scrub * speed * sf * delta
	else:
		speed = move_toward(speed, 0.0, air_drag * delta)
		if speed > boost_max_speed:
			speed = move_toward(speed, boost_max_speed, 10.0 * delta)

	# ---------------------------------------------------------------- steering
	var sfrac := clampf(absf(speed) / max_speed, 0.0, 1.3)
	var turn_rate := lerpf(turn_rate_slow, turn_rate_fast, clampf(sfrac, 0.0, 1.0))
	if sfrac > 1.0:
		turn_rate *= 0.85
	if not grounded:
		turn_rate *= air_steer_factor
	var dir_sign := -1.0 if speed < -0.1 else 1.0
	heading += steer * turn_rate * dir_sign * delta

	# ---------------------------------------------------------------- vertical
	var vy := velocity.y
	var horiz := forward() * speed
	if grounded:
		var n := get_floor_normal()
		vy = -(horiz.x * n.x + horiz.z * n.z) / maxf(n.y, 0.2)
	else:
		var g := gravity
		if vy < 0.0:
			g *= fall_gravity_mult
		elif not jump_held:
			g *= jump_release_mult
		vy -= g * delta
		vy = maxf(vy, -60.0)

	if jump_buf > 0.0 and (grounded or coyote > 0.0):
		jump_buf = 0.0
		coyote = 0.0
		vy = jump_velocity + maxf(vy, 0.0) * 0.5
		grounded = false
		jumped.emit()

	velocity = horiz + Vector3.UP * vy
	var prev_vy := vy
	var was_grounded := grounded
	move_and_slide()

	# ---------------------------------------------------------------- collisions
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		if absf(n.y) > 0.4:
			var c := col.get_collider()
			if n.y > 0.4 and c is Node and (c as Node).is_in_group("boost_floor") and floor_boost_cooldown <= 0.0:
				floor_boost_cooldown = 0.4
				give_boost(floor_boost_time, max_speed * 1.25)
			continue
		var wn := Vector3(n.x, 0.0, n.z).normalized()
		var in_dir := forward() * signf(speed if absf(speed) > 0.01 else 1.0)
		var impact := -in_dir.dot(wn)
		if impact <= 0.05:
			continue
		var collider := col.get_collider()
		var is_boost_wall := collider is Node and (collider as Node).is_in_group("boost_wall")
		if not is_on_floor() and absf(speed) > 4.0 and impact > 0.2 and cling_cooldown <= 0.0:
			# Slammed into a wall mid-air: grab it for a moment. Jump to kick off.
			cling_time = wall_cling_time
			cling_normal = wn
			cling_in_dir = in_dir
			cling_speed = absf(speed)
			cling_boost = is_boost_wall
			velocity = Vector3(0.0, maxf(velocity.y, -1.0), 0.0)
			if jump_buf > 0.0:
				_wall_kick(steer_raw)
			break
		else:
			# Grounded wall hit: slide along it and lose speed depending on angle.
			var tangent := (in_dir - wn * in_dir.dot(wn))
			if tangent.length() > 0.05 and impact < 0.9:
				tangent = tangent.normalized() * signf(speed if absf(speed) > 0.01 else 1.0)
				var new_heading := atan2(-tangent.x, -tangent.z)
				heading = lerp_angle(heading, new_heading, 0.6)
			var lost := impact * impact * 0.9
			if absf(speed) > 8.0 and impact > 0.5:
				bonked.emit(impact * absf(speed) / max_speed)
			speed *= (1.0 - lost)
			break

	grounded = is_on_floor()
	if grounded:
		if not was_grounded:
			kick_count = 0
			landed.emit(clampf(-prev_vy / 25.0, 0.0, 1.0))
		coyote = coyote_time
		air_time = 0.0
	else:
		air_time += delta

func _update_stamina(delta: float, held: bool, throttle: float) -> void:
	var can := held and not is_exhausted and stamina > 0.0 and throttle > 0.1 and speed > 2.0
	if grounded or not can:
		sprinting = can
	# airborne: keep whatever stance we jumped with, and don't drain
	if sprinting and grounded:
		stamina -= stamina_drain * delta
		regen_wait = stamina_regen_delay
		if stamina <= 0.0:
			stamina = 0.0
			is_exhausted = true
			sprinting = false
			exhausted.emit()
	elif not sprinting:
		regen_wait -= delta
		if regen_wait <= 0.0:
			stamina += (stamina_regen_exhausted if is_exhausted else stamina_regen) * delta
			if stamina >= 1.0:
				stamina = 1.0
				is_exhausted = false

## Called by a burst pod when we're inside its blast.
func hit_by_blast(center: Vector3) -> void:
	if cling_time > 0.0:
		return
	var airborne := not grounded or velocity.y > 0.0
	if airborne:
		# Blast jump: launched up and forward with a big boost.
		velocity.y = maxf(velocity.y, 12.0)
		boost_time = maxf(boost_time, 1.8)
		speed = maxf(speed + 6.0, boost_max_speed)
		grounded = false
		blast_jumped.emit()
		boosted.emit()
	else:
		# Ran into it on foot: stumble.
		speed *= 0.45
		velocity.y = 6.0
		grounded = false
		var away := global_position - center
		away.y = 0.0
		bonked.emit(0.8)

func _wall_kick(steer_raw: float) -> void:
	var n := cling_normal
	var d_in := cling_in_dir
	var out := d_in.bounce(n)
	if absf(steer_raw) > 0.2:
		# Steering at the moment of the kick picks which way along the wall to go:
		# this is what lets you take a 90 degree corner at full speed.
		var left := Vector3.UP.cross(d_in)
		var want := left * signf(steer_raw)
		var t := want - n * want.dot(n)
		if t.length() > 0.1:
			out = out.lerp(t.normalized(), clampf(absf(steer_raw), 0.0, 1.0) * 0.85)
	out.y = 0.0
	out = out.normalized()
	var away := out.dot(n)
	if away < 0.25:
		out = (out + n * (0.25 - away)).normalized()
	heading = atan2(-out.x, -out.z)
	speed = maxf(cling_speed * wall_kick_keep, wall_kick_min_speed)
	if cling_boost:
		boost_time = wall_boost_time
		speed = maxf(speed + 8.0, boost_max_speed)
	velocity = out * speed + Vector3.UP * wall_kick_up
	cling_time = 0.0
	cling_cooldown = 0.12
	jump_buf = 0.0
	kick_count += 1
	wall_kicked.emit(cling_boost)
	if cling_boost:
		boosted.emit()
