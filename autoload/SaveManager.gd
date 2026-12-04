# res://autoload/SaveManager.gd
extends Node

const SAVE_FILE: String = "user://save.json"
const SAVE_SALT: String = "gemdoku-miner-secure-hash-salt-2026-v2"
const TEMPLATE_FILE: String = "res://save_template.json"
const GAME_VERSION: String = "1.0"
const PROTOCOL_VERSION: String = "v4"

var username: String = ""
var account_id: String = ""
var secret_id: String = ""
var secret_hash: String = ""
var current_level: int = 1
var max_level_reached: int = 1
var total_levels_cleared: int = 0
var daily_tools: int = 0
var daily_crowns: int = 0
var tools_inventory: Dictionary = {"gem": 3, "hint": 5, "cross": 5}
var inventory_timestamp: int = 0
var last_reset_period: String = ""
var last_crowned_period: String = ""
var streak_count: int = 0
var last_streak_period: String = ""
var custom_color: String = "cyan"
var pending_cloud_sync: bool = false
var last_save_timestamp: float = 0.0
var music_enabled: bool = true
var sfx_enabled: bool = true
var vibrations_enabled: bool = true
var online_cache: Array = []
var accounts: Dictionary = {}

const USERNAME_COLORS: Dictionary = {
	"cyan": Color("46d7ff"),
	"gold": Color("ffcd3c"),
	"emerald": Color("50fa7b"),
	"purple": Color("bd93f9"),
	"ruby": Color("ff5555"),
	"orange": Color("ffb86c")
}

var http_remote_sync: HTTPRequest

signal account_switched(account_name: String, level: int)
signal account_updated
signal inventory_updated
signal daily_reset_occurred(message: String)
signal daily_reset_detailed(summary: Dictionary)

func _ready() -> void:
	http_remote_sync = HTTPRequest.new()
	add_child(http_remote_sync)
	http_remote_sync.timeout = 10.0
	http_remote_sync.request_completed.connect(_on_cloud_account_received)
	load_save()
	TimeService.period_changed.connect(func(_new_p):
		if not LeaderboardManager.is_syncing:
			LeaderboardManager.sync_all_async()
	)

func is_logged_in() -> bool:
	return not username.strip_edges().is_empty()

func get_color_for_name(col_name: String) -> Color:
	return USERNAME_COLORS.get(col_name.to_lower(), USERNAME_COLORS["cyan"])

func get_custom_color() -> Color:
	return get_color_for_name(custom_color)

func compute_secret_hash(sec: String) -> String:
	if sec.strip_edges().is_empty():
		return ""
	var ctx = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(sec.to_utf8_buffer())
	var digest = ctx.finish()
	return digest.hex_encode().substr(0, 16)

func generate_random_secret() -> String:
	var chars = "ABCDEF0123456789"
	var p1 = ""
	var p2 = ""
	for i in range(4):
		p1 += chars[randi() % chars.length()]
		p2 += chars[randi() % chars.length()]
	return "GEM-%s-%s" % [p1, p2]

func encode_dreamlo_text(crowns: int, inv: Dictionary, sh: String = "", lc: String = "", streak: int = 0, color: String = "cyan", lr: String = "", ls: String = "", inv_ts: int = 0) -> String:
	var g = max(0, inv.get("gem", 3))
	var h = max(0, inv.get("hint", 5))
	var c = max(0, inv.get("cross", 5))
	var s_hash = sh.replace("_", "") if not sh.is_empty() else "0"
	var l_crowned = lc.replace("_", "") if not lc.is_empty() else "0"
	var col = color if not color.is_empty() else "cyan"
	var l_reset = lr.replace("_", "") if not lr.is_empty() else "0"
	var l_streak = ls.replace("_", "") if not ls.is_empty() else "0"
	var ts_val = inv_ts if inv_ts > 0 else inventory_timestamp
	return "%d_%d_%d_%d_%s_%s_%d_%s_%s_%s_%d_v4" % [crowns, g, h, c, s_hash, l_crowned, streak, col, l_reset, l_streak, ts_val]

func decode_dreamlo_text(txt: String) -> Dictionary:
	var res = {
		"crowns": 0,
		"gem": 3,
		"hint": 5,
		"cross": 5,
		"secret_hash": "",
		"last_crowned_period": "",
		"streak": 0,
		"color": "cyan",
		"last_reset_period": "",
		"last_streak_period": "",
		"inventory_timestamp": 0,
		"version": "v0"
	}
	if txt.is_empty():
		return res
	var sep = "_" if "_" in txt else (":" if ":" in txt else "")
	if sep != "":
		var parts = txt.split(sep)
		if parts.size() > 0 and parts[0].is_valid_int():
			res["crowns"] = parts[0].to_int()
		if parts.size() >= 4:
			res["gem"] = max(0, parts[1].to_int())
			res["hint"] = max(0, parts[2].to_int())
			res["cross"] = max(0, parts[3].to_int())
		if parts.size() >= 5:
			var p4 = parts[4]
			if p4.length() == 16:
				res["secret_hash"] = p4
			elif "-10h" in p4:
				res["last_crowned_period"] = p4
		if parts.size() >= 6:
			var p5 = parts[5]
			if "-10h" in p5:
				res["last_crowned_period"] = p5
			elif p5.length() == 16:
				res["secret_hash"] = p5
		if parts.size() >= 7 and parts[6].is_valid_int():
			res["streak"] = max(0, parts[6].to_int())
		if parts.size() >= 8:
			var c = parts[7].strip_edges().to_lower()
			if USERNAME_COLORS.has(c):
				res["color"] = c
		# Décodage robuste multi-versions :
		# v4 : 12 champs (crowns, gem, hint, cross, shash, lcrowned, streak, color, lreset, lstreak, inv_ts, v4)
		if parts.size() >= 12:
			var p8 = parts[8].strip_edges()
			if "-10h" in p8:
				res["last_reset_period"] = p8
			var p9 = parts[9].strip_edges()
			if "-10h" in p9:
				res["last_streak_period"] = p9
			if parts[10].is_valid_int():
				res["inventory_timestamp"] = parts[10].to_int()
			res["version"] = parts[11].strip_edges().to_lower()
		# v3 : 11 champs (crowns, gem, hint, cross, shash, lcrowned, streak, color, lreset, lstreak, v3)
		elif parts.size() >= 11:
			var p8 = parts[8].strip_edges()
			if "-10h" in p8:
				res["last_reset_period"] = p8
			var p9 = parts[9].strip_edges()
			if "-10h" in p9:
				res["last_streak_period"] = p9
			res["version"] = parts[10].strip_edges().to_lower()
		# v2 : 10 champs (crowns, gem, hint, cross, shash, lcrowned, streak, color, lreset, v2)
		elif parts.size() >= 10:
			var p8 = parts[8].strip_edges()
			if "-10h" in p8:
				res["last_reset_period"] = p8
			res["version"] = parts[9].strip_edges().to_lower()
		elif parts.size() >= 9:
			var p8 = parts[8].strip_edges().to_lower()
			if "-10h" in p8:
				res["last_reset_period"] = p8
			else:
				res["version"] = p8
	elif txt.is_valid_int():
		res["crowns"] = txt.to_int()
	return res

func consume_aide(aide_name: String) -> bool:
	if tools_inventory.get(aide_name, 0) <= 0:
		return false
	tools_inventory[aide_name] -= 1
	inventory_timestamp = max(inventory_timestamp + 1, int(Time.get_unix_time_from_system()))
	pending_cloud_sync = true
	_save_active_to_accounts()
	save()
	inventory_updated.emit()
	LeaderboardManager.push_score_now()
	return true

func add_aide(aide_name: String, amount: int = 1) -> void:
	tools_inventory[aide_name] = tools_inventory.get(aide_name, 0) + amount
	inventory_timestamp = max(inventory_timestamp + 1, int(Time.get_unix_time_from_system()))
	pending_cloud_sync = true
	_save_active_to_accounts()
	save()
	inventory_updated.emit()
	LeaderboardManager.push_score_now()

func _save_active_to_accounts() -> void:
	if not is_logged_in():
		return
	var key = username.to_upper().strip_edges()
	accounts[key] = {
		"username": username,
		"account_id": account_id,
		"secret_hash": secret_hash,
		"current_level": current_level,
		"max_level_reached": max_level_reached,
		"total_levels_cleared": total_levels_cleared,
		"daily_tools": daily_tools,
		"daily_crowns": daily_crowns,
		"streak_count": streak_count,
		"last_streak_period": last_streak_period,
		"custom_color": custom_color,
		"tools_inventory": tools_inventory.duplicate(),
		"inventory_timestamp": inventory_timestamp,
		"last_reset_period": last_reset_period,
		"last_crowned_period": last_crowned_period
	}

func get_saved_accounts() -> Array:
	var list = []
	for k in accounts.keys():
		if k == "__GUEST__":
			continue
		list.append(accounts[k])
	return list

func forget_saved_account(account_name: String) -> void:
	var key = account_name.to_upper().strip_edges()
	if accounts.has(key):
		accounts.erase(key)
		save()
		account_updated.emit()

func _apply_account_dict(acc: Dictionary, sec_id: String, sec_hash: String) -> void:
	username = str(acc.get("username", ""))
	secret_id = sec_id
	secret_hash = sec_hash
	account_id = str(acc.get("account_id", str(randi()).sha256_text().substr(0, 8).to_upper()))
	current_level = int(acc.get("current_level", 1))
	max_level_reached = int(acc.get("max_level_reached", current_level))
	total_levels_cleared = int(acc.get("total_levels_cleared", 0))
	daily_tools = int(acc.get("daily_tools", 0))
	daily_crowns = int(acc.get("daily_crowns", 0))
	streak_count = int(acc.get("streak_count", 0))
	last_streak_period = str(acc.get("last_streak_period", ""))
	custom_color = str(acc.get("custom_color", "cyan"))
	inventory_timestamp = int(acc.get("inventory_timestamp", 0))
	var inv = acc.get("tools_inventory", {})
	tools_inventory = {
		"gem": max(0, int(inv.get("gem", 3))),
		"hint": max(0, int(inv.get("hint", 5))),
		"cross": max(0, int(inv.get("cross", 5)))
	}
	var p = str(acc.get("last_reset_period", ""))
	if p.is_empty():
		p = TimeService.get_current_period_id()
	last_reset_period = p
	last_crowned_period = str(acc.get("last_crowned_period", ""))
	pending_cloud_sync = false
	_save_active_to_accounts()
	save()

func create_account(new_name: String, new_secret: String) -> Dictionary:
	var regex = RegEx.new()
	regex.compile("[^\\p{L}\\p{N}_\\-]")
	var clean_n = regex.sub(new_name.strip_edges(), "", true).substr(0, 14).strip_edges()
	var clean_s = regex.sub(new_secret.strip_edges(), "", true).substr(0, 20).strip_edges()

	if clean_n.length() < 2:
		return {"success": false, "message": "Nom trop court (min 2 caractères)"}
	if clean_s.length() < 3:
		return {"success": false, "message": "Identifiant trop court (min 3 caractères)"}

	for s in LeaderboardManager.online_scores:
		if s.get("username", "").to_upper() == clean_n.to_upper():
			return {"success": false, "message": "Ce nom d'utilisateur est déjà pris"}

	account_id = str(randi()).sha256_text().substr(0, 8).to_upper()
	username = clean_n
	secret_id = clean_s
	secret_hash = compute_secret_hash(clean_s)
	current_level = 1
	max_level_reached = 1
	total_levels_cleared = 0
	daily_tools = 0
	daily_crowns = 0
	streak_count = 0
	last_streak_period = ""
	custom_color = "cyan"
	pending_cloud_sync = true
	tools_inventory = {"gem": 3, "hint": 5, "cross": 5}
	last_reset_period = TimeService.get_current_period_id()
	last_crowned_period = ""

	_save_active_to_accounts()
	save()
	LeaderboardManager.sync_all_async()
	account_switched.emit(username, current_level)
	account_updated.emit()
	inventory_updated.emit()
	return {"success": true, "message": "Compte créé ! Notez bien votre identifiant : " + clean_s}

func login_with_secret(secret_in: String, target_username: String = "") -> Dictionary:
	var regex = RegEx.new()
	regex.compile("[^\\p{L}\\p{N}_\\-]")
	var clean_s = regex.sub(secret_in.strip_edges(), "", true).substr(0, 20).strip_edges()
	if clean_s.is_empty():
		return {"success": false, "message": "Veuillez saisir votre identifiant secret"}

	var target_hash = compute_secret_hash(clean_s)
	var target_key = target_username.to_upper().strip_edges()

	# 1. Si un compte spécifique a été sélectionné sur cet appareil
	if not target_key.is_empty() and accounts.has(target_key):
		var acc = accounts[target_key]
		var expected_hash = acc.get("secret_hash", "")
		var hash_ok = (not expected_hash.is_empty() and expected_hash == target_hash)
		if not hash_ok:
			for s in LeaderboardManager.online_scores:
				if s.get("username", "").to_upper() == target_key and s.get("secret_hash", "") == target_hash:
					hash_ok = true
					break

		if not hash_ok:
			return {"success": false, "message": "Identifiant secret incorrect pour %s" % acc.get("username", target_username)}

		_apply_account_dict(acc, clean_s, target_hash)
		for s in LeaderboardManager.online_scores:
			if s.get("username", "").to_upper() == target_key and s.get("secret_hash", "") == target_hash:
				current_level = int(s.get("level", 1))
				max_level_reached = current_level
				daily_tools = int(s.get("daily_tools", 0))
				daily_crowns = int(s.get("crowns", 0))
				streak_count = int(s.get("streak", 0))
				var s_lr = str(s.get("last_reset_period", ""))
				if not s_lr.is_empty():
					last_reset_period = s_lr
				else:
					last_reset_period = TimeService.get_current_period_id()
				var s_ls = str(s.get("last_streak_period", ""))
				if not s_ls.is_empty():
					last_streak_period = s_ls
				elif last_reset_period == TimeService.get_current_period_id() and daily_tools > 0:
					last_streak_period = TimeService.get_current_period_id()
				elif streak_count > 0 and last_streak_period.is_empty():
					last_streak_period = TimeService.get_previous_period_id()
				var s_inv = s.get("inventory", {})
				var cloud_inv_ts = int(s.get("inventory_timestamp", 0))
				if cloud_inv_ts > inventory_timestamp or inventory_timestamp == 0:
					tools_inventory = {
						"gem": max(0, int(s_inv.get("gem", 3))),
						"hint": max(0, int(s_inv.get("hint", 5))),
						"cross": max(0, int(s_inv.get("cross", 5)))
					}
					inventory_timestamp = cloud_inv_ts
				elif inventory_timestamp > cloud_inv_ts:
					pending_cloud_sync = true
				if not s.get("last_crowned_period", "").is_empty():
					last_crowned_period = str(s.get("last_crowned_period", ""))
				_save_active_to_accounts()
				save()
				break
		pending_cloud_sync = false
		fetch_cloud_account(username)
		LeaderboardManager.sync_all_async()
		account_switched.emit(username, current_level)
		account_updated.emit()
		inventory_updated.emit()
		return {"success": true, "message": "Connecté à %s !" % username}

	# 2. Recherche automatique dans les comptes enregistrés sur cet appareil par empreinte secrète
	for key in accounts.keys():
		if key == "__GUEST__":
			continue
		var acc = accounts[key]
		if acc.get("secret_hash", "") == target_hash:
			_apply_account_dict(acc, clean_s, target_hash)
			for s in LeaderboardManager.online_scores:
				if s.get("secret_hash", "") == target_hash:
					current_level = int(s.get("level", 1))
					max_level_reached = current_level
					daily_tools = int(s.get("daily_tools", 0))
					daily_crowns = int(s.get("crowns", 0))
					streak_count = int(s.get("streak", 0))
					var s_lr = str(s.get("last_reset_period", ""))
					if not s_lr.is_empty():
						last_reset_period = s_lr
					else:
						last_reset_period = TimeService.get_current_period_id()
					var s_ls = str(s.get("last_streak_period", ""))
					if not s_ls.is_empty():
						last_streak_period = s_ls
					elif last_reset_period == TimeService.get_current_period_id() and daily_tools > 0:
						last_streak_period = TimeService.get_current_period_id()
					elif streak_count > 0 and last_streak_period.is_empty():
						last_streak_period = TimeService.get_previous_period_id()
					var s_inv = s.get("inventory", {})
					var cloud_inv_ts = int(s.get("inventory_timestamp", 0))
					if cloud_inv_ts > inventory_timestamp or inventory_timestamp == 0:
						tools_inventory = {
							"gem": max(0, int(s_inv.get("gem", 3))),
							"hint": max(0, int(s_inv.get("hint", 5))),
							"cross": max(0, int(s_inv.get("cross", 5)))
						}
						inventory_timestamp = cloud_inv_ts
					elif inventory_timestamp > cloud_inv_ts:
						pending_cloud_sync = true
					if not s.get("last_crowned_period", "").is_empty():
						last_crowned_period = str(s.get("last_crowned_period", ""))
					_save_active_to_accounts()
					save()
					break
			pending_cloud_sync = false
			fetch_cloud_account(username)
			LeaderboardManager.sync_all_async()
			account_switched.emit(username, current_level)
			account_updated.emit()
			inventory_updated.emit()
			return {"success": true, "message": "Connecté à %s !" % username}

	# 3. Recherche par identifiant secret sur le cloud Dreamlo
	for s in LeaderboardManager.online_scores:
		if s.get("secret_hash", "") == target_hash:
			username = s["username"]
			secret_id = clean_s
			secret_hash = target_hash
			account_id = str(randi()).sha256_text().substr(0, 8).to_upper()
			current_level = int(s.get("level", 1))
			max_level_reached = current_level
			daily_tools = int(s.get("daily_tools", 0))
			daily_crowns = int(s.get("crowns", 0))
			streak_count = int(s.get("streak", 0))
			var s_lr = str(s.get("last_reset_period", ""))
			if not s_lr.is_empty():
				last_reset_period = s_lr
			else:
				last_reset_period = TimeService.get_current_period_id()
			var s_ls = str(s.get("last_streak_period", ""))
			if not s_ls.is_empty():
				last_streak_period = s_ls
			elif last_reset_period == TimeService.get_current_period_id() and daily_tools > 0:
				last_streak_period = TimeService.get_current_period_id()
			elif streak_count > 0:
				last_streak_period = TimeService.get_previous_period_id()
			else:
				last_streak_period = ""
			custom_color = str(s.get("color", "cyan"))
			var inv = s.get("inventory", {})
			var cloud_inv_ts = int(s.get("inventory_timestamp", 0))
			tools_inventory = {
				"gem": max(0, int(inv.get("gem", 3))),
				"hint": max(0, int(inv.get("hint", 5))),
				"cross": max(0, int(inv.get("cross", 5)))
			}
			inventory_timestamp = cloud_inv_ts
			last_crowned_period = str(s.get("last_crowned_period", ""))
			pending_cloud_sync = false

			_save_active_to_accounts()
			save()
			fetch_cloud_account(username)
			LeaderboardManager.sync_all_async()
			account_switched.emit(username, current_level)
			account_updated.emit()
			inventory_updated.emit()
			return {"success": true, "message": "Compte synchronisé : " + username}

	# 4. Fallback de migration : Vérification par pseudo sur Dreamlo (anciens comptes)
	for s in LeaderboardManager.online_scores:
		if s.get("username", "").to_upper() == clean_s.to_upper():
			var s_h = s.get("secret_hash", "")
			if s_h.is_empty() or s_h == "0":
				var new_sec = generate_random_secret()
				username = s["username"]
				secret_id = new_sec
				secret_hash = compute_secret_hash(new_sec)
				account_id = str(randi()).sha256_text().substr(0, 8).to_upper()
				current_level = int(s.get("level", 1))
				max_level_reached = current_level
				daily_tools = int(s.get("daily_tools", 0))
				daily_crowns = int(s.get("crowns", 0))
				streak_count = int(s.get("streak", 0))
				var s_lr = str(s.get("last_reset_period", ""))
				if not s_lr.is_empty():
					last_reset_period = s_lr
				else:
					last_reset_period = TimeService.get_current_period_id()
				var s_ls = str(s.get("last_streak_period", ""))
				if not s_ls.is_empty():
					last_streak_period = s_ls
				elif last_reset_period == TimeService.get_current_period_id() and daily_tools > 0:
					last_streak_period = TimeService.get_current_period_id()
				elif streak_count > 0:
					last_streak_period = TimeService.get_previous_period_id()
				else:
					last_streak_period = ""
				custom_color = str(s.get("color", "cyan"))
				var inv = s.get("inventory", {})
				var cloud_inv_ts = int(s.get("inventory_timestamp", 0))
				tools_inventory = {
					"gem": int(inv.get("gem", 3)),
					"hint": int(inv.get("hint", 5)),
					"cross": int(inv.get("cross", 5))
				}
				inventory_timestamp = cloud_inv_ts
				last_crowned_period = str(s.get("last_crowned_period", ""))

				_save_active_to_accounts()
				save()
				DisplayServer.clipboard_set(new_sec)
				LeaderboardManager.sync_all_async()
				account_switched.emit(username, current_level)
				account_updated.emit()
				inventory_updated.emit()
				return {
					"success": true,
					"migrated": true,
					"secret_id": new_sec,
					"message": "Bienvenue %s ! Nouvel identifiant secret généré : %s (copié ! Notez-le)" % [username, new_sec]
				}
			else:
				return {
					"success": false,
					"message": "Le compte '%s' est protégé par un identifiant secret. Saisissez votre identifiant secret." % s["username"]
				}

	return {"success": false, "message": "Identifiant secret introuvable"}

func update_username(new_name: String) -> Dictionary:
	if not is_logged_in():
		return {"success": false, "message": "Aucun compte connecté"}

	var regex = RegEx.new()
	regex.compile("[^\\p{L}\\p{N}_\\-]")
	var clean = regex.sub(new_name.strip_edges(), "", true).substr(0, 14).strip_edges()
	if clean.length() < 2:
		return {"success": false, "message": "Nom trop court (min 2 caractères)"}
	if clean.to_upper() == username.to_upper():
		return {"success": true, "message": "Nom inchangé"}

	for s in LeaderboardManager.online_scores:
		if s.get("username", "").to_upper() == clean.to_upper() and s.get("secret_hash") != secret_hash:
			return {"success": false, "message": "Le nom '%s' est déjà pris par un autre joueur" % clean}

	var old_u = username
	LeaderboardManager.delete_remote_player_async(old_u)
	var old_key = old_u.to_upper().strip_edges()
	if accounts.has(old_key):
		accounts.erase(old_key)

	username = clean
	_save_active_to_accounts()
	save()
	LeaderboardManager.sync_all_async()
	account_updated.emit()
	return {"success": true, "message": "Nom changé en : " + clean}

func update_secret_id(new_secret: String) -> Dictionary:
	if not is_logged_in():
		return {"success": false, "message": "Aucun compte connecté"}

	var regex = RegEx.new()
	regex.compile("[^\\p{L}\\p{N}_\\-]")
	var clean = regex.sub(new_secret.strip_edges(), "", true).substr(0, 20).strip_edges()
	if clean.length() < 3:
		return {"success": false, "message": "Identifiant trop court (min 3 caractères)"}

	secret_id = clean
	secret_hash = compute_secret_hash(clean)
	_save_active_to_accounts()
	save()
	LeaderboardManager.sync_all_async()
	return {"success": true, "message": "Nouvel identifiant secret enregistré !"}

func delete_account() -> Dictionary:
	if not is_logged_in():
		return {"success": false, "message": "Aucun compte connecté"}

	var old_u = username
	LeaderboardManager.delete_remote_player_async(old_u)
	var old_key = old_u.to_upper().strip_edges()
	if accounts.has(old_key):
		accounts.erase(old_key)

	username = ""
	secret_id = ""
	secret_hash = ""
	account_id = ""
	current_level = 1
	max_level_reached = 1
	total_levels_cleared = 0
	daily_tools = 0
	daily_crowns = 0
	streak_count = 0
	last_streak_period = ""
	custom_color = "cyan"
	tools_inventory = {"gem": 3, "hint": 5, "cross": 5}
	pending_cloud_sync = false

	save()
	LeaderboardManager.sync_all_async()
	account_switched.emit("", 1)
	account_updated.emit()
	inventory_updated.emit()
	return {"success": true, "message": "Compte '%s' supprimé définitivement." % old_u}

func logout() -> void:
	if is_logged_in():
		_save_active_to_accounts()
		LeaderboardManager.sync_all_async()
	username = ""
	secret_id = ""
	secret_hash = ""
	account_id = ""
	current_level = 1
	max_level_reached = 1
	total_levels_cleared = 0
	daily_tools = 0
	daily_crowns = 0
	streak_count = 0
	last_streak_period = ""
	custom_color = "cyan"
	tools_inventory = {"gem": 3, "hint": 5, "cross": 5}
	pending_cloud_sync = false
	save()
	account_switched.emit("", 1)
	account_updated.emit()
	inventory_updated.emit()

func login(uname: String) -> void:
	var clean = uname.strip_edges()
	if clean.is_empty():
		return
	var key = clean.to_upper()
	if accounts.has(key):
		var acc = accounts[key]
		_apply_account_dict(acc, acc.get("secret_id", "SEC-" + clean), acc.get("secret_hash", compute_secret_hash("SEC-" + clean)))
		account_switched.emit(username, current_level)
		account_updated.emit()
		inventory_updated.emit()
		return
	create_account(clean, "SEC-" + clean)


func fetch_cloud_account(uname: String) -> void:
	if not http_remote_sync:
		return
	if http_remote_sync.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		http_remote_sync.cancel_request()
	var url = "http://dreamlo.com/lb/%s/pipe-get/%s" % [LeaderboardManager.DREAMLO_PUBLIC, uname.uri_encode()]
	http_remote_sync.request(url, ["User-Agent: Gemdoku/1.0"], HTTPClient.METHOD_GET)

func _on_cloud_account_received(_res: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var raw = body.get_string_from_utf8().strip_edges()
	if raw.is_empty() or not "|" in raw:
		return
	var parts = raw.split("|")
	if parts.size() >= 4 and parts[0].to_upper() == username.to_upper():
		var cloud_lvl = parts[1].to_int()
		var cloud_tools = parts[2].to_int()
		var decoded = decode_dreamlo_text(parts[3])
		
		var old_lvl = current_level
		var cur_period = TimeService.get_current_period_id()
		var cloud_lr = decoded.get("last_reset_period", "")
		var cloud_ls = decoded.get("last_streak_period", "")
		if not cloud_lr.is_empty() and cloud_lr >= last_reset_period:
			last_reset_period = cloud_lr
		elif cloud_tools > 0 and last_reset_period < cur_period:
			last_reset_period = cur_period

		if cloud_lvl > current_level:
			current_level = cloud_lvl
			max_level_reached = max(max_level_reached, current_level)
			daily_tools = cloud_tools
			daily_crowns = decoded["crowns"]
			if not cloud_lr.is_empty():
				last_reset_period = cloud_lr
			pending_cloud_sync = false
			_save_active_to_accounts()
		elif cloud_lvl < current_level:
			# Progression locale supérieure (ex: hors-ligne) : LE CLIENT EST PRIORITAIRE
			pending_cloud_sync = true
		else:
			if not pending_cloud_sync:
				if last_reset_period == cur_period:
					daily_tools = max(daily_tools, cloud_tools)
				daily_crowns = max(daily_crowns, decoded["crowns"])

		# Réconciliation de l'inventaire d'aides (Timestamp Lamport / Last-Write-Wins)
		var cloud_inv_ts = int(decoded.get("inventory_timestamp", 0))
		if cloud_inv_ts > inventory_timestamp or inventory_timestamp == 0:
			tools_inventory["gem"] = max(0, decoded["gem"])
			tools_inventory["hint"] = max(0, decoded["hint"])
			tools_inventory["cross"] = max(0, decoded["cross"])
			inventory_timestamp = cloud_inv_ts
			_save_active_to_accounts()
		elif inventory_timestamp > cloud_inv_ts:
			pending_cloud_sync = true

		if not decoded["secret_hash"].is_empty() and secret_hash.is_empty():
			secret_hash = decoded["secret_hash"]
		if not decoded["last_crowned_period"].is_empty():
			if decoded["last_crowned_period"] > last_crowned_period:
				last_crowned_period = decoded["last_crowned_period"]

		var cloud_streak = int(decoded.get("streak", 0))
		if not cloud_ls.is_empty() and cloud_ls > last_streak_period:
			streak_count = cloud_streak
			last_streak_period = cloud_ls
		elif not last_streak_period.is_empty() and last_streak_period > cloud_ls:
			pending_cloud_sync = true
		else:
			if cloud_streak > streak_count:
				streak_count = cloud_streak
			if last_streak_period.is_empty() and not cloud_ls.is_empty():
				last_streak_period = cloud_ls
			elif last_streak_period.is_empty() and streak_count > 0:
				if last_reset_period == cur_period and daily_tools > 0:
					last_streak_period = cur_period
				else:
					last_streak_period = TimeService.get_previous_period_id()

		if decoded.has("color") and not decoded["color"].is_empty():
			if custom_color.is_empty():
				custom_color = decoded["color"]

		save()
		LeaderboardManager.sync_all_async()
		if current_level != old_lvl:
			account_switched.emit(username, current_level)
		account_updated.emit()
		inventory_updated.emit()

func check_daily_reset(player_rank: int = 999, top_player: String = "") -> Dictionary:
	var current_period = TimeService.get_current_period_id()

	# Si le joueur vient d'installer ou de se connecter sans période précédente enregistrée,
	# on initialise la période sans distribuer de récompense rétroactive
	if last_reset_period.is_empty():
		last_reset_period = current_period
		_save_active_to_accounts()
		save()
		return {"reset": false, "message": ""}

	# Si une synchronisation réseau est en cours pour un joueur connecté, on attend qu'elle se termine
	if LeaderboardManager.is_syncing and is_logged_in():
		return {"reset": false, "message": ""}

	# Si daily_crowns est à 0, purger toute période résiduelle pour garantir l'attribution
	if daily_crowns == 0:
		last_crowned_period = ""

	# Cas 1 : Changement de cycle (10h00 passées)
	if last_reset_period != current_period:
		var g_gain = 1
		var h_gain = 2
		var c_gain = 2
		var crowned = false
		var crown_awarded = false
		
		var prev_period = TimeService.get_previous_period_id()
		if not last_streak_period.is_empty():
			if last_streak_period != prev_period and last_streak_period != current_period:
				streak_count = 0
		else:
			if streak_count > 0:
				last_streak_period = prev_period
		
		if is_logged_in():
			var is_top = (not top_player.is_empty() and top_player.to_upper() == username.to_upper()) or (player_rank == 1)
			if is_top:
				if last_crowned_period != current_period:
					daily_crowns += 1
					last_crowned_period = current_period
					crowned = true
					crown_awarded = true
			
			if crowned or player_rank == 1:
				g_gain = 5; h_gain = 5; c_gain = 5
			elif player_rank <= 3:
				g_gain = 4; h_gain = 4; c_gain = 4
			elif player_rank <= 10:
				g_gain = 3; h_gain = 3; c_gain = 3
			elif player_rank <= 25:
				g_gain = 2; h_gain = 3; c_gain = 3
			else:
				g_gain = 1; h_gain = 2; c_gain = 2

			tools_inventory["gem"] = tools_inventory.get("gem", 0) + g_gain
			tools_inventory["hint"] = tools_inventory.get("hint", 0) + h_gain
			tools_inventory["cross"] = tools_inventory.get("cross", 0) + c_gain
			inventory_timestamp = max(inventory_timestamp + 1, int(Time.get_unix_time_from_system()))

		daily_tools = 0
		last_reset_period = current_period
		pending_cloud_sync = true
		save()
		inventory_updated.emit()
		var msg = "Reset 10h00 ! 👑 VOUS ÊTES #1 ! +1 Couronne et bonus !" if crown_awarded else "Reset 10h00 ! Récompense (Rang #%d) : +%d Gemmes, +%d Indices, +%d Croix !" % [player_rank, g_gain, h_gain, c_gain]
		var summary = {
			"rank": player_rank,
			"top_player": top_player,
			"crowned": crown_awarded,
			"gem_gain": g_gain,
			"hint_gain": h_gain,
			"cross_gain": c_gain,
			"streak": streak_count,
			"message": msg
		}
		daily_reset_detailed.emit(summary)
		daily_reset_occurred.emit(msg)
		return {
			"reset": true,
			"message": msg,
			"summary": summary
		}

	return {"reset": false, "message": ""}

func record_victory(tools_harvested: int) -> Dictionary:
	var cur_period = TimeService.get_current_period_id()
	var prev_period = TimeService.get_previous_period_id()
	if last_reset_period != cur_period:
		check_daily_reset()

	current_level += 1
	max_level_reached = max(max_level_reached, current_level)
	total_levels_cleared += 1
	daily_tools += tools_harvested

	if last_streak_period == cur_period:
		pass
	elif last_streak_period == prev_period:
		streak_count += 1
		last_streak_period = cur_period
	else:
		if streak_count > 0 and last_streak_period.is_empty():
			streak_count += 1
			last_streak_period = cur_period
		else:
			streak_count = 1
			last_streak_period = cur_period

	# Faible probabilité (20%) de gagner UNE SEULE aide aléatoire lors d'une victoire
	var won_aide: String = ""
	if randf() < 0.20:
		var aide_pool = ["gem", "hint", "cross"]
		won_aide = aide_pool[randi() % aide_pool.size()]
		tools_inventory[won_aide] = tools_inventory.get(won_aide, 0) + 1
		inventory_timestamp = max(inventory_timestamp + 1, int(Time.get_unix_time_from_system()))

	pending_cloud_sync = true
	save()
	LeaderboardManager.push_score_now()
	account_updated.emit()
	inventory_updated.emit()

	return {
		"tools_harvested": tools_harvested,
		"won_aide": won_aide
	}

func record_defeat() -> int:
	var lost = min(3, daily_tools)
	daily_tools = max(0, daily_tools - 3)
	pending_cloud_sync = true
	save()
	LeaderboardManager.push_score_now()
	account_updated.emit()
	inventory_updated.emit()
	return lost

func update_custom_color(col_key: String) -> void:
	var clean_key = col_key.to_lower().strip_edges()
	if USERNAME_COLORS.has(clean_key):
		custom_color = clean_key
		pending_cloud_sync = true
		_save_active_to_accounts()
		save()
		LeaderboardManager.push_score_now()
		account_updated.emit()

func set_vibrations_enabled(val: bool) -> void:
	vibrations_enabled = val
	save()

func to_dict() -> Dictionary:
	return {
		"account_id": account_id,
		"username": username,
		"secret_id": secret_id,
		"secret_hash": secret_hash,
		"current_level": current_level,
		"max_level_reached": max_level_reached,
		"total_levels_cleared": total_levels_cleared,
		"daily_tools": daily_tools,
		"daily_crowns": daily_crowns,
		"tools_inventory": tools_inventory,
		"inventory_timestamp": inventory_timestamp,
		"last_reset_period": last_reset_period,
		"last_crowned_period": last_crowned_period,
		"streak_count": streak_count,
		"last_streak_period": last_streak_period,
		"custom_color": custom_color,
		"pending_cloud_sync": pending_cloud_sync,
		"last_save_timestamp": last_save_timestamp,
		"music_enabled": music_enabled,
		"sfx_enabled": sfx_enabled,
		"vibrations_enabled": vibrations_enabled,
		"online_cache": online_cache,
		"accounts": accounts
	}

func _normalize_data(v: Variant) -> Variant:
	if v is Dictionary:
		var d: Dictionary = {}
		var keys = v.keys()
		keys.sort()
		for k in keys:
			d[k] = _normalize_data(v[k])
		return d
	elif v is Array:
		var arr: Array = []
		for item in v:
			arr.append(_normalize_data(item))
		return arr
	elif v is float:
		if is_equal_approx(v, floor(v)):
			return int(v)
		return v
	return v

func compute_hmac(json_str: String) -> String:
	var crypto = Crypto.new()
	var key_bytes = SAVE_SALT.to_utf8_buffer()
	var msg_bytes = json_str.to_utf8_buffer()
	var digest = crypto.hmac_digest(HashingContext.HASH_SHA256, key_bytes, msg_bytes)
	return digest.hex_encode()

func save() -> void:
	last_save_timestamp = Time.get_unix_time_from_system()
	_save_active_to_accounts()
	var data = to_dict()
	var norm = _normalize_data(data)
	var json_str = JSON.stringify(norm)
	var sig = compute_hmac(json_str)
	var payload = {"version": 1, "data": data, "signature": sig}
	
	var file = FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(payload, "\t"))
		file.close()

func _apply_loaded_data(data: Dictionary) -> void:
	account_id = str(data.get("account_id", ""))
	username = str(data.get("username", ""))
	secret_id = str(data.get("secret_id", ""))
	secret_hash = str(data.get("secret_hash", ""))
	if not username.is_empty() and secret_id.is_empty():
		if account_id.is_empty():
			account_id = str(randi()).sha256_text().substr(0, 8).to_upper()
		secret_id = account_id
		secret_hash = compute_secret_hash(secret_id)

	current_level = int(data.get("current_level", 1))
	max_level_reached = int(data.get("max_level_reached", current_level))
	total_levels_cleared = int(data.get("total_levels_cleared", 0))
	daily_tools = int(data.get("daily_tools", 0))
	daily_crowns = int(data.get("daily_crowns", 0))
	inventory_timestamp = int(data.get("inventory_timestamp", 0))
	var raw_inv = data.get("tools_inventory", {})
	tools_inventory = {
		"gem": max(0, int(raw_inv.get("gem", 3))),
		"hint": max(0, int(raw_inv.get("hint", 5))),
		"cross": max(0, int(raw_inv.get("cross", 5)))
	}
	var p = str(data.get("last_reset_period", ""))
	if p.is_empty():
		p = TimeService.get_current_period_id()
	last_reset_period = p
	last_crowned_period = str(data.get("last_crowned_period", ""))
	streak_count = int(data.get("streak_count", 0))
	last_streak_period = str(data.get("last_streak_period", ""))
	custom_color = str(data.get("custom_color", "cyan"))
	pending_cloud_sync = bool(data.get("pending_cloud_sync", false))
	music_enabled = bool(data.get("music_enabled", true))
	sfx_enabled = bool(data.get("sfx_enabled", true))
	vibrations_enabled = bool(data.get("vibrations_enabled", true))
	online_cache = data.get("online_cache", [])
	accounts = data.get("accounts", {})

func load_save() -> void:
	if not FileAccess.file_exists(SAVE_FILE):
		account_id = str(randi()).sha256_text().substr(0, 8).to_upper()
		username = ""
		secret_id = ""
		secret_hash = ""
		current_level = 1
		max_level_reached = 1
		total_levels_cleared = 0
		daily_tools = 0
		daily_crowns = 0
		tools_inventory = {"gem": 3, "hint": 5, "cross": 5}
		streak_count = 0
		last_streak_period = ""
		last_crowned_period = ""
		custom_color = "cyan"
		pending_cloud_sync = false
		music_enabled = true
		sfx_enabled = true
		vibrations_enabled = true
		online_cache = []
		accounts = {}
		last_reset_period = TimeService.get_current_period_id()
		save()
		return

	var file = FileAccess.open(SAVE_FILE, FileAccess.READ)
	if not file:
		return
	var content = file.get_as_text()
	file.close()

	var test_json = JSON.new()
	if test_json.parse(content) != OK:
		return
	var payload = test_json.get_data()
	var data = payload.get("data", {})
	var sig = payload.get("signature", "")
	
	var norm = _normalize_data(data)
	if compute_hmac(JSON.stringify(norm)) != sig:
		print("[SÉCURITÉ] Sauvegarde altérée. Restauration de sécurité.")
		return

	_apply_loaded_data(data)
