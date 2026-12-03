extends Node2D

const TIERS = [
	{"name": "Ash Quartz",      "r": 34.0,  "core": Color("#94a3b8"), "mid": Color("#475569"), "dark": Color("#1e293b"), "sym": 0, "pts": 10},
	{"name": "Glacial Cyan",    "r": 44.0,  "core": Color("#38bdf8"), "mid": Color("#0284c7"), "dark": Color("#0c4a6e"), "sym": 1, "pts": 25},
	{"name": "Cobalt Sapphire", "r": 56.0,  "core": Color("#60a5fa"), "mid": Color("#2563eb"), "dark": Color("#1e3a8a"), "sym": 2, "pts": 55},
	{"name": "Amethyst Violet", "r": 70.0,  "core": Color("#c084fc"), "mid": Color("#7e22ce"), "dark": Color("#3b0764"), "sym": 3, "pts": 110},
	{"name": "Cyber Emerald",   "r": 86.0,  "core": Color("#34d399"), "mid": Color("#059669"), "dark": Color("#064e3b"), "sym": 4, "pts": 220},
	{"name": "Crimson Ruby",    "r": 104.0, "core": Color("#fb7185"), "mid": Color("#e11d48"), "dark": Color("#881337"), "sym": 5, "pts": 450},
	{"name": "Molten Amber",    "r": 124.0, "core": Color("#fbbf24"), "mid": Color("#d97706"), "dark": Color("#78350f"), "sym": 6, "pts": 900},
	{"name": "Liquid Platinum", "r": 146.0, "core": Color("#f8fafc"), "mid": Color("#94a3b8"), "dark": Color("#334155"), "sym": 7, "pts": 1800},
	{"name": "Sovereign Gold",  "r": 172.0, "core": Color("#fde047"), "mid": Color("#eab308"), "dark": Color("#713f12"), "sym": 8, "pts": 3600}
]

const SPHERE_SHADER_CODE = """
shader_type canvas_item;
uniform vec4 core_color : source_color;
uniform vec4 mid_color : source_color;
uniform vec4 dark_color : source_color;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	if (d > 1.0) {
		discard;
	}
	float grad_t = clamp(length(uv - vec2(-0.32, -0.34)) * 0.78, 0.0, 1.0);
	vec3 col = mix(core_color.rgb, mid_color.rgb, smoothstep(0.0, 0.58, grad_t));
	col = mix(col, dark_color.rgb, smoothstep(0.55, 1.0, grad_t));

	float bounce = smoothstep(0.65, 0.0, length(uv - vec2(0.36, 0.40)));
	col += vec3(0.34) * bounce;

	vec2 spec_uv = uv - vec2(-0.34, -0.36);
	float rot = 0.785398;
	vec2 r_uv = vec2(spec_uv.x * cos(rot) - spec_uv.y * sin(rot), spec_uv.x * sin(rot) + spec_uv.y * cos(rot));
	float spec_ellipse = length(vec2(r_uv.x / 0.42, r_uv.y / 0.17));
	float spec = smoothstep(1.0, 0.2, spec_ellipse) * 0.88;
	col += vec3(spec);

	float glint = smoothstep(0.11, 0.02, length(uv - vec2(-0.52, -0.14))) * 0.85;
	col += vec3(glint);

	float rim = smoothstep(0.86, 0.99, d) * 0.35;
	col += vec3(rim);

	float alpha = 1.0 - smoothstep(0.97, 1.0, d);
	COLOR = vec4(col, alpha);
}
"""

var sphere_shader: Shader
var vessel_rect := Rect2(60, 230, 600, 910)
var danger_y := 380.0
var current_tier := 0
var next_tier := 1
var drop_x := 360.0
var can_drop := true
var drop_timer := 0.0
var score := 0
var best_score := 0
var combo := 0
var combo_timer := 0.0
var overflow_timer := 0.0
var is_game_over := false
var is_muted := false

var balls_container: Node2D
var preview_ball: Node2D
var next_preview_holder: Control
var score_label: Label
var best_label: Label
var combo_label: Label
var game_over_panel: Control
var final_score_label: Label
var final_best_label: Label
var sfx_player: AudioStreamPlayer
var chime_stream: AudioStreamWAV

var particles: Array = []
var floating_texts: Array = []

class EmblemDrawer extends Node2D:
	var sym := 0
	var radius := 30.0
	func _draw() -> void:
		var col := Color(1, 1, 1, 0.82)
		var w : float = max(2.2, radius * 0.08)
		var s : float = radius * 0.42
		match sym:
			0:
				draw_line(Vector2(-s, 0), Vector2(s, 0), col, w, true)
				draw_line(Vector2(0, -s), Vector2(0, s), col, w, true)
				draw_arc(Vector2.ZERO, s * 0.46, 0, TAU, 24, col, w, true)
			1:
				draw_arc(Vector2.ZERO, s * 0.75, 0, TAU, 28, col, w, true)
				draw_circle(Vector2(s * 0.25, -s * 0.2), s * 0.34, col)
			2:
				var pts := PackedVector2Array([
					Vector2(s * 0.15, -s), Vector2(-s * 0.45, s * 0.1),
					Vector2(s * 0.05, s * 0.1), Vector2(-s * 0.15, s),
					Vector2(s * 0.45, -s * 0.1), Vector2(-s * 0.05, -s * 0.1)
				])
				draw_colored_polygon(pts, col)
			3:
				for i in range(6):
					var a1 := i * PI / 3.0 - PI / 6.0
					var a2 := (i + 1) * PI / 3.0 - PI / 6.0
					draw_line(Vector2(cos(a1), sin(a1)) * s * 0.85, Vector2(cos(a2), sin(a2)) * s * 0.85, col, w, true)
				for i in range(3):
					var a := i * TAU / 3.0 - PI / 6.0
					draw_line(Vector2.ZERO, Vector2(cos(a), sin(a)) * s * 0.85, col, w, true)
			4:
				for i in range(8):
					var a := i * PI / 4.0
					var l := s * 0.95 if i % 2 == 0 else s * 0.45
					draw_line(Vector2.ZERO, Vector2(cos(a), sin(a)) * l, col, w, true)
			5:
				for i in range(3):
					var a := i * TAU / 3.0
					draw_arc(Vector2(cos(a), sin(a)) * s * 0.35, s * 0.48, a, a + PI * 1.15, 20, col, w, true)
			6:
				for i in range(3):
					var a := i * TAU / 3.0 - PI / 2.0
					draw_arc(Vector2(cos(a), sin(a)) * s * 0.38, s * 0.46, 0, TAU, 24, col, w, true)
			7:
				var pts := PackedVector2Array([Vector2(0, -s), Vector2(s * 0.8, 0), Vector2(0, s), Vector2(-s * 0.8, 0), Vector2(0, -s)])
				draw_polyline(pts, col, w, true)
				draw_line(Vector2(-s * 0.8, 0), Vector2(s * 0.8, 0), col, w, true)
				draw_line(Vector2(0, -s), Vector2(0, s), col, w, true)
			8:
				draw_arc(Vector2.ZERO, s * 0.48, 0, TAU, 24, col, w, true)
				for i in range(12):
					var a := i * PI / 6.0
					draw_line(Vector2(cos(a), sin(a)) * s * 0.62, Vector2(cos(a), sin(a)) * s * 0.98, col, w, true)

func _ready() -> void:
	load_best_score()
	sphere_shader = Shader.new()
	sphere_shader.code = SPHERE_SHADER_CODE

	build_procedural_audio()
	setup_layout()
	build_vessel_walls()

	balls_container = Node2D.new()
	add_child(balls_container)

	preview_ball = create_sphere_visual(current_tier, TIERS[current_tier]["r"])
	add_child(preview_ball)

	build_hud()
	reset_game()

func setup_layout() -> void:
	var vp := get_viewport_rect().size
	if vp.x < 100 or vp.y < 100:
		vp = Vector2(720, 1280)
	var w : float = min(vp.x - 48.0, 620.0)
	var h : float = min(vp.y - 340.0, w * 1.52)
	var x : float = (vp.x - w) * 0.5
	var y : float = 210.0
	vessel_rect = Rect2(x, y, w, h)
	danger_y = y + h * 0.16
	drop_x = vp.x * 0.5

func build_vessel_walls() -> void:
	var static_body := StaticBody2D.new()
	var phys := PhysicsMaterial.new()
	phys.friction = 0.35
	phys.bounce = 0.15
	static_body.physics_material_override = phys
	add_child(static_body)

	var thick := 60.0
	# Floor
	add_wall_box(static_body, Vector2(vessel_rect.position.x + vessel_rect.size.x * 0.5, vessel_rect.end.y + thick * 0.5), Vector2(vessel_rect.size.x + thick * 2.0, thick))
	# Left Wall
	add_wall_box(static_body, Vector2(vessel_rect.position.x - thick * 0.5, vessel_rect.position.y + vessel_rect.size.y * 0.5), Vector2(thick, vessel_rect.size.y * 2.0))
	# Right Wall
	add_wall_box(static_body, Vector2(vessel_rect.end.x + thick * 0.5, vessel_rect.position.y + vessel_rect.size.y * 0.5), Vector2(thick, vessel_rect.size.y * 2.0))

func add_wall_box(parent: StaticBody2D, pos: Vector2, ext: Vector2) -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = ext
	col.shape = shape
	col.position = pos
	parent.add_child(col)

func create_sphere_visual(tier_idx: int, r: float) -> Node2D:
	var t: Dictionary = TIERS[tier_idx]
	var root := Node2D.new()

	var rect := ColorRect.new()
	rect.size = Vector2(r * 2.0, r * 2.0)
	rect.position = Vector2(-r, -r)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mat := ShaderMaterial.new()
	mat.shader = sphere_shader
	mat.set_shader_parameter("core_color", t["core"])
	mat.set_shader_parameter("mid_color", t["mid"])
	mat.set_shader_parameter("dark_color", t["dark"])
	rect.material = mat
	root.add_child(rect)

	var emblem := EmblemDrawer.new()
	emblem.sym = t["sym"]
	emblem.radius = r
	root.add_child(emblem)

	return root

func spawn_ball(tier_idx: int, pos: Vector2, vel := Vector2.ZERO, is_merged_spawn := false) -> void:
	var r : float = TIERS[tier_idx]["r"]
	var body := RigidBody2D.new()
	body.position = pos
	body.linear_velocity = vel
	body.mass = (r / 34.0) * (r / 34.0)
	body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	body.contact_monitor = true
	body.max_contacts_reported = 8

	var phys := PhysicsMaterial.new()
	phys.friction = 0.35
	phys.bounce = 0.16
	body.physics_material_override = phys

	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = r
	col.shape = shape
	body.add_child(col)

	var vis := create_sphere_visual(tier_idx, r)
	body.add_child(vis)

	body.set_meta("tier", tier_idx)
	body.set_meta("merged", false)
	body.set_meta("age", 0.6 if is_merged_spawn else 0.0)

	body.body_entered.connect(func(other: Node) -> void:
		on_ball_collision(body, other)
	)

	balls_container.add_child(body)

	if is_merged_spawn:
		vis.scale = Vector2(1.26, 0.78)
		var tw := create_tween()
		tw.tween_property(vis, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func on_ball_collision(a: RigidBody2D, other: Node) -> void:
	if is_game_over or not is_instance_valid(a) or not is_instance_valid(other):
		return
	if not (other is RigidBody2D):
		return
	var b := other as RigidBody2D
	if a.get_meta("merged", false) or b.get_meta("merged", false):
		return
	var ta : int = a.get_meta("tier", -1)
	var tb : int = b.get_meta("tier", -1)
	if ta == tb and ta >= 0:
		a.set_meta("merged", true)
		b.set_meta("merged", true)
		var mid_pos := (a.position + b.position) * 0.5
		var avg_vel := (a.linear_velocity + b.linear_velocity) * 0.25 + Vector2(0, -140)
		a.queue_free()
		b.queue_free()

		if ta < TIERS.size() - 1:
			var next_t := ta + 1
			var nr : float = TIERS[next_t]["r"]
			var clamped_x : float = clamp(mid_pos.x, vessel_rect.position.x + nr + 2.0, vessel_rect.end.x - nr - 2.0)
			var clamped_y : float = min(mid_pos.y, vessel_rect.end.y - nr - 2.0)
			call_deferred("spawn_ball", next_t, Vector2(clamped_x, clamped_y), avg_vel, true)
			add_score(TIERS[next_t]["pts"], mid_pos)
			spawn_burst(mid_pos, TIERS[next_t]["core"], 16)
			play_chime(1.0 + next_t * 0.14)
			Input.vibrate_handheld(22)
		else:
			add_score(5000, mid_pos)
			spawn_burst(mid_pos, Color("#fde047"), 28)
			play_chime(2.2)
			Input.vibrate_handheld(50)

func spawn_burst(pos: Vector2, col: Color, count: int) -> void:
	for i in range(count):
		var a := randf() * TAU
		var spd := randf_range(120.0, 380.0)
		particles.append({
			"pos": pos,
			"vel": Vector2(cos(a), sin(a)) * spd + Vector2(0, -80),
			"r": randf_range(4.0, 8.0),
			"col": col,
			"life": randf_range(0.45, 0.7),
			"max_life": 0.7
		})

func add_score(pts: int, pos: Vector2) -> void:
	combo += 1
	combo_timer = 1.4
	var mult : int = min(combo, 8)
	var total := pts * mult
	score += total
	score_label.text = str(score)
	if score > best_score:
		best_score = score
		best_label.text = str(best_score)
		save_best_score()
	if mult > 1:
		combo_label.visible = true
		combo_label.text = str(mult) + "x"
	floating_texts.append({
		"pos": pos,
		"text": "+%d (%dx)" % [total, mult] if mult > 1 else "+%d" % total,
		"life": 0.85
	})

func _input(event: InputEvent) -> void:
	if is_game_over:
		return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.position.y < 185:
			return
		var r : float = TIERS[current_tier]["r"]
		drop_x = clamp(event.position.x, vessel_rect.position.x + r + 4.0, vessel_rect.end.x - r - 4.0)
		if not event.pressed and can_drop:
			drop_current_ball()
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if event.position.y < 185:
			return
		var r : float = TIERS[current_tier]["r"]
		drop_x = clamp(event.position.x, vessel_rect.position.x + r + 4.0, vessel_rect.end.x - r - 4.0)

func drop_current_ball() -> void:
	if not can_drop or is_game_over:
		return
	var r : float = TIERS[current_tier]["r"]
	var sx : float = clamp(drop_x, vessel_rect.position.x + r + 4.0, vessel_rect.end.x - r - 4.0)
	spawn_ball(current_tier, Vector2(sx, vessel_rect.position.y - r * 0.25), Vector2(randf_range(-10, 10), 80), false)
	play_chime(0.85 + current_tier * 0.1)
	Input.vibrate_handheld(12)

	current_tier = next_tier
	next_tier = randi() % 4
	refresh_preview_balls()

	can_drop = false
	drop_timer = 0.42

func refresh_preview_balls() -> void:
	if is_instance_valid(preview_ball):
		preview_ball.queue_free()
	preview_ball = create_sphere_visual(current_tier, TIERS[current_tier]["r"])
	add_child(preview_ball)

	for c in next_preview_holder.get_children():
		c.queue_free()
	var mini := create_sphere_visual(next_tier, 18.0)
	mini.position = Vector2(20, 20)
	next_preview_holder.add_child(mini)

func _process(delta: float) -> void:
	if not can_drop:
		drop_timer -= delta
		if drop_timer <= 0.0:
			can_drop = true

	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo = 0
			combo_label.visible = false

	if is_instance_valid(preview_ball):
		preview_ball.visible = can_drop and not is_game_over
		var r : float = TIERS[current_tier]["r"]
		preview_ball.position = Vector2(drop_x, vessel_rect.position.y - r * 0.35)

	# Overflow check
	if not is_game_over:
		var above := false
		for child in balls_container.get_children():
			if child is RigidBody2D:
				var age : float = child.get_meta("age", 0.0) + delta
				child.set_meta("age", age)
				var r : float = TIERS[child.get_meta("tier", 0)]["r"]
				if age > 1.2 and (child.position.y - r) < danger_y:
					above = true
		if above:
			overflow_timer += delta
			if overflow_timer >= 2.2:
				trigger_game_over()
		else:
			overflow_timer = max(0.0, overflow_timer - delta * 1.5)

	# Particles & floating text
	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		p["pos"] += p["vel"] * delta
		p["vel"].y += 620.0 * delta
		p["life"] -= delta
		if p["life"] <= 0.0:
			particles.remove_at(i)

	for i in range(floating_texts.size() - 1, -1, -1):
		var ft: Dictionary = floating_texts[i]
		ft["pos"].y -= 65.0 * delta
		ft["life"] -= delta
		if ft["life"] <= 0.0:
			floating_texts.remove_at(i)

	queue_redraw()

func _draw() -> void:
	var vp := get_viewport_rect().size
	# Obsidian backdrop
	draw_rect(Rect2(Vector2.ZERO, vp), Color("#050507"), true)
	draw_circle(Vector2(vp.x * 0.2, vp.y * 0.25), 260, Color(0.20, 0.21, 0.26, 0.14))
	draw_circle(Vector2(vp.x * 0.8, vp.y * 0.78), 300, Color(0.18, 0.19, 0.24, 0.15))

	# Containment vessel
	draw_rect(vessel_rect, Color(0.06, 0.065, 0.095, 0.72), true)
	draw_rect(vessel_rect, Color(0.75, 0.78, 0.88, 0.26), false, 3.0)

	# Calibration ticks
	for i in range(1, 6):
		var ty := vessel_rect.position.y + (vessel_rect.size.y / 6.0) * i
		draw_line(Vector2(vessel_rect.position.x + 6, ty), Vector2(vessel_rect.position.x + 20, ty), Color(0.7, 0.75, 0.85, 0.18), 2.0)
		draw_line(Vector2(vessel_rect.end.x - 20, ty), Vector2(vessel_rect.end.x - 6, ty), Color(0.7, 0.75, 0.85, 0.18), 2.0)

	# Danger line
	var d_alpha := 0.35 if overflow_timer <= 0.0 else 0.55 + sin(Time.get_ticks_msec() * 0.015) * 0.35
	draw_dashed_line(Vector2(vessel_rect.position.x + 12, danger_y), Vector2(vessel_rect.end.x - 12, danger_y), Color(0.96, 0.25, 0.37, d_alpha), 2.5, 12.0)

	# Aiming plumb line
	if can_drop and not is_game_over:
		var r : float = TIERS[current_tier]["r"]
		draw_dashed_line(Vector2(drop_x, vessel_rect.position.y + r * 0.65), Vector2(drop_x, vessel_rect.end.y - 6), Color(0.8, 0.84, 0.94, 0.22), 2.0, 10.0)

	# Particles
	for p in particles:
		var c: Color = p["col"]
		c.a = clamp(p["life"] / p["max_life"], 0.0, 1.0)
		draw_circle(p["pos"], p["r"], c)

	# Floating score text
	var font := ThemeDB.fallback_font
	for ft in floating_texts:
		var c := Color(0.98, 0.99, 1.0, clamp(ft["life"] * 1.4, 0.0, 1.0))
		draw_string(font, ft["pos"] - Vector2(45, 0), ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 90, 22, c)

func trigger_game_over() -> void:
	is_game_over = true
	final_score_label.text = str(score)
	final_best_label.text = str(best_score)
	game_over_panel.visible = true
	Input.vibrate_handheld(80)

func reset_game() -> void:
	for child in balls_container.get_children():
		child.queue_free()
	particles.clear()
	floating_texts.clear()
	score = 0
	combo = 0
	combo_timer = 0.0
	overflow_timer = 0.0
	is_game_over = false
	can_drop = true
	score_label.text = "0"
	combo_label.visible = false
	game_over_panel.visible = false
	current_tier = randi() % 3
	next_tier = randi() % 4
	refresh_preview_balls()

func build_hud() -> void:
	var canvas_layer := CanvasLayer.new()
	add_child(canvas_layer)

	var hud_panel := PanelContainer.new()
	hud_panel.position = Vector2(24, 52)
	hud_panel.size = Vector2(672, 104)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.06, 0.085, 0.92)
	sb.border_color = Color(0.75, 0.78, 0.86, 0.18)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	hud_panel.add_theme_stylebox_override("panel", sb)
	canvas_layer.add_child(hud_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hud_panel.add_child(hbox)

	var title_box := VBoxContainer.new()
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t_lbl := Label.new()
	t_lbl.text = "ELIXIR DROP"
	t_lbl.add_theme_font_size_override("font_size", 24)
	var sub_lbl := Label.new()
	sub_lbl.text = "NATIVE ENGINE"
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", Color("#8a8f9e"))
	title_box.add_child(t_lbl)
	title_box.add_child(sub_lbl)
	hbox.add_child(title_box)

	combo_label = Label.new()
	combo_label.text = "2x"
	combo_label.visible = false
	combo_label.add_theme_font_size_override("font_size", 20)
	combo_label.add_theme_color_override("font_color", Color("#38bdf8"))
	hbox.add_child(combo_label)

	var next_lbl := Label.new()
	next_lbl.text = "NEXT"
	next_lbl.add_theme_font_size_override("font_size", 14)
	next_lbl.add_theme_color_override("font_color", Color("#8a8f9e"))
	hbox.add_child(next_lbl)

	next_preview_holder = Control.new()
	next_preview_holder.custom_minimum_size = Vector2(44, 44)
	hbox.add_child(next_preview_holder)

	score_label = make_stat_pill(hbox, "SCORE", "0")
	best_label = make_stat_pill(hbox, "BEST", str(best_score))

	var mute_btn := Button.new()
	mute_btn.text = "SFX"
	mute_btn.custom_minimum_size = Vector2(64, 56)
	mute_btn.pressed.connect(func() -> void:
		is_muted = not is_muted
		mute_btn.text = "OFF" if is_muted else "SFX"
	)
	hbox.add_child(mute_btn)

	var rst_btn := Button.new()
	rst_btn.text = "↻"
	rst_btn.custom_minimum_size = Vector2(56, 56)
	rst_btn.add_theme_font_size_override("font_size", 26)
	rst_btn.pressed.connect(reset_game)
	hbox.add_child(rst_btn)

	# Bottom 9-tier progression bar
	var ladder := HBoxContainer.new()
	ladder.position = Vector2(60, vessel_rect.end.y + 34)
	ladder.size = Vector2(600, 54)
	ladder.alignment = BoxContainer.ALIGNMENT_CENTER
	ladder.add_theme_constant_override("separation", 24)
	canvas_layer.add_child(ladder)
	for i in range(TIERS.size()):
		var slot := Control.new()
		var lr := 12.0 + i * 1.1
		slot.custom_minimum_size = Vector2(lr * 2.0, lr * 2.0)
		var sp := create_sphere_visual(i, lr)
		sp.position = Vector2(lr, lr)
		slot.add_child(sp)
		ladder.add_child(slot)

	# Game Over Modal
	game_over_panel = ColorRect.new()
	game_over_panel.color = Color(0.02, 0.02, 0.03, 0.86)
	game_over_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_over_panel.visible = false
	canvas_layer.add_child(game_over_panel)

	var card := PanelContainer.new()
	card.position = Vector2(110, 440)
	card.size = Vector2(500, 360)
	card.add_theme_stylebox_override("panel", sb)
	game_over_panel.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 20)
	card.add_child(vbox)

	var go_title := Label.new()
	go_title.text = "VESSEL OVERFLOW"
	go_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_title.add_theme_font_size_override("font_size", 32)
	vbox.add_child(go_title)

	final_score_label = Label.new()
	final_score_label.text = "0"
	final_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	final_score_label.add_theme_font_size_override("font_size", 42)
	vbox.add_child(final_score_label)

	final_best_label = Label.new()
	final_best_label.text = "0"
	final_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	final_best_label.add_theme_font_size_override("font_size", 22)
	final_best_label.add_theme_color_override("font_color", Color("#38bdf8"))
	vbox.add_child(final_best_label)

	var again_btn := Button.new()
	again_btn.text = "PLAY AGAIN"
	again_btn.custom_minimum_size = Vector2(280, 68)
	again_btn.add_theme_font_size_override("font_size", 24)
	again_btn.pressed.connect(reset_game)
	vbox.add_child(again_btn)

func make_stat_pill(parent: Control, title: String, val: String) -> Label:
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.custom_minimum_size = Vector2(88, 60)
	var l1 := Label.new()
	l1.text = title
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l1.add_theme_font_size_override("font_size", 13)
	l1.add_theme_color_override("font_color", Color("#7e8394"))
	var l2 := Label.new()
	l2.text = val
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l2.add_theme_font_size_override("font_size", 24)
	vb.add_child(l1)
	vb.add_child(l2)
	parent.add_child(vb)
	return l2

func build_procedural_audio() -> void:
	sfx_player = AudioStreamPlayer.new()
	add_child(sfx_player)
	chime_stream = AudioStreamWAV.new()
	chime_stream.format = AudioStreamWAV.FORMAT_16_BITS
	chime_stream.mix_rate = 22050
	var samples := 3300
	var bytes := PackedByteArray()
	bytes.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / 22050.0
		var env := exp(-t * 18.0)
		var s := int(sin(TAU * 440.0 * t) * env * 14000.0)
		bytes.encode_s16(i * 2, s)
	chime_stream.data = bytes

func play_chime(pitch: float) -> void:
	if is_muted:
		return
	sfx_player.stream = chime_stream
	sfx_player.pitch_scale = pitch
	sfx_player.play()

func save_best_score() -> void:
	var f := FileAccess.open("user://best.save", FileAccess.WRITE)
	if f:
		f.store_32(best_score)

func load_best_score() -> void:
	if FileAccess.file_exists("user://best.save"):
		var f := FileAccess.open("user://best.save", FileAccess.READ)
		if f:
			best_score = f.get_32()
