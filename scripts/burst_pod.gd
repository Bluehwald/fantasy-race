extends Node3D
class_name BurstPod
## A seed pod the rider lobs ahead. It lands, its fuse runs down, and it bursts.
## Jump through the burst for a launch + boost; run into it on foot and you stumble.

signal burst(pos: Vector3)

const GRAVITY := 32.0
const FUSE_AFTER_LANDING := 0.35
const FLIGHT_TIME := 0.45
const MAX_FUSE := 1.6
const BLAST_RADIUS := 4.8
const BLAST_TIME := 0.22

var vel := Vector3.ZERO
var critter: Critter
var landed := false
var age := 0.0
var fuse := FUSE_AFTER_LANDING
var bursting := -1.0
var hit_done := false

var pod_mesh: MeshInstance3D
var pod_mat: StandardMaterial3D
var blast_mesh: MeshInstance3D
var blast_mat: StandardMaterial3D

func _ready() -> void:
	pod_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.55
	sm.height = 1.0
	pod_mesh.mesh = sm
	pod_mat = StandardMaterial3D.new()
	pod_mat.albedo_color = Color(0.55, 0.2, 0.75)
	pod_mat.emission_enabled = true
	pod_mat.emission = Color(1.0, 0.3, 0.9)
	pod_mat.emission_energy_multiplier = 0.0
	pod_mesh.material_override = pod_mat
	add_child(pod_mesh)
	var stem := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.04
	cm.bottom_radius = 0.1
	cm.height = 0.45
	stem.mesh = cm
	stem.position.y = 0.6
	var stm := StandardMaterial3D.new()
	stm.albedo_color = Color(0.3, 0.6, 0.2)
	stem.material_override = stm
	pod_mesh.add_child(stem)

	blast_mesh = MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 1.0
	bm.height = 2.0
	blast_mesh.mesh = bm
	blast_mat = StandardMaterial3D.new()
	blast_mat.albedo_color = Color(1.0, 0.55, 0.95, 0.6)
	blast_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blast_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blast_mat.emission_enabled = true
	blast_mat.emission = Color(1.0, 0.5, 0.9)
	blast_mat.emission_energy_multiplier = 2.5
	blast_mesh.material_override = blast_mat
	blast_mesh.visible = false
	add_child(blast_mesh)

func _physics_process(delta: float) -> void:
	age += delta
	if bursting >= 0.0:
		bursting += delta
		var k := bursting / BLAST_TIME
		blast_mesh.scale = Vector3.ONE * lerpf(0.5, BLAST_RADIUS, minf(k, 1.0))
		blast_mat.albedo_color.a = 0.6 * (1.0 - clampf((bursting - BLAST_TIME) / 0.25, 0.0, 1.0))
		if not hit_done and bursting < BLAST_TIME + 0.12 and critter:
			var cpos := critter.global_position + Vector3.UP * 1.3
			if cpos.distance_to(global_position) < maxf(BLAST_RADIUS * minf(k, 1.0), 3.0) + 1.2:
				hit_done = true
				critter.hit_by_blast(global_position)
		if bursting > BLAST_TIME + 0.3:
			queue_free()
		return

	if not landed:
		vel.y -= GRAVITY * delta
		var from := global_position
		var to := from + vel * delta
		var q := PhysicsRayQueryParameters3D.create(from, to + vel.normalized() * 0.5)
		if critter:
			q.exclude = [critter.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			var n: Vector3 = hit.normal
			if n.y > 0.5:
				global_position = hit.position + Vector3.UP * 0.5
				landed = true
				vel = Vector3.ZERO
			else:
				# bounced off a wall: drop straight down
				vel.x = 0.0
				vel.z = 0.0
				global_position = hit.position + n * 0.6
		else:
			global_position = to
		pod_mesh.rotation.x += delta * 10.0
		if global_position.y < -20.0:
			queue_free()
			return
	else:
		fuse -= delta
		pod_mesh.rotation.x = lerpf(pod_mesh.rotation.x, 0.0, 0.2)
	# blink faster as the fuse runs down; swell just before popping
	var urgency := 1.0 - clampf(fuse / FUSE_AFTER_LANDING, 0.0, 1.0) if landed else 0.0
	pod_mat.emission_energy_multiplier = (0.5 + 0.5 * sin(age * (12.0 + urgency * 30.0))) * (1.0 + urgency * 3.0)
	pod_mesh.scale = Vector3.ONE * (1.0 + urgency * 0.35)
	if (landed and fuse <= 0.0) or age > MAX_FUSE:
		_burst()

func _burst() -> void:
	bursting = 0.0
	pod_mesh.visible = false
	blast_mesh.visible = true
	blast_mesh.scale = Vector3.ONE * 0.5
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 40
	p.lifetime = 0.6
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	p.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.7, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = m
	p.spread = 180.0
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 16.0
	p.gravity = Vector3(0, -12, 0)
	p.damping_min = 4.0
	p.damping_max = 6.0
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	add_child(p)
	p.emitting = true
	burst.emit(global_position)
