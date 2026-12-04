# res://scenes/AidesToolbar.gd
class_name AidesToolbar
extends PanelContainer

signal gem_hint_requested
signal tip_hint_requested
signal crosses_hint_requested

@onready var gem_btn: Button = %GemBtn
@onready var gem_badge: Label = %GemBadge
@onready var tip_btn: Button = %TipBtn
@onready var tip_badge: Label = %TipBadge
@onready var cross_btn: Button = %CrossBtn
@onready var cross_badge: Label = %CrossBadge

func _ready() -> void:
	gem_btn.pressed.connect(_on_gem_pressed)
	tip_btn.pressed.connect(_on_tip_pressed)
	cross_btn.pressed.connect(_on_cross_pressed)
	SaveManager.inventory_updated.connect(update_inventory_display)
	update_inventory_display()

func update_inventory_display() -> void:
	var g = SaveManager.tools_inventory.get("gem", 0)
	var h = SaveManager.tools_inventory.get("hint", 0)
	var c = SaveManager.tools_inventory.get("cross", 0)
	
	gem_badge.text = "x%d" % g
	gem_btn.disabled = (g <= 0)
	
	tip_badge.text = "x%d" % h
	tip_btn.disabled = (h <= 0)
	
	cross_badge.text = "x%d" % c
	cross_btn.disabled = (c <= 0)

func _on_gem_pressed() -> void:
	AudioManager.play("click")
	gem_hint_requested.emit()

func _on_tip_pressed() -> void:
	AudioManager.play("click")
	tip_hint_requested.emit()

func _on_cross_pressed() -> void:
	AudioManager.play("click")
	crosses_hint_requested.emit()
