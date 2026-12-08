extends Node3D
class_name CritterVisual
## Primitive-built critter + rider, with procedural gallop, lean, squash and stretch.
## Everything here is cosmetic; it reads state from the Critter body.

var critter: Critter

var yaw := 0.0
var phase := 0.0
var squash := 0.0          # >0 squashed, <0 stretched
var squash_vel := 0.0
var lean := 0.0
var pitch := 0.0
var spin := 0.0            # extra yaw flourish after a wall kick
var ear_lag := 0.0
var rider_lag := Vector2.ZERO
var last_step_side := 0
var quad := 0.0            # 0 = upright on hind legs, 1 = on all fours (sprinting)
var lunge := 0.0
var throw_t := 0.0
const STAND_PITCH := 0.8

var root: Node3D
var body: Node3D
var head: Node3D
var legs: Array[Node3D] = []
var ears: Array[Node3D] = []
var tail: Node3D
var rider: Node3D
var rider_arms: Array[Node3D] = []
var dust: CPUParticles3D
var trail: CPUParticles3D
var puff: CPUParticles3D
var sparks: CPUParticles3D

var FUR := Color(0.18, 0.62, 0.58)
var BELLY := Color(0.95, 0.92, 0.80)
var HORN := Color(1.0, 0.78, 0.30)
var RIDER_SUIT := Color(0.20, 0.30, 0.75)
var RIDER_SCARF := Color(0.90, 0.25, 0.20)

var tongue_mesh: MeshInstance3D
var tongue_tip_mesh: MeshInstance3D
var stun_spin := 0.0

func _ready() -> void:
	root = Node3D.new()
	add_child(root)
	body = Node3D.new()
	body.position.y = 1.55
	root.add_child(body)

	# torso: a squashed sphere
	_mesh(body, _sphere(1.0), FUR, Vector3.ZERO, Vector3(1.15, 0.95, 1.45))
	_mesh(body, _sphere(1.0), BELLY, Vector3(0, -0.28, -0.1), Vector3(0.95, 0.7, 1.25))
	# head
	head = Node3D.new()
	head.position = Vector3(0, 0.55, -1.35)
	body.add_child(head)
	_mesh(head, _sphere(0.7), FUR, Vector3.ZERO, Vector3(1, 0.9, 1.05))
	_mesh(head, _sphere(0.45), BELLY, Vector3(0, -0.18, -0.45), Vector3(1.0, 0.7, 0.8))  # snout
	_mesh(head, _sphere(0.12), Color(0.08, 0.08, 0.1), Vector3(-0.32, 0.18, -0.52))
	_mesh(head, _sphere(0.12), Color(0.08, 0.08, 0.1), Vector3(0.32, 0.18, -0.52))
	_mesh(head, _sphere(0.045), Color.WHITE, Vector3(-0.35, 0.23, -0.62))
	_mesh(head, _sphere(0.045), Color.WHITE, Vector3(0.29, 0.23, -0.62))
	var horn := _mesh(head, _cone(0.16, 0.5), HORN, Vector3(0, 0.72, -0.2))
	horn.rotation.x = -0.35
	for side in [-1.0, 1.0]:
		var ear_pivot := Node3D.new()
		ear_pivot.position = Vector3(0.42 * side, 0.45, 0.15)
		head.add_child(ear_pivot)
		var ear := _mesh(ear_pivot, _sphere(0.5), FUR, Vector3(0.0, 0.0, 0.5), Vector3(0.35, 0.12, 1.0))
		ear.rotation.z = 0.0
		ears.append(ear_pivot)
	# legs: pivot at the hip so they can swing
	var leg_pos := [Vector3(-0.6, -0.45, -0.75), Vector3(0.6, -0.45, -0.75), Vector3(-0.6, -0.45, 0.8), Vector3(0.6, -0.45, 0.8)]
	for p in leg_pos:
		var pivot := Node3D.new()
		pivot.position = p
		body.add_child(pivot)
		_mesh(pivot, _capsule(0.28, 1.1), FUR, Vector3(0, -0.45, 0))
		_mesh(pivot, _sphere(0.3), BELLY, Vector3(0, -0.95, -0.08), Vector3(1.0, 0.6, 1.2))
		legs.append(pivot)
	# tail
	tail = Node3D.new()
	tail.position = Vector3(0, 0.3, 1.35)
	body.add_child(tail)
	_mesh(tail, _sphere(0.4), BELLY, Vector3(0, 0.25, 0.25), Vector3(0.9, 0.9, 1.2))

	# rider sits on the back
	rider = Node3D.new()
	rider.position = Vector3(0, 0.95, 0.15)
	body.add_child(rider)
	_mesh(rider, _capsule(0.32, 0.9), RIDER_SUIT, Vector3(0, 0.35, 0))
	_mesh(rider, _sphere(0.36), Color(1.0, 0.85, 0.7), Vector3(0, 1.05, 0))
	_mesh(rider, _sphere(0.4), Color(0.95, 0.95, 0.98), Vector3(0, 1.15, 0.03), Vector3(1.0, 0.75, 1.0)) # helmet
	_mesh(rider, _sphere(0.11), Color(0.1, 0.1, 0.1), Vector3(-0.13, 1.05, -0.32))
	_mesh(rider, _sphere(0.11), Color(0.1, 0.1, 0.1), Vector3(0.13, 1.05, -0.32))
	_mesh(rider, _cylinder(0.3, 0.12), RIDER_SCARF, Vector3(0, 0.78, 0))
	var scarf_tail := _mesh(rider, _box(Vector3(0.18, 0.08, 0.6)), RIDER_SCARF, Vector3(0.1, 0.78, 0.45))
	scarf_tail.rotation.x = 0.3
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.33 * side, 0.6, -0.05)
		rider.add_child(arm)
		_mesh(arm, _capsule(0.1, 0.55), RIDER_SUIT, Vector3(0, -0.05, -0.25)).rotation.x = PI * 0.5
		rider_arms.append(arm)
	# reins
	_mesh(body, _box(Vector3(0.04, 0.04, 1.1)), Color(0.4, 0.25, 0.1), Vector3(-0.3, 0.95, -0.55))
	_mesh(body, _box(Vector3(0.04, 0.04, 1.1)), Color(0.4, 0.25, 0.1), Vector3(0.3, 0.95, -0.55))

	_make_particles()
	tongue_mesh = MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.22, 0.12, 1.0)
	tongue_mesh.mesh = tb
	var tmat := _mat(Color(1.0, 0.42, 0.55))
	tongue_mesh.material_override = tmat
	tongue_mesh.top_level = true
	tongue_mesh.visible = false
	add_child(tongue_mesh)
	tongue_tip_mesh = _mesh(self, _sphere(0.35), Color(1.0, 0.35, 0.5))
	tongue_tip_mesh.top_level = true
	tongue_tip_mesh.visible = false

func _make_particles() -> void:
	dust = CPUParticles3D.new()
	dust.amount = 48
	dust.lifetime = 0.7
	dust.mesh = _sphere(0.25)
	dust.material_override = _mat(Color(0.85, 0.78, 0.6, 0.8), true)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(0.8, 0.1, 0.3)
	dust.position = Vector3(0, 0.2, 1.0)
	dust.direction = Vector3(0, 1, 1)
	dust.spread = 35.0
	dust.initial_velocity_min = 1.5
	dust.initial_velocity_max = 3.5
	dust.gravity = Vector3(0, -2, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.3
	dust.scale_amount_curve = _fade_curve()
	dust.local_coords = false
	dust.emitting = false
	root.add_child(dust)

	trail = CPUParticles3D.new()
	trail.amount = 80
	trail.lifetime = 0.45
	trail.mesh = _sphere(0.3)
	trail.material_override = _mat(Color(1.0, 0.6, 0.1), false, true)
	trail.position = Vector3(0, 1.4, 1.6)
	trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	trail.emission_sphere_radius = 0.6
	trail.direction = Vector3(0, 0.3, 1)
	trail.spread = 20.0
	trail.initial_velocity_min = 2.0
	trail.initial_velocity_max = 4.0
	trail.gravity = Vector3.ZERO
	trail.scale_amount_curve = _fade_curve()
	trail.local_coords = false
	trail.emitting = false
	root.add_child(trail)

	puff = CPUParticles3D.new()
	puff.amount = 28
	puff.lifetime = 0.6
	puff.one_shot = true
	puff.explosiveness = 1.0
	puff.mesh = _sphere(0.35)
	puff.material_override = _mat(Color(0.9, 0.85, 0.7, 0.85), true)
	puff.direction = Vector3(0, 0.25, 0)
	puff.spread = 180.0
	puff.flatness = 0.8
	puff.initial_velocity_min = 4.0
	puff.initial_velocity_max = 7.0
	puff.damping_min = 6.0
	puff.damping_max = 8.0
	puff.gravity = Vector3(0, 1, 0)
	puff.scale_amount_curve = _fade_curve()
	puff.local_coords = false
	puff.emitting = false
	puff.position.y = 0.2
	root.add_child(puff)

	sparks = CPUParticles3D.new()
	sparks.amount = 36
	sparks.lifetime = 0.5
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.mesh = _box(Vector3(0.15, 0.15, 0.15))
	sparks.material_override = _mat(Color(1.0, 0.95, 0.5), false, true)
	sparks.direction = Vector3(0, 0, 1)
	sparks.spread = 70.0
	sparks.initial_velocity_min = 6.0
	sparks.initial_velocity_max = 12.0
	sparks.gravity = Vector3(0, -15, 0)
	sparks.scale_amount_curve = _fade_curve()
	sparks.local_coords = false
	sparks.emitting = false
	sparks.position = Vector3(0, 1.5, -1.6)
	root.add_child(sparks)

	critter.landed.connect(_on_landed)
	critter.jumped.connect(_on_jumped)
	critter.wall_kicked.connect(_on_wall_kicked)
	critter.bonked.connect(_on_bonked)

func throw_anim() -> void:
	throw_t = 0.35

func snap_to_heading() -> void:
	yaw = critter.heading
	spin = 0.0

func _on_landed(impact: float) -> void:
	squash_vel -= 6.0 + impact * 14.0
	if impact > 0.15:
		puff.amount = int(12 + impact * 20)
		puff.restart()
		puff.emitting = true

func _on_jumped() -> void:
	squash_vel += 9.0
	puff.amount = 12
	puff.restart()
	puff.emitting = true

func _on_wall_kicked(_boosted: bool) -> void:
	# sparks at the wall we just left (behind us now, we already turned)
	sparks.global_position = critter.global_position + critter.cling_normal * -1.2 + Vector3.UP * 1.5
	sparks.direction = Vector3(0, 0.3, 1)
	sparks.restart()
	sparks.emitting = true
	squash_vel += 12.0
	# a little barrel-roll flourish
	spin = 0.6 * signf(wrapf(critter.heading - yaw, -PI, PI))

func _on_bonked(strength: float) -> void:
	squash_vel -= 8.0 * strength

func _process(delta: float) -> void:
	if critter == null:
		return
	var spd := critter.speed
	var sf := clampf(absf(spd) / critter.max_speed, 0.0, 1.4)
	var grounded := critter.grounded
	var clinging := critter.is_clinging()

	# yaw follows heading quickly; the wall-kick flourish unwinds a full spin
	yaw = lerp_angle(yaw, critter.heading, 1.0 - exp(-14.0 * delta))
	spin = lerpf(spin, 0.0, 1.0 - exp(-6.0 * delta))
	root.rotation.y = yaw

	# lean into turns, harder when fast
	var target_lean := critter.steer * 0.32 * clampf(sf, 0.0, 1.0)
	if not grounded:
		target_lean *= 0.5
	lean = lerpf(lean, target_lean, 1.0 - exp(-8.0 * delta))

	# pitch: nose up when rising, down when falling
	var target_pitch := 0.0
	if clinging:
		target_pitch = 0.5
	elif not grounded:
		target_pitch = clampf(critter.velocity.y * 0.025, -0.4, 0.35)
	pitch = lerpf(pitch, target_pitch, 1.0 - exp(-10.0 * delta))

	# squash spring
	var k := 180.0
	var damp := 14.0
	squash_vel += (-k * squash - damp * squash_vel) * delta
	squash += squash_vel * delta
	squash = clampf(squash, -0.45, 0.45)
	var sq := squash
	body.scale = Vector3(1.0 - sq * 0.5, 1.0 + sq, 1.0 - sq * 0.5)

	# stance: upright on the hind legs normally, drops onto all fours to sprint
	var want_quad := 1.0 if critter.sprinting else 0.0
	if not grounded and not clinging:
		want_quad = quad  # keep the stance we jumped with
	if want_quad > quad + 0.5 and quad < 0.05:
		lunge = 1.0  # the "lean forward and go" moment
	quad = move_toward(quad, want_quad, delta * 5.0)
	lunge = move_toward(lunge, 0.0, delta * 3.0)
	var biped := 1.0 - quad
	var stand := biped * STAND_PITCH - lunge * 0.25

	var bob := 0.0
	var gallop_pitch := 0.0
	var amp := clampf(sf, 0.25, 1.0)
	var front_swing := 0.0
	var back_l := 0.0
	var back_r := 0.0
	if grounded and absf(spd) > 0.5:
		var prev := phase
		phase += delta * (5.0 + absf(spd) * lerpf(0.55, 0.42, quad)) * signf(spd)
		# quadruped gallop
		var q_bob := absf(sin(phase)) * 0.38 * amp
		var q_pitch := sin(phase * 2.0) * 0.09 * amp
		# biped run: hind legs alternate, two footfalls per cycle
		var b_bob := absf(sin(phase)) * 0.28 * amp
		bob = lerpf(b_bob, q_bob, quad)
		gallop_pitch = q_pitch * quad + sin(phase * 2.0) * 0.04 * amp * biped
		var q_fl := sin(phase) * 0.95 * amp
		var q_bl := sin(phase + PI * 0.85) * 0.95 * amp
		front_swing = lerpf(0.9 + sin(phase) * 0.15 * amp, q_fl, quad)
		back_l = lerpf(sin(phase) * 1.0 * amp, q_bl, quad)
		back_r = lerpf(sin(phase + PI) * 1.0 * amp, sin(phase + PI * 0.85 + 0.35) * 0.95 * amp, quad)
		legs[0].rotation.x = front_swing - stand
		legs[1].rotation.x = lerpf(front_swing, sin(phase + 0.35) * 0.95 * amp, quad) - stand
		legs[2].rotation.x = back_l - stand
		legs[3].rotation.x = back_r - stand
		if int(floor(prev / PI)) != int(floor(phase / PI)):
			critter.footstep.emit(amp)
	elif not grounded:
		var tuck := 1.0 if not clinging else -0.6
		var r := 1.0 - exp(-12.0 * delta)
		legs[0].rotation.x = lerpf(legs[0].rotation.x, 0.9 * tuck - stand * 0.5, r)
		legs[1].rotation.x = lerpf(legs[1].rotation.x, 0.9 * tuck - stand * 0.5, r)
		legs[2].rotation.x = lerpf(legs[2].rotation.x, -0.9 * tuck - stand, r)
		legs[3].rotation.x = lerpf(legs[3].rotation.x, -0.9 * tuck - stand, r)
	else:
		var r := 1.0 - exp(-10.0 * delta)
		legs[0].rotation.x = lerpf(legs[0].rotation.x, biped * 0.9 - stand, r)
		legs[1].rotation.x = lerpf(legs[1].rotation.x, biped * 0.9 - stand, r)
		legs[2].rotation.x = lerpf(legs[2].rotation.x, -stand, r)
		legs[3].rotation.x = lerpf(legs[3].rotation.x, -stand, r)
		var breath := 0.012 if critter.is_exhausted else 0.003
		bob = sin(Time.get_ticks_msec() * breath) * (0.06 if critter.is_exhausted else 0.03)

	# pivot the upright stance around the hind hips so the feet stay on the ground
	var p_total := pitch + gallop_pitch + stand
	var hip_y := -0.45 * cos(p_total) - 0.8 * sin(p_total)
	var hip_z := -0.45 * sin(p_total) + 0.8 * cos(p_total)
	body.position = Vector3(0.0, 1.55 + bob + (-0.45 - hip_y) - biped * 0.15, (0.8 - hip_z) * 0.6)
	body.rotation = Vector3(p_total, 0.0, lean + spin)

	# ears flop behind with speed and lag vertical motion
	var ear_target := -0.25 + clampf(critter.velocity.y * 0.03, -0.5, 0.5) - sf * 0.25 + stand * 0.4
	ear_lag = lerpf(ear_lag, ear_target, 1.0 - exp(-6.0 * delta))
	for i in ears.size():
		ears[i].rotation.x = ear_lag + sin(phase * 2.0 + i) * 0.1 * sf
		ears[i].rotation.y = -0.25 if i == 0 else 0.25
	tail.rotation.x = -0.3 - sin(phase * 2.0) * 0.3 * sf - biped * 0.4
	var droop := 0.35 if critter.is_exhausted else 0.0
	head.rotation.x = -gallop_pitch * 1.5 - pitch * 0.4 - stand * 0.85 - droop + lunge * 0.2

	# rider: stays roughly upright, lags behind the mount and tucks in when sprinting
	var rider_target := Vector2(lean * 1.5, -sf * lerpf(0.2, 0.55, quad) - bob * 0.4)
	if not grounded:
		rider_target.y = -0.15 + clampf(-critter.velocity.y * 0.02, -0.3, 0.4)
	rider_lag = rider_lag.lerp(rider_target, 1.0 - exp(-7.0 * delta))
	rider.rotation = Vector3(rider_lag.y - stand * 0.9, 0.0, rider_lag.x)
	rider.position.y = 0.95 - bob * 0.25 + (0.25 if not grounded and critter.velocity.y > 2.0 else 0.0) * 0.5
	throw_t = maxf(throw_t - delta, 0.0)
	for i in rider_arms.size():
		var arm_x := -0.2 + sin(phase) * 0.1 * sf
		if i == 1 and throw_t > 0.0:
			var tk := throw_t / 0.35
			arm_x = lerpf(-0.2, 2.6, sin(tk * PI))  # overhead lob
		rider_arms[i].rotation.x = arm_x

	# tongue
	var out := critter.tongue != Critter.Tongue.IDLE
	tongue_mesh.visible = out
	tongue_tip_mesh.visible = out
	if out:
		var a := head.global_position + root.global_basis.z * -0.6
		var b := critter.tongue_tip
		var tl := a.distance_to(b)
		if tl > 0.05:
			tongue_mesh.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
			tongue_mesh.scale = Vector3(1, 1, tl)
		tongue_tip_mesh.global_position = b
	# spin-out when yanked
	if critter.stun_time > 0.0:
		stun_spin += delta * 18.0
	else:
		stun_spin = lerp_angle(stun_spin, 0.0, 1.0 - exp(-10.0 * delta))
	root.rotation.y = yaw + stun_spin

	dust.emitting = grounded and absf(spd) > 7.0
	trail.emitting = critter.boost_time > 0.0

# --- helpers ----------------------------------------------------------------

func _mat(c: Color, transparent := false, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.75
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emissive:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _mesh(parent: Node3D, m: Mesh, c: Color, pos := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(c)
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 20
	s.rings = 12
	return s

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c

func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	return c

func _cylinder(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	return c

func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

func _fade_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0))
	return c
