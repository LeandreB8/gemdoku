# res://scripts/Cell.gd
class_name Cell
extends Control

signal cell_clicked(cell: Cell, is_double: bool)
signal cell_drag_entered(cell: Cell)
signal cell_released(cell: Cell)
signal state_changed(cell: Cell, new_state: int)

enum State { EMPTY = 0, CROSS = 1, GEM = 2, ERROR_CROSS = 3 }

const REGION_COLORS: Array[Color] = [
	Color("7b2cbf"), # 0 : Améthyste
	Color("1d4ed8"), # 1 : Saphir
	Color("15803d"), # 2 : Émeraude
	Color("ea580c"), # 3 : Ambre
	Color("dc2626"), # 4 : Rubis
	Color("ca8a04"), # 5 : Topaze
	Color("06b6d4"), # 6 : Turquoise
	Color("db2777"), # 7 : Tourmaline
	Color("78350f"), # 8 : Quartz Fumé
	Color("4ade80"), # 9 : Jade
	Color("475569"), # 10 : Platine
	Color("991b1b"), # 11 : Grenat
]

const COLOR_GOLD: Color = Color("ffcd3c")
const COLOR_ERROR: Color = Color("f54155")
const COLOR_WHITE: Color = Color("ebeef5")

var row: int = 0
var col: int = 0
var region_id: int = 0
var is_solution: bool = false
var state: int = State.EMPTY

var is_hovered: bool = false
var is_hinted: bool = false

var last_click_time: float = 0.0
const DOUBLE_CLICK_DELAY: float = 0.35 # 350 ms

var sparkle_phase: float = 0.0
var sparkle_tween: Tween

@onready var gem_shadow: TextureRect = $GemShadow
@onready var gem_texture: TextureRect = $GemTexture
@onready var cross_drawer: Control = $CrossDrawer

var base_pos: Vector2 = Vector2.ZERO

func _ready() -> void:
	custom_minimum_size = Vector2(20, 20)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)
	resized.connect(_on_resized)
	_update_display(false)

func setup(p_row: int, p_col: int, p_region: int, p_is_solution: bool) -> void:
	row = p_row
	col = p_col
	region_id = p_region
	is_solution = p_is_solution
	state = State.EMPTY
	is_hinted = false
	queue_redraw()
	_update_display(false)

func _on_resized() -> void:
	pivot_offset = size / 2.0
	var pad = size * 0.12
	var inner_pos = pad
	var inner_size = size - (pad * 2.0)
	if gem_shadow:
		gem_shadow.position = inner_pos + Vector2(0, max(1.5, size.y * 0.035))
		gem_shadow.size = inner_size
		gem_shadow.pivot_offset = inner_size / 2.0
	if gem_texture:
		gem_texture.position = inner_pos
		gem_texture.size = inner_size
		gem_texture.pivot_offset = inner_size / 2.0
	if cross_drawer:
		cross_drawer.size = size
		cross_drawer.queue_redraw()
	queue_redraw()

func _draw() -> void:
	var color = REGION_COLORS[region_id % REGION_COLORS.size()]
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 7
	style.corner_radius_top_right = 7
	style.corner_radius_bottom_left = 7
	style.corner_radius_bottom_right = 7
	style.corner_detail = 8
	style.anti_aliasing = true
	style.anti_aliasing_size = 1.0

	if is_hinted:
		style.border_color = COLOR_GOLD
		style.set_border_width_all(3)
	elif is_hovered:
		style.border_color = Color(1, 1, 1, 0.9)
		style.set_border_width_all(2)
	else:
		var lighter = Color(min(1.0, color.r + 0.14), min(1.0, color.g + 0.14), min(1.0, color.b + 0.14))
		style.border_color = lighter
		style.set_border_width_all(1)

	draw_style_box(style, Rect2(Vector2.ZERO, size))

	if state == State.GEM:
		var center = size / 2.0
		var r = min(size.x, size.y) * 0.40
		# Paillettes animées scintillantes
		_draw_sparkle(Vector2(center.x + r * 0.52, center.y - r * 0.48), sparkle_phase, 0.0)
		_draw_sparkle(Vector2(center.x - r * 0.48, center.y + r * 0.42), sparkle_phase, 0.5)

func _draw_sparkle(pos: Vector2, phase: float, offset: float) -> void:
	var local_p = fposmod(phase + offset, 1.0)
	var a = sin(local_p * PI)
	if a <= 0.01:
		return
	var star_size = min(size.x, size.y) * 0.13 * a
	var sparkle_color = Color(1.0, 1.0, 1.0, a * 0.9)
	draw_line(pos + Vector2(-star_size, 0), pos + Vector2(star_size, 0), sparkle_color, 1.5, true)
	draw_line(pos + Vector2(0, -star_size), pos + Vector2(0, star_size), sparkle_color, 1.5, true)
	draw_circle(pos, max(1.0, star_size * 0.25), sparkle_color, true, -1.0, true)

func set_state(new_state: int, animate: bool = true) -> void:
	if state == new_state:
		return
	state = new_state
	_update_display(animate)
	state_changed.emit(self, state)

func _start_sparkle() -> void:
	_stop_sparkle()
	sparkle_tween = create_tween().set_loops()
	sparkle_tween.tween_method(func(val: float):
		sparkle_phase = val
		queue_redraw()
	, 0.0, 1.0, 2.0)

func _stop_sparkle() -> void:
	if sparkle_tween and sparkle_tween.is_valid():
		sparkle_tween.kill()
	sparkle_tween = null

func _exit_tree() -> void:
	_stop_sparkle()

func _update_display(animate: bool) -> void:
	if not is_inside_tree():
		return

	if state == State.GEM:
		if gem_shadow:
			gem_shadow.visible = true
		gem_texture.visible = true
		cross_drawer.visible = false
		queue_redraw()
		_start_sparkle()
		if animate:
			gem_texture.scale = Vector2(0.2, 0.2)
			if gem_shadow:
				gem_shadow.scale = Vector2(0.2, 0.2)
			var tw = create_tween()
			tw.tween_property(gem_texture, "scale", Vector2(1.15, 1.15), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if gem_shadow:
				tw.parallel().tween_property(gem_shadow, "scale", Vector2(1.15, 1.15), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(gem_texture, "scale", Vector2(1.0, 1.0), 0.08)
			if gem_shadow:
				tw.parallel().tween_property(gem_shadow, "scale", Vector2(1.0, 1.0), 0.08)
		else:
			gem_texture.scale = Vector2.ONE
			if gem_shadow:
				gem_shadow.scale = Vector2.ONE
	elif state == State.CROSS or state == State.ERROR_CROSS:
		_stop_sparkle()
		if gem_shadow:
			gem_shadow.visible = false
		gem_texture.visible = false
		cross_drawer.visible = true
		cross_drawer.queue_redraw()
		queue_redraw()
		if state == State.ERROR_CROSS and animate:
			_shake()
	else: # EMPTY
		_stop_sparkle()
		if gem_shadow:
			gem_shadow.visible = false
		gem_texture.visible = false
		cross_drawer.visible = false
		queue_redraw()

func _shake() -> void:
	var tw = create_tween()
	var cur_pos = position
	tw.tween_property(self, "position", cur_pos + Vector2(-6, 0), 0.04)
	tw.tween_property(self, "position", cur_pos + Vector2(6, 0), 0.04)
	tw.tween_property(self, "position", cur_pos + Vector2(-4, 0), 0.04)
	tw.tween_property(self, "position", cur_pos, 0.04)

func set_hinted(val: bool) -> void:
	if is_hinted != val:
		is_hinted = val
		queue_redraw()

func _on_mouse_entered() -> void:
	is_hovered = true
	queue_redraw()
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cell_drag_entered.emit(self)

func _on_mouse_exited() -> void:
	is_hovered = false
	queue_redraw()

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.is_pressed():
			var now = Time.get_ticks_msec() / 1000.0
			var is_double = (now - last_click_time) <= DOUBLE_CLICK_DELAY
			last_click_time = now
			cell_clicked.emit(self, is_double)
		else:
			cell_released.emit(self)
