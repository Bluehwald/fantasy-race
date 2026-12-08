extends Node
class_name RivalAI
## Drives a rival critter: follows the track by section, jumps the gaps, wall-kicks the
## corners (or swings round a post), sprints while it has stamina and lashes its tongue
## at anyone just ahead.

var c: Critter
var skill := 1.0          # 0..1, how sharp its timing is
var lane := 0.0           # lateral offset in metres
var aggression := 0.6     # how eager it is to tongue-yank
var next_cp := 1          # mirrors the race state (main keeps it updated)

var jump_hold := 0.0
var think := 0.0
var stuck_time := 0.0
var want_respawn := false
var kick_lock := 0.0
var rng := RandomNumberGenerator.new()
var race_t := 0.0
var tongue_rest := 0.0

# For each "next checkpoint" index: where to aim, and the section's travel direction.
# Corner targets sit behind the corner walls so the rival runs into them and kicks.
const AIM := {
	1: [Vector2(0, -175), Vector2(0, -1)],
	2: [Vector2(0, -175), Vector2(0, -1)],
	3: [Vector2(160, -157), Vector2(1, 0)],
	4: [Vector2(160, -157), Vector2(1, 0)],
	5: [Vector2(140, 20), Vector2(0, 1)],
	6: [Vector2(140, 20), Vector2(0, 1)],
	7: [Vector2(-20, 1), Vector2(-1, 0)],
	0: [Vector2(-20, 1), Vector2(-1, 0)],
}
# [x0, x1, z0, z1] spots to jump (gaps, ramps, and in front of corner walls)
const JUMPS := [
	[-7, 7, -82, -79], [-7, 7, -153, -150], [48, 52, -164, -150], [91, 94, -164, -150],
	[133, 136, -164, -150], [133, 147, -43, -40], [133, 147, -8, -5], [78, 81, -6, 8], [4, 7, -6, 8],
]

func _ready() -> void:
	process_physics_priority = -10
	rng.randomize()

func _physics_process(delta: float) -> void:
	if c == null or not c.control_enabled:
		return
	jump_hold -= delta
	kick_lock -= delta
	race_t += delta
	tongue_rest -= delta
	c.in_throttle = 1.0
	c.in_brake = 0.0
	c.in_jump_held = jump_hold > 0.0
	c.in_sprint = not c.is_exhausted and c.stamina > 0.25 * (1.0 - skill) and (c.sprinting or c.stamina > 0.6)

	var p := Vector2(c.global_position.x, c.global_position.z)
	var aim: Array = AIM[next_cp]
	var target: Vector2 = aim[0]
	var dir: Vector2 = aim[1]
	target += Vector2(-dir.y, dir.x) * lane
	var to := target - p
	var want := atan2(-to.x, -to.y)
	var diff := wrapf(want - c.heading, -PI, PI)
	var steer := clampf(diff * 2.2, -1.0, 1.0)
	if c.is_clinging():
		steer = -1.0  # clockwise track: always kick right
		if c.cling_time < c.wall_cling_time - lerpf(0.2, 0.04, skill) and jump_hold <= 0.0:
			_jump()
		kick_lock = 0.45
	elif kick_lock > 0.0:
		steer = 0.0
	if c.tongue == Critter.Tongue.LATCHED:
		# swing until we face down the next straight, then let go
		var next_dir: Vector2 = (AIM[(next_cp + 1) % 8] as Array)[1]
		var f := c.forward()
		c.in_tongue_held = Vector2(f.x, f.z).dot(next_dir) < 0.92
		steer = 0.0
	else:
		c.in_tongue_held = false
	c.in_steer = steer

	if c.grounded and jump_hold <= -0.1:
		for z in JUMPS:
			if p.x >= z[0] and p.x <= z[1] and p.y >= z[2] and p.y <= z[3]:
				if rng.randf() < 0.85 + skill * 0.15:
					_jump()
				break

	think -= delta
	if think <= 0.0:
		think = rng.randf_range(0.2, 0.5)
		_maybe_tongue()

	if absf(c.speed) < 4.0 and not c.is_clinging():
		stuck_time += delta
		if stuck_time > 2.0:
			want_respawn = true
			stuck_time = 0.0
	else:
		stuck_time = 0.0

func _maybe_tongue() -> void:
	if c.tongue != Critter.Tongue.IDLE or c.tongue_cooldown > 0.0 or race_t < 3.0:
		return
	for t in c.tongue_targets:
		if t == c or not is_instance_valid(t):
			continue
		var rel: Vector3 = (t as Node3D).global_position - c.global_position
		rel.y = 0.0
		var d := rel.length()
		var ang := rad_to_deg(c.forward().angle_to(rel))
		if t is Critter:
			if tongue_rest <= 0.0 and d > 6.0 and d < c.tongue_range - 4.0 and ang < 25.0 and rng.randf() < aggression:
				c.in_tongue_pressed = true
				tongue_rest = rng.randf_range(3.0, 7.0)
				return
		elif next_cp % 2 == 0 and skill > 0.5 and d < 16.0 and d > 6.0 and ang > 25.0 and ang < 70.0 and c.grounded and rng.randf() < 0.5:
			# sometimes swing round the corner post instead of wall-kicking
			c.in_tongue_pressed = true
			c.in_tongue_held = true
			return

func _jump() -> void:
	c.in_jump_pressed = true
	jump_hold = 0.35
