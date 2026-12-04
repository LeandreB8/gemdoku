# res://scenes/CrossDrawer.gd
extends Control

func _draw() -> void:
	var parent_cell = get_parent()
	if not parent_cell or not (parent_cell.state == 1 or parent_cell.state == 3):
		return
	
	var is_err = (parent_cell.state == 3)
	var color = parent_cell.COLOR_ERROR if is_err else parent_cell.COLOR_WHITE
	
	var cx = size.x / 2.0
	var cy = size.y / 2.0
	var cell_size = min(size.x, size.y)
	var radius = cell_size * 0.24
	var line_width = max(3.0, cell_size * 0.11)
	var cap_r = max(1.0, line_width / 2.0)
	
	var p1 = Vector2(cx - radius, cy - radius)
	var p2 = Vector2(cx + radius, cy + radius)
	var p3 = Vector2(cx - radius, cy + radius)
	var p4 = Vector2(cx + radius, cy - radius)
	
	draw_line(p1, p2, color, line_width, true)
	draw_line(p3, p4, color, line_width, true)
	
	draw_circle(p1, cap_r, color, true, -1.0, true)
	draw_circle(p2, cap_r, color, true, -1.0, true)
	draw_circle(p3, cap_r, color, true, -1.0, true)
	draw_circle(p4, cap_r, color, true, -1.0, true)
	draw_circle(Vector2(cx, cy), cap_r, color, true, -1.0, true)
