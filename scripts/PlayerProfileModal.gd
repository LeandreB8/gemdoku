# res://scripts/PlayerProfileModal.gd
class_name PlayerProfileModal
extends Control

signal closed

@onready var modal_panel: PanelContainer = %ModalPanel
@onready var username_lbl: Label = %UsernameLbl
@onready var rank_lbl: Label = %RankLbl
@onready var level_lbl: Label = %LevelLbl
@onready var streak_lbl: Label = %StreakLbl
@onready var crowns_lbl: Label = %CrownsLbl
@onready var tools_lbl: Label = %ToolsLbl
@onready var close_btn: Button = %CloseBtn

func _ready() -> void:
	close_btn.pressed.connect(_on_close_pressed)

func open(player_data: Dictionary, rank: int) -> void:
	var uname = player_data.get("username", "Joueur")
	var lvl = player_data.get("level", 1)
	var crowns = player_data.get("crowns", 0)
	var tools = player_data.get("daily_tools", 0)
	var streak = player_data.get("streak", 0)
	var color_key = player_data.get("color", "cyan")
	var is_me = player_data.get("is_me", false)
	var p_col = SaveManager.get_color_for_name(color_key)
	username_lbl.text = uname + (" (Vous)" if is_me else "")
	username_lbl.add_theme_color_override("font_color", p_col)

	var st = modal_panel.get_theme_stylebox("panel")
	if st is StyleBoxFlat:
		var st_clone = st.duplicate() as StyleBoxFlat
		st_clone.border_color = p_col
		modal_panel.add_theme_stylebox_override("panel", st_clone)

	var daily_king_username = LeaderboardManager.get_top_player()
	var is_daily_king = (not daily_king_username.is_empty() and uname.to_upper() == daily_king_username.to_upper())
	if is_daily_king:
		rank_lbl.text = "Rang Mondial : #%d  👑 Roi du Jour (Détient la Couronne)" % rank
	else:
		rank_lbl.text = "Rang Mondial : #%d" % rank
	rank_lbl.add_theme_color_override("font_color", Color("ffcd3c") if rank <= 3 else Color("46d7ff"))

	level_lbl.text = "Progression : Niveau %d" % lvl

	if streak > 0:
		streak_lbl.text = "🔥 Série Quotidienne : %d jour%s" % [streak, "s" if streak > 1 else ""]
		streak_lbl.add_theme_color_override("font_color", Color("ffb86c"))
	else:
		streak_lbl.text = "🔥 Série : Aucune série active"
		streak_lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))

	crowns_lbl.text = "👑 Couronnes Permanentes (Gagnées à 10h) : %d" % crowns
	crowns_lbl.add_theme_color_override("font_color", Color("ffcd3c"))

	tools_lbl.text = "⛏️ Outils récoltés aujourd'hui : %d" % tools
	tools_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))

	visible = true
	modal_panel.scale = Vector2(0.85, 0.85)
	modal_panel.pivot_offset = modal_panel.size / 2.0
	var tw = create_tween()
	tw.tween_property(modal_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_close_pressed() -> void:
	AudioManager.play("click")
	visible = false
	closed.emit()
