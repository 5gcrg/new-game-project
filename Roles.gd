extends Node

var roles = {}       # player Node -> role

func set_role(player: Node, role: String) -> void:
	roles[player] = role
	print("%s is now %s" % [player.name, role])

func get_role(player: Node) -> String:
	return roles.get(player, "")

func is_seeker(player: Node) -> bool:
	return roles.get(player, "") == "Seeker"

func is_hider(player: Node) -> bool:
	return roles.get(player, "") == "Hider"

func clear_roles() -> void:
	roles.clear()
