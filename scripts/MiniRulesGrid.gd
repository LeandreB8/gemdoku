# res://scripts/MiniRulesGrid.gd
class_name MiniRulesGrid
extends Control

signal clicked

@export var is_interactive: bool = false

var sparkle_phase: float = 0.0

const REGION_COLORS: Array[Color] = [
	Color(0.14, 0.62, 0.42, 0.90), # Vert émeraude
	Color(0.45, 0.30, 0.85, 0.90), # Indigo / violet
	Color(0.90, 0.55, 0.12, 0.90)  # Ambre / orange
]

# Matrice de régions 3x3
const REGION_MAP: Array = [
	[0, 0, 1],
	[0, 1, 1],
	[2, 2, 2]
]

# État des cellules : 0=vide, 1=gemme, 2=croix ligne/col, 3=croix diagonale
const CELL_STATES: Array = [
	[1, 2, 2], # Gemme en (0,0) -> (0,1) et (0,2) barrés (même ligne)
	[2, 3, 2], # (1,0) barré (colonne), (1,1) barré (contact diag), (1,2) barré (colonne de (2,2))
	[2, 2, 1]  # (2,0) et (2,1) barrés, (2,2) a la 2ème gemme
]

func _ready() -> void:
	custom_minimum_size = Vector2(86, 86)
	mouse_filter = Control.MOUSE_FILTER_STOP if is_interactive else Control.MOUSE_FILTER_PASS

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		clicked.emit()

func _process(delta: float) -> void:
	sparkle_phase += delta * 3.5
	if sparkle_phase > TAU:
		sparkle_phase -= TAU
	queue_redraw()

func _draw() -> void:
	var total_w = size.x
	var total_h = size.y
	var grid_side = min(total_w, total_h)
	var gap = max(2.5, grid_side * 0.035)
	var cell_size = (grid_side - gap * 2.0) / 3.0
	var offset_x = (total_w - grid_side) / 2.0
	var offset_y = (total_h - grid_side) / 2.0

	for r in range(3):
		for c in range(3):
			var reg_id = REGION_MAP[r][c]
			var reg_color = REGION_COLORS[reg_id]
			var pos = Vector2(offset_x + c * (cell_size + gap), offset_y + r * (cell_size + gap))
			var cell_rect = Rect2(pos, Vector2(cell_size, cell_size))
			
			# Fond de case colorée
			var sb = StyleBoxFlat.new()
			sb.bg_color = reg_color
			sb.corner_radius_top_left = 4
			sb.corner_radius_top_right = 4
			sb.corner_radius_bottom_left = 4
			sb.corner_radius_bottom_right = 4
			draw_style_box(sb, cell_rect)

			var state = CELL_STATES[r][c]
			var center = pos + Vector2(cell_size / 2.0, cell_size / 2.0)

			if state == 1:
				_draw_mini_gem(center, cell_size * 0.38)
			elif state == 2:
				_draw_mini_cross(center, cell_size * 0.28, Color(0.95, 0.25, 0.35, 0.85))
			elif state == 3:
				_draw_mini_diag_block(center, cell_size * 0.28, Color(1.0, 0.75, 0.2, 0.95))

func _draw_mini_gem(center: Vector2, radius: float) -> void:
	# Ombre portée losange sous la gemme (épouse la forme exacte)
	var shadow_offset = Vector2(0, radius * 0.12)
	var shadow_diamond = PackedVector2Array([
		center + shadow_offset + Vector2(0, -radius),
		center + shadow_offset + Vector2(radius * 0.85, 0),
		center + shadow_offset + Vector2(0, radius),
		center + shadow_offset + Vector2(-radius * 0.85, 0)
	])
	draw_colored_polygon(shadow_diamond, Color(0.02, 0.04, 0.12, 0.70))

	# Losange gemme cyan éclatant
	var diamond = PackedVector2Array([
		center + Vector2(0, -radius),
		center + Vector2(radius * 0.85, 0),
		center + Vector2(0, radius),
		center + Vector2(-radius * 0.85, 0)
	])
	draw_colored_polygon(diamond, Color(0.275, 0.843, 1.0, 1.0))

	# Coeur blanc
	var inner_r = radius * 0.45
	var inner_diamond = PackedVector2Array([
		center + Vector2(0, -inner_r),
		center + Vector2(inner_r * 0.85, 0),
		center + Vector2(0, inner_r),
		center + Vector2(-inner_r * 0.85, 0)
	])
	draw_colored_polygon(inner_diamond, Color(1.0, 1.0, 1.0, 0.85))

	# Étoile scintillante
	var pulse = 0.7 + 0.3 * sin(sparkle_phase + center.x)
	var star_size = radius * 0.5 * pulse
	var star_offset = center + Vector2(radius * 0.3, -radius * 0.3)
	_draw_star(star_offset, star_size)

func _draw_star(pos: Vector2, sz: float) -> void:
	draw_circle(pos, sz * 0.4, Color.WHITE, true, -1.0, true)
	var pts = PackedVector2Array([
		pos + Vector2(0, -sz),
		pos + Vector2(sz * 0.22, -sz * 0.22),
		pos + Vector2(sz, 0),
		pos + Vector2(sz * 0.22, sz * 0.22),
		pos + Vector2(0, sz),
		pos + Vector2(-sz * 0.22, sz * 0.22),
		pos + Vector2(-sz, 0),
		pos + Vector2(-sz * 0.22, -sz * 0.22)
	])
	draw_colored_polygon(pts, Color.WHITE)

func _draw_mini_cross(center: Vector2, arm: float, color: Color) -> void:
	draw_line(center - Vector2(arm, arm), center + Vector2(arm, arm), color, 2.2, true)
	draw_line(center - Vector2(arm, -arm), center + Vector2(arm, -arm), color, 2.2, true)

func _draw_mini_diag_block(center: Vector2, radius: float, color: Color) -> void:
	# Symbole rond barré (sens interdit / contact)
	draw_circle(center, radius, Color(0.12, 0.12, 0.18, 0.85), true, -1.0, true)
	draw_arc(center, radius, 0, TAU, 20, color, 2.0, true)
	draw_line(center - Vector2(radius * 0.65, radius * 0.65), center + Vector2(radius * 0.65, radius * 0.65), color, 2.0, true)
