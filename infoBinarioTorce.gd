extends Node2D

# ------------------------------------------------------------------ Regole
const BITS := 4
const LEVELS: Array[int] = [5, 10, 3, 14, 7]  # 5 domande per partita
const POINTS := 20
const TIME_LIMIT := 45.0                      # per l'intera partita
const HOURGLASS_ON_LEFT := true               # true = come nello sketch
const DARKNESS := 0.95                        # opacità del nero ai bordi (0-1)

# ------------------------------------------------------------------ Palette
const PLUM_DARK := Color("2e222f")
const PLUM := Color("45293f")
const WINE := Color("7a3045")
const RED := Color("993d41")
const ORANGE := Color("cd683d")
const GOLD := Color("fbb954")
const NIGHT := Color("28353e")
const NAVY := Color("344a5a")
const TEAL_DARK := Color("407080")
const TEAL := Color("508da0")
const CYAN := Color("5bbfc5")
const YELLOW := Color("f2ec8b")
const SAND := Color("b0a987")
const CLAY := Color("997f73")
const MAUVE := Color("665964")
const SHADOW := Color("443846")
const SLATE := Color("576069")
const SAGE_DARK := Color("788a87")
const IVORY := Color("d6dad3")
const SAGE := Color("a9b2a2")

enum State { INTRO, PLAYING, FEEDBACK, ENDED }

var state: State = State.INTRO
var bits: Array[bool] = []
var question := 0
var correct := 0
var time_left := TIME_LIMIT
var feedback := ""
var feedback_color := IVORY
var timed_out := false

# Valori animati con i Tween
var flip_angle := 0.0
var flipped := false
var shake := 0.0
var panel_pop := 0.0
var door_open := 0.0
var door_shake := 0.0
var result_alpha := 0.0

var t := 0.0
var font: Font
var glow_tex: GradientTexture2D
var tween: Tween

# Spazio virtuale responsivo: altezza minima 720, larghezza minima 1280
var ui_scale := 1.0
var W := 1280.0
var H := 720.0


func _ready() -> void:
	font = ThemeDB.fallback_font
	bits.resize(BITS)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	glow_tex = GradientTexture2D.new()
	glow_tex.gradient = grad
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 128
	glow_tex.height = 128
	_update_layout()
	_new_run()


# ================================================================== Logica
func _new_run() -> void:
	if tween:
		tween.kill()
	state = State.INTRO
	question = 0
	correct = 0
	time_left = TIME_LIMIT
	timed_out = false
	feedback = ""
	bits.fill(false)
	flip_angle = 0.0
	flipped = false
	shake = 0.0
	panel_pop = 0.0
	door_open = 0.0
	door_shake = 0.0
	result_alpha = 0.0

	# Ingresso: capovolgimento -> shake smorzato -> pannello timer
	tween = create_tween()
	tween.tween_interval(0.3)
	tween.tween_property(self, "flip_angle", PI, 1.0) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		flipped = true
		flip_angle = 0.0
		shake = 1.0)
	tween.tween_property(self, "shake", 0.0, 0.8)
	tween.tween_property(self, "panel_pop", 1.0, 0.45) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: state = State.PLAYING)


func score_raw() -> int:
	return correct * POINTS


func score_final() -> int:
	if correct == LEVELS.size():
		return score_raw()
	return floori(score_raw() / 2.0)


func value() -> int:
	var v := 0
	for i in BITS:
		if bits[i]:
			v += 1 << (BITS - 1 - i)
	return v


func toggle(i: int) -> void:
	if state == State.PLAYING:
		bits[i] = not bits[i]


func submit() -> void:
	if state != State.PLAYING or value() == 0:
		return
	if value() == LEVELS[question]:
		correct += 1
		feedback = "Esatto! +%d punti" % POINTS
		feedback_color = YELLOW
	else:
		feedback = "Sbagliato! Era %d, non %d" % [LEVELS[question], value()]
		feedback_color = ORANGE

	if question == LEVELS.size() - 1:
		_end_run(false)
		return

	state = State.FEEDBACK
	tween = create_tween()
	tween.tween_interval(1.0)
	tween.tween_callback(func() -> void:
		question += 1
		bits.fill(false)
		feedback = ""
		state = State.PLAYING)


func _end_run(by_timeout: bool) -> void:
	if tween:
		tween.kill()
	state = State.ENDED
	timed_out = by_timeout
	feedback = ""
	tween = create_tween()
	if correct == LEVELS.size():
		tween.tween_property(self, "door_open", 1.0, 1.8) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	else:
		door_shake = 1.0
		tween.tween_property(self, "door_shake", 0.0, 1.0)
	tween.tween_property(self, "result_alpha", 1.0, 0.4)


func _process(delta: float) -> void:
	t += delta
	_update_layout()
	if state == State.PLAYING or state == State.FEEDBACK:
		time_left = maxf(time_left - delta, 0.0)
		if time_left <= 0.0:
			_end_run(true)
	queue_redraw()


# ================================================================== Input
func _unhandled_input(e: InputEvent) -> void:
	var click: bool = e is InputEventMouseButton and e.pressed \
		and e.button_index == MOUSE_BUTTON_LEFT
	var key: int = KEY_NONE
	if e is InputEventKey and e.pressed and not e.echo:
		key = e.keycode
	var confirm := key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE

	if state == State.ENDED:
		if result_alpha >= 1.0 and (click or confirm):
			_new_run()
		return

	if click:
		var p: Vector2 = e.position / ui_scale
		if _confirm_rect().has_point(p):
			submit()
			return
		for i in BITS:
			if _torch_hitbox(i).has_point(p):
				toggle(i)
				return
	elif confirm:
		submit()
	elif key >= KEY_1 and key < KEY_1 + BITS:
		toggle(key - KEY_1)
	elif key >= KEY_KP_1 and key < KEY_KP_1 + BITS:
		toggle(key - KEY_KP_1)


# ================================================================== Layout
func _update_layout() -> void:
	var vp := get_viewport_rect().size
	ui_scale = maxf(minf(vp.x / 1280.0, vp.y / 720.0), 0.01)
	W = vp.x / ui_scale
	H = vp.y / ui_scale


func _horizon() -> float:
	return H * 0.55


func _torch_x(i: int) -> float:
	return W * 0.5 + (i - 1.5) * 105.0


func _torch_hitbox(i: int) -> Rect2:
	return Rect2(_torch_x(i) - 50.0, H - 345.0, 100.0, 270.0)


func _confirm_rect() -> Rect2:
	return Rect2(W * 0.5 - 135.0, H - 60.0, 270.0, 44.0)


func _column_x() -> float:
	var margin := 138.0
	return W - margin if HOURGLASS_ON_LEFT else margin


func _side_x(left: bool) -> float:
	var x := maxf(180.0, W * 0.14)
	return x if left else W - x


# ================================================================== Disegno
func _base() -> Transform2D:
	return Transform2D(0.0, Vector2(ui_scale, ui_scale), 0.0, Vector2.ZERO)


func _draw() -> void:
	draw_set_transform_matrix(_base())
	_draw_wall()
	_draw_floor()
	_draw_door()
	_draw_decay()
	var edge := 34.0 if HOURGLASS_ON_LEFT else W - 34.0
	for x: float in [edge, W * 0.5 - 255.0, W * 0.5 + 255.0]:
		_draw_brazier(Vector2(x, _horizon() - 165.0))
	_draw_altar()
	_draw_hourglass(Vector2(_side_x(HOURGLASS_ON_LEFT), H * 0.55))
	_draw_column(_column_x())
	_draw_vignette()
	_draw_column_windows(_column_x())
	_draw_hud()
	if state == State.ENDED and result_alpha > 0.0:
		_draw_results()


func _glow(c: Vector2, r: float, col: Color, a: float) -> void:
	draw_texture_rect(glow_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, a))


func _text(s: String, center: Vector2, fsize: int, col: Color, width := 600.0) -> void:
	# center.y è la linea di base del testo
	var pos := center - Vector2(width * 0.5, 0.0)
	draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, width, fsize, 5, Color(PLUM_DARK, col.a))
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, width, fsize, col)


func _panel(r: Rect2, border: Color) -> void:
	draw_rect(r.grow(5), PLUM_DARK)
	draw_rect(r, NIGHT)
	draw_rect(r, border, false, 3.0)


func _flame(p: Vector2, s: float, phase: float) -> void:
	var f := sin(t * 11.0 + phase) * 4.0 + sin(t * 17.0 + phase * 2.0) * 2.0
	_glow(p + Vector2(0, -30) * s, (95.0 + f * 2.0) * s, ORANGE, 0.45)
	var layers: Array[Color] = [RED, ORANGE, GOLD, YELLOW]
	for k in layers.size():
		var m := s * (1.0 - k * 0.22)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-17, 0) * m, p + Vector2(-13 - f * 0.3, -26) * m,
			p + Vector2(f, -64 - f) * m, p + Vector2(13 - f * 0.3, -28) * m,
			p + Vector2(17, 0) * m, p + Vector2(0, 7) * m]), layers[k])


func _shadow(c: Vector2, rx: float, ry: float, a := 0.85) -> void:
	var r := Rect2(c - Vector2(rx, ry), Vector2(rx, ry) * 2.0)
	for i in 2:
		draw_texture_rect(glow_tex, r, false, Color(_black(), a))


func _black() -> Color:
	return PLUM_DARK.darkened(0.8)


func _draw_vignette() -> void:
	var edge := Color(_black(), DARKNESS)
	var mid := Color(_black(), DARKNESS * 0.4)
	var clear := Color(_black(), 0.0)
	var outer := [Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]
	var half := [Vector2(70, 55), Vector2(W - 70, 55), Vector2(W - 70, H - 55), Vector2(70, H - 55)]
	var inner := [Vector2(210, 150), Vector2(W - 210, 150), Vector2(W - 210, H - 130), Vector2(210, H - 130)]
	for i in 4:
		var j := (i + 1) % 4
		draw_polygon(PackedVector2Array([outer[i], outer[j], half[j], half[i]]),
			PackedColorArray([edge, edge, mid, mid]))
		draw_polygon(PackedVector2Array([half[i], half[j], inner[j], inner[i]]),
			PackedColorArray([mid, mid, clear, clear]))


func _cobweb(c: Vector2, dir: float, r: float) -> void:
	var col := Color(SAGE, 0.22)
	for i in 5:
		var a := PI * 0.5 * i / 4.0
		draw_line(c, c + Vector2(cos(a) * dir, sin(a)) * r, col, 1.0)
	for ring in range(1, 5):
		var pts := PackedVector2Array()
		for i in 9:
			var a := PI * 0.5 * i / 8.0
			var d := r * ring / 4.5 * (1.0 if i % 2 == 0 else 0.86)
			pts.append(c + Vector2(cos(a) * dir, sin(a)) * d)
		draw_polyline(pts, col, 1.0)


func _chain(top: Vector2, links: int) -> void:
	var p := top
	for i in links:
		var wide := 6.0 if i % 2 == 0 else 2.0
		draw_rect(Rect2(p + Vector2(-wide * 0.5 + 2, 2), Vector2(wide, 14)), Color(_black(), 0.7), false, 3.0)
		draw_rect(Rect2(p + Vector2(-wide * 0.5, 0), Vector2(wide, 14)), SLATE.darkened(0.25), false, 2.0)
		p.y += 11.0
	draw_arc(p + Vector2(0, 8), 10.0, 0.0, TAU, 20, SLATE.darkened(0.25), 4.0)


func _skull(p: Vector2, s: float) -> void:
	var bone := SAND.darkened(0.3)
	_shadow(p + Vector2(0, 15) * s, 34.0 * s, 11.0 * s)
	for dir: float in [-1.0, 1.0]:  # ossa incrociate
		draw_line(p + Vector2(-28, 14 - 7 * dir) * s, p + Vector2(28, 14 + 7 * dir) * s, bone.darkened(0.2), 5.0 * s)
	draw_circle(p + Vector2(0, -4) * s, 15.0 * s, bone)
	draw_rect(Rect2(p + Vector2(-8, 5) * s, Vector2(16, 10) * s), bone)
	for dir: float in [-1.0, 1.0]:
		draw_circle(p + Vector2(6 * dir, -3) * s, 4.5 * s, _black())
	for x: float in [-4.0, 0.0, 4.0]:
		draw_line(p + Vector2(x, 8) * s, p + Vector2(x, 15) * s, _black(), 1.0)


func _draw_decay() -> void:
	var cx := W * 0.5
	_cobweb(Vector2(0, 44), 1.0, 150.0)
	_cobweb(Vector2(W, 44), -1.0, 120.0)
	_chain(Vector2(cx - 330, 44), 11)
	_chain(Vector2(cx + 322, 44), 7)
	_skull(Vector2(maxf(cx - 560.0, 55.0), H - 38.0), 0.9)
	_skull(Vector2(cx + 300.0, _horizon() + 26.0), 0.55)


# ---------------------------------------------------------------- Muro
func _draw_wall() -> void:
	var hz := _horizon()
	draw_rect(Rect2(0, 0, W, hz), PLUM_DARK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234  # seme fisso: la muratura non "sfarfalla"
	var tones: Array[Color] = [SHADOW.darkened(0.45), PLUM.darkened(0.4), NIGHT.darkened(0.3), MAUVE.darkened(0.6)]
	var y := 0.0
	var row := 0
	while y < hz:
		var h := minf(46.0, hz - y)
		var x := -50.0 if row % 2 == 0 else 0.0
		while x < W:
			var bw := rng.randf_range(80.0, 130.0)
			var block := Rect2(x + 2.0, y + 2.0, bw - 4.0, maxf(h - 4.0, 1.0))
			draw_rect(block, tones[rng.randi() % tones.size()])
			draw_line(block.position, block.position + Vector2(block.size.x, 0), Color(MAUVE, 0.3), 2.0)
			draw_line(block.position + Vector2(0, block.size.y), block.end, _black(), 3.0)
			if rng.randf() < 0.07:
				_shadow(block.get_center(), 50.0, 45.0, 0.5)
				draw_line(block.get_center(), block.get_center() + Vector2(0, rng.randf_range(20, 55)), Color(WINE, 0.45), 3.0)
			if rng.randf() < 0.2 and h > 30.0:
				var a := block.position + Vector2(rng.randf_range(15, 55), 4)
				draw_polyline(PackedVector2Array([a, a + Vector2(8, 13), a + Vector2(2, 22), a + Vector2(11, 34)]), PLUM_DARK, 1.5)
			x += bw
		y += 46.0
		row += 1

	# fregio con incisioni luminose (meandro greco)
	var fy := 14.0
	draw_rect(Rect2(0, fy - 6, W, 34), Color(PLUM_DARK, 0.85))
	var pulse := 0.55 + 0.35 * sin(t * 2.0)
	var mx := 4.0
	while mx < W:
		draw_polyline(PackedVector2Array([
			Vector2(mx, fy + 22), Vector2(mx, fy), Vector2(mx + 24, fy), Vector2(mx + 24, fy + 16),
			Vector2(mx + 10, fy + 16), Vector2(mx + 10, fy + 8)]), Color(TEAL_DARK, pulse * 0.6), 2.0)
		mx += 36.0


# ---------------------------------------------------------------- Sentiero
func _path_half(y: float) -> float:
	return lerpf(118.0, 380.0, clampf((y - _horizon()) / (H - _horizon()), 0.0, 1.0))


func _draw_floor() -> void:
	var hz := _horizon()
	var cx := W * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 987
	draw_rect(Rect2(0, hz, W, H - hz), NIGHT.darkened(0.55))
	# terra battuta ai lati: sassolini e crepe
	for i in 420:
		var depth := rng.randf()
		var p := Vector2(rng.randf() * W, hz + depth * (H - hz))
		var col := SLATE if i % 3 == 0 else SHADOW
		draw_circle(p, 0.8 + 2.6 * depth * rng.randf(), Color(col, 0.55))
		if i % 28 == 0:
			draw_polyline(PackedVector2Array([p, p + Vector2(14, 4), p + Vector2(23, -1), p + Vector2(39, 5)]), _black(), 1.5)

	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - _path_half(hz), hz), Vector2(cx + _path_half(hz), hz),
		Vector2(cx + _path_half(H), H), Vector2(cx - _path_half(H), H)]), _black())

	var weights: Array[float] = [0.07, 0.09, 0.12, 0.15, 0.17, 0.19, 0.21]
	var tones: Array[Color] = [MAUVE.darkened(0.35), CLAY.darkened(0.5), SHADOW.darkened(0.15), SLATE.darkened(0.4)]
	var y := hz
	for row in weights.size():
		var y2 := y + (H - hz) * weights[row]
		var offset := 0.5 if row % 2 == 0 else 0.0
		for i in 6:
			var u0 := clampf((i - offset) / 5.0, 0.0, 1.0)
			var u1 := clampf((i + 1 - offset) / 5.0, 0.0, 1.0)
			if u1 - u0 < 0.01:
				continue
			var a := _path_half(y + 2.0)
			var b := _path_half(y2 - 2.0)
			var tl := Vector2(cx - a + 2.0 * a * u0 + 2.0, y + 2.0)
			var tr := Vector2(cx - a + 2.0 * a * u1 - 2.0, y + 2.0)
			var br := Vector2(cx - b + 2.0 * b * u1 - 2.0, y2 - 2.0)
			var bl := Vector2(cx - b + 2.0 * b * u0 + 2.0, y2 - 2.0)
			var col: Color = tones[rng.randi() % tones.size()]
			draw_colored_polygon(PackedVector2Array([tl, tr, br, bl]), col)
			draw_line(tl, tr, col.lightened(0.18), 2.0)
			draw_line(bl, br, _black(), 3.0)
			# grana, scheggiature e muschio dentro ogni lastra
			for n in 14:
				var u := rng.randf_range(0.08, 0.92)
				var v := rng.randf_range(0.12, 0.88)
				var p := tl.lerp(tr, u).lerp(bl.lerp(br, u), v)
				var grain := col.lightened(0.15) if n % 3 == 0 else col.darkened(0.35)
				draw_circle(p, rng.randf_range(0.8, 2.4), grain)
			var m := tl.lerp(br, 0.5)
			var k := (y2 - y) / 60.0
			if rng.randf() < 0.35:
				draw_polyline(PackedVector2Array([
					m + Vector2(-18, -9) * k, m + Vector2(-3, -2) * k,
					m + Vector2(2, 9) * k, m + Vector2(17, 13) * k]), _black(), 1.5)
			if rng.randf() < 0.2:
				for n in 9:
					draw_circle(bl.lerp(br, 0.2) + Vector2(rng.randf_range(0, 22), rng.randf_range(-7, 0)), 2.5, Color(SAGE_DARK.darkened(0.45), 0.7))
		y = y2
	for side: float in [-1.0, 1.0]:
		draw_line(Vector2(cx + side * _path_half(hz), hz), Vector2(cx + side * _path_half(H), H), CLAY.darkened(0.45), 3.0)
	_shadow(Vector2(cx, hz), 230.0, 34.0)


# ---------------------------------------------------------------- Portone
func _leaf(side: float, width_k: float, cx: float, hz: float) -> PackedVector2Array:
	# side: -1 anta sinistra, +1 anta destra. L'anta si restringe verso il cardine.
	var hw := 100.0
	var spring := hz - 165.0
	var pts := PackedVector2Array([Vector2(hw, hz), Vector2(hw, spring)])
	for i in range(1, 13):
		var a := (PI * 0.5) * i / 12.0
		pts.append(Vector2(hw * cos(a), spring - 105.0 * sin(a)))
	pts.append(Vector2(0, hz))
	for i in pts.size():
		var x := hw - (hw - pts[i].x) * width_k
		pts[i] = Vector2(cx + side * x, pts[i].y)
	return pts


func _draw_door() -> void:
	var hz := _horizon()
	var cx := W * 0.5 + sin(t * 60.0) * 8.0 * door_shake
	var locked := state == State.ENDED and correct < LEVELS.size()

	_shadow(Vector2(cx, hz - 160), 260.0, 250.0)

	# cornice: architrave e frontone
	draw_rect(Rect2(cx - 150, hz - 292, 300, 292), SLATE.darkened(0.55))
	draw_rect(Rect2(cx - 168, hz - 314, 336, 24), SAGE_DARK.darkened(0.35))
	draw_rect(Rect2(cx - 176, hz - 322, 352, 8), SAGE_DARK)
	var gable := PackedVector2Array([Vector2(cx - 172, hz - 322), Vector2(cx, hz - 358), Vector2(cx + 172, hz - 322)])
	draw_colored_polygon(gable, SLATE.darkened(0.2))
	draw_polyline(gable, SAGE_DARK, 4.0)
	_glow(Vector2(cx, hz - 334), 30.0, CYAN, 0.6 + 0.3 * sin(t * 2.5))
	draw_circle(Vector2(cx, hz - 334), 7.0, CYAN)

	# vano interno: la luce si vede solo quando le ante si aprono
	for side: float in [-1.0, 1.0]:
		draw_colored_polygon(_leaf(side, 1.0, cx, hz), PLUM_DARK.lerp(YELLOW, door_open))
	if door_open > 0.0:
		_glow(Vector2(cx, hz - 110), 260.0 * door_open, GOLD, 0.8 * door_open)

	# battenti
	var k := 1.0 - 0.86 * door_open
	for side: float in [-1.0, 1.0]:
		var leaf := _leaf(side, k, cx, hz)
		draw_colored_polygon(leaf, WINE.darkened(0.5))
		leaf.append(leaf[0])
		draw_polyline(leaf, CLAY.darkened(0.4), 3.0)
		for n: float in [0.3, 0.7]:
			var px := cx + side * (100.0 - 100.0 * n * k)
			draw_line(Vector2(px, hz - 6), Vector2(px, hz - 180), PLUM, 3.0)
		var knob := Vector2(cx + side * (100.0 - 78.0 * k), hz - 62)
		draw_arc(knob, 11.0 * maxf(k, 0.3), 0.0, TAU, 20, GOLD, 4.0)

	# colonne ai lati
	for side: float in [-1.0, 1.0]:
		var x := cx + side * 128.0
		draw_rect(Rect2(x - 17, hz - 280, 34, 268), SAGE_DARK.darkened(0.35))
		for g: float in [-8.0, 0.0, 8.0]:
			draw_line(Vector2(x + g, hz - 276), Vector2(x + g, hz - 16), SHADOW, 2.5)
		draw_rect(Rect2(x - 23, hz - 292, 46, 12), SAGE_DARK)
		draw_rect(Rect2(x - 23, hz - 12, 46, 12), SAGE_DARK)

	# finestra centrale con il valore da comporre
	var a := 1.0 - door_open
	if a > 0.01:
		var r := Rect2(cx - 62, hz - 196, 124, 92)
		draw_rect(r, Color(NIGHT, a))
		draw_rect(r, Color(RED if locked else GOLD, a), false, 4.0)
		_glow(r.get_center(), 90.0, RED if locked else GOLD, 0.25 * a)
		_text("OBIETTIVO", Vector2(cx, hz - 174), 16, Color(SAND, a), 124)
		_text(str(LEVELS[question]), Vector2(cx, hz - 118), 56, Color(YELLOW, a), 124)
	if locked:
		draw_rect(Rect2(cx - 108, hz - 88, 216, 16), SLATE)
		_text("SIGILLATO", Vector2(cx, hz - 34), 28, ORANGE)


func _draw_brazier(p: Vector2) -> void:
	_glow(p, 120.0, GOLD, 0.18 + 0.05 * sin(t * 5.0 + p.x))
	_flame(p + Vector2(0, -6), 0.75, p.x)
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-26, -4), p + Vector2(26, -4), p + Vector2(17, 24), p + Vector2(-17, 24)]), SLATE)
	draw_rect(Rect2(p + Vector2(-29, -8), Vector2(58, 8)), CLAY)
	draw_rect(Rect2(p + Vector2(-6, 24), Vector2(12, 20)), SHADOW)


# ---------------------------------------------------------------- Altare
func _draw_altar() -> void:
	var cx := W * 0.5
	var top := H - 190.0
	_shadow(Vector2(cx, H - 66.0), 330.0, 46.0, 1.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 205, top - 30), Vector2(cx + 205, top - 30),
		Vector2(cx + 230, top), Vector2(cx - 230, top)]), SLATE.darkened(0.15))
	var front := Rect2(cx - 230, top, 460, 118)
	draw_rect(front, SLATE.darkened(0.45))
	draw_rect(Rect2(front.position, Vector2(front.size.x, 12)), Color(_black(), 0.55))
	draw_rect(front, SAGE_DARK.darkened(0.3), false, 3.0)
	draw_rect(Rect2(cx - 242, top + 116, 484, 12), SHADOW)

	for i in BITS:
		var x := _torch_x(i)
		var base := Vector2(x, top - 12)
		_shadow(base + Vector2(14, 3), 34.0, 9.0, 1.0)
		if bits[i]:
			_glow(base + Vector2(0, -75), 95.0, GOLD, 0.4)
		draw_rect(Rect2(base + Vector2(-8, -68), Vector2(16, 68)), CLAY.darkened(0.3))
		draw_rect(Rect2(base + Vector2(-16, -76), Vector2(32, 12)), NIGHT)
		draw_rect(Rect2(base + Vector2(-14, -5), Vector2(28, 8)), SHADOW)
		if bits[i]:
			_flame(base + Vector2(0, -80), 0.9, i * 1.7)
		var lit := YELLOW if bits[i] else IVORY
		_text(str(1 << (BITS - 1 - i)), Vector2(x, top + 52), 40, lit, 90)
		_text("[%d]" % (i + 1), Vector2(x, top + 92), 22, GOLD if bits[i] else SAGE, 90)

	var btn := _confirm_rect()
	var ready_to_send := state == State.PLAYING and value() > 0
	_panel(btn, GOLD if ready_to_send else SLATE)
	_text("CONFERMA [Invio]", Vector2(cx, btn.position.y + 29), 20, YELLOW if ready_to_send else SAGE_DARK, 270)


# ---------------------------------------------------------------- Clessidra
func _glass_half(y: float) -> float:
	# semi-larghezza del vetro a distanza y (0..162) dalla strozzatura
	var w := 7.0 + 75.0 * smoothstep(0.0, 125.0, y)
	if y > 125.0:
		w -= 20.0 * pow((y - 125.0) / 37.0, 2.0)
	return w


func _glass_shape(side: float, y0: float, y1: float, inset: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 17:
		var y := lerpf(y0, y1, i / 16.0)
		pts.append(Vector2(_glass_half(y) - inset, side * y))
	for i in 17:
		var y := lerpf(y1, y0, i / 16.0)
		pts.append(Vector2(-(_glass_half(y) - inset), side * y))
	return pts


func _cap(y: float) -> void:
	var wood := CLAY.darkened(0.5)
	draw_rect(Rect2(-112, y - 13, 224, 26), wood)
	draw_rect(Rect2(-112, y - 13, 224, 7), CLAY.darkened(0.2))
	draw_rect(Rect2(-112, y + 5, 224, 8), PLUM_DARK)
	draw_rect(Rect2(-104, y - 3, 208, 4), GOLD.darkened(0.45))
	draw_rect(Rect2(-112, y - 13, 224, 26), _black(), false, 2.0)
	for x: float in [-92.0, 0.0, 92.0]:
		draw_circle(Vector2(x, y - 1), 5.0, GOLD.darkened(0.3))
		draw_circle(Vector2(x - 1.5, y - 2.5), 1.8, YELLOW)


func _draw_hourglass(c: Vector2) -> void:
	var offset := Vector2(sin(t * 63.0), cos(t * 51.0)) * 14.0 * shake * shake
	var tilt := flip_angle + sin(t * 45.0) * 0.12 * shake * shake
	_shadow(c + Vector2(18, 196), 170.0, 34.0, 1.0)
	_glow(c, 175.0, TEAL_DARK, 0.16)
	draw_set_transform_matrix(_base() * Transform2D(tilt, c + offset))

	for side: float in [-1.0, 1.0]:  # vetro
		draw_colored_polygon(_glass_shape(side, 0.0, 162.0, 0.0), Color(TEAL, 0.17))

	# sabbia: tutta in basso prima del capovolgimento, poi segue il tempo
	var up := time_left / TIME_LIMIT if flipped else 0.0
	var down := 1.0 - up
	if up > 0.03:
		var h := 138.0 * up
		var sand := _glass_shape(-1.0, 3.0, h + 3.0, 4.0)
		sand.insert(17, Vector2(0, -h - 3.0 + minf(7.0, h * 0.5)))  # imbuto
		draw_colored_polygon(sand, GOLD.darkened(0.2))
	var level_y := 160.0 - 112.0 * down
	if down > 0.03:
		var sand := _glass_shape(1.0, level_y, 160.0, 4.0)
		sand.append(Vector2(0, level_y - 16.0 * minf(down * 4.0, 1.0)))  # mucchietto
		draw_colored_polygon(sand, GOLD.darkened(0.2))
	if flipped and up > 0.0 and state != State.ENDED:
		draw_line(Vector2(0, -3), Vector2(0, level_y - 4.0), GOLD, 2.5)
		for i in 5:
			var fall := fmod(t * 1.6 + i * 0.2, 1.0)
			draw_circle(Vector2(sin(i * 4.0) * 2.5, lerpf(2.0, level_y - 8.0, fall)), 1.6, YELLOW)

	# contorno, ombra interna e riflessi del vetro
	for side: float in [-1.0, 1.0]:
		var edge := PackedVector2Array()
		var shade := PackedVector2Array()
		var shine := PackedVector2Array()
		for i in 21:
			var y := 162.0 * i / 20.0
			edge.append(Vector2(side * _glass_half(y), y))
			shade.append(Vector2(side * (_glass_half(y) - 6.0), y))
			shine.append(Vector2(-_glass_half(y) * 0.68, side * y))
		for v: float in [1.0, -1.0]:
			var e2 := PackedVector2Array()
			var s2 := PackedVector2Array()
			for i in edge.size():
				e2.append(Vector2(edge[i].x, edge[i].y * v))
				s2.append(Vector2(shade[i].x, shade[i].y * v))
			draw_polyline(s2, Color(_black(), 0.35 if side > 0.0 else 0.15), 8.0, true)
			draw_polyline(e2, Color(SAGE, 0.75), 2.0, true)
		draw_polyline(shine.slice(5, 18), Color(IVORY, 0.4), 4.0, true)

	# colonnine in legno tornito, anello centrale e basi
	for side: float in [-1.0, 1.0]:
		var x := side * 98.0
		draw_rect(Rect2(x - 6, -170, 12, 340), CLAY.darkened(0.5))
		draw_line(Vector2(x - 3, -170), Vector2(x - 3, 170), CLAY.darkened(0.15), 2.0)
		for y: float in [-130.0, 0.0, 130.0]:
			draw_circle(Vector2(x, y), 10.0, CLAY.darkened(0.4))
			draw_circle(Vector2(x - 3, y - 3), 3.0, SAND.darkened(0.2))
	draw_rect(Rect2(-13, -5, 26, 10), GOLD.darkened(0.4))
	_cap(-175.0)
	_cap(175.0)
	draw_set_transform_matrix(_base())

	if panel_pop > 0.01:
		var urgent := time_left <= 10.0
		var col := YELLOW
		if urgent:
			col = RED.lerp(ORANGE, 0.5 + 0.5 * sin(t * 10.0))
		var origin := c + Vector2(0, -96)
		draw_set_transform_matrix(_base() * Transform2D(0.0, Vector2.ONE * panel_pop, 0.0, origin))
		_panel(Rect2(-72, -30, 144, 60), col)
		var label := "%.1fs" % time_left if time_left > 0.0 else "SCADUTO"
		_text(label, Vector2(0, 12), 34 if time_left > 0.0 else 26, col, 140)
		draw_set_transform_matrix(_base())


# ---------------------------------------------------------------- Pilastro ionico
func _volute(c: Vector2, dir: float) -> void:
	draw_circle(c, 27.0, SLATE)
	var pts := PackedVector2Array()
	for i in 49:
		var k := i / 48.0
		var a := -PI * 0.5 + dir * k * TAU * 2.2
		pts.append(c + Vector2(cos(a), sin(a)) * lerpf(25.0, 2.0, k))
	draw_polyline(pts, PLUM_DARK, 3.0)


func _draw_column(x: float) -> void:
	var top := 76.0
	var bottom := H - 74.0
	_shadow(Vector2(x + 10, bottom + 52), 175.0, 30.0, 1.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - 82, top + 34), Vector2(x + 82, top + 34),
		Vector2(x + 92, bottom), Vector2(x - 92, bottom)]), SLATE)
	for i in range(-3, 4):
		draw_line(Vector2(x + i * 23.0, top + 38), Vector2(x + i * 26.0, bottom - 4), SHADOW, 8.0)
		draw_line(Vector2(x + i * 23.0 + 6, top + 38), Vector2(x + i * 26.0 + 6, bottom - 4), SAGE_DARK, 2.0)

	# lato in ombra del fusto
	draw_polygon(PackedVector2Array([
		Vector2(x, top + 34), Vector2(x + 82, top + 34), Vector2(x + 92, bottom), Vector2(x, bottom)]),
		PackedColorArray([Color(_black(), 0.0), Color(_black(), 0.7), Color(_black(), 0.7), Color(_black(), 0.0)]))
	draw_rect(Rect2(x - 82, top + 36, 164, 14), Color(_black(), 0.5))

	# capitello
	draw_rect(Rect2(x - 118, top - 12, 236, 16), SAGE_DARK)
	draw_rect(Rect2(x - 92, top + 4, 184, 32), SLATE)
	_volute(Vector2(x - 92, top + 28), -1.0)
	_volute(Vector2(x + 92, top + 28), 1.0)

	# base a gradini
	draw_rect(Rect2(x - 100, bottom, 200, 18), SAGE_DARK)
	draw_rect(Rect2(x - 108, bottom + 18, 216, 16), SHADOW)
	draw_rect(Rect2(x - 112, bottom + 34, 224, 22), SLATE)


func _draw_column_windows(x: float) -> void:
	var top := 76.0
	var score := score_final() if state == State.ENDED else score_raw()
	var r1 := Rect2(x - 88, top + 80, 176, 100)
	var r2 := Rect2(x - 88, top + 210, 176, 100)
	_panel(r1, GOLD)
	_text("PUNTEGGIO", Vector2(x, r1.position.y + 28), 20, SAND, 170)
	_text(str(score), Vector2(x, r1.position.y + 82), 48, YELLOW, 170)
	_panel(r2, CYAN)
	_text("DOMANDE", Vector2(x, r2.position.y + 28), 20, SAND, 170)
	_text("%d / %d" % [correct, LEVELS.size()], Vector2(x, r2.position.y + 82), 48, CYAN, 170)


# ---------------------------------------------------------------- Testi
func _draw_hud() -> void:
	# sopra la clessidra, dove non copre portone e fiamme
	var x := _side_x(HOURGLASS_ON_LEFT)
	_text("Domanda %d di %d" % [question + 1, LEVELS.size()], Vector2(x, 78), 24, IVORY, 340)
	if state == State.INTRO:
		_text("Preparati...", Vector2(x, 110), 20, SAND, 340)
	elif state == State.FEEDBACK:
		_text(feedback, Vector2(x, 110), 20, feedback_color, 340)
	elif state == State.PLAYING:
		_text("Valore attuale: %d" % value(), Vector2(x, 110), 20, SAND, 340)


func _draw_results() -> void:
	var cx := W * 0.5
	var a := result_alpha
	var won := correct == LEVELS.size()
	var r := Rect2(cx - 280, H - 290, 560, 240)
	draw_rect(r, Color(PLUM_DARK, 0.96 * a))
	draw_rect(r, Color(GOLD if won else RED, a), false, 5.0)

	var title := "IL PORTONE SI APRE!" if won else "IL PORTONE RESTA CHIUSO"
	if timed_out:
		title = "TEMPO SCADUTO!"
	_text(title, Vector2(cx, r.position.y + 52), 34, Color(YELLOW if won else ORANGE, a), 540)
	_text("Risposte esatte: %d / %d" % [correct, LEVELS.size()], Vector2(cx, r.position.y + 96), 22, Color(IVORY, a), 540)
	var calc := "%d x %d = %d punti" % [correct, POINTS, score_raw()]
	if not won:
		calc = "Meno di 5 esatte: %d : 2 = %d punti" % [score_raw(), score_final()]
	_text(calc, Vector2(cx, r.position.y + 134), 22, Color(SAND, a), 540)
	_text("Totale: %d" % score_final(), Vector2(cx, r.position.y + 180), 34, Color(CYAN, a), 540)
	_text("Clicca o premi Invio per rigiocare", Vector2(cx, r.position.y + 220), 18, Color(SAGE, a), 540)
