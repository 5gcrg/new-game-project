extends CharacterBody3D

var SPEED = 5.0
const JUMP_VELOCITY = 4.5
var player_name: String = "Unnamed"
var role: String = ""
var is_frozen: bool = false  # Add frozen state
@export var health: int = 100
@export var mouse_sensitivity: float = 0.001
@onready var camera = $Camera3D
@onready var flashlight = $Camera3D/Flashlight

func _enter_tree() -> void:
	set_multiplayer_authority(name.to_int())
	
func _ready() -> void:
	
	if is_multiplayer_authority():
		camera.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		camera.current = false
	if not flashlight and has_node("Camera3D/Flashlight"):
		flashlight = get_node("Camera3D/Flashlight")

func set_frozen(frozen: bool) -> void:
	is_frozen = frozen
	if frozen:
		velocity = Vector3.ZERO
		print("🧊 Player frozen!")
	else:
		print("🔥 Player unfrozen!")

func set_player_role(new_role: String) -> void:
	role = new_role
	if role == "Seeker":
		SPEED = 7.0
	else:
		SPEED = 5.0
	
	print("🎮 Player %s role set to %s, speed: %s" % [name, role, SPEED])
	
	# Update flashlight immediately
	if flashlight and flashlight.has_method("update_flashlight_visibility"):
		flashlight.update_flashlight_visibility()
		print("✅ Flashlight visibility updated for %s" % role)
	else:
		print("❌ Flashlight not found or method missing")
		# Try to get it if it wasn't set
		if has_node("Camera3D/Flashlight"):
			flashlight = get_node("Camera3D/Flashlight")
			if flashlight.has_method("update_flashlight_visibility"):
				flashlight.update_flashlight_visibility()
				print("✅ Flashlight found and updated")

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or is_frozen:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.rotate_x(-event.relative.y * mouse_sensitivity)
		camera.rotation.x = clampf(camera.rotation.x, -deg_to_rad(70), deg_to_rad(70))
		
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority() or is_frozen:
		return
		
	if not is_on_floor():
		velocity += get_gravity() * delta
	
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var input_dir := Input.get_vector("left", "right", "up", "down")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
	move_and_slide()
	
func reset_velocity() -> void:
	velocity = Vector3.ZERO



func _on_exit_pressed() -> void:
	get_tree().quit()
