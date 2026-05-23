extends Node

const SERVER_PORT = 7777
const MAX_PLAYERS = 16
const SERVER_ADDRESS = "127.0.0.1"

var players: Dictionary = {}
var player_scene = preload("res://Player.tscn")
var _world: Node3D = null

func _ready():
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	await get_tree().process_frame
	_cache_world()

	if OS.has_feature("dedicated_server") or DisplayServer.get_name() == "headless":
		start_server()
	elif OS.has_feature("server"):
		start_server()
		await get_tree().create_timer(0.2).timeout
		connect_to_server(SERVER_ADDRESS)
	else:
		await get_tree().create_timer(0.2).timeout
		connect_to_server(SERVER_ADDRESS)

func _cache_world() -> void:
	_world = get_tree().get_first_node_in_group("world")
	if not _world:
		_world = get_node_or_null("/root/World")
	if not _world:
		for child in get_tree().root.get_children():
			if child.name == "World":
				_world = child
				break
	if _world:
		print("[SERVER] World node found: ", _world.get_path())
	else:
		push_error("[SERVER] World node not found")

func _get_world() -> Node3D:
	if not is_instance_valid(_world):
		_cache_world()
	return _world

func start_server() -> void:
	print("[SERVER] Starting dedicated server on port ", SERVER_PORT)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(SERVER_PORT, MAX_PLAYERS)
	if err != OK:
		push_error("[SERVER] Failed to start server: " + str(err))
		return
	multiplayer.multiplayer_peer = peer
	print("[SERVER] Server started. Waiting for connections...")
	# Spawn host player if this is a listen server (non-headless)
	if not (OS.has_feature("dedicated_server") or DisplayServer.get_name() == "headless"):
		call_deferred("_spawn_player_for_all", 1)

func connect_to_server(address: String) -> void:
	print("[CLIENT] Connecting to ", address, ":", SERVER_PORT)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, SERVER_PORT)
	if err != OK:
		push_error("[CLIENT] Failed to create client: " + str(err))
		return
	multiplayer.multiplayer_peer = peer

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	print("[SERVER] Peer connected: ", id)
	_spawn_player_for_all(id)

func _on_peer_disconnected(id: int) -> void:
	print("[SERVER/CLIENT] Peer disconnected: ", id)
	if multiplayer.is_server():
		rpc("_despawn_player_remote", id)
		_despawn_player_local(id)

func _on_connected_to_server() -> void:
	print("[CLIENT] Connected! My peer ID: ", multiplayer.get_unique_id())

func _on_connection_failed() -> void:
	push_error("[CLIENT] Connection failed. Retrying in 3 s...")
	await get_tree().create_timer(3.0).timeout
	connect_to_server(SERVER_ADDRESS)

func _on_server_disconnected() -> void:
	push_error("[CLIENT] Server disconnected. Retrying in 3 s...")
	multiplayer.multiplayer_peer = null
	await get_tree().create_timer(3.0).timeout
	connect_to_server(SERVER_ADDRESS)

func _spawn_player_for_all(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_spawn_player_local(peer_id)
	rpc("_spawn_player_remote", peer_id)

func _spawn_player_local(peer_id: int) -> void:
	var world := _get_world()
	if not world:
		push_error("[SERVER] World not ready for peer %d" % peer_id)
		return
	if players.has(peer_id) and is_instance_valid(players[peer_id]):
		return
	var player = player_scene.instantiate()
	player.name = str(peer_id)
	var spawn_index := players.size()
	var spawn_pos := Vector3(spawn_index * 2.0, 4.0, 0.0)
	player.target_pos = spawn_pos
	player.position = spawn_pos
	player.set_multiplayer_authority(peer_id)
	world.add_child(player)
	players[peer_id] = player
	print("[SERVER] Spawned player for peer %d at %s" % [peer_id, player.target_pos])

@rpc("authority", "call_remote", "reliable")
func _spawn_player_remote(peer_id: int) -> void:
	var world := _get_world()
	if not world:
		await get_tree().process_frame
		world = _get_world()
	if not world:
		push_error("[CLIENT] World not ready for peer %d" % peer_id)
		return
	if players.has(peer_id) and is_instance_valid(players[peer_id]):
		return
	var player = player_scene.instantiate()
	player.name = str(peer_id)
	var spawn_index := players.size()
	var spawn_pos := Vector3(spawn_index * 2.0, 4.0, 0.0)
	player.target_pos = spawn_pos
	player.position = spawn_pos
	player.set_multiplayer_authority(peer_id)
	world.add_child(player)
	players[peer_id] = player
	print("[CLIENT] Spawned replicated player for peer %d" % peer_id)

@rpc("authority", "call_remote", "reliable")
func _despawn_player_remote(peer_id: int) -> void:
	_despawn_player_local(peer_id)

func _despawn_player_local(peer_id: int) -> void:
	if players.has(peer_id):
		if is_instance_valid(players[peer_id]):
			players[peer_id].queue_free()
		players.erase(peer_id)
		print("[SERVER] Despawned player for peer ", peer_id)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _receive_player_state(peer_id: int, pos: Vector3, rot_y: float, vel: Vector3, sprinting: bool) -> void:
	if multiplayer.is_server():
		if players.has(peer_id) and is_instance_valid(players[peer_id]):
			var player = players[peer_id]
			player.target_pos = pos
			player.position = pos
			player.target_dir = rot_y
			player.rotation.y = rot_y
			player.sync_velocity = vel
			player.is_sprinting = sprinting
		rpc("_apply_remote_player_state", peer_id, pos, rot_y, vel, sprinting)
		return
	if not players.has(peer_id):
		return
	var player = players[peer_id]
	if not is_instance_valid(player):
		return
	if player.is_multiplayer_authority():
		return
	player.target_pos = pos
	player.target_dir = rot_y
	player.sync_velocity = vel
	player.is_sprinting = sprinting

@rpc("authority", "call_remote", "unreliable_ordered")
func _apply_remote_player_state(peer_id: int, pos: Vector3, rot_y: float, vel: Vector3, sprinting: bool) -> void:
	if not players.has(peer_id):
		return
	var player = players[peer_id]
	if not is_instance_valid(player):
		return
	if player.is_multiplayer_authority():
		return
	player.target_pos = pos
	player.target_dir = rot_y
	player.sync_velocity = vel
	player.is_sprinting = sprinting
