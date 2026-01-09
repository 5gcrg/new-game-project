extends Node3D

@onready var raycast = $RayCast3D
@onready var light = $SpotLight3D
var flash_on = false
var can_tag = true
var tag_cooldown = 1.0
var cooldown_timer = 0.0
var cooldown_time = 5.0
var cooldown = 0.0

func _ready() -> void:
	flash_on = false
	raycast.enabled = true
	light.visible = false
	self.hide()
	can_tag = true

func get_player() -> Node:
	var camera = get_parent()
	if camera:
		return camera.get_parent()
	return null

func update_flashlight_visibility():
	var player = get_player()
	
	if player == null:
		print("ERROR: Could not find player node!")
		return
	
	if Roles.is_seeker(player):
		self.show()
	else:
		self.hide()
		light.visible = false
		flash_on = false
		can_tag = true

func _input(event: InputEvent) -> void:
	var player = get_player()
	
	if player == null:
		return
	
	if not player.is_multiplayer_authority():
		return
		
	if not Roles.is_seeker(player):
		return
	
	if event.is_action_pressed("flashlight_on") and cooldown == 0:
		flash_on = !flash_on
		rpc("sync_flashlight", flash_on)

@rpc("any_peer", "call_local")
func sync_flashlight(is_on: bool):
	flash_on = is_on
	light.visible = is_on

func _process(delta: float) -> void:
	var player = get_player()
	
	if player == null:
		return
	

	if cooldown > 0:
		cooldown -= delta
		if cooldown <= 0:
			cooldown  = 0
			can_tag = true
			print("Cooldown finished! ", cooldown, " can tag ", can_tag)
	if Input.is_action_just_pressed("flashlight_on") and cooldown == 0 and flash_on:
		cooldown = cooldown_time
		print("flashlight toggled, cooldown started: ", cooldown)
		

	# Only process for the local player
	if not player.is_multiplayer_authority():
		return
		
	# Only process if player is seeker and flashlight is on
	if not Roles.is_seeker(player):
		return
		
	if not flash_on:
		return
	
	
	if raycast.is_colliding():
		var hit = raycast.get_collider()
		
		if can_tag and hit != player and hit is CharacterBody3D:
			if Roles.is_hider(hit):
				print("🎯 TAGGING HIDER: ", hit.name)
				tag_player(hit)
				
				# Start cooldown
				can_tag = false
				cooldown_timer = tag_cooldown

func tag_player(hider: Node) -> void:
	var multiplayer_manager = get_tree().root.get_node_or_null("Game")
	
	if not multiplayer_manager:
		multiplayer_manager = get_tree().root.get_node_or_null("game")
	
	if multiplayer_manager and multiplayer_manager.has_method("request_tag"):
		var hider_id = int(hider.name)
		print("📡 Sending tag request for player: ", hider_id)
		
		# If we're the server, call directly. Otherwise, send RPC to server.
		if multiplayer.is_server():
			multiplayer_manager.request_tag(hider_id)
		else:
			multiplayer_manager.rpc_id(1, "request_tag", hider_id)
	else:
		print("❌ ERROR: Could not find Game node or request_tag method!")
