extends Node2D

const CHUNK := preload("res://scenes/Chunk.tscn")
const CHUNK_SIZE := 8
const SQUARE_SIZE := 8

@export var height := 128
@export var width := 128
@export var destroy_interval := 0.01
var _destroy_cooldown := 0.0
var _dig_hold_ticks := 0
var _last_dig_position := Vector2.ZERO
var _has_last_dig_position := false
var v_chunks: int = int(ceil(float(height) / float(CHUNK_SIZE)))
var h_chunks: int = int(ceil(float(width) / float(CHUNK_SIZE)))
var chunks := []
var altered_chunks := {}
#FIX NOISE- AIR SHOULD ALWAYS BE ZERO, ROCK SHOULD ALWAYS BE 1 INSIDE

func _ready() -> void:
	get_tree().debug_collisions_hint = true
	randomize()
	_fit_world_to_viewport()
	generate_world(_get_noise(randi()))

func _fit_world_to_viewport() -> void:
	# There is no camera, so the world is shown 1:1 in the viewport. Chunks are
	# only generated for width x height cells, so grow the grid to cover the
	# whole window (otherwise the area past width * SQUARE_SIZE is empty).
	var view := get_viewport_rect().size
	width = maxi(width, int(ceil(view.x / float(SQUARE_SIZE))))
	height = maxi(height, int(ceil(view.y / float(SQUARE_SIZE))))
	h_chunks = int(ceil(float(width) / float(CHUNK_SIZE)))
	v_chunks = int(ceil(float(height) / float(CHUNK_SIZE)))
	# Round up to whole chunks so the editable grid matches the generated one.
	width = h_chunks * CHUNK_SIZE
	height = v_chunks * CHUNK_SIZE

func _process(delta: float) -> void:
	_destroy_cooldown = maxf(_destroy_cooldown - delta, 0.0)
	if(Input.is_action_just_pressed("debug_mouse")):
		get_child(1).position = get_global_mouse_position()
		var pos = (get_global_mouse_position() / SQUARE_SIZE).round()
#		print(pos)
#		explosion(get_global_mouse_position(), 50.0, -1.0)
#		var z = (get_global_mouse_position() / SQUARE_SIZE).round()
#		set_vertex(z.y, z.x, -0.1, true)
#		for chunk in $Chunks.get_children():
#			chunk.initalize_mesh()
	if(Input.is_action_pressed("debug_mouse2")):
		if _destroy_cooldown <= 0.0:
			_dig_hold_ticks += 1
			# One tick excavates half the blast radius, then the hole grows
			# smoothly toward the full radius while the button is held.
			var step_radius := 50.0 * (1.0 - 0.5 / float(_dig_hold_ticks))
			var cursor := get_global_mouse_position()
			# Sweep the path since the previous stamp so fast mouse movement
			# leaves an overlapping tunnel instead of disconnected holes.
			var from := _last_dig_position if _has_last_dig_position else cursor
			var step_length := maxf(step_radius * 0.5, 1.0)
			var stamps := maxi(1, int(ceil(from.distance_to(cursor) / step_length)))
			for s in range(stamps + 1):
				var point := from.lerp(cursor, float(s) / float(stamps))
				explosion(point, step_radius, 1.0, false)
			update_chunks()
			_last_dig_position = cursor
			_has_last_dig_position = true
			_destroy_cooldown = destroy_interval
	else:
		_dig_hold_ticks = 0
		_has_last_dig_position = false
	queue_redraw()
	#print(Engine.get_frames_per_second())

func _draw() -> void:
	draw_circle(get_global_mouse_position(), 50.0, Color(1.0, 1.0, 0.0, 0.3))
	draw_circle((get_global_mouse_position() / SQUARE_SIZE).round() * SQUARE_SIZE, 5.0, Color(1.0, 0.0, 0.0, 0.4))
#	for i in range(0, v_chunks):
#		for j in range(0, h_chunks):
#			var z = Vector2(j + 1, i + 1) * CHUNK_SIZE * SQUARE_SIZE
#			draw_line(Vector2(0.0, z.y), Vector2(h_chunks * CHUNK_SIZE * SQUARE_SIZE, z.y), Color(1.0, 0.0, 0.0, 1.0))
#			draw_line(Vector2(z.x, 0.0), Vector2(z.x, v_chunks * CHUNK_SIZE * SQUARE_SIZE), Color(1.0, 0.0, 0.0, 1.0))
#	for i in range(0, CHUNK_SIZE):
#		for j in range(0, CHUNK_SIZE):
#			var z = Vector2(j + 1, i + 1) * SQUARE_SIZE
#			draw_line(Vector2(0.0, z.y), Vector2(h_chunks * CHUNK_SIZE * SQUARE_SIZE, z.y), Color(1.0, 0.0, 0.0, 1.0))
#			draw_line(Vector2(z.x, 0.0), Vector2(z.x, v_chunks * CHUNK_SIZE * SQUARE_SIZE), Color(1.0, 0.0, 0.0, 1.0))


func _get_noise(noise_seed: int) -> Array:  #priv mark?
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.fractal_octaves = 2
	noise.fractal_gain = 0.9
	noise.frequency = 1.0 / 34.0
	var n_max := 0.0
	var n_avg := 0.0
	for i in range(height):
		for j in range(width):
			var n = abs(noise.get_noise_2d(j,i))
			n_avg += n
			if n > n_max:
				n_max = n
	n_avg /= height * width
	
	var data = []
	for i in range(v_chunks * CHUNK_SIZE + 1): #debug
		data.append([])
		for j in range(h_chunks * CHUNK_SIZE + 1):
			data[i].append(1)
	
	return data

func generate_world(terrain_data: Array) -> void:
	chunks.resize(v_chunks)
	for i in range(v_chunks):
		chunks[i] = []
		chunks[i].resize(h_chunks)
		for j in range(h_chunks):
			chunks[i][j] = CHUNK.instantiate()
			chunks[i][j].set_size(CHUNK_SIZE, SQUARE_SIZE)
			chunks[i][j].position = Vector2(j, i) * CHUNK_SIZE * SQUARE_SIZE
			for k in range(CHUNK_SIZE + 1):
				for l in range(CHUNK_SIZE + 1):
					chunks[i][j].vertices[k][l] = terrain_data[i * CHUNK_SIZE + k][j * CHUNK_SIZE + l]
			$Chunks.add_child(chunks[i][j])
	for chunk in $Chunks.get_children():
		chunk.initalize_mesh()

func get_vertex(row: int, col: int) -> float:
	var chunk_row: int = (row - 1) / (CHUNK_SIZE)
	var chunk_col: int = (col - 1) / (CHUNK_SIZE)
	var vertex_row := (row - chunk_row * CHUNK_SIZE) % (CHUNK_SIZE + 1)
	var vertex_col := (col - chunk_col * CHUNK_SIZE) % (CHUNK_SIZE + 1)
	return chunks[chunk_row][chunk_col].vertices[vertex_row][vertex_col]

func set_vertex(row: int, col: int, value: float, add: bool = false) -> void:
	if row < 0 or col < 0 or row > height or col > width:
		return
	
	var chunk_row: int = (row - 1) / (CHUNK_SIZE)
	var chunk_col: int = (col - 1) / (CHUNK_SIZE)
	var vertex_row := (row - chunk_row * CHUNK_SIZE) % (CHUNK_SIZE + 1)
	var vertex_col := (col - chunk_col * CHUNK_SIZE) % (CHUNK_SIZE + 1)
	
	if add:
		value += chunks[chunk_row][chunk_col].vertices[vertex_row][vertex_col]
	
	value = clamp(value, 0.0, 1.0)
	
	var chunk = chunks[chunk_row][chunk_col]
	chunk.vertices[vertex_row][vertex_col] = value
	altered_chunks[chunk] = true
	
	var v_edge := vertex_row == CHUNK_SIZE
	var v_bound := chunk_row < v_chunks - 1
	var h_edge := vertex_col == CHUNK_SIZE
	var h_bound := chunk_col < h_chunks - 1
	if v_bound and v_edge:
		chunk = chunks[chunk_row + 1][chunk_col] 
		chunk.vertices[0][vertex_col] = value
		altered_chunks[chunk] = true
	if h_bound and h_edge:
		chunk = chunks[chunk_row][chunk_col + 1] 
		chunk.vertices[vertex_row][0] = value
		altered_chunks[chunk] = true
	if v_bound and v_edge and h_bound and h_edge:
		chunk = chunks[chunk_row + 1][chunk_col + 1]
		chunk.vertices[0][0] = value
		altered_chunks[chunk] = true

func update_chunks(): #unoptimized debug function
	for chunk in altered_chunks.keys():
		chunk.initalize_mesh()
	altered_chunks.clear()
	

func explosion(location: Vector2, radius: float, intensity: float, rebuild: bool = true) -> void:
	var radius_cells := radius / SQUARE_SIZE
	var loc := location / SQUARE_SIZE
	# Width of the soft rim in grid cells. Keeping this several cells wide
	# means neighbouring vertices always have partial values, so marching
	# squares interpolates a smooth circle instead of snapping to the lattice
	# (which is what causes flat/scalloped edges after holding the button).
	var taper := 2.0
	var cell_radius := int(ceil(radius_cells + taper * 0.5)) + 1
	var start := Vector2i((loc - Vector2(cell_radius, cell_radius)).round())
	for i in range(cell_radius * 2 + 1):
		for j in range(cell_radius * 2 + 1):
			var vx := start.x + j
			var vy := start.y + i
			if vx < 0 or vy < 0 or vx > width or vy > height:
				continue
			var dist := Vector2(vx, vy).distance_to(loc)
			var t := clampf((dist - (radius_cells - taper * 0.5)) / taper, 0.0, 1.0)
			t = t * t * (3.0 - 2.0 * t) #smoothstep, 0 at center -> 1 outside
			var current := get_vertex(vy, vx)
			if intensity >= 0.0:
				# Dig: only ever lower the vertex, so repeated ticks cannot
				# over-erode past the circle or refill anything.
				if t < current:
					set_vertex(vy, vx, t - current, true)
			elif 1.0 - t > current:
				set_vertex(vy, vx, (1.0 - t) - current, true)
	if rebuild:
		update_chunks()
