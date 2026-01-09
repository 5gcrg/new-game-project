extends Node3D

@onready var menu_name = $Menu/Panel/VBoxContainer/LineEdit
@onready var MENU = $Menu
@onready var vbox1 = $Menu/Panel/VBoxContainer
@onready var join_menu = $Menu/Panel/VBoxContainer2
@onready var join_text = $Menu/Panel/VBoxContainer2/LineEdit
@onready var lobby = $lobby
@onready var button = $lobby/Button
@onready var lobby_container = $lobby/VBoxContainer
@onready var seeker_spawn_area = $Seeker
@onready var hider_spawn_area = $Hider
@onready var menu = $Control
var enet_peer = ENetMultiplayerPeer.new()

const PLAYER = preload("res://scenes/player.tscn")

const PORT = 6969
const DEFAULT_ADDRESS = "localhost"

var ready_stats = {}
var countdown_label: Label = null
var game_timer_label: Label = null
var game_time_remaining: int = 180  # 3 minutes in seconds
var game_timer_active: bool = false
var game_in_progress: bool = false  # ✅ ADD THIS

var random_names: Array = [
	"Arden",
	"Lyra",
	"Kael",
	"Mira",
	"Thorne",
	"Selene",
	"Darius",
	"Elara",
	"Orion",
	"Nyx"
]

func _ready() -> void:
	multiplayer.peer_disconnected.connect(remove_player)
	multiplayer.peer_connected.connect(_on_peer_connected)
	menu.hide()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			menu.show()
			print("menu showed!")
		else:
			menu.hide()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			print("menu hidden!")

func _process(delta: float) -> void:
	if game_timer_active and game_timer_label:
		update_game_timer()

func update_game_timer():
	var minutes = game_time_remaining / 60
	var seconds = game_time_remaining % 60
	game_timer_label.text = "Time: %02d:%02d" % [minutes, seconds]
	
	# Change color as time runs out
	if game_time_remaining <= 30:
		game_timer_label.add_theme_color_override("font_color", Color.RED)
	elif game_time_remaining <= 60:
		game_timer_label.add_theme_color_override("font_color", Color.YELLOW)

func _on_create_pressed() -> void:
	enet_peer.create_server(PORT)
	multiplayer.multiplayer_peer = enet_peer
	MENU.hide()
	lobby.show()

	var peer_id = multiplayer.get_unique_id()
	var chosen_name = menu_name.text.strip_edges()
	if chosen_name == "":
		chosen_name = random_names.pick_random()
	chosen_name += str(peer_id)
	button.text = "Start"
	Players.players.append({"name": chosen_name, "id": peer_id})
	set_ready(peer_id, false)
	
	rpc("sync_lobby", Players.players, ready_stats)

func _on_join_pressed() -> void:
	vbox1.hide()
	join_menu.show()

func remove_player(peer_id):
	for i in range(Players.players.size()):
		if Players.players[i]["id"] == peer_id:
			Players.players.remove_at(i)
			ready_stats.erase(peer_id)
			rpc("sync_lobby", Players.players, ready_stats)
			rpc("_log_quit", peer_id)
			break

func _on_exit_pressed() -> void:
	pass

func _on_join_btn_pressed() -> void:
	var ip_addr = join_text.text.strip_edges()
	if ip_addr == "":
		ip_addr = DEFAULT_ADDRESS

	enet_peer.create_client(ip_addr, PORT)
	multiplayer.multiplayer_peer = enet_peer

	MENU.hide()
	lobby.show()
	button.text = "Ready"

	multiplayer.connected_to_server.connect(_on_connected_to_server)

@rpc("any_peer")
func request_sync_list():
	var sender_id = multiplayer.get_remote_sender_id()
	rpc_id(sender_id, "sync_lobby", Players.players, ready_stats)

func _on_connected_to_server():
	var chosen_name = menu_name.text.strip_edges()
	if chosen_name == "":
		chosen_name = random_names.pick_random()
	chosen_name += str(multiplayer.get_unique_id())
	rpc_id(1, "register_name", chosen_name)

@rpc("any_peer")
func register_name(name: String):
	# ✅ CHECK IF GAME IS IN PROGRESS
	if game_in_progress:
		var peer_id = multiplayer.get_remote_sender_id()
		print("❌ Player %d tried to join during active game - REJECTED" % peer_id)
		rpc_id(peer_id, "notify_game_in_progress")
		# Disconnect the player
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		return
	
	var peer_id = multiplayer.get_remote_sender_id()
	add_player(peer_id, name)

# ✅ ADD THIS NEW RPC
@rpc("authority", "call_local")
func notify_game_in_progress():
	# Show error message to rejected player
	var error_label = Label.new()
	error_label.text = "Game already in progress!\nPlease try again later."
	error_label.add_theme_font_size_override("font_size", 36)
	error_label.add_theme_color_override("font_color", Color.RED)
	error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error_label.anchor_left = 0.5
	error_label.anchor_right = 0.5
	error_label.anchor_top = 0.5
	error_label.anchor_bottom = 0.5
	error_label.offset_left = -300
	error_label.offset_right = 300
	error_label.offset_top = -50
	error_label.offset_bottom = 50
	add_child(error_label)
	
	await get_tree().create_timer(3.0).timeout
	get_tree().quit()  # Close the game for the rejected player

func add_player(peer_id: int, chosen_name: String):
	Players.players.append({"name": chosen_name, "id": peer_id})
	set_ready(peer_id, false)
	rpc("sync_lobby", Players.players, ready_stats)

@rpc("any_peer", "call_local")
func sync_lobby(players: Array, ready_status: Dictionary):
	ready_stats = ready_status
	clear_lobby_list()
	for player in players:
		var is_ready = ready_stats.get(player["id"], false)
		add_label_to_list(player["id"], player["name"], is_ready)
		
func add_label_to_list(peer_id: int, name: String, is_ready: bool = false):
	var lobby_item = preload("res://scenes/lobby_item.tscn").instantiate()
	var name_label = lobby_item.get_node("MarginContainer/HBoxContainer/Name")
	var status_label = lobby_item.get_node("MarginContainer/HBoxContainer/Status")

	name_label.text = name
	lobby_item.name = "LobbyItem_" + str(peer_id)
	
	if is_ready:
		status_label.text = "Ready"
		status_label.modulate = Color.GREEN
	else:
		status_label.text = "Not Ready"
		status_label.modulate = Color.RED

	lobby_container.add_child(lobby_item)

func clear_lobby_list():
	for child in lobby_container.get_children():
		child.queue_free()

@rpc("any_peer", "call_local")
func sync_list(players: Array):
	clear_lobby_list()
	for player in players:
		var is_ready = ready_stats.get(player["id"], false)
		add_label_to_list(player["id"], player["name"], is_ready)

func set_ready(peer_id: int, is_ready: bool):
	ready_stats[peer_id] = is_ready

@rpc("any_peer", "call_local")
func toggle_ready(peer_id: int, is_ready: bool):
	ready_stats[peer_id] = is_ready
	
	var lobby_item = lobby_container.get_node_or_null("LobbyItem_" + str(peer_id))
	if lobby_item:
		var status_label = lobby_item.get_node("MarginContainer/HBoxContainer/Status")
		if is_ready:
			status_label.text = "Ready"
			status_label.modulate = Color.GREEN
		else:
			status_label.text = "Not Ready"
			status_label.modulate = Color.RED
	
	if multiplayer.is_server() and all_ready():
		print("All players ready! Starting game in 3 seconds...")
		await get_tree().create_timer(3.0).timeout
		rpc("start_game")

func all_ready() -> bool:
	if ready_stats.size() == 0:
		return false
	for id in ready_stats.keys():
		if not ready_stats[id]:
			return false
	return true

@rpc("any_peer", "call_local", "reliable")
func start_game():
	game_in_progress = true  # ✅ SET GAME AS IN PROGRESS
	lobby.hide()
	
	# Create game timer
	create_game_timer()
	
	for player_info in Players.players:
		var player = PLAYER.instantiate()
		player.name = str(player_info["id"])
		player.add_to_group("players")
		add_child(player)

	await get_tree().process_frame
	
	if multiplayer.is_server():
		assign_roles()

func create_game_timer():
	game_timer_label = Label.new()
	game_timer_label.add_theme_font_size_override("font_size", 48)
	game_timer_label.add_theme_color_override("font_color", Color.WHITE)
	game_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_timer_label.anchor_left = 0.5
	game_timer_label.anchor_right = 0.5
	game_timer_label.anchor_top = 0.0
	game_timer_label.anchor_bottom = 0.0
	game_timer_label.offset_left = -150
	game_timer_label.offset_right = 150
	game_timer_label.offset_top = 20
	game_timer_label.offset_bottom = 80
	game_timer_label.text = "Time: 03:00"
	add_child(game_timer_label)
		
func assign_roles():
	if Players.players.size() == 0:
		return
	
	randomize()
	var seeker_index = randi() % Players.players.size()
	
	print("=== ROLE ASSIGNMENT ===")
	print("Seeker will be index: %d out of %d players" % [seeker_index, Players.players.size()])
	
	for i in range(Players.players.size()):
		var player_id = Players.players[i]["id"]
		var role = "Seeker" if i == seeker_index else "Hider"
		var spawn_pos = get_seeker_spawn_position() if role == "Seeker" else get_hider_spawn_position()
		
		print("Assigning %s to player %d (%s)" % [role, player_id, Players.players[i]["name"]])
		rpc("set_player_role", player_id, role, spawn_pos)
	
	print("Starting 15 second countdown...")
	rpc("start_countdown")

@rpc("any_peer", "call_local", "reliable")
func start_countdown():
	countdown_label = Label.new()
	countdown_label.add_theme_font_size_override("font_size", 72)
	countdown_label.add_theme_color_override("font_color", Color.YELLOW)
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.anchor_left = 0.5
	countdown_label.anchor_right = 0.5
	countdown_label.anchor_top = 0.3
	countdown_label.anchor_bottom = 0.3
	countdown_label.offset_left = -200
	countdown_label.offset_right = 200
	add_child(countdown_label)
	
	for i in range(3, 0, -1):
		countdown_label.text = str(i)
		await get_tree().create_timer(1.0).timeout
	
	countdown_label.text = "GO!"
	countdown_label.add_theme_color_override("font_color", Color.GREEN)
	await get_tree().create_timer(1.0).timeout
	
	countdown_label.queue_free()
	countdown_label = null
	
	rpc("unfreeze_seeker")
	
	# Start the game timer
	if multiplayer.is_server():
		rpc("start_game_timer")
	
	print("Game has begun! Seekers can now hunt!")

@rpc("any_peer", "call_local", "reliable")
func start_game_timer():
	game_timer_active = true
	game_time_remaining = 180  
	
	# ✅ Only the server should count down and sync
	if not multiplayer.is_server():
		return
	
	# Countdown every second
	while game_time_remaining > 0:
		await get_tree().create_timer(1.0).timeout
		game_time_remaining -= 1
		rpc("sync_game_timer", game_time_remaining)
	
	# Time's up!
	rpc("end_game", "time")

@rpc("any_peer", "call_local")
func sync_game_timer(time_left: int):
	game_time_remaining = time_left

@rpc("any_peer", "call_local")
func end_game(reason: String):
	game_timer_active = false
	game_in_progress = false
	
	var end_label = Label.new()
	end_label.add_theme_font_size_override("font_size", 64)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_label.anchor_left = 0.5
	end_label.anchor_right = 0.5
	end_label.anchor_top = 0.4
	end_label.anchor_bottom = 0.4
	end_label.offset_left = -300
	end_label.offset_right = 300
	end_label.offset_top = -50
	end_label.offset_bottom = 50
	
	if reason == "time":
		end_label.text = "TIME'S UP! Hiders Win!"
		end_label.add_theme_color_override("font_color", Color.GREEN)
	elif reason == "seekers":
		end_label.text = "ALL HIDERS TAGGED! SEEKERS WIN!"
		end_label.add_theme_color_override("font_color", Color.RED)
	else:
		end_label.text = "All Hiders Tagged! Seekers Win!"
		end_label.add_theme_color_override("font_color", Color.RED)
	
	add_child(end_label)

	
	print("Game Over: %s" % end_label.text)

@rpc("any_peer", "call_local", "reliable")
func unfreeze_seeker():
	var player = get_node_or_null(str(multiplayer.get_unique_id()))
	if player and player.has_method("set_frozen"):
		player.set_frozen(false)

@rpc("any_peer", "call_local", "reliable")
func set_player_role(player_id: int, role: String, spawn_pos: Vector3):
	await get_tree().create_timer(0.2).timeout
	
	var player = get_node_or_null(str(player_id))
	if player:
		player.global_position = spawn_pos
		
		Roles.set_role(player, role)
		
		if player.has_method("set_player_role"):
			player.set_player_role(role)
		
		if role == "Seeker" and player.has_method("set_frozen"):
			player.set_frozen(true)
		
		var player_name = ""
		for p in Players.players:
			if p["id"] == player_id:
				player_name = p["name"]
				break
		print("🎭 %s (ID: %s) is now a %s" % [player_name, player_id, role])
		
		if player_id == multiplayer.get_unique_id():
			show_role_notification(role)
	else:
		print("ERROR: Player node not found: ", player_id)

func get_hider_spawn_position() -> Vector3:
	if hider_spawn_area:
		var spawn_shape = hider_spawn_area.get_node("CollisionShape3D")
		if spawn_shape and spawn_shape.shape is BoxShape3D:
			var box_shape = spawn_shape.shape as BoxShape3D
			var extents = box_shape.size / 2.0
			
			var random_pos = Vector3(
				randf_range(-extents.x, extents.x),
				0,
				randf_range(-extents.z, extents.z)
			)
			return hider_spawn_area.global_position + random_pos
		else:
			return hider_spawn_area.global_position
	else:
		return Vector3(5, 1, 5)

func show_role_notification(role: String):
	var label = Label.new()
	label.text = "You are a " + role + "!"
	label.add_theme_font_size_override("font_size", 48)
	
	if role == "Seeker":
		label.add_theme_color_override("font_color", Color.RED)
	else:
		label.add_theme_color_override("font_color", Color.GREEN)
	
	label.position = Vector2(get_viewport().size.x / 2 - 200, 100)
	add_child(label)
	
	await get_tree().create_timer(3.0).timeout
	label.queue_free()

func _on_button_pressed() -> void:
	var peer_id = multiplayer.get_unique_id()
	
	if multiplayer.is_server():
		if all_ready():
			rpc("start_game")
		else:
			var is_ready = not ready_stats.get(peer_id, false)
			rpc("toggle_ready", peer_id, is_ready)
	else:
		var is_ready = not ready_stats.get(peer_id, false)
		rpc("toggle_ready", peer_id, is_ready)
		button.text = "Not Ready" if is_ready else "Ready"
		
func _on_peer_connected(peer_id: int) -> void:
	pass

@rpc("authority", "call_local", "reliable")
func convert_to_seeker(player_id: int):
	print("🔄 Converting player %s to Seeker..." % player_id)
	
	var player = get_node_or_null(str(player_id))
	if not player:
		print("❌ Player not found for conversion:", player_id)
		return

	print("✅ Player found: ", player.name)
	
	Roles.set_role(player, "Seeker")
	print("✅ Role set in Roles singleton")

	if player.has_method("set_player_role"):
		player.set_player_role("Seeker")
		print("✅ set_player_role() called")
	else:
		print("❌ Player doesn't have set_player_role method!")

	player.global_position = get_seeker_spawn_position()
	player.velocity = Vector3.ZERO
	print("✅ Player teleported to seeker spawn")
	
	if player_id == multiplayer.get_unique_id():
		show_conversion_notification()

	print("⚡ Player", player_id, "converted to Seeker - COMPLETE")

func get_seeker_spawn_position() -> Vector3:
	if seeker_spawn_area:
		var spawn_shape = seeker_spawn_area.get_node("CollisionShape3D")
		if spawn_shape and spawn_shape.shape is BoxShape3D:
			var box_shape = spawn_shape.shape as BoxShape3D
			var extents = box_shape.size / 2.0
			
			var random_pos = Vector3(
				randf_range(-extents.x, extents.x),
				0,
				randf_range(-extents.z, extents.z)
			)
			return seeker_spawn_area.global_position + random_pos
		else:
			return seeker_spawn_area.global_position
	else:
		return Vector3(0, 1, 0)

func show_conversion_notification():
	var label = Label.new()
	label.text = "You've been tagged! You're now a Seeker!"
	label.add_theme_font_size_override("font_size", 36)
	label.add_theme_color_override("font_color", Color.RED)
	label.position = Vector2(get_viewport().size.x / 2 - 300, 100)
	add_child(label)
	
	await get_tree().create_timer(3.0).timeout
	label.queue_free()

@rpc("any_peer", "call_remote", "reliable")
func request_tag(target_id: int):
	if not multiplayer.is_server():
		return
	
	var sender_id = multiplayer.get_remote_sender_id()
	
	# If sender_id is 0, it means it was called locally (server calling itself)
	if sender_id == 0:
		sender_id = 1  # Server is always peer ID 1
	
	var seeker = get_node_or_null(str(sender_id))
	var target = get_node_or_null(str(target_id))

	if not seeker or not target:
		return
	if not Roles.is_seeker(seeker):
		return
	if not Roles.is_hider(target):
		return

	# Server cooldown
	var now := Time.get_ticks_msec()
	if seeker.has_meta("last_tag"):
		if now - seeker.get_meta("last_tag") < 1000:
			return
	seeker.set_meta("last_tag", now)

	# Distance check
	if seeker.global_position.distance_to(target.global_position) > 8.0:
		return

	rpc("convert_to_seeker", target_id)
	check_win_condition()


func check_win_condition():
	for player in get_tree().get_nodes_in_group("players"):
		if Roles.is_hider(player):
			return  # Still hiders alive

	# No hiders left
	rpc("end_game", "seekers")


func _on_resume_pressed() -> void:
	menu.hide()


func _on_backtomenu_pressed() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	# Clear singletons
	
	Players.players.clear()
	Roles.clear_roles()
	get_tree().reload_current_scene()
	
@rpc("any_peer", "call_local", "reliable")
func _log_quit(peer_id: int) -> void:
	print("Peer %s quit" % peer_id)
