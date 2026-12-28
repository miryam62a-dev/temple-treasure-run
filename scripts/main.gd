extends Node3D
## Temple Treasure Run - endless 3-lane jungle temple runner (Godot 4).
## Realistic ready-made CC0 characters + lions, textured stone temple,
## jungle trees, rolling rocks, river crossings, colorful treasure.
## All UI text is in English, as requested.
## Failing sends you back to the START of the run (no mid-run checkpoints).

const Monetization := preload("res://scripts/monetization.gd")

const LANES := [-2.3, 0.0, 2.3]
const SEG_LEN := 24.0
const SEG_COUNT := 9

const CHARACTERS := [
	{"id": "explorer", "name": "Jungle Explorer", "cost": 0},
	{"id": "hiker", "name": "Hiker", "cost": 0},
	{"id": "female-athlete", "name": "Athlete", "cost": 150},
	{"id": "ninja", "name": "Ninja", "cost": 300},
	{"id": "viking", "name": "Viking", "cost": 400},
	{"id": "female-knight", "name": "Knight", "cost": 500},
	{"id": "samurai", "name": "Samurai", "cost": 600},
	{"id": "soldier", "name": "Soldier", "cost": 350},
	{"id": "female-soldier", "name": "Special Forces", "cost": 450},
	{"id": "mummy", "name": "Mummy", "cost": 800},
]

var money = null # monetization node
var camera: Camera3D
var player := Node3D.new()
var player_model: Node3D
var lions: Array = []
var segments: Array = []
var obstacles: Array = [] # {node, lane, z, kind}
var treasures: Array = [] # {node, lane, z, value, taken}
var boulders: Array = []

var state := "menu" # menu | playing | over
var lane := 1
var player_x := 0.0
var player_y := 0.0
var vy := 0.0
var sliding := 0.0
var distance := 0.0
var speed := 11.0
var score := 0
var coins_run := 0
var next_event_at := 350.0
var event_kind := ""
var shield := false
var boost_time := 0.0
var invuln_time := 0.0
var tilt_cooldown := 0.0
var stage := 0
var shield_bubble: MeshInstance3D
var env_ref: Environment
const STAGES := [
	{"name": "SUNSET CLIFFS", "top": Color(0.45, 0.25, 0.55), "horizon": Color(1.0, 0.55, 0.25), "fog": Color(0.95, 0.6, 0.4)},
	{"name": "GOLDEN TEMPLE", "top": Color(0.3, 0.35, 0.7), "horizon": Color(1.0, 0.75, 0.35), "fog": Color(0.9, 0.75, 0.5)},
	{"name": "JUNGLE DUSK", "top": Color(0.15, 0.3, 0.45), "horizon": Color(0.95, 0.5, 0.3), "fog": Color(0.6, 0.55, 0.45)},
	{"name": "MIDNIGHT TEMPLE", "top": Color(0.05, 0.08, 0.25), "horizon": Color(0.45, 0.3, 0.55), "fog": Color(0.3, 0.3, 0.45)},
]

var save := {"coins": 200, "gems": 0, "unlocked": ["explorer", "hiker"],
	"character": "explorer", "vip": false, "best": 0}

var hud_label: Label
var menu_layer: CanvasLayer
var shop_panel: PanelContainer
var msg_label: Label
var touch_start := Vector2.ZERO

func _ready() -> void:
	randomize()
	money = Monetization.new()
	add_child(money)
	money.purchase_finished.connect(_on_purchase)
	money.rewarded_ad_finished.connect(_on_rewarded)
	load_save()
	build_environment()
	build_track()
	spawn_player()
	spawn_lions()
	build_ui()
	show_menu()

# ---------------------------------------------------------------- save
func load_save() -> void:
	if FileAccess.file_exists("user://save.json"):
		var f := FileAccess.open("user://save.json", FileAccess.READ)
		var data = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			for k in data:
				save[k] = data[k]

func store_save() -> void:
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(save))

# ---------------------------------------------------------------- materials
func tex_mat(path: String, uv_scale := Vector3.ONE, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.albedo_color = tint
	m.uv1_scale = uv_scale
	m.roughness = 0.95
	return m

func color_mat(c: Color, rough := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metallic
	return m

func box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

func cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.8
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

# ---------------------------------------------------------------- world
func build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = STAGES[0].top
	sky_mat.sky_horizon_color = STAGES[0].horizon
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.35, 0.2, 0.25)
	sky_mat.ground_horizon_color = Color(0.95, 0.6, 0.4)
	sky_mat.sun_angle_max = 25.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = STAGES[0].fog
	env_ref = env
	env.fog_density = 0.008
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, -35, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.72, 0.45)
	sun.shadow_enabled = true
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 62
	add_child(camera)

func make_tree(parent: Node3D, pos: Vector3, big := 1.0) -> void:
	var tree := Node3D.new()
	tree.position = pos
	parent.add_child(tree)
	var bark := tex_mat("res://assets/textures/bark.png", Vector3(2, 3, 1))
	var trunk := cylinder(tree, Vector3(0, 2.2 * big, 0), 0.32 * big, 4.4 * big, bark)
	trunk.rotation_degrees.z = randf_range(-4, 4)
	# layered leaf cards with alpha texture - looks like real foliage, not blocks
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_texture = load("res://assets/textures/leaves.png")
	leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf_mat.alpha_scissor_threshold = 0.35
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf_mat.roughness = 1.0
	for i in 7:
		var card := MeshInstance3D.new()
		var quad := QuadMesh.new()
		var s := randf_range(3.2, 4.6) * big
		quad.size = Vector2(s, s)
		quad.material = leaf_mat
		card.mesh = quad
		card.position = Vector3(randf_range(-0.9, 0.9), randf_range(4.2, 6.2) * big, randf_range(-0.9, 0.9))
		card.rotation_degrees = Vector3(randf_range(-25, 25), randf() * 360.0, randf_range(-20, 20))
		tree.add_child(card)

func make_pillar(parent: Node3D, pos: Vector3, broken := false) -> void:
	var stone := tex_mat("res://assets/textures/stone.png", Vector3(1, 2, 1))
	var h := randf_range(2.2, 3.4) if broken else 5.2
	cylinder(parent, pos + Vector3(0, h / 2.0, 0), 0.55, h, stone)
	box(parent, pos + Vector3(0, 0.25, 0), Vector3(1.5, 0.5, 1.5), stone)
	if not broken:
		box(parent, pos + Vector3(0, h + 0.25, 0), Vector3(1.6, 0.5, 1.6), stone)

func build_segment(index: int) -> Node3D:
	var seg := Node3D.new()
	seg.position.z = -index * SEG_LEN
	add_child(seg)
	var stone := tex_mat("res://assets/textures/stone.png", Vector3(2, 6, 1))
	# narrow raised ancient stone causeway above the clouds
	box(seg, Vector3(0, -0.3, -SEG_LEN / 2.0), Vector3(7.6, 0.6, SEG_LEN), stone)
	# cliff sides dropping into the abyss
	var cliff := tex_mat("res://assets/textures/stone.png", Vector3(3, 2, 1), Color(0.75, 0.65, 0.6))
	box(seg, Vector3(-4.1, -3.2, -SEG_LEN / 2.0), Vector3(1.2, 5.4, SEG_LEN), cliff)
	box(seg, Vector3(4.1, -3.2, -SEG_LEN / 2.0), Vector3(1.2, 5.4, SEG_LEN), cliff)
	# sea of clouds far below on both sides
	var cloud_mat := color_mat(Color(1.0, 0.92, 0.88), 1.0)
	for i in 8:
		var side_c := -1.0 if i % 2 == 0 else 1.0
		var cloud := MeshInstance3D.new()
		var puff := SphereMesh.new()
		puff.radius = randf_range(2.5, 4.5)
		puff.height = puff.radius * 0.55
		puff.radial_segments = 10
		puff.rings = 6
		puff.material = cloud_mat
		cloud.mesh = puff
		cloud.position = Vector3(side_c * randf_range(8.0, 17.0),
			randf_range(-7.5, -5.5), -randf() * SEG_LEN)
		seg.add_child(cloud)
	# distant floating rock islands with a tree, like the reference art
	if index % 3 == 1:
		var isle_side := -1.0 if index % 2 == 0 else 1.0
		var isle := MeshInstance3D.new()
		var rock_mesh := CylinderMesh.new()
		rock_mesh.top_radius = 2.6
		rock_mesh.bottom_radius = 0.4
		rock_mesh.height = 5.0
		rock_mesh.radial_segments = 8
		rock_mesh.material = cliff
		isle.mesh = rock_mesh
		isle.position = Vector3(isle_side * 11.0, -2.2, -SEG_LEN * 0.5)
		seg.add_child(isle)
		make_tree(seg, Vector3(isle_side * 11.0, 0.3, -SEG_LEN * 0.5), 1.0)
	# edge stones
	for i in 6:
		var z := -i * 4.0 - 2.0
		box(seg, Vector3(-3.9, 0.22, z), Vector3(0.65, 0.65, 1.5), stone)
		box(seg, Vector3(3.9, 0.22, z), Vector3(0.65, 0.65, 1.5), stone)
	# trees, pillars, rocks
	for i in 7:
		var side := -1.0 if i % 2 == 0 else 1.0
		if i < 2:
			make_tree(seg, Vector3(side * randf_range(6.0, 8.0), -0.6, -randf() * SEG_LEN), randf_range(0.8, 1.1))
	if index % 2 == 0:
		make_pillar(seg, Vector3(-5.6, 0, -6), randf() < 0.3)
		make_pillar(seg, Vector3(5.6, 0, -18), randf() < 0.3)
	return seg

func build_track() -> void:
	for i in SEG_COUNT:
		segments.append(build_segment(i))

func decorate_segment(seg: Node3D, world_z: float) -> void:
	# Called when a segment recycles ahead: add obstacles + treasure.
	# Difficulty grows with distance - hard from the start, harder later.
	var density: float = clamp(0.55 + distance / 2500.0, 0.55, 0.95)
	for slot in 3:
		var z := world_z - 6.0 - slot * 7.0
		if randf() < density:
			var kind: String = ["barrier", "beam", "rock", "fire"][randi() % 4]
			var lane_i := randi() % 3
			spawn_obstacle(kind, lane_i, z)
			if distance > 600.0 and randf() < 0.45:
				spawn_obstacle(kind, (lane_i + 1 + randi() % 2) % 3, z)
		# colorful treasure line
		if randf() < 0.8:
			var lane_i := randi() % 3
			var gem := randf() < 0.25
			for c in 5:
				spawn_treasure(lane_i, z - c * 1.4, gem)
		# shield / speed-boost power-ups, rare and precious
		if randf() < 0.16:
			spawn_powerup(randi() % 3, z - 3.5, "shield" if randf() < 0.5 else "boost")

func spawn_obstacle(kind: String, lane_i: int, z: float) -> void:
	var node := Node3D.new()
	node.position = Vector3(LANES[lane_i], 0, z)
	add_child(node)
	var stone := tex_mat("res://assets/textures/stone.png", Vector3(1, 1, 1))
	match kind:
		"barrier": # jump over it
			box(node, Vector3(0, 0.45, 0), Vector3(2.0, 0.9, 0.5), stone)
			box(node, Vector3(0, 0.95, 0), Vector3(2.1, 0.18, 0.6),
				color_mat(Color(0.75, 0.2, 0.15)))
		"beam": # slide under it
			box(node, Vector3(-1.0, 1.1, 0), Vector3(0.35, 2.2, 0.35), stone)
			box(node, Vector3(1.0, 1.1, 0), Vector3(0.35, 2.2, 0.35), stone)
			box(node, Vector3(0, 1.85, 0), Vector3(2.4, 0.7, 0.5),
				tex_mat("res://assets/textures/bark.png"))
		"rock": # dodge it
			var mi := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.95
			sphere.height = 1.7
			sphere.radial_segments = 9
			sphere.rings = 6
			sphere.material = tex_mat("res://assets/textures/stone.png", Vector3(2, 2, 1),
				Color(0.85, 0.85, 0.85))
			mi.mesh = sphere
			mi.position.y = 0.8
			mi.scale = Vector3(1, 0.9, 1)
			node.add_child(mi)
		"fire": # jump it, fast
			box(node, Vector3(0, 0.12, 0), Vector3(2.0, 0.25, 1.2),
				color_mat(Color(0.15, 0.1, 0.08)))
			var flame := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.05
			cone.bottom_radius = 0.8
			cone.height = 1.1
			var fm := color_mat(Color(1.0, 0.45, 0.1))
			fm.emission_enabled = true
			fm.emission = Color(1.0, 0.4, 0.05)
			fm.emission_energy_multiplier = 2.0
			cone.material = fm
			flame.mesh = cone
			flame.position.y = 0.7
			node.add_child(flame)
	obstacles.append({"node": node, "lane": lane_i, "z": z, "kind": kind})

func spawn_treasure(lane_i: int, z: float, gem: bool) -> void:
	var node := MeshInstance3D.new()
	if gem:
		var prism := PrismMesh.new()
		prism.size = Vector3(0.45, 0.7, 0.45)
		var colors := [Color(0.2, 0.6, 1), Color(1, 0.25, 0.3),
			Color(0.3, 1, 0.5), Color(0.8, 0.4, 1)]
		var m := color_mat(colors[randi() % colors.size()], 0.15, 0.4)
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 0.7
		prism.material = m
		node.mesh = prism
	else:
		# diamond-shaped gold coin, like the reference game
		var coin := CylinderMesh.new()
		coin.top_radius = 0.44
		coin.bottom_radius = 0.44
		coin.height = 0.12
		coin.radial_segments = 4
		var gm := color_mat(Color(1.0, 0.78, 0.12), 0.2, 0.9)
		gm.emission_enabled = true
		gm.emission = Color(1.0, 0.65, 0.1)
		gm.emission_energy_multiplier = 0.55
		coin.material = gm
		node.mesh = coin
		node.rotation_degrees = Vector3(90, 0, 45)
	node.position = Vector3(LANES[lane_i], 0.9, z)
	add_child(node)
	treasures.append({"node": node, "lane": lane_i, "z": z,
		"value": 5 if gem else 1, "taken": false, "kind": "gem" if gem else "coin"})

func spawn_powerup(lane_i: int, z: float, kind: String) -> void:
	var node := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 14
	sphere.rings = 10
	var c := Color(0.3, 0.85, 1.0) if kind == "shield" else Color(1.0, 0.55, 0.1)
	var m := color_mat(c, 0.15, 0.3)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.6
	sphere.material = m
	node.mesh = sphere
	node.position = Vector3(LANES[lane_i], 1.0, z)
	add_child(node)
	treasures.append({"node": node, "lane": lane_i, "z": z,
		"value": 0, "taken": false, "kind": kind})

# ---------------------------------------------------------------- actors
func load_model(id: String) -> Node3D:
	var scene = load("res://assets/models/%s.glb" % id)
	if scene == null:
		return Node3D.new()
	var model: Node3D = scene.instantiate()
	# play a running animation if the model has one
	var anim := find_anim(model)
	if anim:
		var names := anim.get_animation_list()
		var pick := ""
		for n in names:
			var low := n.to_lower()
			if "run" in low or "sprint" in low:
				pick = n
				break
		if pick == "" and names.size() > 0:
			pick = names[0]
		if pick != "":
			anim.get_animation(pick).loop_mode = Animation.LOOP_LINEAR
			anim.play(pick)
	return model

func find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := find_anim(child)
		if found:
			return found
	return null

func spawn_player() -> void:
	if player_model:
		player_model.queue_free()
	player_model = load_model(save.character)
	player.add_child(player_model)
	if not player.is_inside_tree():
		add_child(player)
	player.position = Vector3.ZERO
	player.rotation_degrees.y = 180 # face away from camera, into the temple
	if shield_bubble == null:
		shield_bubble = MeshInstance3D.new()
		var bubble := SphereMesh.new()
		bubble.radius = 1.05
		bubble.height = 2.1
		bubble.radial_segments = 18
		bubble.rings = 12
		var bm := color_mat(Color(0.35, 0.85, 1.0, 0.28), 0.1, 0.2)
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.emission_enabled = true
		bm.emission = Color(0.3, 0.8, 1.0)
		bm.emission_energy_multiplier = 0.8
		bubble.material = bm
		shield_bubble.mesh = bubble
		shield_bubble.position = Vector3(0, 1.0, 0)
		shield_bubble.visible = false
		player.add_child(shield_bubble)

const LION_OFFSETS := [-2.2, 0.0, 2.2]

func spawn_lions() -> void:
	for i in 3:
		var lion := load_model("lion")
		lion.position = Vector3(LION_OFFSETS[i], 0, 4.4 if i == 1 else 3.7)
		lion.rotation_degrees.y = 180
		lion.scale = Vector3.ONE * 0.9
		add_child(lion)
		lions.append(lion)

# ---------------------------------------------------------------- events
func start_event() -> void:
	event_kind = "rocks" if randf() < 0.5 else "river"
	if event_kind == "rocks":
		show_msg("ROCKSLIDE! Dodge the boulders!")
		for i in 5:
			var b := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.9
			sphere.height = 1.8
			sphere.radial_segments = 10
			sphere.rings = 7
			sphere.material = tex_mat("res://assets/textures/stone.png", Vector3(2, 2, 1))
			b.mesh = sphere
			b.position = Vector3(LANES[randi() % 3], 0.9, player.position.z - 55.0 - i * 14.0)
			add_child(b)
			boulders.append(b)
	else:
		show_msg("RIVER AHEAD! Stay on the logs!")
		var river := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(60, 26)
		var wm := tex_mat("res://assets/textures/water.png", Vector3(10, 5, 1))
		wm.roughness = 0.15
		wm.metallic = 0.3
		plane.material = wm
		river.mesh = plane
		river.position = Vector3(0, -0.55, player.position.z - 62.0)
		add_child(river)
		# log bridge in the middle lane
		var bark := tex_mat("res://assets/textures/bark.png", Vector3(1, 4, 1))
		for i in 9:
			var log_mi := cylinder(self, Vector3(0, -0.15, player.position.z - 50.0 - i * 3.0),
				0.55, 3.4, bark)
			log_mi.rotation_degrees = Vector3(0, 0, 90)
		# falling into the river = obstacle across side lanes
		spawn_obstacle("rock", 0, player.position.z - 62.0)
		spawn_obstacle("rock", 2, player.position.z - 62.0)

func apply_stage(idx: int) -> void:
	stage = idx
	if env_ref == null:
		return
	var sky_mat := env_ref.sky.sky_material as ProceduralSkyMaterial
	if sky_mat:
		sky_mat.sky_top_color = STAGES[idx].top
		sky_mat.sky_horizon_color = STAGES[idx].horizon
		sky_mat.ground_horizon_color = STAGES[idx].horizon
	env_ref.fog_light_color = STAGES[idx].fog

# ---------------------------------------------------------------- game flow
func start_run() -> void:
	for o in obstacles:
		o.node.queue_free()
	for t in treasures:
		t.node.queue_free()
	for b in boulders:
		b.queue_free()
	obstacles.clear()
	treasures.clear()
	boulders.clear()
	lane = 1
	player_x = 0.0
	player_y = 0.0
	vy = 0.0
	sliding = 0.0
	distance = 0.0
	speed = 11.5
	score = 0
	coins_run = 0
	next_event_at = 350.0
	shield = false
	boost_time = 0.0
	invuln_time = 0.0
	stage = 0
	apply_stage(0)
	if shield_bubble:
		shield_bubble.visible = false
	player.position = Vector3.ZERO
	for i in segments.size():
		segments[i].position.z = -i * SEG_LEN
		if i >= 2:
			decorate_segment(segments[i], segments[i].position.z)
	state = "playing"
	menu_layer.visible = false
	money.show_banner()
	if save.vip:
		money.hide_banner()

func game_over(reason: String) -> void:
	if shield:
		shield = false
		invuln_time = 1.6
		if shield_bubble:
			shield_bubble.visible = false
		show_msg("Your shield saved you!")
		return
	state = "over"
	save.coins += coins_run
	save.best = maxi(save.best, score)
	store_save()
	show_menu("Game over - %s\nScore: %d   Coins: +%d   Best: %d" % [reason, score, coins_run, save.best])

func _process(delta: float) -> void:
	# camera always follows behind the hero
	camera.position = Vector3(player_x * 0.55, 4.6 + player_y * 0.4, player.position.z + 8.5)
	camera.look_at(Vector3(player_x * 0.8, 1.4, player.position.z - 10.0), Vector3.UP)
	for i in lions.size():
		var lion: Node3D = lions[i]
		lion.position = Vector3(player_x * 0.85 + LION_OFFSETS[i],
			abs(sin(Time.get_ticks_msec() * 0.012 + i * 2.1)) * 0.12,
			player.position.z + (4.5 if i == 1 else 3.8))
	if state != "playing":
		return

	speed = minf(speed + delta * 0.14, 24.0) # hard, and getting harder
	boost_time = maxf(boost_time - delta, 0.0)
	invuln_time = maxf(invuln_time - delta, 0.0)
	tilt_cooldown = maxf(tilt_cooldown - delta, 0.0)
	# tilt the phone left/right to change lane and grab the coins
	var accel := Input.get_accelerometer()
	if tilt_cooldown <= 0.0 and absf(accel.x) > 3.2:
		move(1 if accel.x > 0.0 else -1)
		tilt_cooldown = 0.38
	var run_speed := speed * (1.65 if boost_time > 0.0 else 1.0)
	distance += run_speed * delta
	score = int(distance) + coins_run * 10
	player.position.z -= run_speed * delta
	var new_stage := mini(int(distance / 800.0), STAGES.size() - 1)
	if new_stage != stage:
		apply_stage(new_stage)
		show_msg("STAGE: %s" % STAGES[new_stage].name)
	player_x = lerpf(player_x, LANES[lane], delta * 11.0)

	# jump / gravity / slide
	if player_y > 0.0 or vy > 0.0:
		vy -= 26.0 * delta
		player_y = maxf(player_y + vy * delta, 0.0)
		if player_y == 0.0:
			vy = 0.0
	sliding = maxf(sliding - delta, 0.0)
	player.position.x = player_x
	player.position.y = player_y
	player_model.scale.y = 0.55 if sliding > 0.0 else 1.0
	player_model.rotation_degrees.x = -18.0 if sliding > 0.0 else 0.0

	# recycle track segments
	for seg in segments:
		if seg.position.z - SEG_LEN > player.position.z + 18.0:
			seg.position.z -= SEG_LEN * SEG_COUNT
			decorate_segment(seg, seg.position.z)

	# events: sudden rocks, then a river, again and again
	if distance > next_event_at:
		next_event_at += randf_range(320.0, 480.0)
		start_event()
	for b in boulders:
		b.position.z += delta * 6.0 # boulders roll TOWARD you
		b.rotation_degrees.x -= delta * 260.0
		if abs(b.position.z - player.position.z) < 1.0 \
				and abs(b.position.x - player_x) < 1.2 and player_y < 1.1:
			if boost_time > 0.0 or invuln_time > 0.0:
				b.visible = false
				b.position.z = player.position.z + 30.0
			else:
				game_over("Crushed by a boulder!")
				return

	# collisions
	for o in obstacles:
		if abs(o.z - player.position.z) < 0.75 and o.lane == lane:
			var hit := false
			match o.kind:
				"barrier", "fire":
					hit = player_y < 0.85
				"beam":
					hit = sliding <= 0.0 and player_y < 0.4
				"rock":
					hit = player_y < 1.5
			if hit:
				if boost_time > 0.0:
					o.node.visible = false
					o.z = player.position.z + 30.0
					score += 25
				elif invuln_time > 0.0:
					pass
				else:
					game_over("You crashed!")
					return
	for t in treasures:
		if t.taken:
			continue
		t.node.rotation_degrees.y += delta * 240.0
		if abs(t.z - player.position.z) < 1.0 and t.lane == lane and player_y < 1.8:
			t.taken = true
			t.node.visible = false
			match t.get("kind", "coin"):
				"shield":
					shield = true
					if shield_bubble:
						shield_bubble.visible = true
					show_msg("SHIELD ON!")
				"boost":
					boost_time = 4.0
					show_msg("SPEED BOOST!")
				"gem":
					save.gems += 1
					coins_run += t.value
				_:
					coins_run += t.value
	var extras := ""
	if shield:
		extras += "    SHIELD"
	if boost_time > 0.0:
		extras += "    BOOST!"
	hud_label.text = "Score %d    Coins %d    Gems %d%s" % [score, save.coins + coins_run, save.gems, extras]

func move(dir: int) -> void:
	if state == "playing":
		lane = clampi(lane + dir, 0, 2)

func jump() -> void:
	if state == "playing" and player_y == 0.0:
		vy = 9.5
		sliding = 0.0

func slide() -> void:
	if state == "playing":
		if player_y > 0.0:
			vy = -16.0
		sliding = 0.75

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT, KEY_A: move(-1)
			KEY_RIGHT, KEY_D: move(1)
			KEY_UP, KEY_W, KEY_SPACE: jump()
			KEY_DOWN, KEY_S: slide()
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_start = event.position
		else:
			var d: Vector2 = event.position - touch_start
			if d.length() < 24.0:
				jump()
			elif abs(d.x) > abs(d.y):
				move(1 if d.x > 0 else -1)
			elif d.y < 0:
				jump()
			else:
				slide()

# ---------------------------------------------------------------- UI (English)
func make_button(text: String, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 64)
	b.add_theme_font_size_override("font_size", 30)
	parent.add_child(b)
	return b

func build_ui() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	hud_label = Label.new()
	hud_label.add_theme_font_size_override("font_size", 34)
	hud_label.position = Vector2(24, 18)
	hud_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	hud.add_child(hud_label)
	msg_label = Label.new()
	msg_label.add_theme_font_size_override("font_size", 40)
	msg_label.position = Vector2(24, 120)
	msg_label.add_theme_color_override("font_color", Color(1, 0.85, 0.2))
	msg_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	hud.add_child(msg_label)

	menu_layer = CanvasLayer.new()
	add_child(menu_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(640, 0)
	var stone_style := StyleBoxFlat.new()
	stone_style.bg_color = Color(0.16, 0.12, 0.09, 0.92)
	stone_style.border_color = Color(0.85, 0.62, 0.2)
	stone_style.set_border_width_all(6)
	stone_style.set_corner_radius_all(18)
	stone_style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", stone_style)
	menu_layer.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "TEMPLE TREASURE RUN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(1.0, 0.72, 0.18))
	title.add_theme_color_override("font_shadow_color", Color(0.35, 0.15, 0.0))
	vbox.add_child(title)

	var sub := Label.new()
	sub.name = "Subtitle"
	sub.text = "TAKE THE TREASURE IF YOU DARE!"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 26)
	vbox.add_child(sub)

	var idol := Label.new()
	idol.text = "◆"
	idol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idol.add_theme_font_size_override("font_size", 110)
	idol.add_theme_color_override("font_color", Color(1.0, 0.78, 0.15))
	idol.add_theme_color_override("font_shadow_color", Color(0.6, 0.35, 0.0))
	vbox.add_child(idol)
	var play := make_button("PLAY!", vbox)
	play.custom_minimum_size = Vector2(0, 92)
	play.add_theme_font_size_override("font_size", 48)
	play.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	play.pressed.connect(start_run)

	var chars_label := Label.new()
	chars_label.text = "Choose your hero:"
	chars_label.add_theme_font_size_override("font_size", 28)
	vbox.add_child(chars_label)
	var grid := GridContainer.new()
	grid.columns = 2
	vbox.add_child(grid)
	for c in CHARACTERS:
		var label: String = c.name
		if not (c.id in save.unlocked):
			label += "  (%d coins)" % c.cost
		var b := make_button(label, grid)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(_on_pick_character.bind(c))

	var shop_btn := make_button("SHOP - Upgrades", vbox)
	shop_btn.pressed.connect(func() -> void: shop_panel.visible = not shop_panel.visible)

	shop_panel = PanelContainer.new()
	shop_panel.visible = false
	vbox.add_child(shop_panel)
	var shop_box := VBoxContainer.new()
	shop_panel.add_child(shop_box)
	for pid in money.PRODUCTS:
		var p: Dictionary = money.PRODUCTS[pid]
		var b := make_button("%s  -  %s" % [p.title, p.price_hint], shop_box)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func() -> void: money.buy(pid))

	var ad_btn := make_button("Watch ad: +50 coins", vbox)
	ad_btn.pressed.connect(func() -> void: money.show_rewarded_ad())

	var help := Label.new()
	help.text = "Tilt your phone or swipe: left/right = move, up = jump, down = slide.\nGrab the shield and speed boost. If you fall, you start again!"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 22)
	vbox.add_child(help)

func show_menu(note := "") -> void:
	state = "menu"
	menu_layer.visible = true
	money.show_banner()
	if save.vip:
		money.hide_banner()
	if note != "":
		show_msg(note)

func show_msg(text: String) -> void:
	msg_label.text = text
	var tw := create_tween()
	msg_label.modulate.a = 1.0
	tw.tween_interval(2.6)
	tw.tween_property(msg_label, "modulate:a", 0.0, 0.8)

func _on_pick_character(c: Dictionary) -> void:
	if c.id in save.unlocked:
		save.character = c.id
		spawn_player()
		show_msg("%s selected!" % c.name)
	elif save.coins >= c.cost:
		save.coins -= c.cost
		save.unlocked.append(c.id)
		save.character = c.id
		spawn_player()
		show_msg("%s unlocked!" % c.name)
	else:
		show_msg("Not enough coins for %s (%d)" % [c.name, c.cost])
	store_save()

func _on_purchase(product_id: String, ok: bool, message: String) -> void:
	if ok:
		var p: Dictionary = money.PRODUCTS.get(product_id, {})
		save.gems += int(p.get("gems", 0))
		if product_id == "vip_no_ads":
			save.vip = true
			money.hide_banner()
		if product_id == "all_characters":
			for c in CHARACTERS:
				if not (c.id in save.unlocked):
					save.unlocked.append(c.id)
		store_save()
		show_msg("Thank you! Purchase complete.")
	else:
		show_msg(message)

func _on_rewarded(ok: bool, message: String) -> void:
	if ok:
		save.coins += 50
		store_save()
		show_msg("+50 coins!")
	else:
		show_msg(message)
