# res://scripts/RulesBanner.gd
class_name RulesBanner
extends PanelContainer

signal open_rules_requested

const MiniRulesGridScript = preload("res://scripts/MiniRulesGrid.gd")

@onready var rules_btn: Button = %RulesBtn
@onready var mini_grid: Control = %MiniGrid

func _ready() -> void:
	if rules_btn:
		rules_btn.pressed.connect(_on_open_pressed)
	if mini_grid:
		mini_grid.clicked.connect(_on_open_pressed)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		_on_open_pressed()

func _on_open_pressed() -> void:
	AudioManager.play("click")
	open_rules_requested.emit()
