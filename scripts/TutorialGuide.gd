# res://scripts/TutorialGuide.gd
class_name TutorialGuide
extends Control

signal tutorial_completed
signal tutorial_exited

const TUTORIAL_PUZZLE = {
	"size": 4,
	"diff": "Tutoriel",
	"regions": [
		[0, 0, 1, 1],
		[2, 0, 1, 1],
		[2, 3, 3, 3],
		[2, 2, 3, 3]
	],
	"solution": [
		[0, 1, 0, 0],
		[0, 0, 0, 1],
		[1, 0, 0, 0],
		[0, 0, 1, 0]
	]
}

@onready var banner_panel: PanelContainer = %BannerPanel
@onready var step_badge: Label = %StepBadge
@onready var step_title: Label = %StepTitle
@onready var step_desc: Label = %StepDesc
@onready var quit_btn: Button = %QuitBtn
@onready var dots_container: HBoxContainer = %DotsContainer
@onready var victory_modal: Control = %VictoryModal
@onready var play_now_btn: Button = %PlayNowBtn
@onready var replay_btn: Button = %ReplayBtn
@onready var confetti_particles: CPUParticles2D = %ConfettiParticles

var board: Board = null
var current_step: int = 1
var is_active: bool = false
var step_targets: Array[Vector2i] = []
var confetti_texture: ImageTexture

func _ready() -> void:
	if quit_btn:
		quit_btn.pressed.connect(_on_quit_pressed)
	if play_now_btn:
		play_now_btn.pressed.connect(_on_play_now_pressed)
	if replay_btn:
		replay_btn.pressed.connect(_on_replay_pressed)
	visible = false
	if victory_modal:
		victory_modal.visible = false
	_setup_confetti()

func _setup_confetti() -> void:
	if not confetti_particles:
		return
	var img = Image.create(10, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	confetti_texture = ImageTexture.create_from_image(img)
	confetti_particles.texture = confetti_texture
	confetti_particles.emitting = false
	confetti_particles.one_shot = true
	confetti_particles.amount = 80
	confetti_particles.lifetime = 2.4
	confetti_particles.explosiveness = 0.85
	confetti_particles.direction = Vector2(0, -1)
	confetti_particles.spread = 75.0
	confetti_particles.initial_velocity_min = 260.0
	confetti_particles.initial_velocity_max = 480.0
	confetti_particles.gravity = Vector2(0, 520.0)
	confetti_particles.angular_velocity_min = -180.0
	confetti_particles.angular_velocity_max = 180.0
	confetti_particles.scale_amount_min = 0.7
	confetti_particles.scale_amount_max = 1.4
	confetti_particles.hue_variation_min = -1.0
	confetti_particles.hue_variation_max = 1.0
	confetti_particles.color = Color("ff3366")

func start(p_board: Board) -> void:
	board = p_board
	is_active = true
	visible = true
	if victory_modal:
		victory_modal.visible = false
	
	board.is_tutorial = true
	board.load_puzzle(4, "Tutoriel", TUTORIAL_PUZZLE)
	
	for r in range(board.grid_size):
		for c in range(board.grid_size):
			var cell = board.cells[r][c] as Cell
			if not cell.state_changed.is_connected(_on_cell_state_changed):
				cell.state_changed.connect(_on_cell_state_changed)
	
	_go_to_step(1)

func _clear_all_hints() -> void:
	if not board or board.cells.is_empty():
		return
	for r in range(board.grid_size):
		for c in range(board.grid_size):
			board.cells[r][c].set_hinted(false)

func _go_to_step(step: int) -> void:
	current_step = step
	_clear_all_hints()
	step_targets.clear()
	_update_dots(step)
	
	match step:
		1:
			step_badge.text = "Étape 1 / 5"
			step_title.text = "1. 💎 Poser une gemme (Double-clic)"
			step_desc.text = "Chaque région colorée contient exactement 1 gemme.\n👉 Double-cliquez sur la case en surbrillance pour poser votre 1ère gemme !"
			var target = Vector2i(0, 1)
			step_targets.append(target)
			board.cells[target.x][target.y].set_hinted(true)
		2:
			step_badge.text = "Étape 2 / 5"
			step_title.text = "2. ↔️ Bloquer la ligne & colonne (Clic simple)"
			var list = [Vector2i(0, 0), Vector2i(0, 2), Vector2i(0, 3), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]
			for pos in list:
				if board.cells[pos.x][pos.y].state != Cell.State.CROSS:
					step_targets.append(pos)
					board.cells[pos.x][pos.y].set_hinted(true)
			_update_step_2_desc()
		3:
			step_badge.text = "Étape 3 / 5"
			step_title.text = "3. 🚫 Aucun contact en diagonale !"
			var diag = [Vector2i(1, 0), Vector2i(1, 2)]
			for pos in diag:
				if board.cells[pos.x][pos.y].state != Cell.State.CROSS:
					step_targets.append(pos)
					board.cells[pos.x][pos.y].set_hinted(true)
			_update_step_3_desc()
		4:
			step_badge.text = "Étape 4 / 5"
			step_title.text = "4. 🔍 Déduction par élimination"
			step_desc.text = "Dans la région bleue en haut à droite, 3 cases sont déjà bloquées !\n👉 Il n'y a qu'un choix possible : double-cliquez sur (1, 3) pour y poser la gemme 💎 !"
			var target = Vector2i(1, 3)
			step_targets.append(target)
			board.cells[target.x][target.y].set_hinted(true)
		5:
			step_badge.text = "Étape 5 / 5"
			step_title.text = "5. 🏆 Compléter la grille !"
			step_desc.text = "Plus qu'un emplacement pour la région verte (2, 0) et la région orange (3, 2).\n👉 Double-cliquez sur ces deux cases pour remporter la partie !"
			var targets = [Vector2i(2, 0), Vector2i(3, 2)]
			for pos in targets:
				if board.cells[pos.x][pos.y].state != Cell.State.GEM:
					step_targets.append(pos)
					board.cells[pos.x][pos.y].set_hinted(true)

func _update_step_2_desc() -> void:
	var left = step_targets.size()
	step_desc.text = "Règle n°2 : Une seule gemme par ligne et colonne !\n👉 Cliquez 1 fois sur les cases en surbrillance pour poser une croix ✕ (%d restante%s)." % [left, "s" if left > 1 else ""]

func _update_step_3_desc() -> void:
	var left = step_targets.size()
	step_desc.text = "Règle n°3 : Deux gemmes ne peuvent JAMAIS se toucher, même en diagonale !\n👉 Bloquez les 2 cases diagonales avec une croix ✕ (%d restante%s)." % [left, "s" if left > 1 else ""]

func _on_cell_state_changed(cell: Cell, new_state: int) -> void:
	if not is_active or not board:
		return
	
	var pos = Vector2i(cell.row, cell.col)
	
	match current_step:
		1:
			if pos == Vector2i(0, 1) and new_state == Cell.State.GEM:
				AudioManager.play("gem")
				AudioManager.vibrate(40)
				_clear_all_hints()
				_go_to_step(2)
		2:
			if pos in step_targets and new_state == Cell.State.CROSS:
				step_targets.erase(pos)
				cell.set_hinted(false)
				AudioManager.play("click")
				if step_targets.is_empty():
					AudioManager.vibrate(40)
					_go_to_step(3)
				else:
					_update_step_2_desc()
		3:
			if pos in step_targets and new_state == Cell.State.CROSS:
				step_targets.erase(pos)
				cell.set_hinted(false)
				AudioManager.play("click")
				if step_targets.is_empty():
					AudioManager.vibrate(40)
					_go_to_step(4)
				else:
					_update_step_3_desc()
		4:
			if pos == Vector2i(1, 3) and new_state == Cell.State.GEM:
				AudioManager.play("gem")
				AudioManager.vibrate(40)
				_clear_all_hints()
				_auto_cross_step_4()
				_go_to_step(5)
		5:
			if pos in step_targets and new_state == Cell.State.GEM:
				step_targets.erase(pos)
				cell.set_hinted(false)
				AudioManager.play("gem")
				AudioManager.vibrate(40)
				if step_targets.is_empty():
					_finish_tutorial()

func _auto_cross_step_4() -> void:
	var auto_cells = [Vector2i(2, 3), Vector2i(3, 3), Vector2i(2, 2)]
	for p in auto_cells:
		if board.cells[p.x][p.y].state == Cell.State.EMPTY:
			board.cells[p.x][p.y].set_state(Cell.State.CROSS)

func _finish_tutorial() -> void:
	_clear_all_hints()
	_update_dots(5)
	board.game_state = "VICTORY"
	AudioManager.play("victory")
	AudioManager.vibrate(250)
	
	if victory_modal:
		victory_modal.visible = true
		victory_modal.modulate.a = 0.0
		if confetti_particles:
			confetti_particles.restart()
			confetti_particles.emitting = true
		var tw = create_tween()
		tw.tween_property(victory_modal, "modulate:a", 1.0, 0.3)
	tutorial_completed.emit()

func _update_dots(step: int) -> void:
	if not dots_container:
		return
	var dots = dots_container.get_children()
	for i in range(dots.size()):
		var dot = dots[i] as ColorRect
		if i < step:
			dot.color = Color(0.275, 0.843, 1, 1)
		else:
			dot.color = Color(0.25, 0.25, 0.35, 1)

func _on_quit_pressed() -> void:
	AudioManager.play("click")
	_exit_tutorial()

func _on_play_now_pressed() -> void:
	AudioManager.play("click")
	_exit_tutorial()

func _on_replay_pressed() -> void:
	AudioManager.play("click")
	if victory_modal:
		victory_modal.visible = false
	start(board)

func _exit_tutorial() -> void:
	is_active = false
	visible = false
	if victory_modal:
		victory_modal.visible = false
	_clear_all_hints()
	if board:
		board.is_tutorial = false
	tutorial_exited.emit()
