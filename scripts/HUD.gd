# res://scripts/HUD.gd
class_name HUD
extends PanelContainer

signal settings_requested

@onready var level_label: Label = %LevelLabel
@onready var account_btn: Button = %AccountBtn
@onready var settings_btn: Button = %SettingsBtn
@onready var pickaxe_1: TextureRect = %Pickaxe1
@onready var pickaxe_2: TextureRect = %Pickaxe2
@onready var pickaxe_3: TextureRect = %Pickaxe3
@onready var tools_label: Label = %ToolsLabel

var pickaxes: Array[TextureRect] = []

func _ready() -> void:
	pickaxes = [pickaxe_1, pickaxe_2, pickaxe_3]
	settings_btn.pressed.connect(_on_settings_pressed)
	account_btn.pressed.connect(_on_settings_pressed)
	SaveManager.account_updated.connect(_update_account_display)
	SaveManager.inventory_updated.connect(_update_tools_display)
	LeaderboardManager.leaderboard_updated.connect(_update_account_display)
	_update_account_display()
	_update_tools_display()

func set_level_info(level: int, p_size: int = 0, _diff: String = "") -> void:
	if level <= 0:
		level_label.text = "🎓 Tutoriel"
	else:
		if p_size > 0:
			level_label.text = "Niveau %d (%dx%d)" % [level, p_size, p_size]
		else:
			level_label.text = "Niveau %d" % level

func update_lives(remaining: int, animate_idx: int = -1) -> void:
	for i in range(pickaxes.size()):
		var p = pickaxes[i]
		if i < remaining:
			p.modulate = Color.WHITE
			p.scale = Vector2.ONE
		else:
			if i == animate_idx:
				var tw = create_tween()
				tw.tween_property(p, "scale", Vector2(1.4, 1.4), 0.1)
				tw.parallel().tween_property(p, "modulate:a", 0.0, 0.25)
			else:
				p.modulate = Color(1, 1, 1, 0.2)
				p.scale = Vector2.ONE

func _update_account_display() -> void:
	if level_label.text != "🎓 Tutoriel" and not "(" in level_label.text:
		level_label.text = "Niveau %d" % SaveManager.current_level
	if SaveManager.is_logged_in():
		var is_first = LeaderboardManager.get_player_rank() == 1 and not SaveManager.username.is_empty()
		var cr_txt = ""
		if is_first:
			cr_txt = " 👑"
		elif SaveManager.daily_crowns > 1:
			cr_txt = " 👑x%d" % SaveManager.daily_crowns
		elif SaveManager.daily_crowns == 1:
			cr_txt = " 👑"
		var st_txt = ""
		if SaveManager.streak_count > 1:
			st_txt = " 🔥%d" % SaveManager.streak_count
		elif SaveManager.streak_count == 1:
			st_txt = " 🔥"
		account_btn.text = SaveManager.username + cr_txt + st_txt
		account_btn.tooltip_text = "Connecté en tant que " + SaveManager.username
		var col = SaveManager.get_custom_color()
		account_btn.add_theme_color_override("font_color", col)
		account_btn.add_theme_color_override("font_hover_color", col.lightened(0.2))
		account_btn.add_theme_color_override("font_pressed_color", col.darkened(0.1))
		account_btn.add_theme_color_override("font_focus_color", col)
	else:
		account_btn.text = "Se connecter"
		account_btn.tooltip_text = "Joueur invité (Cliquez pour vous connecter)"
		var guest_col = Color("4be68c")
		account_btn.add_theme_color_override("font_color", guest_col)
		account_btn.add_theme_color_override("font_hover_color", guest_col.lightened(0.2))
		account_btn.add_theme_color_override("font_pressed_color", guest_col.darkened(0.1))
		account_btn.add_theme_color_override("font_focus_color", guest_col)

func _update_tools_display() -> void:
	tools_label.text = "%d" % SaveManager.daily_tools

func _on_settings_pressed() -> void:
	AudioManager.play("click")
	settings_requested.emit()
