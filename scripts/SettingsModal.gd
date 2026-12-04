# res://scripts/SettingsModal.gd
class_name SettingsModal
extends Control

signal closed

@onready var tab_account_btn: Button = %TabAccountBtn
@onready var tab_leaderboard_btn: Button = %TabLeaderboardBtn
@onready var account_panel: Control = %AccountPanel
@onready var leaderboard_panel: Control = %LeaderboardPanel

# Mode Déconnecté
@onready var guest_section: VBoxContainer = %GuestSection
@onready var btn_mode_login: Button = %BtnModeLogin
@onready var btn_mode_create: Button = %BtnModeCreate
@onready var login_box: VBoxContainer = %LoginBox
@onready var login_secret_input: LineEdit = %LoginSecretInput
@onready var eye_login_btn: Button = %EyeLoginBtn
@onready var do_login_btn: Button = %DoLoginBtn

@onready var create_box: VBoxContainer = %CreateBox
@onready var create_name_input: LineEdit = %CreateNameInput
@onready var create_secret_input: LineEdit = %CreateSecretInput
@onready var eye_create_btn: Button = %EyeCreateBtn
@onready var auto_secret_btn: Button = %AutoSecretBtn
@onready var do_create_btn: Button = %DoCreateBtn
@onready var login_status_lbl: Label = %LoginStatusLbl
@onready var forgot_secret_btn: Button = %ForgotSecretBtn
@onready var saved_accounts_box: VBoxContainer = %SavedAccountsBox
@onready var saved_accounts_list: VBoxContainer = %SavedAccountsList

# Mode Connecté (Profil)
@onready var user_section: VBoxContainer = %UserSection
@onready var current_user_lbl: Label = %CurrentUserLbl
@onready var edit_name_btn: Button = %EditNameBtn
@onready var edit_name_box: HBoxContainer = %EditNameBox
@onready var edit_name_input: LineEdit = %EditNameInput
@onready var save_name_btn: Button = %SaveNameBtn
@onready var cancel_name_btn: Button = %CancelNameBtn

@onready var secret_val_lbl: Label = %SecretValLbl
@onready var eye_profile_btn: Button = %EyeProfileBtn
@onready var copy_secret_btn: Button = %CopySecretBtn
@onready var edit_secret_btn: Button = %EditSecretBtn
@onready var edit_secret_box: HBoxContainer = %EditSecretBox
@onready var edit_secret_input: LineEdit = %EditSecretInput
@onready var save_secret_btn: Button = %SaveSecretBtn
@onready var cancel_secret_btn: Button = %CancelSecretBtn

@onready var stats_lbl: Label = %StatsLbl
@onready var logout_btn: Button = %LogoutBtn
@onready var delete_account_btn: Button = %DeleteAccountBtn
@onready var delete_confirm_box: VBoxContainer = %DeleteConfirmBox
@onready var confirm_delete_btn: Button = %ConfirmDeleteBtn
@onready var cancel_delete_btn: Button = %CancelDeleteBtn
@onready var user_status_lbl: Label = %UserStatusLbl

# Inventaire & Audio
@onready var inv_gem_lbl: Label = %InvGemLbl
@onready var inv_hint_lbl: Label = %InvHintLbl
@onready var inv_cross_lbl: Label = %InvCrossLbl
@onready var sfx_check: CheckButton = %SfxCheck
@onready var music_check: CheckButton = %MusicCheck
@onready var vibration_check: CheckButton = %VibrationCheck
@onready var color_buttons_row: HBoxContainer = %ColorButtonsRow
@onready var player_profile_modal: Control = %PlayerProfileModal

# Classement
@onready var sort_level_btn: Button = %SortLevelBtn
@onready var sort_crowns_btn: Button = %SortCrownsBtn
@onready var sort_tools_btn: Button = %SortToolsBtn
@onready var refresh_btn: Button = %RefreshBtn
@onready var leaderboard_list: VBoxContainer = %LeaderboardList
@onready var countdown_lbl: Label = %CountdownLbl

@onready var close_btn: Button = %CloseBtn

const COLOR_GEM_MAIN: Color = Color("46d7ff")
const COLOR_GOLD: Color = Color("ffcd3c")
const COLOR_WHITE: Color = Color("ebeef5")
const COLOR_ERROR: Color = Color("f54155")
const COLOR_SUCCESS: Color = Color("4be68c")

var current_sort: String = "level"
var countdown_timer: float = 0.0
var show_secret_profile: bool = false
var show_secret_login: bool = false
var show_secret_create: bool = false
var color_btn_map: Dictionary = {}
var selected_account_to_login: String = ""

func _ready() -> void:
	close_btn.pressed.connect(_on_close_pressed)
	tab_account_btn.pressed.connect(func(): _switch_tab(0))
	tab_leaderboard_btn.pressed.connect(func(): _switch_tab(1))

	# Mode Déconnecté
	btn_mode_login.pressed.connect(func(): _set_guest_mode("login"))
	btn_mode_create.pressed.connect(func(): _set_guest_mode("create"))
	do_login_btn.pressed.connect(_on_do_login_pressed)
	login_secret_input.text_submitted.connect(func(_t): _on_do_login_pressed())
	eye_login_btn.pressed.connect(_on_toggle_eye_login)
	do_create_btn.pressed.connect(_on_do_create_pressed)
	eye_create_btn.pressed.connect(_on_toggle_eye_create)
	auto_secret_btn.pressed.connect(_on_auto_secret_pressed)
	forgot_secret_btn.pressed.connect(_on_forgot_secret_pressed)

	# Mode Connecté
	edit_name_btn.pressed.connect(_on_edit_name_clicked)
	save_name_btn.pressed.connect(_on_save_name_clicked)
	cancel_name_btn.pressed.connect(func(): edit_name_box.visible = false)

	eye_profile_btn.pressed.connect(_on_toggle_eye_profile)
	copy_secret_btn.pressed.connect(_on_copy_secret_clicked)
	edit_secret_btn.pressed.connect(_on_edit_secret_clicked)
	save_secret_btn.pressed.connect(_on_save_secret_clicked)
	cancel_secret_btn.pressed.connect(func(): edit_secret_box.visible = false)

	logout_btn.pressed.connect(_on_logout_pressed)
	delete_account_btn.pressed.connect(func(): delete_confirm_box.visible = true)
	confirm_delete_btn.pressed.connect(_on_confirm_delete_pressed)
	cancel_delete_btn.pressed.connect(func(): delete_confirm_box.visible = false)

	# Audio & Vibrations
	sfx_check.toggled.connect(_on_sfx_toggled)
	music_check.toggled.connect(_on_music_toggled)
	vibration_check.toggled.connect(_on_vibration_toggled)
	_setup_color_buttons()

	# Leaderboard
	sort_level_btn.pressed.connect(func(): _set_sort("level"))
	sort_crowns_btn.pressed.connect(func(): _set_sort("crowns"))
	sort_tools_btn.pressed.connect(func(): _set_sort("tools"))
	refresh_btn.pressed.connect(_on_refresh_pressed)

	LeaderboardManager.leaderboard_updated.connect(_update_leaderboard_ui)
	SaveManager.account_updated.connect(_update_account_ui)
	SaveManager.inventory_updated.connect(_update_inventory_ui)

	_set_guest_mode("login")
	_switch_tab(0)

func open() -> void:
	visible = true
	sfx_check.set_pressed_no_signal(SaveManager.sfx_enabled)
	music_check.set_pressed_no_signal(SaveManager.music_enabled)
	vibration_check.set_pressed_no_signal(SaveManager.vibrations_enabled)
	_update_account_ui()
	_update_inventory_ui()
	_update_leaderboard_ui()
	_update_countdown()
	LeaderboardManager.sync_all_async()

func _process(delta: float) -> void:
	if not visible:
		return
	countdown_timer += delta
	if countdown_timer >= 1.0:
		countdown_timer = 0.0
		_update_countdown()

func _update_countdown() -> void:
	var info = TimeService.get_time_until_next_reset()
	countdown_lbl.text = "Reset 10h00 dans %s" % info.get("formatted", "")

func _switch_tab(index: int) -> void:
	AudioManager.play("click")
	if index == 0:
		account_panel.visible = true
		leaderboard_panel.visible = false
		tab_account_btn.add_theme_color_override("font_color", COLOR_GEM_MAIN)
		tab_leaderboard_btn.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
		_update_account_ui()
	else:
		account_panel.visible = false
		leaderboard_panel.visible = true
		tab_leaderboard_btn.add_theme_color_override("font_color", COLOR_GEM_MAIN)
		tab_account_btn.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
		_update_leaderboard_ui()

func _set_guest_mode(mode: String) -> void:
	AudioManager.play("click")
	if mode == "login":
		login_box.visible = true
		create_box.visible = false
		btn_mode_login.add_theme_color_override("font_color", COLOR_GEM_MAIN)
		btn_mode_create.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	else:
		selected_account_to_login = ""
		login_secret_input.placeholder_text = "Identifiant secret..."
		login_box.visible = false
		create_box.visible = true
		btn_mode_create.add_theme_color_override("font_color", COLOR_GEM_MAIN)
		btn_mode_login.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	login_status_lbl.text = ""

func _update_account_ui() -> void:
	if SaveManager.is_logged_in():
		guest_section.visible = false
		user_section.visible = true
		edit_name_box.visible = false
		edit_secret_box.visible = false
		delete_confirm_box.visible = false
		user_status_lbl.text = ""

		current_user_lbl.text = "👤 " + SaveManager.username
		current_user_lbl.add_theme_color_override("font_color", SaveManager.get_custom_color())
		_refresh_secret_label()

		var st_txt = ("  •  🔥 %d" % SaveManager.streak_count) if SaveManager.streak_count > 0 else ""
		stats_lbl.text = "Niveau %d   •   %d 👑   •   %d ⛏️%s" % [
			SaveManager.current_level,
			SaveManager.daily_crowns,
			SaveManager.daily_tools,
			st_txt
		]
		_highlight_selected_color()
	else:
		guest_section.visible = true
		user_section.visible = false
		login_status_lbl.text = ""
		_refresh_saved_accounts_list()

func _refresh_saved_accounts_list() -> void:
	if not saved_accounts_list:
		return
	for c in saved_accounts_list.get_children():
		c.queue_free()

	var accs = SaveManager.get_saved_accounts()
	if accs.is_empty():
		saved_accounts_box.visible = false
		return

	saved_accounts_box.visible = true
	for acc in accs:
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)

		var btn = Button.new()
		var u_name = str(acc.get("username", ""))
		var u_lvl = int(acc.get("current_level", 1))
		var u_col = str(acc.get("custom_color", "cyan"))
		btn.text = "👤  %s  (Niveau %d)" % [u_name, u_lvl]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.add_theme_font_size_override("font_size", 16)
		btn.add_theme_color_override("font_color", SaveManager.get_color_for_name(u_col))
		btn.pressed.connect(func(): _on_saved_account_clicked(u_name))
		row.add_child(btn)

		var del_btn = Button.new()
		del_btn.text = "✕"
		del_btn.tooltip_text = "Retirer ce compte de cet appareil"
		del_btn.custom_minimum_size = Vector2(36, 44)
		del_btn.add_theme_font_size_override("font_size", 14)
		del_btn.add_theme_color_override("font_color", Color(0.8, 0.4, 0.4))
		del_btn.pressed.connect(func(): _on_forget_saved_account_clicked(u_name))
		row.add_child(del_btn)

		saved_accounts_list.add_child(row)

func _on_saved_account_clicked(acc_name: String) -> void:
	AudioManager.play("click")
	selected_account_to_login = acc_name
	_set_guest_mode("login")
	login_secret_input.text = ""
	login_secret_input.placeholder_text = "Identifiant de %s..." % acc_name
	login_secret_input.grab_focus()
	login_status_lbl.text = "🔑 Saisissez l'identifiant secret de %s pour vous connecter" % acc_name
	login_status_lbl.modulate = COLOR_GOLD

func _on_forget_saved_account_clicked(acc_name: String) -> void:
	AudioManager.play("click")
	if selected_account_to_login == acc_name:
		selected_account_to_login = ""
		login_secret_input.placeholder_text = "Identifiant secret..."
	SaveManager.forget_saved_account(acc_name)
	_refresh_saved_accounts_list()
	login_status_lbl.text = "Compte '%s' retiré de cet appareil." % acc_name
	login_status_lbl.modulate = COLOR_GOLD

func _on_forgot_secret_pressed() -> void:
	AudioManager.play("click")
	login_status_lbl.modulate = COLOR_GOLD
	login_status_lbl.text = "💡 Comment retrouver votre compte :\n• Cliquez sur votre compte ci-dessus et saisissez votre identifiant secret.\n• Pour un ancien compte sans identifiant, vous pouvez saisir son pseudo."

func _refresh_secret_label() -> void:
	if show_secret_profile:
		secret_val_lbl.text = SaveManager.secret_id
	else:
		secret_val_lbl.text = "••••••••"

func _update_inventory_ui() -> void:
	inv_gem_lbl.text = "%d" % SaveManager.tools_inventory.get("gem", 0)
	inv_hint_lbl.text = "%d" % SaveManager.tools_inventory.get("hint", 0)
	inv_cross_lbl.text = "%d" % SaveManager.tools_inventory.get("cross", 0)

# ================= ACTIONS DÉCONNECTÉ =================

func _on_toggle_eye_login() -> void:
	show_secret_login = not show_secret_login
	login_secret_input.secret = not show_secret_login

func _on_toggle_eye_create() -> void:
	show_secret_create = not show_secret_create
	create_secret_input.secret = not show_secret_create

func _on_auto_secret_pressed() -> void:
	AudioManager.play("click")
	create_secret_input.text = SaveManager.generate_random_secret()
	create_secret_input.secret = false
	show_secret_create = true

func _on_do_login_pressed() -> void:
	var sec = login_secret_input.text.strip_edges()
	if sec.is_empty():
		if not selected_account_to_login.is_empty():
			login_status_lbl.text = "Veuillez saisir l'identifiant secret de %s" % selected_account_to_login
		else:
			login_status_lbl.text = "Veuillez saisir votre identifiant secret ou votre pseudo"
		login_status_lbl.modulate = COLOR_ERROR
		return

	AudioManager.play("click")
	var res = SaveManager.login_with_secret(sec, selected_account_to_login)
	if res.get("success", false):
		selected_account_to_login = ""
		login_secret_input.text = ""
		login_secret_input.placeholder_text = "Identifiant secret..."
		_update_account_ui()
		user_status_lbl.text = res.get("message", "Connecté")
		user_status_lbl.modulate = COLOR_SUCCESS
	else:
		login_status_lbl.text = res.get("message", "Identifiant introuvable")
		login_status_lbl.modulate = COLOR_ERROR

func _on_do_create_pressed() -> void:
	var name_val = create_name_input.text.strip_edges()
	var sec_val = create_secret_input.text.strip_edges()
	if name_val.is_empty():
		login_status_lbl.text = "Veuillez entrer un nom d'utilisateur"
		login_status_lbl.modulate = COLOR_ERROR
		return
	if sec_val.is_empty():
		login_status_lbl.text = "Veuillez entrer ou générer un identifiant secret"
		login_status_lbl.modulate = COLOR_ERROR
		return

	AudioManager.play("click")
	var res = SaveManager.create_account(name_val, sec_val)
	if res.get("success", false):
		login_status_lbl.text = res.get("message", "Compte créé")
		login_status_lbl.modulate = COLOR_SUCCESS
		create_name_input.text = ""
		create_secret_input.text = ""
	else:
		login_status_lbl.text = res.get("message", "Erreur lors de la création")
		login_status_lbl.modulate = COLOR_ERROR

# ================= ACTIONS CONNECTÉ =================

func _on_edit_name_clicked() -> void:
	AudioManager.play("click")
	edit_name_box.visible = not edit_name_box.visible
	if edit_name_box.visible:
		edit_name_input.text = SaveManager.username
		edit_name_input.grab_focus()

func _on_save_name_clicked() -> void:
	var val = edit_name_input.text.strip_edges()
	AudioManager.play("click")
	var res = SaveManager.update_username(val)
	if res.get("success", false):
		user_status_lbl.text = res.get("message", "")
		user_status_lbl.modulate = COLOR_SUCCESS
		edit_name_box.visible = false
	else:
		user_status_lbl.text = res.get("message", "")
		user_status_lbl.modulate = COLOR_ERROR

func _on_toggle_eye_profile() -> void:
	show_secret_profile = not show_secret_profile
	_refresh_secret_label()

func _on_copy_secret_clicked() -> void:
	AudioManager.play("click")
	DisplayServer.clipboard_set(SaveManager.secret_id)
	user_status_lbl.text = "Identifiant secret copié dans le presse-papier !"
	user_status_lbl.modulate = COLOR_SUCCESS

func _on_edit_secret_clicked() -> void:
	AudioManager.play("click")
	edit_secret_box.visible = not edit_secret_box.visible
	if edit_secret_box.visible:
		edit_secret_input.text = SaveManager.secret_id
		edit_secret_input.grab_focus()

func _on_save_secret_clicked() -> void:
	var val = edit_secret_input.text.strip_edges()
	AudioManager.play("click")
	var res = SaveManager.update_secret_id(val)
	if res.get("success", false):
		user_status_lbl.text = res.get("message", "")
		user_status_lbl.modulate = COLOR_SUCCESS
		edit_secret_box.visible = false
		_refresh_secret_label()
	else:
		user_status_lbl.text = res.get("message", "")
		user_status_lbl.modulate = COLOR_ERROR

func _on_logout_pressed() -> void:
	AudioManager.play("click")
	SaveManager.logout()

func _on_confirm_delete_pressed() -> void:
	AudioManager.play("click")
	var res = SaveManager.delete_account()
	delete_confirm_box.visible = false
	if res.get("success", false):
		login_status_lbl.text = res.get("message", "Compte supprimé")
		login_status_lbl.modulate = COLOR_SUCCESS

# ================= AUDIO & VIBRATIONS =================

func _on_sfx_toggled(val: bool) -> void:
	SaveManager.sfx_enabled = val
	SaveManager.save()

func _on_music_toggled(val: bool) -> void:
	SaveManager.music_enabled = val
	SaveManager.save()

func _on_vibration_toggled(val: bool) -> void:
	SaveManager.set_vibrations_enabled(val)
	if val:
		AudioManager.vibrate(50)

# ================= COULEURS DU PSEUDO =================

func _setup_color_buttons() -> void:
	if not color_buttons_row:
		return
	for c in color_buttons_row.get_children():
		c.queue_free()
	color_btn_map.clear()

	var color_defs = [
		{"key": "cyan", "name": "Cyan", "color": Color("46d7ff")},
		{"key": "gold", "name": "Or", "color": Color("ffcd3c")},
		{"key": "emerald", "name": "Émeraude", "color": Color("50fa7b")},
		{"key": "purple", "name": "Violet", "color": Color("bd93f9")},
		{"key": "ruby", "name": "Rubis", "color": Color("ff5555")},
		{"key": "orange", "name": "Orange", "color": Color("ffb86c")}
	]

	for item in color_defs:
		var btn = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.add_theme_font_size_override("font_size", 13)
		var k = item["key"]
		btn.pressed.connect(func(): _on_color_selected(k))
		color_buttons_row.add_child(btn)
		color_btn_map[k] = {"button": btn, "name": item["name"], "color": item["color"]}

	_highlight_selected_color()

func _on_color_selected(col_key: String) -> void:
	AudioManager.play("click")
	SaveManager.update_custom_color(col_key)
	current_user_lbl.add_theme_color_override("font_color", SaveManager.get_custom_color())
	_highlight_selected_color()
	_update_leaderboard_ui()

func _highlight_selected_color() -> void:
	for k in color_btn_map:
		var data = color_btn_map[k]
		var btn: Button = data["button"]
		var col_name: String = data["name"]
		var col_val: Color = data["color"]
		var is_selected = (k == SaveManager.custom_color)

		btn.text = ("✓ " + col_name) if is_selected else col_name

		var s = StyleBoxFlat.new()
		s.corner_radius_top_left = 6
		s.corner_radius_top_right = 6
		s.corner_radius_bottom_left = 6
		s.corner_radius_bottom_right = 6

		if is_selected:
			s.bg_color = Color(col_val.r * 0.28, col_val.g * 0.28, col_val.b * 0.28, 0.95)
			s.border_color = col_val
			s.set_border_width_all(2)
			btn.add_theme_color_override("font_color", col_val)
			btn.add_theme_color_override("font_hover_color", col_val.lightened(0.2))
			btn.add_theme_color_override("font_pressed_color", col_val)
			btn.add_theme_color_override("font_focus_color", col_val)
		else:
			s.bg_color = Color(0.12, 0.13, 0.18, 0.9)
			s.border_color = Color(0.26, 0.3, 0.4, 0.8)
			s.set_border_width_all(1)
			var dimmed = col_val.lerp(Color(0.7, 0.7, 0.75), 0.35)
			btn.add_theme_color_override("font_color", dimmed)
			btn.add_theme_color_override("font_hover_color", col_val)
			btn.add_theme_color_override("font_pressed_color", dimmed)
			btn.add_theme_color_override("font_focus_color", dimmed)

		var s_hover = s.duplicate()
		if is_selected:
			s_hover.bg_color = Color(col_val.r * 0.36, col_val.g * 0.36, col_val.b * 0.36, 1.0)
		else:
			s_hover.bg_color = Color(0.18, 0.2, 0.28, 1.0)
			s_hover.border_color = col_val.lerp(Color(0.5, 0.5, 0.6), 0.3)

		btn.add_theme_stylebox_override("normal", s)
		btn.add_theme_stylebox_override("hover", s_hover)
		btn.add_theme_stylebox_override("pressed", s_hover)
		btn.add_theme_stylebox_override("focus", s)

# ================= LEADERBOARD =================

func _set_sort(sort_key: String) -> void:
	current_sort = sort_key
	AudioManager.play("click")
	sort_level_btn.add_theme_color_override("font_color", COLOR_GEM_MAIN if sort_key == "level" else COLOR_WHITE)
	sort_crowns_btn.add_theme_color_override("font_color", COLOR_GEM_MAIN if sort_key == "crowns" else COLOR_WHITE)
	sort_tools_btn.add_theme_color_override("font_color", COLOR_GEM_MAIN if sort_key == "tools" else COLOR_WHITE)
	_update_leaderboard_ui()

func _on_refresh_pressed() -> void:
	AudioManager.play("click")
	LeaderboardManager.sync_all_async()

func _update_leaderboard_ui() -> void:
	for child in leaderboard_list.get_children():
		child.queue_free()

	var ranked = LeaderboardManager.get_ranked_list(current_sort)

	# Bannière explicative des couronnes
	var info_box = PanelContainer.new()
	var info_style = StyleBoxFlat.new()
	info_style.bg_color = Color(0.12, 0.16, 0.24, 0.9)
	info_style.corner_radius_top_left = 10
	info_style.corner_radius_top_right = 10
	info_style.corner_radius_bottom_left = 10
	info_style.corner_radius_bottom_right = 10
	info_style.content_margin_left = 14
	info_style.content_margin_right = 14
	info_style.content_margin_top = 10
	info_style.content_margin_bottom = 10
	info_box.add_theme_stylebox_override("panel", info_style)
	var info_lbl = Label.new()
	info_lbl.text = "👑 Le #1 en outils récoltés dans la journée (⛏️) détient la couronne. Si vous le dépassez, vous lui prenez la couronne ! À 10h00, le vainqueur remporte +1 couronne permanente."
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.add_theme_font_size_override("font_size", 18)
	info_lbl.add_theme_color_override("font_color", Color("ffd700"))
	info_box.add_child(info_lbl)
	leaderboard_list.add_child(info_box)

	if ranked.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = "Chargement..."
		empty_lbl.add_theme_font_size_override("font_size", 22)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		leaderboard_list.add_child(empty_lbl)
		return

	var daily_king_username = LeaderboardManager.get_top_player()

	for i in range(ranked.size()):
		var item = ranked[i]
		var rank = i + 1
		var uname = item.get("username", "Anonyme")
		var crowns = item.get("crowns", 0)
		var streak = item.get("streak", 0)
		var col_key = item.get("color", "cyan")
		var is_me = item.get("is_me", false)

		var row_btn = Button.new()
		row_btn.custom_minimum_size = Vector2(0, 66)
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		var row_style = StyleBoxFlat.new()
		row_style.content_margin_left = 16
		row_style.content_margin_right = 16
		row_style.content_margin_top = 10
		row_style.content_margin_bottom = 10
		row_style.corner_radius_top_left = 10
		row_style.corner_radius_top_right = 10
		row_style.corner_radius_bottom_left = 10
		row_style.corner_radius_bottom_right = 10

		if is_me:
			row_style.bg_color = Color(0.12, 0.22, 0.32, 1.0)
			row_style.border_color = SaveManager.get_custom_color()
			row_style.border_width_left = 2
			row_style.border_width_top = 2
			row_style.border_width_right = 2
			row_style.border_width_bottom = 2
		else:
			row_style.bg_color = Color(0.12, 0.12, 0.16, 0.9) if (i % 2 == 0) else Color(0.09, 0.09, 0.12, 0.9)
			row_style.border_color = Color(0.2, 0.2, 0.26, 0.6)
			row_style.border_width_left = 1
			row_style.border_width_top = 1
			row_style.border_width_right = 1
			row_style.border_width_bottom = 1

		row_btn.add_theme_stylebox_override("normal", row_style)
		var hover_style = row_style.duplicate()
		hover_style.bg_color = Color(0.18, 0.24, 0.34, 1.0)
		row_btn.add_theme_stylebox_override("hover", hover_style)
		row_btn.add_theme_stylebox_override("pressed", hover_style)

		var hbox = HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hbox.add_theme_constant_override("separation", 12)

		var rank_lbl = Label.new()
		rank_lbl.custom_minimum_size = Vector2(46, 0)
		rank_lbl.text = "#%d" % rank
		rank_lbl.add_theme_font_size_override("font_size", 24)
		rank_lbl.add_theme_color_override("font_color", COLOR_GOLD if rank <= 3 else Color(0.8, 0.8, 0.8))
		hbox.add_child(rank_lbl)

		var name_lbl = Label.new()
		name_lbl.text = uname + (" (Moi)" if is_me else "")
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 22)
		name_lbl.add_theme_color_override("font_color", SaveManager.get_color_for_name(col_key))
		hbox.add_child(name_lbl)

		var is_daily_king = (not daily_king_username.is_empty() and uname.to_upper() == daily_king_username.to_upper())
		if is_daily_king:
			var king_lbl = Label.new()
			king_lbl.text = "👑 Roi du Jour"
			king_lbl.add_theme_font_size_override("font_size", 20)
			king_lbl.add_theme_color_override("font_color", COLOR_GOLD)
			hbox.add_child(king_lbl)

		if crowns > 0:
			var cr_lbl = Label.new()
			cr_lbl.text = "👑 %d" % crowns
			cr_lbl.add_theme_font_size_override("font_size", 22)
			cr_lbl.add_theme_color_override("font_color", COLOR_GOLD)
			hbox.add_child(cr_lbl)

		if streak > 0:
			var st_lbl = Label.new()
			st_lbl.text = "🔥 %dj" % streak
			st_lbl.add_theme_font_size_override("font_size", 22)
			st_lbl.add_theme_color_override("font_color", Color("ffb86c"))
			hbox.add_child(st_lbl)

		var view_lbl = Label.new()
		view_lbl.text = "Profil ›"
		view_lbl.add_theme_font_size_override("font_size", 18)
		view_lbl.add_theme_color_override("font_color", Color(0.55, 0.7, 0.9))
		hbox.add_child(view_lbl)

		row_btn.add_child(hbox)

		var it = item
		var rk = rank
		row_btn.pressed.connect(func():
			AudioManager.play("click")
			if player_profile_modal:
				player_profile_modal.open(it, rk)
		)

		leaderboard_list.add_child(row_btn)

func _on_close_pressed() -> void:
	AudioManager.play("click")
	visible = false
	closed.emit()
