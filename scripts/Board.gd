# res://scenes/Board.gd
class_name Board
extends Control

signal life_lost(remaining_lives: int)
signal level_completed(lives_left: int, victory_info: Dictionary)
signal level_failed()

const CellScene = preload("res://scenes/Cell.tscn")

var grid_size: int = 5
var difficulty: String = "Facile"
var cells: Array = [] # 2D array [row][col] of Cell
var lives: int = 3
var game_state: String = "PLAYING"
var drag_action: int = -1
var is_tutorial: bool = false

var highlight_timer: Timer

@onready var grid_container: Control = $GridArea

func _ready() -> void:
	highlight_timer = Timer.new()
	highlight_timer.one_shot = true
	highlight_timer.wait_time = 2.5
	highlight_timer.timeout.connect(_on_highlight_timeout)
	add_child(highlight_timer)
	resized.connect(_recalculate_layout)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.is_pressed():
		drag_action = -1

func clear_board() -> void:
	for child in grid_container.get_children():
		child.queue_free()
	cells.clear()

func load_puzzle(p_size: int, p_diff: String, puzzle_data: Dictionary) -> void:
	grid_size = p_size
	difficulty = p_diff
	lives = 3
	game_state = "PLAYING"
	drag_action = -1
	
	clear_board()

	var regs = puzzle_data.get("regions", [])
	var sol = puzzle_data.get("solution", [])

	for r in range(grid_size):
		var row_arr: Array = []
		for c in range(grid_size):
			var cell_inst = CellScene.instantiate() as Cell
			grid_container.add_child(cell_inst)
			var reg_id = regs[r][c] if r < regs.size() and c < regs[r].size() else 0
			var is_sol = (sol[r][c] == 1) if r < sol.size() and c < sol[r].size() else false
			cell_inst.setup(r, c, reg_id, is_sol)
			cell_inst.cell_clicked.connect(_on_cell_clicked)
			cell_inst.cell_drag_entered.connect(_on_cell_drag_entered)
			cell_inst.cell_released.connect(_on_cell_released)
			row_arr.append(cell_inst)
		cells.append(row_arr)

	_recalculate_layout()
	_animate_grid_appearance()

func _recalculate_layout() -> void:
	if cells.is_empty() or grid_size <= 0:
		return
	
	var avail_w = size.x - 24.0
	var avail_h = size.y - 24.0
	var board_side = max(100.0, min(avail_w, avail_h))
	
	var gap = max(4.0, floor(40.0 / float(grid_size)))
	var total_gap = gap * (grid_size - 1)
	var cell_side = floor((board_side - total_gap) / float(grid_size))
	var actual_board_side = cell_side * grid_size + total_gap
	
	grid_container.size = Vector2(actual_board_side, actual_board_side)
	grid_container.position = (size - grid_container.size) / 2.0

	for r in range(grid_size):
		for c in range(grid_size):
			var cell_node = cells[r][c] as Cell
			var pos_x = c * (cell_side + gap)
			var pos_y = r * (cell_side + gap)
			cell_node.position = Vector2(pos_x, pos_y)
			cell_node.size = Vector2(cell_side, cell_side)
			cell_node.pivot_offset = Vector2(cell_side / 2.0, cell_side / 2.0)

func _animate_grid_appearance() -> void:
	if cells.is_empty():
		return
	var tw = create_tween()
	for r in range(grid_size):
		for c in range(grid_size):
			var cell_node = cells[r][c] as Cell
			cell_node.scale = Vector2.ZERO
			cell_node.modulate.a = 0.0
			var diag = (grid_size - 1 - r) + c
			var delay = float(diag) * 0.028
			tw.parallel().tween_property(cell_node, "scale", Vector2.ONE, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(cell_node, "modulate:a", 1.0, 0.16).set_delay(delay)

func _on_cell_clicked(cell: Cell, is_double: bool) -> void:
	if game_state != "PLAYING":
		return
	if cell.state == Cell.State.GEM or cell.state == Cell.State.ERROR_CROSS:
		return

	if is_double:
		drag_action = -1
		_place_gem_at(cell)
	else:
		if cell.state == Cell.State.EMPTY:
			cell.set_state(Cell.State.CROSS)
			drag_action = Cell.State.CROSS
			AudioManager.play("click")
		elif cell.state == Cell.State.CROSS:
			cell.set_state(Cell.State.EMPTY)
			drag_action = Cell.State.EMPTY
			AudioManager.play("click")

func _on_cell_released(_cell: Cell) -> void:
	drag_action = -1

func _on_cell_drag_entered(cell: Cell) -> void:
	if game_state != "PLAYING" or drag_action == -1:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		drag_action = -1
		return
	if cell.state == Cell.State.GEM or cell.state == Cell.State.ERROR_CROSS:
		return

	if drag_action == Cell.State.CROSS and cell.state == Cell.State.EMPTY:
		cell.set_state(Cell.State.CROSS)
		AudioManager.play("click")
	elif drag_action == Cell.State.EMPTY and cell.state == Cell.State.CROSS:
		cell.set_state(Cell.State.EMPTY)
		AudioManager.play("click")

func _place_gem_at(cell: Cell) -> void:
	if cell.state == Cell.State.GEM:
		return

	if cell.is_solution:
		cell.set_state(Cell.State.GEM)
		AudioManager.play("gem")
		# Pas d'auto-remplissage des croix : le joueur doit les placer lui-même
		_check_victory()
	else:
		cell.set_state(Cell.State.ERROR_CROSS)
		if not is_tutorial:
			lives -= 1
			AudioManager.play("error")
			life_lost.emit(lives)
			if lives <= 0:
				game_state = "DEFEAT"
				level_failed.emit()
		else:
			AudioManager.play("error")

func _auto_fill_crosses_around_gem(gr: int, gc: int) -> void:
	var reg_id = cells[gr][gc].region_id
	# 8-voisins
	for nr in range(gr - 1, gr + 2):
		for nc in range(gc - 1, gc + 2):
			if nr >= 0 and nr < grid_size and nc >= 0 and nc < grid_size and (nr != gr or nc != gc):
				var ncell = cells[nr][nc] as Cell
				if ncell.state == Cell.State.EMPTY:
					ncell.set_state(Cell.State.CROSS)
	# Ligne et colonne
	for c in range(grid_size):
		if c != gc and cells[gr][c].state == Cell.State.EMPTY:
			cells[gr][c].set_state(Cell.State.CROSS)
	for r in range(grid_size):
		if r != gr and cells[r][gc].state == Cell.State.EMPTY:
			cells[r][gc].set_state(Cell.State.CROSS)
	# Région
	for r in range(grid_size):
		for c in range(grid_size):
			if (r != gr or c != gc) and cells[r][c].region_id == reg_id and cells[r][c].state == Cell.State.EMPTY:
				cells[r][c].set_state(Cell.State.CROSS)

func _check_victory() -> void:
	var gem_count = 0
	for r in range(grid_size):
		for c in range(grid_size):
			if cells[r][c].state == Cell.State.GEM:
				gem_count += 1
	if gem_count == grid_size:
		game_state = "VICTORY"
		AudioManager.play("victory")
		if not is_tutorial:
			var v_info = SaveManager.record_victory(lives)
			level_completed.emit(lives, v_info)
		else:
			level_completed.emit(lives, {})

# --- AIDE 1 : GEMME ---
func use_gem_hint() -> bool:
	if game_state != "PLAYING":
		return false
	if SaveManager.tools_inventory.get("gem", 0) <= 0:
		return false

	var unplaced: Array[Vector2i] = []
	for r in range(grid_size):
		for c in range(grid_size):
			if cells[r][c].is_solution and cells[r][c].state != Cell.State.GEM:
				unplaced.append(Vector2i(r, c))

	if unplaced.is_empty():
		return false

	if not SaveManager.consume_aide("gem"):
		return false

	var best_pos = unplaced[0]
	var best_score = 999999
	for pos in unplaced:
		var r = pos.x
		var c = pos.y
		var reg_id = cells[r][c].region_id
		var row_cands = 0
		for cc in range(grid_size):
			if cells[r][cc].state == Cell.State.EMPTY: row_cands += 1
		var col_cands = 0
		for rr in range(grid_size):
			if cells[rr][c].state == Cell.State.EMPTY: col_cands += 1
		var reg_cands = 0
		for rr in range(grid_size):
			for cc in range(grid_size):
				if cells[rr][cc].region_id == reg_id and cells[rr][cc].state == Cell.State.EMPTY:
					reg_cands += 1
		var score = min(row_cands, col_cands, reg_cands) * 100 + (row_cands + col_cands + reg_cands)
		if score < best_score:
			best_score = score
			best_pos = pos

	var target_cell = cells[best_pos.x][best_pos.y] as Cell
	_place_gem_at(target_cell)
	_highlight_cells([best_pos])
	return true

# --- AIDE 2 : INDICE ---
func use_tip_hint() -> bool:
	if game_state != "PLAYING":
		return false
	if SaveManager.tools_inventory.get("hint", 0) <= 0:
		return false

	var found = false
	var highlighted: Array[Vector2i] = []

	# Priorité 1 : Cases touchant une gemme déjà trouvée
	for r in range(grid_size):
		for c in range(grid_size):
			if cells[r][c].state == Cell.State.GEM:
				var nbrs: Array[Vector2i] = []
				for nr in range(r - 1, r + 2):
					for nc in range(c - 1, c + 2):
						if nr >= 0 and nr < grid_size and nc >= 0 and nc < grid_size and (nr != r or nc != c):
							if cells[nr][nc].state == Cell.State.EMPTY:
								nbrs.append(Vector2i(nr, nc))
				if not nbrs.is_empty():
					for p in nbrs:
						cells[p.x][p.y].set_state(Cell.State.CROSS)
					found = true
					highlighted = nbrs
					break

				var row_empty: Array[Vector2i] = []
				for cc in range(grid_size):
					if cc != c and cells[r][cc].state == Cell.State.EMPTY:
						row_empty.append(Vector2i(r, cc))
				if not row_empty.is_empty():
					for p in row_empty:
						cells[p.x][p.y].set_state(Cell.State.CROSS)
					found = true
					highlighted = row_empty
					break

				var col_empty: Array[Vector2i] = []
				for rr in range(grid_size):
					if rr != r and cells[rr][c].state == Cell.State.EMPTY:
						col_empty.append(Vector2i(rr, c))
				if not col_empty.is_empty():
					for p in col_empty:
						cells[p.x][p.y].set_state(Cell.State.CROSS)
					found = true
					highlighted = col_empty
					break

				var reg_id = cells[r][c].region_id
				var reg_empty: Array[Vector2i] = []
				for rr in range(grid_size):
					for cc in range(grid_size):
						if (rr != r or cc != c) and cells[rr][cc].region_id == reg_id and cells[rr][cc].state == Cell.State.EMPTY:
							reg_empty.append(Vector2i(rr, cc))
				if not reg_empty.is_empty():
					for p in reg_empty:
						cells[p.x][p.y].set_state(Cell.State.CROSS)
					found = true
					highlighted = reg_empty
					break
		if found:
			break

	# Priorité 2 : Cases vides évidentes (hors solution)
	if not found:
		var candidates: Array[Vector2i] = []
		for r in range(grid_size):
			for c in range(grid_size):
				if cells[r][c].state == Cell.State.EMPTY and not cells[r][c].is_solution:
					candidates.append(Vector2i(r, c))
		if not candidates.is_empty():
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				var reg_a = cells[a.x][a.y].region_id
				var reg_b = cells[b.x][b.y].region_id
				var count_a = 0
				var count_b = 0
				for cc in range(grid_size):
					if cells[a.x][cc].state == Cell.State.EMPTY: count_a += 1
					if cells[b.x][cc].state == Cell.State.EMPTY: count_b += 1
				for rr in range(grid_size):
					for cc in range(grid_size):
						if cells[rr][cc].region_id == reg_a and cells[rr][cc].state == Cell.State.EMPTY: count_a += 1
						if cells[rr][cc].region_id == reg_b and cells[rr][cc].state == Cell.State.EMPTY: count_b += 1
				return count_a < count_b
			)
			var target = candidates[0]
			cells[target.x][target.y].set_state(Cell.State.CROSS)
			found = true
			highlighted = [target]

	if found:
		SaveManager.consume_aide("hint")
		AudioManager.play("hint")
		_highlight_cells(highlighted)
		return true

	return false

# --- AIDE 3 : AUTO-CROIX ---
func use_crosses_hint() -> bool:
	if game_state != "PLAYING":
		return false
	if SaveManager.tools_inventory.get("cross", 0) <= 0:
		return false

	var candidates: Array[Vector2i] = []
	for r in range(grid_size):
		for c in range(grid_size):
			if cells[r][c].state == Cell.State.EMPTY and not cells[r][c].is_solution:
				candidates.append(Vector2i(r, c))

	if candidates.is_empty():
		return false

	if not SaveManager.consume_aide("cross"):
		return false
	AudioManager.play("click")

	var nb = max(2, int(grid_size * grid_size * 0.15))
	nb = min(nb, candidates.size())
	candidates.shuffle()
	
	var chosen: Array[Vector2i] = []
	for i in range(nb):
		var p = candidates[i]
		cells[p.x][p.y].set_state(Cell.State.CROSS)
		chosen.append(p)

	_highlight_cells(chosen)
	return true

func _highlight_cells(pts: Array[Vector2i]) -> void:
	for r in range(grid_size):
		for c in range(grid_size):
			var is_pt = Vector2i(r, c) in pts
			cells[r][c].set_hinted(is_pt)
	highlight_timer.start(2.5)

func _on_highlight_timeout() -> void:
	for r in range(grid_size):
		for c in range(grid_size):
			cells[r][c].set_hinted(false)
