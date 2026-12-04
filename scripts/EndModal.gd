# res://scenes/EndModal.gd
class_name EndModal
extends Control

signal next_level_pressed
signal retry_pressed

@onready var title_lbl: Label = %TitleLbl
@onready var subtitle_lbl: Label = %SubtitleLbl
@onready var reward_box: HBoxContainer = %RewardBox
@onready var reward_lbl: Label = %RewardLbl
@onready var aide_bonus_lbl: Label = %AideBonusLbl
@onready var streak_lbl: Label = %StreakLbl
@onready var action_btn: Button = %ActionBtn
@onready var modal_panel: PanelContainer = %ModalPanel
@onready var confetti_particles: CPUParticles2D = %ConfettiParticles

const COLOR_VICTORY: Color = Color("4be68c")
const COLOR_ERROR: Color = Color("f54155")
const COLOR_GOLD: Color = Color("ffcd3c")

var is_victory: bool = false
var confetti_texture: ImageTexture

func _ready() -> void:
	action_btn.pressed.connect(_on_action_pressed)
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
	confetti_particles.amount = 90
	confetti_particles.lifetime = 2.4
	confetti_particles.explosiveness = 0.85
	confetti_particles.direction = Vector2(0, -1)
	confetti_particles.spread = 75.0
	confetti_particles.initial_velocity_min = 260.0
	confetti_particles.initial_velocity_max = 500.0
	confetti_particles.gravity = Vector2(0, 520.0)
	confetti_particles.angular_velocity_min = -180.0
	confetti_particles.angular_velocity_max = 180.0
	confetti_particles.scale_amount_min = 0.7
	confetti_particles.scale_amount_max = 1.4
	confetti_particles.hue_variation_min = -1.0
	confetti_particles.hue_variation_max = 1.0
	confetti_particles.color = Color("ff3366")

func show_victory(lives_left: int, won_aide: String = "") -> void:
	is_victory = true
	title_lbl.text = "NIVEAU RÉUSSI !"
	title_lbl.add_theme_color_override("font_color", COLOR_VICTORY)
	subtitle_lbl.text = "Toutes les gemmes ont été trouvées !"
	reward_box.visible = true
	reward_lbl.text = "+%d Outils de score ⛏️" % lives_left
	reward_lbl.add_theme_color_override("font_color", COLOR_GOLD)

	if aide_bonus_lbl:
		if won_aide != "":
			var a_name = "Gemme 💎" if won_aide == "gem" else ("Indice 💡" if won_aide == "hint" else "Croix ❌")
			aide_bonus_lbl.text = "🎁 Butin rare : +1 %s !" % a_name
			aide_bonus_lbl.visible = true
		else:
			aide_bonus_lbl.visible = false

	if streak_lbl:
		if SaveManager.streak_count > 0:
			streak_lbl.text = "🔥 Série : %d jour%s consécutif%s !" % [
				SaveManager.streak_count,
				"s" if SaveManager.streak_count > 1 else "",
				"s" if SaveManager.streak_count > 1 else ""
			]
			streak_lbl.visible = true
		else:
			streak_lbl.visible = false

	action_btn.text = "Niveau Suivant"
	visible = true
	_pop_in()

	if confetti_particles:
		confetti_particles.position = Vector2(size.x / 2.0, size.y * 0.45)
		confetti_particles.restart()
		confetti_particles.emitting = true

func show_defeat(tools_lost: int = 3) -> void:
	is_victory = false
	AudioManager.play("defeat")
	title_lbl.text = "ÉCHEC !"
	title_lbl.add_theme_color_override("font_color", COLOR_ERROR)
	subtitle_lbl.text = "Plus de pioches disponibles."
	if aide_bonus_lbl:
		aide_bonus_lbl.visible = false
	if streak_lbl:
		streak_lbl.visible = false
	if tools_lost > 0:
		reward_box.visible = true
		reward_lbl.text = "-%d Outils ⛏️" % tools_lost
		reward_lbl.add_theme_color_override("font_color", COLOR_ERROR)
	else:
		reward_box.visible = false
	action_btn.text = "Réessayer"
	visible = true
	_pop_in()

func _pop_in() -> void:
	modal_panel.scale = Vector2(0.8, 0.8)
	modal_panel.pivot_offset = modal_panel.size / 2.0
	var tw = create_tween()
	tw.tween_property(modal_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_action_pressed() -> void:
	AudioManager.play("click")
	if confetti_particles:
		confetti_particles.emitting = false
	visible = false
	if is_victory:
		next_level_pressed.emit()
	else:
		retry_pressed.emit()
