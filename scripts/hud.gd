extends Control
## On-screen display: the title screen, Souls-style banners, health/stamina/heat, Night Box
## charges, Dusk Embers, the lock-on target and boss bars, the rest menu, screen flashes,
## edge vignettes for heat and night, a frame-data readout for tuning, and the controls.

const Game = preload("res://scripts/game.gd")

var player = null
var main = null
var show_help := false
var show_debug := false
var serif: Font
var shown_embers := 0.0
var vignette: TextureRect

const GOLD := Color(1.0, 0.82, 0.4)
const INK := Color(0.97, 0.92, 0.84)
const QUIET := Color(0.97, 0.92, 0.84, 0.65)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Noto Serif", "Georgia", "Times New Roman", "DejaVu Serif", "Liberation Serif", "serif"])
	serif = sf
	# Edge vignette: tinted orange by heat, blue under the Night Box.
	vignette = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 1))
	g.add_point(0.55, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 1.05)
	gt.width = 256
	gt.height = 256
	vignette.texture = gt
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.modulate = Color(1, 1, 1, 0)
	vignette.show_behind_parent = true
	add_child(vignette)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_help"):
		show_help = not show_help
	if Input.is_action_just_pressed("toggle_debug"):
		show_debug = not show_debug
	shown_embers = move_toward(shown_embers, float(player.embers), maxf(absf(player.embers - shown_embers) * 4.0, 30.0) * delta)
	# Vignette colour: night blue beats sun orange; low health adds red.
	var c := Color(1.0, 0.55, 0.2, clampf((player.heat - 45.0) / 55.0, 0.0, 1.0) * 0.55)
	if Game.night_radius > 0.05:
		c = Color(0.3, 0.35, 0.95, 0.5 * Game.night_radius / 5.0)
	if player.hp < player.max_hp * 0.3 and player.is_alive():
		c = c.lerp(Color(0.7, 0.05, 0.05, 0.45 + 0.1 * sin(Time.get_ticks_msec() / 150.0)), 0.6)
	vignette.modulate = vignette.modulate.lerp(c, clampf(6.0 * delta, 0.0, 1.0))
	queue_redraw()


func _bar(pos: Vector2, w: float, h: float, ratio: float, col: Color) -> void:
	draw_rect(Rect2(pos - Vector2(2, 2), Vector2(w + 4, h + 4)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(pos, Vector2(w * clampf(ratio, 0.0, 1.0), h)), col)


func _text(pos: Vector2, s: String, size: int = 16, col: Color = INK, font: Font = null) -> void:
	var f := font if font != null else ThemeDB.fallback_font
	draw_string(f, pos + Vector2(1, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.6 * col.a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _centered(y: float, s: String, size: int, col: Color, font: Font = null) -> void:
	var f := font if font != null else ThemeDB.fallback_font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(Vector2((get_viewport_rect().size.x - w) * 0.5, y), s, size, col, font)


func _draw() -> void:
	if player == null:
		return
	var vs := get_viewport_rect().size

	# Screen flash on big moments.
	if main.flash_a > 0.0:
		var fc: Color = main.flash_color
		draw_rect(Rect2(Vector2.ZERO, vs), Color(fc.r, fc.g, fc.b, main.flash_a))

	# Title screen.
	if main.title_a > 0.0:
		var a: float = main.title_a
		draw_rect(Rect2(0, vs.y * 0.62, vs.x, vs.y * 0.38), Color(0.05, 0.02, 0.04, 0.35 * a))
		_centered(vs.y * 0.72, "Ten Thousand Sunsets", 64, Color(1.0, 0.88, 0.62, a), serif)
		_centered(vs.y * 0.72 + 40, "The sun has not set for three hundred years", 20, Color(0.97, 0.9, 0.8, 0.8 * a), serif)
		if Game.mode == "title":
			var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 500.0)
			_centered(vs.y * 0.9, "Press any button", 18, Color(1, 0.92, 0.8, blink * a))
		if Game.mode == "title":
			return

	# Health, stamina, heat (bars grow with levels, as in the Souls games).
	var hp_w: float = 300.0 * player.max_hp / 100.0
	var st_w: float = 240.0 * player.max_st / 100.0
	_bar(Vector2(28, 28), hp_w, 12, player.hp / player.max_hp, Color(0.78, 0.18, 0.16))
	_bar(Vector2(28, 48), st_w, 8, player.st / player.max_st, Color(0.86, 0.76, 0.32))
	var heat_col := Color(1.0, 0.55, 0.2).lerp(Color(1.0, 0.95, 0.85), clampf((player.heat - 60.0) / 40.0, 0.0, 1.0))
	_bar(Vector2(28, 64), 200, 6, player.heat / 100.0, heat_col)
	var where := "Shade"
	if Game.night_radius > 0.05:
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

	# Dusk Embers
	var ec := Vector2(vs.x - 60, vs.y - 52)
	draw_colored_polygon(PackedVector2Array([ec + Vector2(0, -10), ec + Vector2(8, 0), ec + Vector2(0, 10), ec + Vector2(-8, 0)]), Color(1.0, 0.6, 0.25))
	var etxt := "%d" % int(round(shown_embers))
	var ew := ThemeDB.fallback_font.get_string_size(etxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_text(Vector2(ec.x - 18 - ew, ec.y + 9), etxt, 24, INK)

	# Lock-on target (not the boss: it has its own bar).
	var t = player.lock_target
	if t != null and is_instance_valid(t) and t.kind != "boss":
		var w := 300.0
		var x := (vs.x - w) * 0.5
		_bar(Vector2(x, 30), w, 9, t.posture / t.max_posture, GOLD if not t.is_broken() else Color(1, 0.4, 0.2))
		_bar(Vector2(x + 50, 45), w - 100, 4, t.hp / t.max_hp, Color(0.78, 0.18, 0.16))
		_centered(72, "Gilded husk" if t.kind == "gilded" else "Husk", 14, QUIET)

	# Boss bar, bottom centre.
	if main.boss_bar_on:
		var b = main.boss
		var bw := minf(vs.x * 0.6, 760.0)
		var bx := (vs.x - bw) * 0.5
		var by := vs.y - 70
		_text(Vector2(bx, by - 10), b.boss_name, 20, INK, serif)
		_bar(Vector2(bx, by), bw, 10, b.hp / b.max_hp, Color(0.72, 0.12, 0.1))
		_bar(Vector2(bx, by + 16), bw, 5, b.posture / b.max_posture, GOLD if not b.is_broken() else Color(1, 0.4, 0.2))

	# Quick event text (Deflect, Sunstruck ...)
	if main.event_frames > 0:
		var ea := clampf(main.event_frames / 20.0, 0.0, 1.0)
		_centered(vs.y * 0.3, main.event_text, 28, Color(GOLD.r, GOLD.g, GOLD.b, ea), serif)

	# Souls-style banner: a dark band with large serif text that fades in and out.
	if main.banner_t > 0.0:
		var bl: float = main.banner_len
		var bt: float = bl - main.banner_t
		var ba := clampf(minf(bt / 0.6, main.banner_t / 0.8), 0.0, 1.0)
		draw_rect(Rect2(0, vs.y * 0.42, vs.x, 120), Color(0, 0, 0, 0.45 * ba))
		var bc: Color = main.banner_color
		_centered(vs.y * 0.42 + 72, main.banner_text, 54, Color(bc.r, bc.g, bc.b, ba), serif)
		if main.banner_sub != "":
			_centered(vs.y * 0.42 + 104, main.banner_sub, 18, Color(0.97, 0.9, 0.8, 0.85 * ba), serif)

	if player.near_shrine() and player.state == 0:
		_centered(vs.y * 0.72, "R / X  -  Rest at the Shade Shrine", 18, INK)

	# Rest menu: spend Dusk Embers on levels.
	if player.state == 6 and Game.cam_mode == "rest" and player.frame > 20:
		var px := 60.0
		var py := vs.y * 0.32
		draw_rect(Rect2(px - 24, py - 46, 380, 230), Color(0.04, 0.02, 0.06, 0.55))
		_text(Vector2(px, py - 12), "Shade Shrine", 30, Color(1.0, 0.86, 0.55), serif)
		var cost: int = player.level_cost()
		var can: bool = player.embers >= cost
		_text(Vector2(px, py + 22), "Level up costs %d Dusk Embers" % cost, 15, INK if can else QUIET)
		var rows := [["1", "Vigor", player.vigor, "health"], ["2", "Endurance", player.endurance, "stamina"], ["3", "Strength", player.strength, "damage"]]
		for i in rows.size():
			var r: Array = rows[i]
			var y := py + 60 + i * 34
			_text(Vector2(px, y), String(r[0]), 15, QUIET)
			_text(Vector2(px + 70, y), "%s  %d" % [r[1], r[2]], 20, INK if can else QUIET)
			_text(Vector2(px + 230, y), String(r[3]), 14, QUIET)
		_text(Vector2(px, py + 168), "Keys 1-3 or d-pad left / up / right  ·  move to leave", 13, QUIET)

	# Debug: live state and frame data
	if show_debug:
		var y := vs.y - 64
		_text(Vector2(28, y), player.phase_text(), 18, GOLD)
		_text(Vector2(28, y + 24), "Render: %s   ·   F1 switch   ·   F2 hide debug" % ("64-bit (half resolution)" if main.lo_res else "full resolution"), 14, QUIET)
	else:
		_text(Vector2(28, vs.y - 24), "H  controls   ·   F2  frame data", 13, QUIET)

	# Controls
	if show_help:
		var lines := [
			"Move  WASD / left stick",
			"Sprint  hold Shift / L3",
			"Dodge-roll  Space / B",
			"Light attack (3-hit combo)  LMB / J / RB",
			"Heavy attack (hold to charge)  K / RT",
			"Block, deflect  hold RMB / L / LB",
			"Lock on  Tab / R3",
			"Night Box  F / Y",
			"Rest at shrine  R / X",
		]
		var y0 := vs.y - 90 - lines.size() * 20
		draw_rect(Rect2(vs.x - 330, y0 - 24, 310, lines.size() * 20 + 20), Color(0, 0, 0, 0.35))
		for i in lines.size():
			_text(Vector2(vs.x - 318, y0 + i * 20), lines[i], 14, INK)
