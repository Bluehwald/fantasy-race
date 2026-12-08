extends Node3D
class_name Level
## Builds the test circuit out of boxes and wedges. One lap, clockwise when seen from above:
##   A: start straight (north)  -> ramp + gap
##   B: landing straight         -> corner 1: dead-end wall with a BOOST PAD (wall-kick right)
##   C: east run with two gaps   -> corner 2: plain wall (wall-kick right)
##   D: south run: plateau, floor boost, pit -> corner 3: BOOST PAD wall
##   E: west run: floor boost, ramp, long gap -> corner 4: BOOST PAD wall back onto A


const W := 14.0      # track width
const WALL_H := 4.5
const OUTER_H := 8.0   # corner/outer walls are taller so big launches get caught (and can be kicked off)

var ground_mat: ShaderMaterial
var wall_mat: ShaderMaterial
var boost_mat: ShaderMaterial
var ramp_mat: ShaderMaterial

## index -> {pos, yaw}
var checkpoints: Array[Dictionary] = []
var posts: Array[Node3D] = []
var boost_pads: Array[Transform3D] = []

func build() -> void:
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = load("res://shaders/ground.gdshader")
	ramp_mat = ShaderMaterial.new()
	ramp_mat.shader = load("res://shaders/ground.gdshader")
	ramp_mat.set_shader_parameter("color_a", Color(0.93, 0.80, 0.45))
	ramp_mat.set_shader_parameter("color_b", Color(0.85, 0.70, 0.38))
	wall_mat = ShaderMaterial.new()
	wall_mat.shader = load("res://shaders/wall.gdshader")
	boost_mat = ShaderMaterial.new()
	boost_mat.shader = load("res://shaders/boost.gdshader")

	# ---------------- A: start straight, heading -Z
	floor_rect(-7, 7, -70, 8)
	wall_x(-7, -70, 8, -1, OUTER_H)          # west
	wall_x(7, -70, -6, 1)           # east (opening at the south for E)
	floor_boost(Vector3(0, 0, -50), 0.0)
	ramp(Vector3(0, 0, -70), 0.0, W, 12.0, 2.6)
	finish_line(Vector3(0, 0, -20))
	# ---------------- gap z -82 .. -96
	# ---------------- B
	floor_rect(-7, 7, -164, -96)
	wall_x(-7, -164, -96, -1, OUTER_H)
	wall_x(7, -150, -96, 1)
	# ---------------- corner 1 (north wall, runs the full top edge)
	wall_z(-164, -7, 147, -1, OUTER_H)
	wall_pad(Vector3(0, 0, -164), Vector3(0, 0, 1))
	# ---------------- C, heading +X
	floor_rect(7, 52, -164, -150)
	wall_z(-150, 7, 52, 1)
	# gap 52..64
	floor_rect(64, 86, -164, -150)
	ramp(Vector3(86, 0, -157), -PI * 0.5, W, 8.0, 2.0)
	# gap 94..108
	floor_rect(108, 147, -164, -150)
	wall_z(-150, 108, 133, 1)
	# ---------------- corner 2: plain wall
	wall_x(147, -164, 8, 1, OUTER_H)
	# ---------------- D, heading +Z
	floor_rect(133, 147, -150, -40)
	wall_x(133, -150, -40, -1)
	ramp(Vector3(140, 0, -122), PI, W, 10.0, 3.0)
	block(133, 147, -112, -84, 0.0, 3.0, ground_mat)   # plateau, drop off at -84
	floor_boost(Vector3(140, 0, -62), PI)
	# pit z -40 .. -26
	floor_rect(133, 147, -26, 8)
	wall_x(133, -26, -6, -1)
	# ---------------- corner 3: south wall with boost pad
	wall_z(8, -7, 147, 1, OUTER_H)
	wall_pad(Vector3(140, 0, 8), Vector3(0, 0, -1))
	# ---------------- E, heading -X
	floor_rect(78, 133, -6, 8)
	wall_z(-6, 78, 133, -1)
	floor_boost(Vector3(104, 0, 1), PI * 0.5)
	ramp(Vector3(86, 0, 1), PI * 0.5, W, 8.0, 2.4)
	# long gap 48 .. 78 (take the boost!)
	floor_rect(7, 48, -6, 8)
	wall_z(-6, 7, 48, -1)
	# ---------------- corner 4: west wall pad back onto A
	wall_pad(Vector3(-7, 0, 1), Vector3(1, 0, 0))

	# ---------------- tongue posts on the inside of each corner: lash one and hold to swing round
	tongue_post(Vector3(8.5, 0, -148.5))
	tongue_post(Vector3(131.5, 0, -148.5))
	tongue_post(Vector3(131.5, 0, -7.5))
	tongue_post(Vector3(8.5, 0, -7.5))

	# ---------------- checkpoints (must be hit in order; also respawn points)
	add_checkpoint(Vector3(0, 0, -20), 0.0, Vector3(0, 0, -24))          # 0 finish
	add_checkpoint(Vector3(0, 0, -102), 0.0, Vector3(0, 0, -104))        # 1
	add_checkpoint(Vector3(20, 0, -157), -PI * 0.5, Vector3(22, 0, -157)) # 2
	add_checkpoint(Vector3(114, 0, -157), -PI * 0.5, Vector3(116, 0, -157)) # 3
	add_checkpoint(Vector3(140, 0, -142), PI, Vector3(140, 0, -140))     # 4
	add_checkpoint(Vector3(140, 0, -20), PI, Vector3(140, 0, -18))       # 5
	add_checkpoint(Vector3(124, 0, 1), PI * 0.5, Vector3(122, 0, 1))     # 6
	add_checkpoint(Vector3(40, 0, 1), PI * 0.5, Vector3(38, 0, 1))       # 7

	decorate()

# --- pieces -------------------------------------------------------------------

func block(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, mat: Material, group := "") -> StaticBody3D:
	var size := Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0))
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var body := StaticBody3D.new()
	body.position = center
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	if group != "":
		body.add_to_group(group)
	add_child(body)
	return body

func floor_rect(x0: float, x1: float, z0: float, z1: float) -> void:
	block(x0, x1, z0, z1, -3.0, 0.0, ground_mat)

## wall along Z at x. side: -1 = wall sits on the -X side of x, +1 on the +X side
func wall_x(x: float, z0: float, z1: float, side: int, h := WALL_H) -> void:
	block(x, x + side * 1.0, z0, z1, -3.0, h, wall_mat)

func wall_z(z: float, x0: float, x1: float, side: int, h := WALL_H) -> void:
	block(x0, x1, z, z + side * 1.0, -3.0, h, wall_mat)

## Glowing boost pad on a wall. normal = direction the pad faces (into the track).
func wall_pad(center_on_wall: Vector3, normal: Vector3) -> void:
	var t := Vector3.UP.cross(normal).normalized()
	var w := W - 2.0
	var thick := 0.3
	var c := center_on_wall + normal * (thick * 0.5) + Vector3.UP * 2.6
	var body := StaticBody3D.new()
	body.add_to_group("boost_wall")
	body.position = c
	body.basis = Basis(t, Vector3.UP, normal)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, 5.2, thick)
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, 5.2)
	mi.mesh = qm
	mi.position.z = thick * 0.5 + 0.01
	mi.material_override = boost_mat
	body.add_child(mi)
	var frame := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(w + 0.6, 5.8, thick * 0.8)
	frame.mesh = fb
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.25, 0.2, 0.3)
	frame.material_override = fm
	body.add_child(frame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.light_energy = 2.0
	light.omni_range = 10.0
	light.position.z = 2.0
	body.add_child(light)
	add_child(body)

func floor_boost(center: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), center)
	boost_pads.append(xf)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8.0, 8.0)
	mi.mesh = pm
	mi.transform = xf
	mi.position.y += 0.02
	mi.material_override = boost_mat
	add_child(mi)

## Wedge rising along the heading `yaw` (yaw 0 = -Z), starting at `start` (floor level).
func ramp(start: Vector3, yaw: float, width: float, length: float, height: float) -> void:
	var hw := width * 0.5
	var pts := PackedVector3Array([
		Vector3(-hw, 0, 0), Vector3(hw, 0, 0),
		Vector3(-hw, 0, -length), Vector3(hw, 0, -length),
		Vector3(-hw, height, -length), Vector3(hw, height, -length),
		# a little depth below so the lip never shows a seam
		Vector3(-hw, -1.0, 0), Vector3(hw, -1.0, 0),
		Vector3(-hw, -1.0, -length), Vector3(hw, -1.0, -length),
	])
	var body := StaticBody3D.new()
	body.position = start
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-hw, 0, 0); var b := Vector3(hw, 0, 0)
	var c := Vector3(hw, height, -length); var d := Vector3(-hw, height, -length)
	var e := Vector3(-hw, -1, -length); var f := Vector3(hw, -1, -length)
	var ga := Vector3(-hw, -1, 0); var gb := Vector3(hw, -1, 0)
	_quad(st, a, b, c, d)          # slope
	_quad(st, d, c, f, e)          # back face
	_quad(st, gb, b, a, ga)        # front lip
	_quad(st, ga, a, d, e)         # left side
	_quad(st, b, gb, f, c)         # right side
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = ramp_mat
	body.add_child(mi)
	add_child(body)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# counter-clockwise when seen from outside -> Godot wants clockwise front faces
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
	st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)

func tongue_post(base: Vector3) -> void:
	var post := Node3D.new()
	post.add_to_group("tongue_post")
	post.position = base
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.3; cm.bottom_radius = 0.4; cm.height = 6.0
	pole.mesh = cm
	pole.position.y = 3.0
	pole.material_override = _flat(Color(0.95, 0.85, 0.3))
	post.add_child(pole)
	var knob := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.8; sm.height = 1.6
	knob.mesh = sm
	knob.position.y = 6.3
	var km := StandardMaterial3D.new()
	km.albedo_color = Color(1.0, 0.4, 0.6)
	km.emission_enabled = true
	km.emission = Color(1.0, 0.35, 0.55)
	km.emission_energy_multiplier = 1.5
	knob.material_override = km
	post.add_child(knob)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5; tm.outer_radius = 0.75
	ring.mesh = tm
	ring.position.y = 3.0
	ring.material_override = km
	post.add_child(ring)
	add_child(post)
	posts.append(post)

func finish_line(center: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(W, 2.0)
	mi.mesh = pm
	mi.position = center + Vector3.UP * 0.02
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
void fragment() {
	vec2 c = floor(UV * vec2(14.0, 2.0));
	float k = mod(c.x + c.y, 2.0);
	ALBEDO = vec3(k * 0.9 + 0.05);
}"""
	sm.shader = sh
	mi.material_override = sm
	add_child(mi)
	# arch
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.35; cm.bottom_radius = 0.35; cm.height = 9.0
		post.mesh = cm
		post.position = center + Vector3(side * (W * 0.5 + 0.4), 4.5, 0)
		post.material_override = _flat(Color(0.9, 0.2, 0.25))
		add_child(post)
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W + 1.6, 1.4, 0.6)
	beam.mesh = bm
	beam.position = center + Vector3(0, 9.0, 0)
	beam.material_override = _flat(Color(0.95, 0.95, 0.95))
	add_child(beam)

func add_checkpoint(center: Vector3, yaw: float, respawn: Vector3) -> void:
	# Crossing is detected by main (plane test per racer), which is more reliable at speed than an Area.
	checkpoints.append({"pos": respawn + Vector3.UP * 0.2, "yaw": yaw, "center": center})

## Is `p` on a floor boost pad?
func on_floor_boost(p: Vector3) -> bool:
	for pad in boost_pads:
		var local: Vector3 = (pad as Transform3D).affine_inverse() * p
		if absf(local.x) < 4.0 and absf(local.z) < 4.0 and local.y > -0.5 and local.y < 1.5:
			return true
	return false

func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m

func decorate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# sea far below
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	sea.mesh = pm
	sea.position = Vector3(70, -45, -80)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.12, 0.38, 0.65)
	sm.roughness = 0.15
	sm.metallic = 0.2
	sea.material_override = sm
	add_child(sea)
	# rock pillars and floating islands for parallax / speed reference
	var cols := [Color(0.55, 0.47, 0.42), Color(0.62, 0.55, 0.48), Color(0.48, 0.42, 0.40)]
	var placed := 0
	var tries := 0
	while placed < 70 and tries < 2000:
		tries += 1
		var p := Vector3(rng.randf_range(-140, 290), 0, rng.randf_range(-320, 160))
		if _near_track(p, 14.0):
			continue
		placed += 1
		var h := rng.randf_range(20, 65)
		var r := rng.randf_range(2.5, 7.0)
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r * 0.8
		cm.bottom_radius = r
		cm.height = h
		cm.radial_segments = 7
		pillar.mesh = cm
		var top := rng.randf_range(-12, 14)
		pillar.position = Vector3(p.x, top - h * 0.5, p.z)
		pillar.material_override = _flat(cols[rng.randi() % cols.size()])
		add_child(pillar)
		# grassy cap + a tree on some
		var cap := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = r * 0.85; cc.bottom_radius = r * 0.8; cc.height = 0.8
		cc.radial_segments = 7
		cap.mesh = cc
		cap.position = Vector3(p.x, top + 0.2, p.z)
		cap.material_override = _flat(Color(0.42, 0.7, 0.33))
		add_child(cap)
		if rng.randf() < 0.6:
			var trunk := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.3; tm.bottom_radius = 0.45; tm.height = 3.0
			trunk.mesh = tm
			trunk.position = Vector3(p.x, top + 2.0, p.z)
			trunk.material_override = _flat(Color(0.45, 0.3, 0.2))
			add_child(trunk)
			var crown := MeshInstance3D.new()
			var sp := SphereMesh.new()
			var cr := rng.randf_range(1.6, 2.6)
			sp.radius = cr; sp.height = cr * 2.0
			crown.mesh = sp
			crown.position = Vector3(p.x, top + 4.0 + cr * 0.6, p.z)
			crown.material_override = _flat(Color(0.25, 0.55, 0.3).lerp(Color(0.6, 0.75, 0.3), rng.randf()))
			add_child(crown)

func _near_track(p: Vector3, margin: float) -> bool:
	# track bounding ring: outer box x[-7,147] z[-164,8], inner hole x[7,133] z[-150,-6]
	var outer := p.x > -7 - margin and p.x < 147 + margin and p.z > -164 - margin and p.z < 8 + margin
	var inner := p.x > 7 + margin and p.x < 133 - margin and p.z > -150 + margin and p.z < -6 - margin
	return outer and not inner
