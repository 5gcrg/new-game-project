extends CanvasLayer

@onready var player_list = $VBoxContainer
@onready var start_btn = $Button

# SERVER owns this
var player_names := {}
var ready_status := {}

func _ready():
	print("Lobby loaded. Is server:", multiplayer.is_server())

	# Show the button for everyone
	start_btn.visible = true

	# Set text depending on role
	if multiplayer.is_server():
		start_btn.text = "Start"
	else:
		start_btn.text = "Ready"

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	# SERVER registers itself
	if multiplayer.is_server():
		player_names[multiplayer.get_unique_id()] = GlobalName.player_name
		_sync_names()
	else:
		# CLIENT sends name to server (server is always ID 1)
		rpc_id(1, "register_name", GlobalName.player_name)

	_update_players()


# ============================
# SERVER: RECEIVE NAME
# ============================
@rpc("any_peer")
func register_name(name: String):
	if not multiplayer.is_server():
		return

	var id := multiplayer.get_remote_sender_id()
	player_names[id] = name
	print("Registered:", name, "ID:", id)

	_sync_names()

# ============================
# SERVER → ALL CLIENTS
# ============================
func _sync_names():
	rpc("sync_player_names", player_names)

@rpc("authority", "call_local")
func sync_player_names(names: Dictionary):
	player_names = names
	_update_players()

# ============================
# PEER EVENTS
# ============================
func _on_peer_connected(id: int):
	print("Peer connected:", id)
	if multiplayer.is_server():
		_sync_names()

func _on_peer_disconnected(id: int):
	print("Peer disconnected:", id)
	if multiplayer.is_server():
		player_names.erase(id)
		_sync_names()

# ============================
# UI
# ============================
func _update_players():
	for c in player_list.get_children():
		c.queue_free()

	for id in player_names.keys():
		var label := Label.new()
		label.text = player_names[id]
		player_list.add_child(label)


func _on_button_pressed() -> void:
	var my_id = multiplayer.get_unique_id()

	if multiplayer.is_server():
		# Server clicks Start → mark itself ready first
		ready_status[my_id] = true
		_sync_ready_status_to_clients()

		# Only start if everyone ready
		_check_all_ready()
	else:
		# Client clicks Ready → mark itself ready
		ready_status[my_id] = true
		rpc_id(1, "set_player_ready", my_id, true)
		start_btn.disabled = true  # optional: prevent double-click


func _check_all_ready():
	if not multiplayer.is_server():
		return

	for id in player_names.keys():
		if not ready_status.has(id) or ready_status[id] == false:
			print("Not everyone is ready yet")
			return  # someone is not ready

	print("✅ All players ready! Starting game...")
	rpc("_start_game")  # safe RPC call


func _sync_ready_status_to_clients():
	rpc("sync_ready_status", ready_status)


# ------------------------
# Called when host presses Start OR all players are ready
# ------------------------
@rpc("authority", "call_local")
func _start_game():
	if not multiplayer.is_server():
		return  # Only server starts
	print("Starting game...")
	var peer_ids = player_names.keys()
	if peer_ids.size() == 0:
		push_error("No players in lobby!")
		return
	var seeker_id = peer_ids[randi() % peer_ids.size()]
	print("Player %d is chosen as Seeker" % seeker_id)
	for peer_id in peer_ids:
		if peer_id == seeker_id:
			Roles.set_role_name_for_peer(peer_id, "Seeker")
		else:
			Roles.set_role_name_for_peer(peer_id, "Hider")

	# Notify all clients to load the game scene
	rpc("show_game")

@rpc("authority", "call_local")
func show_game():
	# Hide the lobby UI
	self.visible = false  # or $VBoxContainer if your lobby is that node
	start_btn.visible = false

	# Now you can enable the game world
	$"..".visible = true  # your game root node
	print("Game started!")


@rpc("authority", "call_local")
func load_game_scene():
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	self.queue_free()
	print("Game loaded!")


@rpc("authority", "call_local")
func sync_ready_status(status: Dictionary):
	ready_status = status
	_update_player_list_ui()


@rpc("any_peer")
func set_player_ready(peer_id: int, ready: bool):
	if not multiplayer.is_server():
		return

	ready_status[peer_id] = ready
	print("Player %d ready = %s" % [peer_id, ready])

	_check_all_ready()
	_sync_ready_status_to_clients()


func _update_player_list_ui():
	# Clear old UI
	for c in player_list.get_children():
		c.queue_free()

	# Add each player
	for peer_id in player_names.keys():
		var hbox := HBoxContainer.new()
		
		var name_label := Label.new()
		name_label.text = player_names[peer_id]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var ready_label := Label.new()
		var is_ready = ready_status.get(peer_id, false)
		if is_ready:
			ready_label.text = "Ready"
			ready_label.modulate = Color.GREEN
		else:
			ready_label.text = "Not Ready"
			ready_label.modulate = Color.RED

		hbox.add_child(name_label)
		hbox.add_child(ready_label)

		player_list.add_child(hbox)


func _on_create_pressed() -> void:
	pass # Replace with function body.


func _on_join_pressed() -> void:
	pass # Replace with function body.


func _on_exit_pressed() -> void:
	pass # Replace with function body.


func _on_join_btn_pressed() -> void:
	pass # Replace with function body.
