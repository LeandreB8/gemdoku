# res://scripts/RulesModal.gd
class_name RulesModal
extends Control

signal closed
signal start_tutorial_requested

@onready var close_btn: Button = %CloseBtn
@onready var confirm_btn: Button = %ConfirmBtn
@onready var tutorial_btn: Button = %TutorialBtn

func _ready() -> void:
	if close_btn:
		close_btn.pressed.connect(_on_close)
	if confirm_btn:
		confirm_btn.pressed.connect(_on_close)
	if tutorial_btn:
		tutorial_btn.pressed.connect(_on_tutorial_pressed)

func open() -> void:
	visible = true

func _on_close() -> void:
	AudioManager.play("click")
	visible = false
	closed.emit()

func _on_tutorial_pressed() -> void:
	AudioManager.play("click")
	visible = false
	start_tutorial_requested.emit()
