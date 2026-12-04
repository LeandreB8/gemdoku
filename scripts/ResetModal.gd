# res://scripts/ResetModal.gd
class_name ResetModal
extends Control

signal closed

@onready var modal_panel: PanelContainer = %ModalPanel
@onready var title_lbl: Label = %TitleLbl
@onready var rank_lbl: Label = %RankLbl
@onready var crown_box: HBoxContainer = %CrownBox
@onready var crown_lbl: Label = %CrownLbl
@onready var rewards_lbl: Label = %RewardsLbl
@onready var streak_lbl: Label = %StreakLbl
@onready var claim_btn: Button = %ClaimBtn

const COLOR_GOLD: Color = Color("ffcd3c")
const COLOR_GEM: Color = Color("46d7ff")
const COLOR_SUCCESS: Color = Color("4be68c")

func _ready() -> void:
	claim_btn.pressed.connect(_on_claim_pressed)

func open(summary: Dictionary) -> void:
	var rank = summary.get("rank", 999)
	var crowned = summary.get("crowned", false)
	var g = summary.get("gem_gain", 1)
	var h = summary.get("hint_gain", 2)
	var c = summary.get("cross_gain", 2)
	var streak = summary.get("streak", SaveManager.streak_count)

	if rank <= 100:
		rank_lbl.text = "Classement mondial : #%d" % rank
		rank_lbl.add_theme_color_override("font_color", COLOR_GOLD if rank <= 3 else COLOR_GEM)
	else:
		rank_lbl.text = "Nouveau cycle quotidien"
		rank_lbl.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))

	if crowned:
		crown_box.visible = true
		crown_lbl.text = "👑 VOUS ÊTES LE #1 MONDIAL ! +1 Couronne !"
	else:
		crown_box.visible = false

	rewards_lbl.text = "+%d Gemmes  •  +%d Indices  •  +%d Pioches" % [g, h, c]

	if streak > 0:
		streak_lbl.text = "🔥 Série en cours : %d jour%s consécutif%s !" % [
			streak,
			"s" if streak > 1 else "",
			"s" if streak > 1 else ""
		]
		streak_lbl.visible = true
	else:
		streak_lbl.text = "🔥 Commencez votre série aujourd'hui !"
		streak_lbl.visible = true

	visible = true
	modal_panel.scale = Vector2(0.8, 0.8)
	modal_panel.pivot_offset = modal_panel.size / 2.0
	var tw = create_tween()
	tw.tween_property(modal_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_claim_pressed() -> void:
	AudioManager.play("click")
	visible = false
	closed.emit()
