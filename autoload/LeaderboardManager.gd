# res://autoload/LeaderboardManager.gd
extends Node

const DREAMLO_PUBLIC: String = "6ac794c18f40bc15a83fa3c3"
var DREAMLO_PRIVATE: String = ""

static func _load_dreamlo_private_key() -> String:
	var cfg := ConfigFile.new()
	if cfg.load("res://secrets.cfg") == OK:
		return str(cfg.get_value("dreamlo", "private_key", ""))
	return ""

var online_scores: Array[Dictionary] = []
var is_syncing: bool = false
var is_online: bool = false
var has_pending_sync: bool = false
var is_running_server_maintenance: bool = false

signal leaderboard_updated

func _ready() -> void:
	DREAMLO_PRIVATE = _load_dreamlo_private_key()
	sync_all_async()

func sync_all_async() -> void:
	if is_syncing:
		return

	is_syncing = true
	has_pending_sync = true
	if SaveManager.is_logged_in() and SaveManager.pending_cloud_sync:
		_push_score_only()
	else:
		_fetch_leaderboard()

func _fetch_leaderboard() -> void:
	var get_url = "http://dreamlo.com/lb/%s/json" % DREAMLO_PUBLIC
	var http_get = HTTPRequest.new()
	add_child(http_get)
	http_get.timeout = 10.0
	http_get.request_completed.connect(func(res: int, code: int, headers: PackedStringArray, body: PackedByteArray):
		http_get.queue_free()
		_on_receive_completed(res, code, headers, body)
	)
	var err = http_get.request(get_url, ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_GET)
	if err != OK:
		http_get.queue_free()
		is_syncing = false
		is_online = false
		leaderboard_updated.emit()

func _on_receive_completed(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		is_syncing = false
		is_online = false
		has_pending_sync = true
		leaderboard_updated.emit()
		return
	has_pending_sync = false
	is_online = true

	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) == OK:
		var res = json.get_data()
		var board = res.get("dreamlo", {}).get("leaderboard", {})
		var entries = []
		if board.has("entry"):
			var e = board["entry"]
			if e is Array:
				entries = e
			elif e is Dictionary:
				entries = [e]

		var parsed: Array[Dictionary] = []
		for item in entries:
			var ename = str(item.get("name", "Anonyme"))
			var escore = int(item.get("score", 1))
			var etools = int(item.get("seconds", 0))
			var text_val = str(item.get("text", "0"))
			var dec = SaveManager.decode_dreamlo_text(text_val)
			var ver = dec.get("version", "v0")

			var l_streak_p = dec.get("last_streak_period", "")
			if l_streak_p.is_empty():
				var cur_p = TimeService.get_current_period_id()
				if dec.get("last_reset_period", "") == cur_p and etools > 0:
					l_streak_p = cur_p
				elif dec.get("streak", 0) > 0:
					l_streak_p = TimeService.get_previous_period_id()

			parsed.append({
				"username": ename,
				"level": escore,
				"daily_tools": etools,
				"crowns": dec["crowns"],
				"inventory": {"gem": dec["gem"], "hint": dec["hint"], "cross": dec["cross"]},
				"inventory_timestamp": dec.get("inventory_timestamp", 0),
				"secret_hash": dec["secret_hash"],
				"last_crowned_period": dec["last_crowned_period"],
				"last_reset_period": dec.get("last_reset_period", ""),
				"last_streak_period": l_streak_p,
				"streak": dec.get("streak", 0),
				"color": dec.get("color", "cyan"),
				"version": ver
			})

		online_scores = parsed
		SaveManager.online_cache = parsed

		# 1. Synchronisation de la progression Cloud vers le compte local (Multi-appareils sécurisé)
		if SaveManager.is_logged_in():
			for s in parsed:
				if s["username"].to_upper() == SaveManager.username.to_upper():
					var changed = false
					var old_lvl = SaveManager.current_level
					var cur_period = TimeService.get_current_period_id()
					var cloud_reset_p = str(s.get("last_reset_period", ""))
					var cloud_streak_p = str(s.get("last_streak_period", ""))
					var cloud_lvl = int(s.get("level", 1))
					var cloud_tools = int(s.get("daily_tools", 0))
					var cloud_crowns = int(s.get("crowns", 0))
					var cloud_streak = int(s.get("streak", 0))
					var cloud_inv = s.get("inventory", {})

					# --- PROGRESSION DU JOUEUR (Niveau) ---
					if cloud_lvl > SaveManager.current_level:
						SaveManager.current_level = cloud_lvl
						SaveManager.max_level_reached = max(SaveManager.max_level_reached, cloud_lvl)
						SaveManager.pending_cloud_sync = false
						changed = true
					elif SaveManager.current_level > cloud_lvl:
						# Le joueur a progressé plus loin localement (ex: hors-ligne)
						# -> LE CLIENT EST PRIORITAIRE : conserver sa progression et pousser vers le cloud
						SaveManager.pending_cloud_sync = true

					# --- COURONNES ---
					if cloud_crowns > SaveManager.daily_crowns:
						SaveManager.daily_crowns = cloud_crowns
						changed = true

					# --- CYCLE DE RESET (10h00) ---
					if not cloud_reset_p.is_empty() and cloud_reset_p > SaveManager.last_reset_period:
						SaveManager.last_reset_period = cloud_reset_p
						SaveManager.daily_tools = cloud_tools
						changed = true
					elif SaveManager.last_reset_period == cur_period:
						if not SaveManager.pending_cloud_sync:
							if cloud_tools > SaveManager.daily_tools:
								SaveManager.daily_tools = cloud_tools
								changed = true

					# --- SÉRIE QUOTIDIENNE (Flammes 🔥 / Streak) ---
					if not cloud_streak_p.is_empty() and cloud_streak_p > SaveManager.last_streak_period:
						SaveManager.streak_count = cloud_streak
						SaveManager.last_streak_period = cloud_streak_p
						changed = true
					elif not SaveManager.last_streak_period.is_empty() and SaveManager.last_streak_period > cloud_streak_p:
						SaveManager.pending_cloud_sync = true
					else:
						if SaveManager.streak_count != cloud_streak and not SaveManager.pending_cloud_sync:
							SaveManager.streak_count = cloud_streak
							changed = true
						if SaveManager.last_streak_period.is_empty() and not cloud_streak_p.is_empty():
							SaveManager.last_streak_period = cloud_streak_p
							changed = true
						elif SaveManager.last_streak_period.is_empty() and SaveManager.streak_count > 0:
							if SaveManager.last_reset_period == cur_period and SaveManager.daily_tools > 0:
								SaveManager.last_streak_period = cur_period
							else:
								SaveManager.last_streak_period = TimeService.get_previous_period_id()
							changed = true

					# --- INVENTAIRE D'AIDES (Horodatage Monotone / Last-Write-Wins) ---
					var cloud_inv_ts = int(s.get("inventory_timestamp", 0))
					if not SaveManager.pending_cloud_sync:
						if cloud_inv_ts > SaveManager.inventory_timestamp or SaveManager.inventory_timestamp == 0:
							SaveManager.tools_inventory = {
								"gem": max(0, int(cloud_inv.get("gem", 3))),
								"hint": max(0, int(cloud_inv.get("hint", 5))),
								"cross": max(0, int(cloud_inv.get("cross", 5)))
							}
							SaveManager.inventory_timestamp = cloud_inv_ts
							changed = true
						elif SaveManager.inventory_timestamp > cloud_inv_ts:
							SaveManager.pending_cloud_sync = true

					# --- SÉCURITÉ ET MÉFADONNÉES ---
					if not s["secret_hash"].is_empty() and SaveManager.secret_hash.is_empty():
						SaveManager.secret_hash = s["secret_hash"]
						changed = true
					if not s.get("last_crowned_period", "").is_empty():
						if s["last_crowned_period"] > SaveManager.last_crowned_period:
							SaveManager.last_crowned_period = s["last_crowned_period"]
							changed = true
					if not s.get("color", "").is_empty() and SaveManager.custom_color.is_empty():
						SaveManager.custom_color = s["color"]
						changed = true

					if changed:
						SaveManager._save_active_to_accounts()
						SaveManager.save()
						if SaveManager.current_level != old_lvl:
							SaveManager.account_switched.emit(SaveManager.username, SaveManager.current_level)
						SaveManager.account_updated.emit()
						SaveManager.inventory_updated.emit()
					break

		# 2. Déclenchement automatique du reset / attribution des couronnes dès la réception
		var top_u = get_top_player()
		var r_res = SaveManager.check_daily_reset(get_player_rank("tools"), top_u)
		if r_res.get("reset", false):
			SaveManager.daily_reset_occurred.emit(r_res.get("message", ""))
		elif SaveManager.is_logged_in() and not top_u.is_empty() and top_u.to_upper() == SaveManager.username.to_upper():
			var cur_p = TimeService.get_current_period_id()
			if SaveManager.last_crowned_period != cur_p:
				SaveManager.daily_crowns += 1
				SaveManager.last_crowned_period = cur_p
				SaveManager.pending_cloud_sync = true
				SaveManager.save()
				SaveManager.daily_reset_occurred.emit("Reset 10h00 ! 👑 VOUS ÊTES LE #1 DU CLASSEMENT ! +1 Couronne permanente !")

		# 3. Envoi du score à jour vers Dreamlo (uniquement si des modifications locales sont en attente)
		if SaveManager.is_logged_in() and SaveManager.pending_cloud_sync:
			_push_score_only()
		else:
			is_syncing = false

		# 4. Maintenance automatique Dreamlo ("Le premier connecté fait le job du serveur")
		_check_and_run_server_maintenance(parsed)

	leaderboard_updated.emit()

func push_score_now() -> void:
	is_syncing = true
	_push_score_only()

func _push_score_only() -> void:
	if not SaveManager.is_logged_in():
		is_syncing = false
		return
	var safe_name = SaveManager.username.uri_encode()
	var lvl = SaveManager.current_level
	var tools = SaveManager.daily_tools
	var text_val = SaveManager.encode_dreamlo_text(
		SaveManager.daily_crowns,
		SaveManager.tools_inventory,
		SaveManager.secret_hash,
		SaveManager.last_crowned_period,
		SaveManager.streak_count,
		SaveManager.custom_color,
		SaveManager.last_reset_period,
		SaveManager.last_streak_period,
		SaveManager.inventory_timestamp
	).uri_encode()

	# Contournement du blocage High-Score Dreamlo : Suppression préalable avant réinsertion
	var del_url = "http://dreamlo.com/lb/%s/delete/%s" % [DREAMLO_PRIVATE, safe_name]
	var add_url = "http://dreamlo.com/lb/%s/add/%s/%d/%d/%s" % [DREAMLO_PRIVATE, safe_name, lvl, tools, text_val]

	var http_push = HTTPRequest.new()
	add_child(http_push)
	http_push.request_completed.connect(func(_res, _c, _h, _b):
		http_push.queue_free()
		# Attendre 0.35s que la base Dreamlo confirme la suppression
		await get_tree().create_timer(0.35).timeout
		var http_add = HTTPRequest.new()
		add_child(http_add)
		http_add.request_completed.connect(func(_r2, code2, _h2, _b2):
			if code2 == 200:
				SaveManager.pending_cloud_sync = false
				SaveManager.save()
				for item in online_scores:
					if item.get("username", "").to_upper() == SaveManager.username.to_upper():
						item["color"] = SaveManager.custom_color
						item["level"] = lvl
						item["daily_tools"] = tools
						item["crowns"] = SaveManager.daily_crowns
						item["streak"] = SaveManager.streak_count
						break
				leaderboard_updated.emit()
				_fetch_leaderboard()
			else:
				is_syncing = false
				leaderboard_updated.emit()
			http_add.queue_free()
		)
		http_add.request(add_url, ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_GET)
	)
	http_push.request(del_url, ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_GET)

func delete_remote_player_async(u: String) -> void:
	var del_url = "http://dreamlo.com/lb/%s/delete/%s" % [DREAMLO_PRIVATE, u.uri_encode()]
	var http_del = HTTPRequest.new()
	add_child(http_del)
	http_del.request_completed.connect(func(_res, _code, _hdr, _body):
		http_del.queue_free()
	)
	http_del.request(del_url, ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_GET)

func get_ranked_list(sort_by: String = "level") -> Array[Dictionary]:
	var combined: Dictionary = {}
	var cur_p = TimeService.get_current_period_id()
	for item in online_scores:
		var u = item["username"]
		var is_me = SaveManager.is_logged_in() and (u.to_upper() == SaveManager.username.to_upper())
		var item_reset_p = item.get("last_reset_period", "")
		var tools_val = item["daily_tools"]
		if not is_me and (item_reset_p.is_empty() or item_reset_p < cur_p):
			tools_val = 0

		combined[u.to_upper()] = {
			"username": u,
			"level": item["level"],
			"daily_tools": tools_val,
			"crowns": item["crowns"],
			"streak": item.get("streak", 0),
			"color": item.get("color", "cyan"),
			"version": item.get("version", "v0"),
			"last_reset_period": item_reset_p,
			"is_me": is_me
		}

	if SaveManager.is_logged_in():
		var my_u = SaveManager.username
		var cloud_entry = combined.get(my_u.to_upper(), {})
		var lvl = max(SaveManager.current_level, cloud_entry.get("level", 0))
		var crowns = max(SaveManager.daily_crowns, cloud_entry.get("crowns", 0))
		var tools = SaveManager.daily_tools
		var streak = SaveManager.streak_count
		combined[my_u.to_upper()] = {
			"username": my_u,
			"level": lvl,
			"daily_tools": tools,
			"crowns": crowns,
			"streak": streak,
			"color": SaveManager.custom_color,
			"version": SaveManager.PROTOCOL_VERSION,
			"is_me": true
		}

	var list: Array[Dictionary] = []
	for k in combined:
		list.append(combined[k])

	if sort_by == "crowns":
		list.sort_custom(func(a, b):
			if a["crowns"] != b["crowns"]: return a["crowns"] > b["crowns"]
			if a["level"] != b["level"]: return a["level"] > b["level"]
			return a["daily_tools"] > b["daily_tools"]
		)
	elif sort_by == "tools":
		list.sort_custom(func(a, b):
			if a["daily_tools"] != b["daily_tools"]: return a["daily_tools"] > b["daily_tools"]
			if a["level"] != b["level"]: return a["level"] > b["level"]
			return a["crowns"] > b["crowns"]
		)
	else: # "level"
		list.sort_custom(func(a, b):
			if a["level"] != b["level"]: return a["level"] > b["level"]
			if a["daily_tools"] != b["daily_tools"]: return a["daily_tools"] > b["daily_tools"]
			return a["crowns"] > b["crowns"]
		)
	return list

func get_player_rank(sort_by: String = "tools") -> int:
	if not SaveManager.is_logged_in():
		return 999
	var list = get_ranked_list(sort_by)
	for i in range(list.size()):
		if list[i]["is_me"]:
			return i + 1
	return list.size() + 1

func get_top_player() -> String:
	var list = get_ranked_list("tools")
	if list.size() > 0 and list[0].get("daily_tools", 0) > 0:
		return list[0]["username"]
	return ""

# ================= MAINTENANCE DU SERVEUR (10H00) =================
# "Dès 10h00, le premier connecté fait le job du serveur"
func _check_and_run_server_maintenance(entries: Array[Dictionary]) -> void:
	if is_running_server_maintenance:
		return
	var cur_p = TimeService.get_current_period_id()
	var stale_entries: Array[Dictionary] = []
	for s in entries:
		var p_reset = str(s.get("last_reset_period", ""))
		if p_reset.is_empty() or p_reset < cur_p:
			stale_entries.append(s)

	if stale_entries.is_empty():
		return

	# Trier les joueurs d'hier par outils récoltés pour désigner le vainqueur du cycle terminé
	stale_entries.sort_custom(func(a, b):
		if a["daily_tools"] != b["daily_tools"]:
			return a["daily_tools"] > b["daily_tools"]
		return a["level"] > b["level"]
	)

	is_running_server_maintenance = true
	_process_maintenance_queue_async(stale_entries, cur_p)

func _process_maintenance_queue_async(stale_entries: Array[Dictionary], cur_p: String) -> void:
	# 1. Mettre à jour immédiatement en mémoire locale pour affichage instantané
	for i in range(stale_entries.size()):
		var p = stale_entries[i]
		var rank = i + 1
		var uname = p["username"]
		var g_gain = 1
		var h_gain = 2
		var c_gain = 2

		if rank == 1 and p["daily_tools"] > 0 and p.get("last_crowned_period", "") != cur_p:
			p["crowns"] = p.get("crowns", 0) + 1
			p["last_crowned_period"] = cur_p
			g_gain = 5
			h_gain = 5
			c_gain = 5
		elif rank <= 3:
			g_gain = 4
			h_gain = 4
			c_gain = 4
		elif rank <= 10:
			g_gain = 3
			h_gain = 3
			c_gain = 3

		var inv = p.get("inventory", {})
		p["inventory"] = {
			"gem": inv.get("gem", 3) + g_gain,
			"hint": inv.get("hint", 5) + h_gain,
			"cross": inv.get("cross", 5) + c_gain
		}
		var p_inv_ts = int(p.get("inventory_timestamp", 0))
		p["inventory_timestamp"] = max(p_inv_ts + 1, int(Time.get_unix_time_from_system()))
		p["daily_tools"] = 0
		p["last_reset_period"] = cur_p

		for item in online_scores:
			if item["username"].to_upper() == uname.to_upper():
				item["crowns"] = p["crowns"]
				item["last_crowned_period"] = p["last_crowned_period"]
				item["daily_tools"] = 0
				item["last_reset_period"] = cur_p
				item["inventory"] = p["inventory"]
				break

	leaderboard_updated.emit()

	# 2. Pousser les mises à jour distantes sur Dreamlo en tâche de fond (sauf le compte actif local)
	for p in stale_entries:
		var uname = p["username"]
		if SaveManager.is_logged_in() and uname.to_upper() == SaveManager.username.to_upper():
			continue

		var safe_name = uname.uri_encode()
		var lvl = p["level"]
		var text_val = SaveManager.encode_dreamlo_text(
			p["crowns"],
			p["inventory"],
			p.get("secret_hash", ""),
			p.get("last_crowned_period", ""),
			p.get("streak", 0),
			p.get("color", "cyan"),
			cur_p,
			p.get("last_streak_period", ""),
			int(p.get("inventory_timestamp", 0))
		).uri_encode()

		var del_url = "http://dreamlo.com/lb/%s/delete/%s" % [DREAMLO_PRIVATE, safe_name]
		var add_url = "http://dreamlo.com/lb/%s/add/%s/%d/%d/%s" % [DREAMLO_PRIVATE, safe_name, lvl, 0, text_val]

		var http_del = HTTPRequest.new()
		add_child(http_del)
		http_del.request(del_url, ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_GET)
		await http_del.request_completed
		http_del.queue_free()

		await get_tree().create_timer(0.35).timeout

		var http_add = HTTPRequest.new()
		add_child(http_add)
		http_add.request(add_url, ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_GET)
		await http_add.request_completed
		http_add.queue_free()

		await get_tree().create_timer(0.35).timeout

	is_running_server_maintenance = false
	leaderboard_updated.emit()
