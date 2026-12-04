# res://scripts/Main.gd
extends Control

@onready var layout_container: Control = %LayoutContainer
@onready var hud: HUD = %HUD
@onready var rules_banner: PanelContainer = %RulesBanner
@onready var board: Board = %Board
@onready var aides_toolbar: AidesToolbar = %AidesToolbar
@onready var settings_modal: SettingsModal = %SettingsModal
@onready var end_modal: EndModal = %EndModal
@onready var rules_modal: Control = %RulesModal
@onready var reset_modal: Control = %ResetModal
@onready var tutorial_guide: Control = %TutorialGuide
@onready var toast_panel: PanelContainer = %ToastPanel
@onready var toast_lbl: Label = %ToastLbl
@onready var loading_indicator: Control = %LoadingIndicator

var current_level_num: int = 1
var is_tutorial_mode: bool = false
var pregenerated_level: int = -1
var pregenerated_config: Dictionary = {}
var pregenerated_data: Dictionary = {}
var is_pregenerating: bool = false
var gen_thread: Thread

func _ready() -> void:
	_setup_desktop_window()
	resized.connect(_on_viewport_resized)
	_on_viewport_resized()

	hud.settings_requested.connect(_on_settings_requested)
	if rules_banner:
		rules_banner.open_rules_requested.connect(_on_rules_requested)
	if rules_modal:
		rules_modal.start_tutorial_requested.connect(_on_start_tutorial_requested)
	if tutorial_guide:
		tutorial_guide.tutorial_exited.connect(_on_tutorial_exited)
	aides_toolbar.gem_hint_requested.connect(_on_gem_hint_requested)
	aides_toolbar.tip_hint_requested.connect(_on_tip_hint_requested)
	aides_toolbar.crosses_hint_requested.connect(_on_crosses_hint_requested)
	
	board.life_lost.connect(_on_life_lost)
	board.level_completed.connect(_on_level_completed)
	board.level_failed.connect(_on_level_failed)
	
	end_modal.next_level_pressed.connect(_on_next_level)
	end_modal.retry_pressed.connect(_on_retry_level)
	
	SaveManager.daily_reset_occurred.connect(_show_toast)
	SaveManager.daily_reset_detailed.connect(_on_daily_reset_detailed)
	SaveManager.account_switched.connect(_on_account_switched)
	
	current_level_num = SaveManager.current_level
	start_level(current_level_num)

func _setup_desktop_window() -> void:
	# Si on est sur ordinateur (Linux, Windows, macOS), adapter la fenêtre à la hauteur de l'écran en ratio 16/9
	if OS.has_feature("pc") or OS.has_feature("windows") or OS.has_feature("linux") or OS.has_feature("macos"):
		var screen_idx = DisplayServer.window_get_current_screen()
		if screen_idx < 0:
			screen_idx = 0
		var usable = DisplayServer.screen_get_usable_rect(screen_idx)
		var screen_size = DisplayServer.screen_get_size(screen_idx)
		
		# Hauteur de base : privilégier la zone utile si raisonnable (>= 600px), sinon la taille totale d'écran
		var base_h = usable.size.y if (usable.size.y >= 600) else screen_size.y
		if base_h <= 0:
			base_h = 720
		
		var target_h = int(base_h * 0.88)
		# Format 16/9 paysage pour PC (largeur = hauteur * 16/9)
		var target_w = int(target_h * (16.0 / 9.0))
		
		var max_w = usable.size.x if (usable.size.x > 0) else screen_size.x
		if max_w > 0 and target_w > int(max_w * 0.95):
			target_w = int(max_w * 0.95)
			target_h = int(target_w * (9.0 / 16.0))
		
		DisplayServer.window_set_min_size(Vector2i(640, 480))
		DisplayServer.window_set_size(Vector2i(target_w, target_h))
		
		var ref_pos = usable.position if (usable.size.y > 0) else Vector2i.ZERO
		var ref_size = usable.size if (usable.size.y > 0) else screen_size
		var pos_x = ref_pos.x + int(float(ref_size.x - target_w) / 2.0)
		var pos_y = ref_pos.y + int(float(ref_size.y - target_h) / 2.0)
		DisplayServer.window_set_position(Vector2i(pos_x, pos_y))

func _on_viewport_resized() -> void:
	if not layout_container:
		return
	var cur_size = size
	if cur_size.y <= 0:
		return
	# Ratio 9:16 portrait (16/9 vertical)
	var max_w = cur_size.y * (9.0 / 16.0)
	if cur_size.x > max_w + 4.0:
		# Centrer la colonne de jeu sur grand écran PC
		layout_container.custom_minimum_size = Vector2(max_w, cur_size.y)
		layout_container.size = Vector2(max_w, cur_size.y)
		layout_container.position = Vector2((cur_size.x - max_w) / 2.0, 0)
	else:
		layout_container.custom_minimum_size = Vector2.ZERO
		layout_container.size = cur_size
		layout_container.position = Vector2.ZERO

func _clean_thread() -> void:
	if gen_thread and gen_thread.is_started():
		gen_thread.wait_to_finish()
	gen_thread = null

func _exit_tree() -> void:
	_clean_thread()

func start_level(lvl: int) -> void:
	current_level_num = lvl
	hud.set_level_info(lvl)
	hud.update_lives(3)
	
	# Si le niveau a été pré-généré à l'avance
	if pregenerated_level == lvl and not pregenerated_data.is_empty():
		var cfg = pregenerated_config
		var p_data = pregenerated_data
		pregenerated_level = -1
		pregenerated_data = {}
		_apply_level(lvl, cfg, p_data)
		_trigger_background_pregen(lvl + 1)
	else:
		loading_indicator.visible = true
		board.clear_board()
		_start_thread_generation(lvl, true)

func _start_thread_generation(lvl: int, is_current: bool) -> void:
	_clean_thread()
	gen_thread = Thread.new()
	gen_thread.start(_thread_worker.bind(lvl, is_current))

func _thread_worker(lvl: int, is_current: bool) -> void:
	var cfg = PuzzleGenerator.get_level_config(lvl)
	var puzzle_dict = PuzzleGenerator.create_puzzle(cfg["size"], cfg["diff"], cfg.get("pattern", "standard"))
	if puzzle_dict.is_empty():
		puzzle_dict = PuzzleGenerator.create_puzzle(7, "Difficile", "standard")
	call_deferred("_on_thread_finished", lvl, cfg, puzzle_dict, is_current)

func _on_thread_finished(lvl: int, cfg: Dictionary, puzzle_dict: Dictionary, is_current: bool) -> void:
	_clean_thread()

	if is_current:
		loading_indicator.visible = false
		if lvl != current_level_num:
			return
		_apply_level(lvl, cfg, puzzle_dict)
		_trigger_background_pregen(lvl + 1)
	else:
		pregenerated_level = lvl
		pregenerated_config = cfg
		pregenerated_data = puzzle_dict

func _on_account_switched(_uname: String, new_lvl: int) -> void:
	if end_modal:
		end_modal.visible = false
	pregenerated_level = -1
	pregenerated_config.clear()
	pregenerated_data.clear()
	start_level(new_lvl)

func _trigger_background_pregen(next_lvl: int) -> void:
	if pregenerated_level == next_lvl:
		return
	_start_thread_generation(next_lvl, false)

func _apply_level(lvl: int, cfg: Dictionary, puzzle_dict: Dictionary) -> void:
	hud.set_level_info(lvl, cfg["size"], cfg["diff"])
	hud.update_lives(3)
	board.load_puzzle(cfg["size"], cfg["diff"], puzzle_dict)

func _on_settings_requested() -> void:
	settings_modal.open()

func _on_rules_requested() -> void:
	if rules_modal:
		rules_modal.open()

func _on_start_tutorial_requested() -> void:
	start_tutorial()

func start_tutorial() -> void:
	is_tutorial_mode = true
	_clean_thread()
	loading_indicator.visible = false
	if rules_banner:
		rules_banner.visible = false
	if aides_toolbar:
		aides_toolbar.visible = false
	if end_modal:
		end_modal.visible = false
	if rules_modal:
		rules_modal.visible = false

	hud.set_level_info(-1)
	hud.update_lives(3)

	tutorial_guide.start(board)

func _on_tutorial_exited() -> void:
	is_tutorial_mode = false
	if rules_banner:
		rules_banner.visible = true
	if aides_toolbar:
		aides_toolbar.visible = true
	hud.set_level_info(SaveManager.current_level)
	start_level(SaveManager.current_level)

func _on_gem_hint_requested() -> void:
	board.use_gem_hint()

func _on_tip_hint_requested() -> void:
	board.use_tip_hint()

func _on_crosses_hint_requested() -> void:
	board.use_crosses_hint()

func _on_life_lost(remaining_lives: int) -> void:
	if is_tutorial_mode:
		hud.update_lives(3)
		return
	hud.update_lives(remaining_lives, remaining_lives)

func _on_level_completed(lives_left: int, victory_info: Dictionary = {}) -> void:
	if is_tutorial_mode:
		return
	var won_aide = victory_info.get("won_aide", "")
	end_modal.show_victory(lives_left, won_aide)
	_trigger_background_pregen(SaveManager.current_level)

func _on_level_failed() -> void:
	if is_tutorial_mode:
		return
	var lost = SaveManager.record_defeat()
	end_modal.show_defeat(lost)

func _on_next_level() -> void:
	start_level(SaveManager.current_level)

func _on_retry_level() -> void:
	pregenerated_level = -1
	pregenerated_data.clear()
	start_level(current_level_num)

func _show_toast(msg: String) -> void:
	if msg.is_empty():
		return
	toast_lbl.text = msg
	toast_panel.visible = true
	toast_panel.modulate.a = 0.0
	var tw = create_tween()
	tw.tween_property(toast_panel, "modulate:a", 1.0, 0.25)
	tw.tween_interval(4.0)
	tw.tween_property(toast_panel, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func(): toast_panel.visible = false)

func _on_daily_reset_detailed(summary: Dictionary) -> void:
	if reset_modal:
		reset_modal.open(summary)

