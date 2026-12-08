extends CanvasLayer
class_name Hud

var time_label: Label
var lap_label: Label
var pos_label: Label
var lap_time_label: Label
var best_label: Label
var speed_label: Label
var speed_bar: ProgressBar
var center_label: Label
var popup_label: Label
var help_label: Label
var cling_bar: ProgressBar
var stamina_bar: ProgressBar
var stamina_label: Label
var stamina_style: StyleBoxFlat
var flash_t := 0.0

var center_timer := 0.0
var popup_timer := 0.0

static func fmt(t: float) -> String:
	var m := int(t / 60.0)
	var s := fmod(t, 60.0)
	return "%d:%05.2f" % [m, s]

func _ready() -> void:
	time_label = _label(Vector2(0, 18), 44, HORIZONTAL_ALIGNMENT_CENTER, Control.PRESET_CENTER_TOP)
	lap_label = _label(Vector2(28, 18), 40, HORIZONTAL_ALIGNMENT_LEFT, Control.PRESET_TOP_LEFT)
	pos_label = _label(Vector2(-28, 14), 64, HORIZONTAL_ALIGNMENT_RIGHT, Control.PRESET_TOP_RIGHT)
	lap_time_label = _label(Vector2(28, 70), 24, HORIZONTAL_ALIGNMENT_LEFT, Control.PRESET_TOP_LEFT)
	best_label = _label(Vector2(28, 102), 22, HORIZONTAL_ALIGNMENT_LEFT, Control.PRESET_TOP_LEFT)
	speed_label = _label(Vector2(-28, -110), 40, HORIZONTAL_ALIGNMENT_RIGHT, Control.PRESET_BOTTOM_RIGHT)
	center_label = _label(Vector2(0, -60), 96, HORIZONTAL_ALIGNMENT_CENTER, Control.PRESET_CENTER)
	popup_label = _label(Vector2(0, 150), 40, HORIZONTAL_ALIGNMENT_CENTER, Control.PRESET_CENTER_TOP)
	help_label = _label(Vector2(28, -16), 17, HORIZONTAL_ALIGNMENT_LEFT, Control.PRESET_BOTTOM_LEFT)
	help_label.text = """W/S go/brake   A/D steer   SHIFT sprint (stamina)   SPACE jump
Jump into a wall, then jump again: WALL KICK (hold a direction to pick the way out)
E: TONGUE - lash a rival ahead to yank past them; lash a corner post and HOLD to swing
Orange wall pads / floor arrows: boost.   T respawn   R restart   H hide   Esc quit"""
	help_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	speed_bar = ProgressBar.new()
	speed_bar.show_percentage = false
	speed_bar.max_value = 1.0
	_style_bar(speed_bar, Color(0.3, 0.85, 1.0))
	_anchor(speed_bar, Control.PRESET_BOTTOM_RIGHT, Vector2(-348, -54), Vector2(320, 22))
	add_child(speed_bar)

	stamina_bar = ProgressBar.new()
	stamina_bar.show_percentage = false
	stamina_bar.max_value = 1.0
	_style_bar(stamina_bar, Color(0.4, 0.95, 0.4))
	stamina_style = stamina_bar.get_theme_stylebox("fill") as StyleBoxFlat
	_anchor(stamina_bar, Control.PRESET_BOTTOM_RIGHT, Vector2(-348, -24), Vector2(320, 14))
	add_child(stamina_bar)
	stamina_label = _label(Vector2(-356, -30), 16, HORIZONTAL_ALIGNMENT_RIGHT, Control.PRESET_BOTTOM_RIGHT)
	stamina_label.offset_left = -560
	stamina_label.offset_right = -356
	stamina_label.text = "STAMINA"

	cling_bar = ProgressBar.new()
	cling_bar.show_percentage = false
	cling_bar.max_value = 1.0
	_style_bar(cling_bar, Color(1.0, 0.85, 0.3))
	_anchor(cling_bar, Control.PRESET_CENTER, Vector2(-90, 60), Vector2(180, 14))
	cling_bar.visible = false
	add_child(cling_bar)

func _anchor(c: Control, preset: int, pos: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + sz.x
	c.offset_bottom = pos.y + sz.y

func _style_bar(b: ProgressBar, col: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(6)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)

func _label(pos: Vector2, size: int, align: int, preset: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size / 7))
	l.horizontal_alignment = align
	l.set_anchors_preset(preset)
	var w := 900.0
	var h := float(size) * 7.0
	match preset:
		Control.PRESET_CENTER_TOP:
			l.offset_left = pos.x - w * 0.5; l.offset_right = pos.x + w * 0.5
			l.offset_top = pos.y; l.offset_bottom = pos.y + h
		Control.PRESET_CENTER:
			l.offset_left = pos.x - w * 0.5; l.offset_right = pos.x + w * 0.5
			l.offset_top = pos.y - h * 0.5; l.offset_bottom = pos.y + h * 0.5
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		Control.PRESET_TOP_LEFT:
			l.offset_left = pos.x; l.offset_right = pos.x + w
			l.offset_top = pos.y; l.offset_bottom = pos.y + h
		Control.PRESET_BOTTOM_RIGHT:
			l.offset_left = pos.x - w; l.offset_right = pos.x
			l.offset_top = pos.y; l.offset_bottom = pos.y + size * 1.4
		Control.PRESET_TOP_RIGHT:
			l.offset_left = pos.x - w; l.offset_right = pos.x
			l.offset_top = pos.y; l.offset_bottom = pos.y + size * 1.4
		Control.PRESET_BOTTOM_LEFT:
			l.offset_left = pos.x; l.offset_right = pos.x + w
			l.offset_top = pos.y - h * 1.5; l.offset_bottom = pos.y
	add_child(l)
	return l

func show_center(text: String, col: Color, duration := -1.0) -> void:
	center_label.text = text
	center_label.add_theme_color_override("font_color", col)
	center_label.modulate.a = 1.0
	center_timer = duration

func popup(text: String, col: Color) -> void:
	popup_label.text = text
	popup_label.add_theme_color_override("font_color", col)
	popup_label.scale = Vector2.ONE
	popup_timer = 1.1

func toggle_help() -> void:
	help_label.visible = not help_label.visible

func set_position_rank(p: int, total: int) -> void:
	var suffix: String = ["st", "nd", "rd", "th"][clampi(p - 1, 0, 3)]
	pos_label.text = "%d%s/%d" % [p, suffix, total]
	pos_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3) if p == 1 else Color.WHITE)

func set_lap(l: int, total: int) -> void:
	lap_label.text = "LAP %d/%d" % [l, total]

func set_last_lap(t: float, best: float) -> void:
	best_label.text = "last %s   best %s" % [fmt(t), fmt(best)]

func set_time(total: float, lap_t: float) -> void:
	time_label.text = fmt(total)
	lap_time_label.text = "lap  " + fmt(lap_t)

func set_speed(spd: float, max_spd: float, boosting: bool) -> void:
	speed_label.text = "%d km/h" % int(absf(spd) * 3.6)
	speed_bar.value = clampf(absf(spd) / (max_spd * 1.5), 0.0, 1.0)
	speed_label.add_theme_color_override("font_color", Color(1, 0.7, 0.2) if boosting else Color.WHITE)

func set_stamina(v: float, exhausted: bool, sprinting: bool) -> void:
	stamina_bar.value = v
	var col := Color(0.4, 0.95, 0.4)
	if exhausted:
		col = Color(0.95, 0.3, 0.25) if fmod(flash_t, 0.5) < 0.25 else Color(0.6, 0.2, 0.2)
	elif sprinting:
		col = Color(1.0, 0.85, 0.3)
	stamina_style.bg_color = col
	stamina_label.text = "TIRED" if exhausted else ("SPRINT" if sprinting else "STAMINA")

func set_cling(frac: float, boost_wall: bool) -> void:
	cling_bar.visible = frac > 0.0
	cling_bar.value = frac
	if frac > 0.0:
		_style_bar(cling_bar, Color(1.0, 0.6, 0.15) if boost_wall else Color(0.7, 0.9, 1.0))

func _process(delta: float) -> void:
	flash_t += delta
	if center_timer > 0.0:
		center_timer -= delta
		if center_timer <= 0.0:
			center_label.text = ""
	popup_timer -= delta
	popup_label.modulate.a = clampf(popup_timer / 0.4, 0.0, 1.0)
