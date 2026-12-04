# res://scripts/PuzzleGenerator.gd
class_name PuzzleGenerator
extends RefCounted

static func sample_grid_size(level: int) -> int:
	if level == 1:
		return 5
	elif level == 2:
		return 6
	# Loi normale centrée à 8.4, écart-type 1.0 (majorité de 8x8, bon nombre de 9x9, parfois 7x7 ou 10x10)
	var u1 = max(0.0001, randf())
	var u2 = randf()
	var z = sqrt(-2.0 * log(u1)) * cos(2.0 * PI * u2)
	var raw = round(8.4 + z * 1.0)
	return clampi(int(raw), 7, 10)

static func get_level_config(level: int) -> Dictionary:
	var size = sample_grid_size(level)
	var diff = "Facile"
	if size <= 6:
		diff = "Facile" if level <= 2 else "Moyen"
	elif size == 7:
		diff = "Moyen"
	else:
		diff = "Difficile"

	var patterns = ["standard", "l_shapes", "concentric", "blocks_2x2"]
	var pat = patterns.pick_random()
	return {"size": size, "diff": diff, "pattern": pat}

static func generate_gems_placement(size: int) -> Array:
	var cols = []
	for i in range(size):
		cols.append(i)
	return _bt_gems(0, [], cols, size)

static func _bt_gems(r: int, cur: Array, cols: Array, size: int) -> Array:
	if r == size:
		return cur
	var candidates = []
	for c in cols:
		if not c in cur:
			candidates.append(c)
	candidates.shuffle()
	for c in candidates:
		if r > 0 and abs(c - cur[-1]) <= 1:
			continue
		var res = _bt_gems(r + 1, cur + [c], cols, size)
		if res.size() > 0:
			return res
	return []

static func _is_connected_if_removed(grid: Array, size: int, r: int, c: int, reg: int) -> bool:
	var cells: Array[Vector2i] = []
	for i in range(size):
		for j in range(size):
			if grid[i][j] == reg and not (i == r and j == c):
				cells.append(Vector2i(i, j))
	if cells.is_empty():
		return false
	if cells.size() == 1:
		return true

	var visited = {}
	var queue = [cells[0]]
	visited[cells[0]] = true
	var count = 0
	
	var cell_set = {}
	for pt in cells:
		cell_set[pt] = true

	while not queue.is_empty():
		var curr = queue.pop_front()
		count += 1
		for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			var np = curr + d
			if cell_set.has(np) and not visited.has(np):
				visited[np] = true
				queue.append(np)
				
	return count == cells.size()

static func count_solutions(size: int, regions: Array, max_solutions: int = 2) -> int:
	var count = [0]
	var all_mask = (1 << size) - 1
	var regs_in_suffix = []
	for i in range(size + 1):
		regs_in_suffix.append(0)
	for r in range(size - 1, -1, -1):
		var row_mask = 0
		for c in range(size):
			row_mask |= (1 << regions[r][c])
		regs_in_suffix[r] = regs_in_suffix[r + 1] | row_mask
		
	_bt_count(0, -99, 0, 0, size, regions, regs_in_suffix, all_mask, max_solutions, count)
	return count[0]

static func _bt_count(r: int, last_col: int, used_cols: int, used_regs: int, size: int, regions: Array, suffix: Array, all_mask: int, max_sols: int, count: Array) -> void:
	if count[0] >= max_sols:
		return
	if r == size:
		count[0] += 1
		return
	var remaining_regs = all_mask & (~used_regs)
	if remaining_regs & (~suffix[r]):
		return
	
	var row_regs = regions[r]
	for c in range(size):
		var col_bit = 1 << c
		if used_cols & col_bit:
			continue
		if r > 0 and abs(c - last_col) <= 1:
			continue
		var reg_bit = 1 << row_regs[c]
		if used_regs & reg_bit:
			continue
		_bt_count(r + 1, c, used_cols | col_bit, used_regs | reg_bit, size, regions, suffix, all_mask, max_sols, count)

static func create_puzzle(size: int, _difficulty: String = "Difficile", _pattern: String = "standard") -> Dictionary:
	var target_min = 2 if size <= 6 else 3
	var ideal_max = max(7, int(size * 1.8))
	var max_allowed_sz = int(size * size * 0.40)
	var max_attempts = 45

	for attempt in range(max_attempts):
		var gem_cols = generate_gems_placement(size)
		if gem_cols.is_empty():
			continue

		var base_reg = randi() % size
		var grid: Array = []
		for r in range(size):
			var row = []
			for c in range(size):
				row.append(base_reg)
			grid.append(row)

		for r in range(size):
			grid[r][gem_cols[r]] = r

		var sizes: Array = []
		for i in range(size):
			sizes.append(0)
		for r in range(size):
			for c in range(size):
				sizes[grid[r][c]] += 1

		var min_accept = 2 if (attempt > 20 or size <= 6) else target_min

		for step in range(300):
			var min_sz = sizes[0]
			var max_sz = sizes[0]
			for s in sizes:
				if s < min_sz: min_sz = s
				if s > max_sz: max_sz = s
			if min_sz >= target_min and max_sz <= ideal_max:
				break

			var candidates: Array = []
			for r in range(size):
				for c in range(size):
					var reg = grid[r][c]
					if gem_cols[r] == c:
						continue # Protéger la case gemme
					for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
						var np = Vector2i(r, c) + d
						if np.x >= 0 and np.x < size and np.y >= 0 and np.y < size:
							var nreg = grid[np.x][np.y]
							if nreg != reg and sizes[reg] > sizes[nreg] + 1 and sizes[nreg] < max_allowed_sz:
								candidates.append([r, c, reg, nreg])

			if candidates.is_empty():
				break

			candidates.shuffle()
			# Prioriser la croissance des plus petites régions
			candidates.sort_custom(func(a, b):
				return sizes[a[3]] < sizes[b[3]]
			)

			var moved = false
			var test_limit = min(25, candidates.size())
			for i in range(test_limit):
				var cand = candidates[i]
				var cr = cand[0]
				var cc = cand[1]
				var from_reg = cand[2]
				var to_reg = cand[3]

				if not _is_connected_if_removed(grid, size, cr, cc, from_reg):
					continue

				grid[cr][cc] = to_reg
				if count_solutions(size, grid, 2) == 1:
					sizes[from_reg] -= 1
					sizes[to_reg] += 1
					moved = true
					break
				else:
					grid[cr][cc] = from_reg

			if not moved:
				break

		var final_min = sizes[0]
		var final_max = sizes[0]
		for s in sizes:
			if s < final_min: final_min = s
			if s > final_max: final_max = s

		if final_min >= min_accept and final_max <= max_allowed_sz:
			if count_solutions(size, grid, 2) == 1:
				var sol = []
				for r in range(size):
					var row = []
					for c in range(size):
						row.append(1 if gem_cols[r] == c else 0)
					sol.append(row)
				return {"regions": grid, "solution": sol}

	# Repli garanti sans boucle infinie
	if size != 8:
		return create_puzzle(8, "Difficile", "standard")
	return {}
