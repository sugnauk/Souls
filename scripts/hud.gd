extends Control
## On-screen display: health, stamina, heat, Night Box charges, lock-on target,
## a live frame-data readout for tuning, and the controls.

var player = null
var main = null
var show_help := true
var show_debug := true

const GOLD := Color(1.0, 0.82, 0.4)
const INK := Color(0.97, 0.92, 0.84)
const QUIET := Color(0.97, 0.92, 0.84, 0.65)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("toggle_help"):
		show_help = not show_help
	if Input.is_action_just_pressed("toggle_debug"):
		show_debug = not show_debug
	queue_redraw()


func _bar(pos: Vector2, w: float, h: float, ratio: float, col: Color) -> void:
	draw_rect(Rect2(pos - Vector2(2, 2), Vector2(w + 4, h + 4)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(pos, Vector2(w * clampf(ratio, 0.0, 1.0), h)), col)


func _text(pos: Vector2, s: String, size: int = 16, col: Color = INK) -> void:
	var f := ThemeDB.fallback_font
	draw_string(f, pos + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.7))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _centered(y: float, s: String, size: int, col: Color) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(Vector2((size_px().x - w) * 0.5, y), s, size, col)


func size_px() -> Vector2:
	return get_viewport_rect().size


func _draw() -> void:
	if player == null:
		return
	var vs := size_px()

	# Health, stamina, heat
	_bar(Vector2(28, 28), 320, 12, player.hp / player.max_hp, Color(0.78, 0.18, 0.16))
	_bar(Vector2(28, 48), 260, 8, player.st / player.max_st, Color(0.86, 0.76, 0.32))
	var heat_col := Color(1.0, 0.55, 0.2).lerp(Color(1.0, 0.95, 0.85), clampf((player.heat - 60.0) / 40.0, 0.0, 1.0))
	_bar(Vector2(28, 64), 200, 6, player.heat / 100.0, heat_col)
	var where := "Shade"
	if Game_in_night():
		where = "Night"
	elif not player.in_shade:
		where = "Sun"
	_text(Vector2(236, 72), "Heat  ·  %s" % where, 14, QUIET)

	# Night Box charges
	for i in 3:
		var c := Vector2(36 + i * 22, 92)
		var pts := PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)])
		var col := Color(0.55, 0.5, 1.0) if i < player.night_charges else Color(1, 1, 1, 0.18)
		draw_colored_polygon(pts, col)
	if player.night_frames > 0:
		_text(Vector2(104, 98), "Night  %.1f s" % (player.night_frames / 60.0), 14, Color(0.75, 0.75, 1.0))

	# Lock-on target: posture bar (gold) and health (thin red)
	var t = player.lock_target
	if t != null and is_instance_valid(t):
		var w := 360.0
		var x := (vs.x - w) * 0.5
		_bar(Vector2(x, 30), w, 10, t.posture / t.max_posture, GOLD if not t.is_broken() else Color(1, 0.4, 0.2))
		_bar(Vector2(x + 60, 46), w - 120, 4, t.hp / t.max_hp, Color(0.78, 0.18, 0.16))
		_centered(76, "Gilded husk" if t.gilded else "Husk", 14, QUIET)

	# Big event text (Deflect, Posture broken, Todome ...)
	if main.event_frames > 0:
		var a := clampf(main.event_frames / 20.0, 0.0, 1.0)
		_centered(vs.y * 0.3, main.event_text, 30, Color(GOLD.r, GOLD.g, GOLD.b, a))

	if player.near_shrine() and player.state == 0:
		_centered(vs.y * 0.72, "R / X  -  Rest at the Shade Shrine", 18, INK)

	# Debug: live state and frame data
	if show_debug:
		var y := vs.y - 64
		_text(Vector2(28, y), player.phase_text(), 18, GOLD)
		_text(Vector2(28, y + 24), "Render: %s   ·   F1 switch   ·   F2 hide debug" % ("64-bit (half resolution)" if main.lo_res else "full resolution"), 14, QUIET)

	# Controls
	if show_help:
		var lines := [
			"Move  WASD / left stick",
			"Sprint  hold Shift / L3",
			"Dodge-roll  Space / B",
			"Light attack  LMB / J / RB",
			"Heavy attack  K / RT",
			"Block, deflect  hold RMB / L / LB",
			"Lock on  Tab / R3",
			"Night Box  F / Y",
			"Rest at shrine  R / X",
			"H  hide controls",
		]
		var y0 := vs.y - 28 - lines.size() * 20
		for i in lines.size():
			_text(Vector2(vs.x - 270, y0 + i * 20), lines[i], 14, QUIET)


func Game_in_night() -> bool:
	return player.night_frames > 0
