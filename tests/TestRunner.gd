# res://tests/TestRunner.gd
extends Control

func _ready() -> void:
	print("--- DÉBUT DE LA SUITE DE TESTS D'INTÉGRATION GEMDOKU GODOT 4 ---")
	var backup_data = SaveManager.to_dict()
	test_puzzle_generation()
	test_save_and_hmac()
	test_time_service()
	test_defeat_malus()
	test_board_simulation()
	test_account_switching_and_ui()
	test_rules_ui()
	test_v1_features()
	test_crown_streak_and_offline()
	test_v4_aide_inventory_monotonicity()
	
	# Restaurer l'état exact du joueur après les tests
	SaveManager._apply_loaded_data(backup_data)
	SaveManager.save()
	
	print("--- TOUS LES TESTS SONT PASSÉS AVEC SUCCÈS (100%) ! ---")
	get_tree().quit(0)

func test_puzzle_generation() -> void:
	print("[1/5] Test du PuzzleGenerator (Procédural, Motifs & Grandes Grilles)...")
	for lvl in [1, 3, 5, 6, 9, 10]:
		var cfg = PuzzleGenerator.get_level_config(lvl)
		var p = PuzzleGenerator.create_puzzle(cfg["size"], cfg["diff"], cfg.get("pattern", "standard"))
		assert(p.has("regions") and p.has("solution"), "Le puzzle doit avoir regions et solution")
		assert(p["regions"].size() == cfg["size"], "La taille des régions doit correspondre")
		assert(p["solution"].size() == cfg["size"], "La taille de la solution doit correspondre")
		
		# Vérifier 1 gemme par ligne et 1 gemme par colonne
		var col_counts = []
		for i in range(cfg["size"]): col_counts.append(0)
		for r in range(cfg["size"]):
			var row_sum = 0
			for c in range(cfg["size"]):
				if p["solution"][r][c] == 1:
					row_sum += 1
					col_counts[c] += 1
			assert(row_sum == 1, "Chaque ligne doit contenir exactement 1 gemme")
		for c in range(cfg["size"]):
			assert(col_counts[c] == 1, "Chaque colonne doit contenir exactement 1 gemme")

		# Vérifier aucune gemme ne se touche (y compris en diagonale)
		for r in range(cfg["size"]):
			for c in range(cfg["size"]):
				if p["solution"][r][c] == 1:
					for dr in [-1, 0, 1]:
						for dc in [-1, 0, 1]:
							if dr == 0 and dc == 0: continue
							var nr = r + dr
							var nc = c + dc
							if nr >= 0 and nr < cfg["size"] and nc >= 0 and nc < cfg["size"]:
								assert(p["solution"][nr][nc] == 0, "Aucune gemme ne doit toucher une autre en diagonale ou adjacent")

		# Vérifier les tailles des régions (zones stylées >= 1 permises, aucun monstre démesuré)
		var reg_counts = {}
		for r in range(cfg["size"]):
			for c in range(cfg["size"]):
				var reg = p["regions"][r][c]
				reg_counts[reg] = reg_counts.get(reg, 0) + 1
		var max_allowed = int(cfg["size"] * cfg["size"] * 0.45)
		for reg in reg_counts:
			assert(reg_counts[reg] >= 2, "Chaque région doit comporter au moins 2 cases (aucune case isolée de taille 1)")
			assert(reg_counts[reg] <= max_allowed, "Aucune région ne doit être un monstre absorbant plus de 45% de la grille")

		print("  -> Niveau %d (%dx%d - %s - Motif: %s) : OK (Régions équilibrées & diversifiées)" % [lvl, cfg["size"], cfg["size"], cfg["diff"], cfg.get("pattern", "standard")])

func test_save_and_hmac() -> void:
	print("[2/4] Test du SaveManager & Signature HMAC-SHA256...")
	var test_data = {
		"account_id": "TEST_ID",
		"username": "Testeur",
		"current_level": 5,
		"max_level_reached": 5,
		"total_levels_cleared": 4,
		"daily_tools": 0,
		"daily_crowns": 1,
		"tools_inventory": {"gem": 3, "hint": 5, "cross": 5},
		"last_reset_period": TimeService.get_current_period_id(),
		"last_crowned_period": "",
		"last_save_timestamp": Time.get_unix_time_from_system(),
		"music_enabled": true,
		"sfx_enabled": true,
		"online_cache": [],
		"accounts": {}
	}
	var norm = SaveManager._normalize_data(test_data)
	var json_str = JSON.stringify(norm)
	var sig = SaveManager.compute_hmac(json_str)
	assert(not sig.is_empty(), "Signature HMAC ne doit pas être vide")
	assert(SaveManager.compute_hmac(json_str) == sig, "HMAC doit être reproductible")
	print("  -> Validation cryptographique HMAC-SHA256 : OK")

func test_time_service() -> void:
	print("[3/4] Test du TimeService (Cycle 10h00)...")
	var period = TimeService.get_current_period_id()
	assert(period.ends_with("-10h"), "L'identifiant de période doit se terminer par -10h")
	var time_info = TimeService.get_time_until_next_reset()
	assert(time_info.has("formatted"), "Le temps doit comporter un décompte formaté")
	print("  -> Période active : %s | Compte à rebours : %s" % [period, time_info["formatted"]])

func test_board_simulation() -> void:
	print("[4/4] Test du Plateau, Interactions & Aides...")
	var board_scene = preload("res://scenes/Board.tscn")
	var board = board_scene.instantiate() as Board
	add_child(board)
	
	var cfg = PuzzleGenerator.get_level_config(1)
	var puzzle = PuzzleGenerator.create_puzzle(cfg["size"], cfg["diff"])
	board.load_puzzle(cfg["size"], cfg["diff"], puzzle)
	
	assert(board.cells.size() == 5, "La grille doit avoir 5 lignes")
	assert(board.lives == 3, "La grille doit débuter avec 3 vies/pioches")
	assert(board.game_state == "PLAYING", "L'état de jeu doit être PLAYING")
	
	# Test clic simple : croix <-> vide
	var c0 = board.cells[0][0] as Cell
	board._on_cell_clicked(c0, false)
	assert(c0.state == Cell.State.CROSS, "Cellule doit être en croix")
	board._on_cell_clicked(c0, false)
	assert(c0.state == Cell.State.EMPTY, "Cellule doit être vide")
	
	# Test mouse release resets drag
	c0.cell_released.emit(c0)
	assert(board.drag_action == -1, "Le relâchement de souris doit annuler le drag")
	
	# Test Aide 3 (Auto-Croix)
	var prev_c = SaveManager.tools_inventory.get("cross", 0)
	var ok_cross = board.use_crosses_hint()
	if prev_c > 0:
		assert(ok_cross, "Aide auto-croix réussie")
	
	# Test Aide 1 (Gemme)
	var prev_g = SaveManager.tools_inventory.get("gem", 0)
	var ok_gem = board.use_gem_hint()
	if prev_g > 0:
		assert(ok_gem, "Aide gemme réussie")
		assert(SaveManager.tools_inventory["gem"] == prev_g - 1, "Le stock de gemmes doit diminuer de 1 après utilisation")
		assert(SaveManager.pending_cloud_sync, "pending_cloud_sync doit être actif après consommation")
	
	# Simulation victoire
	var sol = puzzle["solution"]
	for r in range(5):
		for c in range(5):
			if sol[r][c] == 1:
				board._place_gem_at(board.cells[r][c])
				
	assert(board.game_state == "VICTORY", "La grille doit atteindre VICTORY")
	print("  -> Plateau de jeu, aides & victoire : OK")
	board.queue_free()

func test_account_switching_and_ui() -> void:
	print("[5/5] Test du changement de compte & Textes UI (Niveau)...")
	
	# Créer un compte JoueurA et le monter au niveau 10
	SaveManager.login("JoueurA")
	SaveManager.current_level = 10
	SaveManager.max_level_reached = 10
	SaveManager._save_active_to_accounts()
	SaveManager.save()
	assert(SaveManager.current_level == 10, "JoueurA doit être niveau 10")
	
	# Capturer l'émission du signal account_switched
	var switched = {"account": "", "level": -1}
	var on_switched = func(acc: String, lvl: int):
		switched["account"] = acc
		switched["level"] = lvl
	SaveManager.account_switched.connect(on_switched)
	
	# Créer un nouveau compte JoueurB
	SaveManager.login("JoueurB")
	assert(SaveManager.current_level == 1, "Le nouveau compte JoueurB doit être niveau 1")
	assert(SaveManager.max_level_reached == 1, "Le max du nouveau compte JoueurB doit être 1")
	assert(switched["account"] == "JoueurB", "Le signal doit émettre le pseudo JoueurB")
	assert(switched["level"] == 1, "Le signal doit émettre le niveau 1")
	
	# Reconnecter JoueurA
	SaveManager.login("JoueurA")
	assert(SaveManager.current_level == 10, "JoueurA doit retrouver son niveau 10")
	assert(switched["account"] == "JoueurA", "Le signal doit émettre JoueurA")
	assert(switched["level"] == 10, "Le signal doit émettre le niveau 10")
	
	SaveManager.account_switched.disconnect(on_switched)
	
	# Vérification du HUD : "Niveau %d" et pas de "Niveau max"
	var hud_scene = preload("res://scenes/HUD.tscn")
	var hud_inst = hud_scene.instantiate() as HUD
	add_child(hud_inst)
	hud_inst.set_level_info(10)
	assert(hud_inst.level_label.text == "Niveau 10", "Le HUD doit afficher 'Niveau 10'")
	assert(not "max" in hud_inst.level_label.text.to_lower(), "Le HUD ne doit pas afficher 'max'")
	hud_inst.queue_free()
	
	# Vérification du SettingsModal : stats_lbl contient 'Niveau 10' et pas 'Niveau max'
	var modal_scene = preload("res://scenes/SettingsModal.tscn")
	var modal_inst = modal_scene.instantiate() as SettingsModal
	add_child(modal_inst)
	modal_inst.open()
	assert("Niveau 10" in modal_inst.stats_lbl.text, "Le modal doit afficher 'Niveau 10'")
	assert(not "max" in modal_inst.stats_lbl.text.to_lower(), "Le modal ne doit pas afficher 'max'")

	# Test Déconnexion & Reconnexion sécurisée par identifiant secret
	var active_secret = SaveManager.secret_id
	SaveManager.logout()
	assert(SaveManager.is_logged_in() == false, "Après logout, le joueur doit être déconnecté")
	assert(SaveManager.username == "", "Le nom d'utilisateur doit être vide")
	
	modal_inst._update_account_ui()
	assert(modal_inst.saved_accounts_box.visible == true, "La boîte des comptes enregistrés doit être visible")
	var saved_accs = SaveManager.get_saved_accounts()
	assert(saved_accs.size() >= 1, "Il doit y avoir au moins un compte enregistré")

	# Tentative avec mauvais secret -> Échec
	var wrong_login = SaveManager.login_with_secret("MAUVAIS_SECRET_12345", "JoueurA")
	assert(wrong_login["success"] == false, "Connexion avec mauvais identifiant doit échouer")
	assert(SaveManager.is_logged_in() == false, "Le joueur ne doit pas être connecté avec un mauvais secret")

	# Tentative avec bon secret -> Succès & Restauration du niveau 10
	var good_login = SaveManager.login_with_secret(active_secret, "JoueurA")
	assert(good_login["success"] == true, "Connexion avec bon identifiant doit réussir")
	assert(SaveManager.is_logged_in() == true, "Le joueur doit être connecté")
	assert(SaveManager.username == "JoueurA", "Le joueur doit être JoueurA")
	assert(SaveManager.current_level == 10, "Le niveau 10 doit être restauré")

	modal_inst.queue_free()
	print("  -> Changement de compte, niveau réinitialisé, affichage 'Niveau' & reconnexion sécurisée par secret : OK")

func test_defeat_malus() -> void:
	print("[4/7] Test du Malus de défaite (-3 outils)...")
	SaveManager.daily_tools = 5
	var lost = SaveManager.record_defeat()
	assert(lost == 3, "Doit perdre 3 outils sur une défaite")
	assert(SaveManager.daily_tools == 2, "Il doit rester 2 outils (5 - 3)")
	
	lost = SaveManager.record_defeat()
	assert(lost == 2, "Doit perdre le reste des outils (2)")
	assert(SaveManager.daily_tools == 0, "Les outils ne doivent pas être négatifs (min 0)")
	print("  -> Malus de défaite (-3 outils avec clamp à 0) : OK")

func test_rules_ui() -> void:
	print("[7/7] Test du Bandeau, Modal des 3 Règles & Partie d'Exemple Guidée (Tutoriel)...")
	var banner_scene = preload("res://scenes/RulesBanner.tscn")
	var banner_inst = banner_scene.instantiate()
	add_child(banner_inst)
	assert(banner_inst != null, "RulesBanner doit être instancié")
	assert(banner_inst.get_node("%MiniGrid") != null, "MiniRulesGrid 3x3 doit être présent dans le bandeau")
	banner_inst.queue_free()

	# Test du Modal des Règles et bouton Lancer l'exemple guidé
	var rules_modal_scene = preload("res://scenes/RulesModal.tscn")
	var rules_modal_inst = rules_modal_scene.instantiate()
	add_child(rules_modal_inst)
	assert(rules_modal_inst != null, "RulesModal doit être instancié")
	assert(rules_modal_inst.get_node("%TutorialBtn") != null, "Le bouton Tutoriel doit exister dans RulesModal")
	rules_modal_inst.open()
	assert(rules_modal_inst.visible == true, "RulesModal doit être visible à l'ouverture")
	
	var test_state = {"tutorial_fired": false}
	rules_modal_inst.start_tutorial_requested.connect(func(): test_state["tutorial_fired"] = true)
	rules_modal_inst._on_tutorial_pressed()
	assert(test_state["tutorial_fired"], "Cliquer sur le bouton tutoriel doit émettre start_tutorial_requested")
	assert(rules_modal_inst.visible == false, "RulesModal doit se fermer après avoir cliqué sur lancer le tutoriel")
	rules_modal_inst.queue_free()

	# Test de la partie d'exemple guidée pas-à-pas (5 étapes)
	var board_scene = preload("res://scenes/Board.tscn")
	var board_inst = board_scene.instantiate() as Board
	add_child(board_inst)

	var guide_scene = preload("res://scenes/TutorialGuide.tscn")
	var guide_inst = guide_scene.instantiate()
	add_child(guide_inst)

	guide_inst.start(board_inst)
	assert(board_inst.is_tutorial == true, "Le plateau doit être en mode tutoriel")
	assert(board_inst.grid_size == 4, "La grille d'apprentissage doit être de taille 4x4")
	assert(guide_inst.current_step == 1, "Le tutoriel doit débuter à l'Étape 1")
	assert(board_inst.cells[0][1].is_hinted == true, "La cellule (0, 1) doit être surlignée à l'étape 1")

	# Étape 1 : Poser la 1ère gemme en (0, 1)
	board_inst._place_gem_at(board_inst.cells[0][1])
	assert(board_inst.cells[0][1].state == Cell.State.GEM, "La gemme doit être posée en (0, 1)")
	assert(guide_inst.current_step == 2, "Doit être passé à l'Étape 2 (Règle 2)")

	# Étape 2 : Poser les croix sur ligne 0 et col 1
	var step2_cells = [Vector2i(0, 0), Vector2i(0, 2), Vector2i(0, 3), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]
	for p in step2_cells:
		board_inst.cells[p.x][p.y].set_state(Cell.State.CROSS)
	assert(guide_inst.current_step == 3, "Doit être passé à l'Étape 3 (Règle 3)")

	# Étape 3 : Poser les croix en diagonale de (0, 1)
	board_inst.cells[1][0].set_state(Cell.State.CROSS)
	board_inst.cells[1][2].set_state(Cell.State.CROSS)
	assert(guide_inst.current_step == 4, "Doit être passé à l'Étape 4 (Déduction)")

	# Étape 4 : Déduction 2ème gemme en (1, 3)
	board_inst._place_gem_at(board_inst.cells[1][3])
	assert(board_inst.cells[1][3].state == Cell.State.GEM, "La gemme (1, 3) doit être posée")
	assert(guide_inst.current_step == 5, "Doit être passé à l'Étape 5 (Complétion)")

	# Étape 5 : Poser les deux dernières gemmes en (2, 0) et (3, 2)
	board_inst._place_gem_at(board_inst.cells[2][0])
	board_inst._place_gem_at(board_inst.cells[3][2])
	assert(guide_inst.victory_modal.visible == true, "Le modal de victoire du tutoriel doit s'afficher")

	# Quitter le tutoriel
	guide_inst._on_play_now_pressed()
	assert(guide_inst.is_active == false, "Le tutoriel doit être inactif après sortie")
	assert(board_inst.is_tutorial == false, "Le plateau ne doit plus être en mode tutoriel")

	# Test d'intégration directe avec la scène Main.tscn
	var main_scene = preload("res://scenes/Main.tscn")
	var main_inst = main_scene.instantiate()
	add_child(main_inst)
	assert(main_inst != null, "Main.tscn doit être instanciable")
	assert(main_inst.tutorial_guide != null, "TutorialGuide doit être présent dans Main")
	
	main_inst._on_start_tutorial_requested()
	assert(main_inst.is_tutorial_mode == true, "Main doit être en mode tutoriel")
	assert(main_inst.rules_banner.visible == false, "RulesBanner doit être masqué pendant le tutoriel")
	assert(main_inst.aides_toolbar.visible == false, "AidesToolbar doit être masquée pendant le tutoriel")
	assert(main_inst.hud.level_label.text == "🎓 Tutoriel", "Le HUD doit afficher Tutoriel")

	main_inst._on_tutorial_exited()
	assert(main_inst.is_tutorial_mode == false, "Main ne doit plus être en mode tutoriel")
	assert(main_inst.rules_banner.visible == true, "RulesBanner doit être réaffiché")
	assert(main_inst.aides_toolbar.visible == true, "AidesToolbar doit être réaffichée")
	main_inst.queue_free()

	board_inst.queue_free()
	guide_inst.queue_free()
	print("  -> Bandeau des 3 règles, aperçu 3x3, bouton, Main.tscn & tutoriel guidé 5 étapes : OK")

func test_v1_features() -> void:
	print("[8/8] Test des 6 fonctionnalités V1 (Vibrations, Confettis, Streak, Bilan Reset, Offline Queue, Couleurs & Profil)...")
	
	# 1. Vibrations haptiques
	SaveManager.set_vibrations_enabled(false)
	assert(SaveManager.vibrations_enabled == false, "Vibrations doivent être désactivables")
	SaveManager.set_vibrations_enabled(true)
	assert(SaveManager.vibrations_enabled == true, "Vibrations doivent être activables")
	
	# 2. Couleurs de pseudo et Dreamlo
	SaveManager.update_custom_color("emerald")
	assert(SaveManager.custom_color == "emerald", "Couleur doit être mise à jour en emerald")
	var encoded = SaveManager.encode_dreamlo_text(3, {"gem": 4, "hint": 5, "cross": 6}, "a1b2c3d4e5f60718", "2026-10-11-10h", 7, "emerald")
	var decoded = SaveManager.decode_dreamlo_text(encoded)
	assert(decoded["crowns"] == 3, "Couronnes décodées correctement")
	assert(decoded["streak"] == 7, "Série décodée correctement")
	assert(decoded["color"] == "emerald", "Couleur décodée correctement")

	# Test de protection : Un fetch Dreamlo contenant l'ancienne couleur 'cyan' ne doit pas écraser 'emerald'
	var mock_body = JSON.stringify({
		"dreamlo": {
			"leaderboard": {
				"entry": [
					{
						"name": SaveManager.username,
						"score": str(SaveManager.current_level),
						"seconds": "3",
						"text": "1_8_11_11_3e8cdb7ba0716a2b_2026-10-11-10h_0_cyan"
					}
				]
			}
		}
	}).to_utf8_buffer()
	LeaderboardManager._on_receive_completed(0, 200, PackedStringArray(), mock_body)
	assert(SaveManager.custom_color == "emerald", "La couleur locale ne doit JAMAIS être écrasée par un retour réseau Dreamlo")
	
	# 3. Série quotidienne (Streak) & File hors-ligne (Queue)
	SaveManager.streak_count = 2
	SaveManager.last_streak_period = TimeService.get_previous_period_id()
	SaveManager.pending_cloud_sync = false
	SaveManager.record_victory(3)
	assert(SaveManager.streak_count == 3, "La victoire consécutive doit incrémenter la série (2 -> 3)")
	assert(SaveManager.pending_cloud_sync == true, "La victoire doit marquer la file d'attente hors-ligne")
	
	# Victoire le même jour : ne doit pas ré-incrémenter la série
	SaveManager.record_victory(3)
	assert(SaveManager.streak_count == 3, "Deux victoires dans le même cycle ne doivent pas incrémenter la série deux fois")
	
	# 4. Bilan du reset modal
	var reset_modal_scene = preload("res://scenes/ResetModal.tscn")
	var reset_inst = reset_modal_scene.instantiate()
	add_child(reset_inst)
	assert(reset_inst != null, "ResetModal doit être instanciable")
	var mock_summary = {
		"rank": 1,
		"top_player": "Testeur",
		"crowned": true,
		"gem_gain": 5,
		"hint_gain": 5,
		"cross_gain": 5,
		"streak": 3,
		"message": "Reset 10h00 ! 👑 VOUS ÊTES #1 !"
	}
	reset_inst.open(mock_summary)
	assert(reset_inst.visible == true, "ResetModal doit être visible après open")
	reset_inst._on_claim_pressed()
	assert(reset_inst.visible == false, "ResetModal doit être masqué après claim")
	reset_inst.queue_free()
	
	# 5. Confettis & EndModal
	var end_modal_scene = preload("res://scenes/EndModal.tscn")
	var end_inst = end_modal_scene.instantiate()
	add_child(end_inst)
	assert(end_inst != null, "EndModal doit être instanciable")
	end_inst.show_victory(3)
	assert(end_inst.visible == true, "EndModal doit être visible en victoire")
	assert(end_inst.get_node("%ConfettiParticles") != null, "ConfettiParticles doit être présent")
	assert(end_inst.get_node("%StreakLbl").visible == true, "StreakLbl doit afficher la série en victoire")
	end_inst._on_action_pressed()
	end_inst.queue_free()
	
	# 6. Profil Joueur Social Modal
	var profile_modal_scene = preload("res://scenes/PlayerProfileModal.tscn")
	var profile_inst = profile_modal_scene.instantiate()
	add_child(profile_inst)
	assert(profile_inst != null, "PlayerProfileModal doit être instanciable")
	var mock_player = {
		"username": "Champion",
		"level": 12,
		"crowns": 4,
		"daily_tools": 15,
		"streak": 5,
		"color": "gold",
		"is_me": false
	}
	profile_inst._on_close_pressed()
	profile_inst.free()

	# 7. UI Paramètres et Choix de Couleur
	var settings_modal_scene = preload("res://scenes/SettingsModal.tscn")
	var settings_inst = settings_modal_scene.instantiate()
	add_child(settings_inst)
	settings_inst.open()
	settings_inst._on_color_selected("gold")
	assert(SaveManager.custom_color == "gold", "La couleur doit être passée à gold")
	assert(settings_inst.color_btn_map["gold"]["button"].text == "✓ Or", "Le bouton Or doit avoir le checkmark ✓")
	assert(settings_inst.color_btn_map["cyan"]["button"].text == "Cyan", "Le bouton Cyan ne doit plus avoir de checkmark")
	settings_inst._on_color_selected("purple")
	assert(SaveManager.custom_color == "purple", "La couleur doit être passée à purple")
	assert(settings_inst.color_btn_map["purple"]["button"].text == "✓ Violet", "Le bouton Violet doit avoir le checkmark ✓")
	assert(settings_inst.color_btn_map["gold"]["button"].text == "Or", "Le bouton Or ne doit plus avoir de checkmark")
	settings_inst._on_close_pressed()
	# 8. Test Nouveau Compte Guest & Template propre (Aucun compte LéandreB par défaut)
	var template_file = FileAccess.open("res://save_template.json", FileAccess.READ)
	assert(template_file != null, "save_template.json doit exister")
	var template_json = JSON.parse_string(template_file.get_as_text())
	template_file.close()
	var t_data = template_json.get("data", {})
	assert(t_data.get("username", "") != "LéandreB", "Le template ne doit JAMAIS contenir LéandreB")
	assert(t_data.get("username", "").is_empty(), "Le template doit avoir un username vide (compte invité)")

	# 9. Test Récompense Victoire (Pioches garanties + drop d'aide probabiliste)
	var loot = SaveManager.record_victory(3)
	assert(loot.has("tools_harvested"), "Le bilan de victoire doit contenir tools_harvested")
	assert(loot["tools_harvested"] == 3, "tools_harvested doit correspondre au nombre de pioches")
	assert(loot.has("won_aide"), "Le bilan doit contenir le champ won_aide (string)")
	if not loot["won_aide"].is_empty():
		assert(loot["won_aide"] in ["gem", "hint", "cross"], "L'aide gagnée doit être un type valide")

	# Test Stock d'aides illimité (aucune limite de 10)
	SaveManager.tools_inventory["gem"] = 42
	var enc = SaveManager.encode_dreamlo_text(1, SaveManager.tools_inventory, "", "", 1, "cyan")
	var dec = SaveManager.decode_dreamlo_text(enc)
	assert(dec["gem"] == 42, "Le stock de gemmes ne doit pas être bridé à 10 (reçu: %d)" % dec["gem"])

	# 10. Test Permissions Mobile dans export_presets.cfg
	var cfg_file = FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	assert(cfg_file != null, "export_presets.cfg doit être présent")
	var cfg_text = cfg_file.get_as_text()
	cfg_file.close()
	assert("android.permission.INTERNET" in cfg_text, "export_presets doit contenir android.permission.INTERNET")
	assert("android.permission.VIBRATE" in cfg_text, "export_presets doit contenir android.permission.VIBRATE")

	print("  -> Vibrations, Confettis, Streak, Bilan Reset, File hors-ligne, Couleurs, Boutons UI, Profil, Loot Aides & Permissions : TOUT EST VALIDÉ (100%) !")

func test_crown_streak_and_offline() -> void:
	print("[9/9] Test Approfondi Couronne sur Outils, Série (Streak) & Mode Hors-ligne...")
	
	# 1. Test Attribution de la Couronne basée sur les OUTILS (et non le niveau)
	LeaderboardManager.is_syncing = false
	SaveManager.username = "JoueurOutils"
	SaveManager.current_level = 2
	SaveManager.daily_tools = 50
	SaveManager.daily_crowns = 0
	SaveManager.last_reset_period = "2026-10-11-10h" # Période précédente
	SaveManager.last_crowned_period = ""
	
	# Simulation du leaderboard avec un joueur de haut niveau (Niveau 15) mais seulement 10 outils
	LeaderboardManager.online_scores = [
		{
			"username": "HautNiveau",
			"level": 15,
			"daily_tools": 10,
			"crowns": 2,
			"streak": 1,
			"color": "cyan",
			"secret_hash": "abc",
			"version": "v2",
			"inventory": {"gem": 3, "hint": 5, "cross": 5},
			"last_crowned_period": "",
			"last_reset_period": "2026-10-11-10h"
		},
		{
			"username": "JoueurOutils",
			"level": 2,
			"daily_tools": 50,
			"crowns": 0,
			"streak": 1,
			"color": "gold",
			"secret_hash": "def",
			"version": "v2",
			"inventory": {"gem": 3, "hint": 5, "cross": 5},
			"last_crowned_period": "",
			"last_reset_period": "2026-10-11-10h"
		}
	]
	
	# Le Roi du Jour doit être JoueurOutils (#1 des outils avec 50 outils), et NON HautNiveau !
	var top_king = LeaderboardManager.get_top_player()
	assert(top_king == "JoueurOutils", "Le Roi du Jour doit être le joueur avec le plus d'outils (reçu: %s)" % top_king)
	
	var tools_rank = LeaderboardManager.get_player_rank("tools")
	assert(tools_rank == 1, "JoueurOutils doit être #1 au classement des outils")
	
	# Test du reset quotidien : JoueurOutils doit remporter la couronne !
	var res_reset = SaveManager.check_daily_reset(tools_rank, top_king)
	assert(res_reset["reset"] == true, "Le reset quotidien doit s'exécuter")
	assert(res_reset["summary"]["crowned"] == true, "JoueurOutils doit remporter la couronne du jour !")
	assert(SaveManager.daily_crowns == 1, "Le total de couronnes doit être incrémenté à 1")
	assert(SaveManager.daily_tools == 0, "Les outils du jour doivent être réinitialisés à 0 pour le nouveau cycle")
	
	# 2. Test Robustesse de la Série (Streak / Flammes 🔥)
	SaveManager.streak_count = 5
	SaveManager.last_streak_period = "" # Cas d'un compte nouvellement synchronisé sans période locale
	SaveManager.record_victory(4)
	assert(SaveManager.streak_count == 6, "La série importée sans période locale doit continuer (5 -> 6, non réinitialisée)")
	
	# Victoire le même jour : pas de double incrément
	SaveManager.record_victory(4)
	assert(SaveManager.streak_count == 6, "La série ne doit pas être incrémentée deux fois dans la même journée")
	
	# Si le joueur manque une journée entière (période sautée)
	LeaderboardManager.is_syncing = false
	SaveManager.last_streak_period = "2026-10-01-10h" # Date ancienne
	SaveManager.last_reset_period = "2026-10-01-10h"
	SaveManager.check_daily_reset(2, "Autre")
	assert(SaveManager.streak_count == 0, "Une journée manquée doit réinitialiser la série à 0")
	
	# 3. Test Multi-appareils & Vérouillage des Flammes (Streak Anti-Exploit)
	# Simulation : Joueur a déjà joué aujourd'hui sur son téléphone (Streak = 5, période courante)
	var cur_p = TimeService.get_current_period_id()
	SaveManager.username = "JoueurMulti"
	SaveManager.streak_count = 5
	SaveManager.last_streak_period = cur_p
	SaveManager.last_reset_period = cur_p
	SaveManager.daily_tools = 21
	SaveManager.pending_cloud_sync = false
	
	# Simulation : Le joueur change d'appareil (PC) et gagne une partie
	SaveManager.record_victory(3)
	assert(SaveManager.streak_count == 5, "Sur un autre appareil le même jour, la série NE DOIT PAS être incrémentée (5 -> 5)")
	assert(SaveManager.daily_tools == 24, "Les outils doivent être cumulés correctement (21 + 3 = 24)")

	# Simulation : Synchronisation Cloud vers PC avec le protocole v3
	var encoded_v3 = SaveManager.encode_dreamlo_text(2, {"gem": 6, "hint": 10, "cross": 8}, "hash123", cur_p, 5, "gold", cur_p, cur_p)
	var decoded_v3 = SaveManager.decode_dreamlo_text(encoded_v3)
	assert(decoded_v3["streak"] == 5, "Série v3 décodée")
	assert(decoded_v3["last_streak_period"] == cur_p, "last_streak_period v3 décodée")
	assert(decoded_v3["last_reset_period"] == cur_p, "last_reset_period v3 décodée")

	# Simulation : Tentative de reset sur le 2ème appareil alors que le cloud a déjà fait le reset aujourd'hui
	var dup_reset = SaveManager.check_daily_reset(1, "JoueurMulti")
	assert(dup_reset["reset"] == false, "Aucun reset dupliqué ne doit être exécuté si la période est déjà à jour")
	assert(SaveManager.daily_tools == 24, "Les outils ne doivent JAMAIS être écrasés à 0 par un faux reset lors du changement d'appareil")

	# 4. Test Mode Hors-ligne & Priorité Client
	SaveManager.current_level = 5
	SaveManager.pending_cloud_sync = true
	# Simulation d'un retour réseau avec un ancien score serveur (Niveau 3)
	var mock_body = JSON.stringify({
		"dreamlo": {
			"leaderboard": {
				"entry": [
					{
						"name": SaveManager.username,
						"score": "3",
						"seconds": "12",
						"text": "0_3_5_5_def_0_0_gold_2026-10-12-10h_v2"
					}
				]
			}
		}
	}).to_utf8_buffer()
	LeaderboardManager._on_receive_completed(0, 200, PackedStringArray(), mock_body)
	assert(SaveManager.current_level == 5, "La progression locale hors-ligne (Niveau 5) ne doit PAS être écrasée par l'ancien score réseau (Niveau 3)")
	assert(SaveManager.pending_cloud_sync == true, "La file d'attente de synchronisation hors-ligne doit rester active pour pousser vers le cloud")
	
	print("  -> Couronne du jour sur outils, gestion de la série (flammes) & synchronisation hors-ligne : 100% VALIDÉ !")

func test_v4_aide_inventory_monotonicity() -> void:
	print("[5/5] Test de la Monotonie & Protection de l'Inventaire d'Aides (v4 Horodatage)...")
	var cur_p = TimeService.get_current_period_id()
	SaveManager.username = "JoueurInventaire"
	SaveManager.current_level = 10
	SaveManager.tools_inventory = {"gem": 5, "hint": 5, "cross": 5}
	SaveManager.inventory_timestamp = 1000
	SaveManager.pending_cloud_sync = false

	# 1. Test Consommation d'aide (consume_aide)
	var ok_consume = SaveManager.consume_aide("gem")
	assert(ok_consume == true, "La consommation d'aide doit réussir")
	assert(SaveManager.tools_inventory["gem"] == 4, "Le nombre de gemmes doit passer à 4")
	assert(SaveManager.inventory_timestamp > 1000, "inventory_timestamp doit avancer lors d'une consommation")
	assert(SaveManager.pending_cloud_sync == true, "pending_cloud_sync doit être actif")
	var ts_after_consume = SaveManager.inventory_timestamp

	# 2. Test Ajout d'aide (add_aide)
	SaveManager.add_aide("hint", 3)
	assert(SaveManager.tools_inventory["hint"] == 8, "Le nombre d'indices doit passer à 8")
	assert(SaveManager.inventory_timestamp > ts_after_consume, "inventory_timestamp doit avancer lors d'un gain d'aide")

	# 3. Test Encodage et Décodage Protocole v4
	var enc_v4 = SaveManager.encode_dreamlo_text(2, SaveManager.tools_inventory, "sechash", cur_p, 3, "gold", cur_p, cur_p, 1500)
	assert("_1500_v4" in enc_v4, "Le texte v4 doit contenir l'horodatage et le tag _v4")
	var dec_v4 = SaveManager.decode_dreamlo_text(enc_v4)
	assert(dec_v4["inventory_timestamp"] == 1500, "Horodatage inventaire v4 décodé correctement")
	assert(dec_v4["version"] == "v4", "Version v4 décodée correctement")
	assert(dec_v4["gem"] == 4 and dec_v4["hint"] == 8 and dec_v4["cross"] == 5, "Inventaire v4 décodé fidèlement")

	# Rétrocompatibilité : v3 et v2
	var dec_v3 = SaveManager.decode_dreamlo_text("2_3_5_5_hash_0_4_cyan_2026-10-12-10h_2026-10-12-10h_v3")
	assert(dec_v3["inventory_timestamp"] == 0, "v3 n'a pas d'horodatage, doit valoir 0")
	assert(dec_v3["version"] == "v3", "Version v3 reconnue")

	var dec_v2 = SaveManager.decode_dreamlo_text("2_3_5_5_hash_0_4_cyan_2026-10-12-10h_v2")
	assert(dec_v2["inventory_timestamp"] == 0, "v2 n'a pas d'horodatage, doit valoir 0")
	assert(dec_v2["version"] == "v2", "Version v2 reconnue")

	# 4. Anti-écrasement par un ancien état serveur (Serveur obsolète avec plus d'aides)
	# Le joueur a dépensé des aides localement (timestamp = 2000, gem = 2)
	SaveManager.tools_inventory = {"gem": 2, "hint": 3, "cross": 4}
	SaveManager.inventory_timestamp = 2000
	SaveManager.pending_cloud_sync = false

	# Le serveur renvoie un ancien paquet v4 avec timestamp = 1000 et gem = 10 (non consommées sur le serv)
	var stale_body = JSON.stringify({
		"dreamlo": {
			"leaderboard": {
				"entry": [
					{
						"name": SaveManager.username,
						"score": "10",
						"seconds": "15",
						"text": "2_10_10_10_hash_0_3_gold_%s_%s_1000_v4" % [cur_p, cur_p]
					}
				]
			}
		}
	}).to_utf8_buffer()
	LeaderboardManager._on_receive_completed(0, 200, PackedStringArray(), stale_body)
	assert(SaveManager.tools_inventory["gem"] == 2, "Le serveur obsolète NE DOIT PAS écraser les aides dépensées localement ! (reçu: %d)" % SaveManager.tools_inventory["gem"])
	assert(SaveManager.tools_inventory["hint"] == 3, "Indices locaux préservés")
	assert(SaveManager.tools_inventory["cross"] == 4, "Croix locales préservées")
	assert(SaveManager.pending_cloud_sync == true, "Le client local doit marquer pending_cloud_sync pour écraser le serveur obsolète")

	# 5. Propagation légitime depuis un autre appareil plus récent
	# Sur un autre appareil, le joueur a gagné des aides plus tard (timestamp = 3000, gem = 12, hint = 15, cross = 18)
	SaveManager.pending_cloud_sync = false
	var newer_body = JSON.stringify({
		"dreamlo": {
			"leaderboard": {
				"entry": [
					{
						"name": SaveManager.username,
						"score": "10",
						"seconds": "15",
						"text": "2_12_15_18_hash_0_3_gold_%s_%s_3000_v4" % [cur_p, cur_p]
					}
				]
			}
		}
	}).to_utf8_buffer()
	LeaderboardManager._on_receive_completed(0, 200, PackedStringArray(), newer_body)
	assert(SaveManager.tools_inventory["gem"] == 12, "L'état plus récent d'un autre appareil doit être appliqué (gem = 12)")
	assert(SaveManager.tools_inventory["hint"] == 15, "L'état plus récent d'un autre appareil doit être appliqué (hint = 15)")
	assert(SaveManager.tools_inventory["cross"] == 18, "L'état plus récent d'un autre appareil doit être appliqué (cross = 18)")
	assert(SaveManager.inventory_timestamp == 3000, "L'horodatage d'inventaire doit être mis à jour à 3000")

	# 6. Découplage niveau / inventaire : un niveau serveur plus élevé ne doit pas écraser un inventaire local plus récent
	SaveManager.current_level = 10
	SaveManager.tools_inventory = {"gem": 1, "hint": 1, "cross": 1}
	SaveManager.inventory_timestamp = 4000
	SaveManager.pending_cloud_sync = false
	var high_lvl_older_inv_body = JSON.stringify({
		"dreamlo": {
			"leaderboard": {
				"entry": [
					{
						"name": SaveManager.username,
						"score": "15", # Niveau plus élevé
						"seconds": "20",
						"text": "2_99_99_99_hash_0_3_gold_%s_%s_2000_v4" % [cur_p, cur_p] # Timestamp plus ancien
					}
				]
			}
		}
	}).to_utf8_buffer()
	LeaderboardManager._on_receive_completed(0, 200, PackedStringArray(), high_lvl_older_inv_body)
	assert(SaveManager.current_level == 15, "Le niveau doit monter à 15")
	assert(SaveManager.tools_inventory["gem"] == 1, "L'inventaire récent ne doit PAS être écrasé même si le niveau serveur est plus grand !")

	print("  -> Monotonie des aides, horodatage v4 & protection contre réinitialisation : 100% VALIDÉ !")


