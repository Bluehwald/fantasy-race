extends Camera3D
class_name ChaseCamera
## Chase cam that swings behind the critter with a little lag, pulls back and widens
## FOV with speed, and shakes on hard landings / bonks.

var target: Critter
var cam_yaw := 0.0
var cam_height := 0.0
var shake := 0.0
var fov_kick := 0.0
var look_pos := Vector3.ZERO

const BASE_FOV := 66.0

func _ready() -> void:
	top_level = true
	fov = BASE_FOV
	far = 900.0
	# the camera is moved in _process from interpolated transforms
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func attach(t: Critter) -> void:
	target = t
	t.landed.connect(func(impact: float): shake = maxf(shake, impact * 0.5))
	t.bonked.connect(func(s: float): shake = maxf(shake, 0.25 + s * 0.5))
	t.wall_kicked.connect(_on_kick)
	t.boosted.connect(func(): fov_kick = maxf(fov_kick, 10.0))
	snap()

func _on_kick(b: bool) -> void:
	shake = maxf(shake, 0.15)
	fov_kick = maxf(fov_kick, 8.0 if b else 4.0)

func snap() -> void:
	cam_yaw = target.heading
	var tp := target.global_position
	cam_height = tp.y
	global_position = _desired(tp, 0.0)
	look_pos = tp + Vector3.UP * 1.8
	look_at(look_pos)

func _desired(tp: Vector3, sf: float) -> Vector3:
	var back := Vector3(sin(cam_yaw), 0.0, cos(cam_yaw))
	var dist := 7.5 + sf * 2.5
	var h := 3.6 + sf * 0.6
	return Vector3(tp.x, cam_height, tp.z) + back * dist + Vector3.UP * h

func _process(delta: float) -> void:
	if target == null:
		return
	var tp := target.get_global_transform_interpolated().origin
	var sf := clampf(absf(target.speed) / target.max_speed, 0.0, 1.5)

	# yaw follows heading with lag; faster when the gap is large (after wall kicks)
	var diff := wrapf(target.heading - cam_yaw, -PI, PI)
	var rate := 3.2 + absf(diff) * 3.0
	if target.is_clinging():
		rate = 1.0
	cam_yaw += diff * (1.0 - exp(-rate * delta))

	# vertical follow is softer in the air so jumps read as jumps
	var vrate := 9.0 if target.grounded else 3.5
	if tp.y < cam_height - 6.0:
		vrate = 6.0
	cam_height = lerpf(cam_height, tp.y, 1.0 - exp(-vrate * delta))

	var want := _desired(tp, sf)
	global_position = global_position.lerp(want, 1.0 - exp(-14.0 * delta))

	var fwd := target.forward()
	var want_look := tp + Vector3.UP * 1.8 + fwd * (3.0 + sf * 4.0)
	want_look.y = lerpf(cam_height, tp.y, 0.5) + 1.8
	look_pos = look_pos.lerp(want_look, 1.0 - exp(-16.0 * delta))
	look_at(look_pos)

	shake = move_toward(shake, 0.0, delta * 1.8)
	if shake > 0.0:
		var t := Time.get_ticks_msec() * 0.05
		h_offset = sin(t * 1.7) * shake * 0.35
		v_offset = cos(t * 2.3) * shake * 0.35
	else:
		h_offset = 0.0
		v_offset = 0.0

	fov_kick = move_toward(fov_kick, 0.0, delta * 12.0)
	var boost_fov := 8.0 if target.boost_time > 0.0 else 0.0
	var want_fov := BASE_FOV + sf * 12.0 + boost_fov + fov_kick
	fov = lerpf(fov, want_fov, 1.0 - exp(-5.0 * delta))
