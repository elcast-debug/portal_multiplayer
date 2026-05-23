extends Node

# ── Configuration ──────────────────────────────────────────────────────────────
const SERVER_PORT   = 7777
const MAX_PLAYERS   = 16
const SERVER_ADDRESS = "127.0.0.1"   # ← change to your server's public IP
# ───────────────────────────────────────────────────────────────────────────────

var players      = {}   # peer_id (int) → Player node
var _pending_ids = []   # peer ids that arrived before World was ready
var player_scene = preload("res://Player.tscn")

# Cached reference set once World node is confirmed in the tree
var _world: Node3D = null

func _ready():
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	if OS.has_feature("dedicated_server") or DisplayServer.get_name() == "headless":
		# Wait one frame so that the main scene (World.tscn) is fully in the tree
		await get_tree().process_frame
		_cache_world()
		start_server()
	else:
		await get_tree().create_timer(0.3).timeout
		connect_to_server(SERVER_ADDRESS)

# ── World reference helper ─────────────────────────────────────────────────────
func _cache_world() -> void:
	# Try group first, then fall back to direct path
	_world = get_tree().get_first_node_in_group("world")
	if not _world:
		_world = get_node_or_null("/root/World")
	if not _world:
		# Last resort: iterate root children
		for child in get_tree().root.get_children():
			if child.name == "World":
				_world = child
				break
	if _world:
		print("[SERVER] World node found: ", _world.get_path())
	else:
		push_error("[SERVER] World node NOT found – will retry on next spawn")

func _get_world() -> Node3D:
	if not is_instance_valid(_world):
		_cache_world()
	return _world

# ── Networking ─────────────────────────────────────────────────────────────────
func start_server() -> void:
	print("[SERVER] Starting dedicated server on port ", SERVER_PORT)
	var peer = ENetMultiplayerPeer.new()
	var err = peer.create_server(SERVER_PORT, MAX_PLAYERS)
	if err != OK:
		push_error("[SERVER] Failed to start server: " + str(err))
		return
	multiplayer.multiplayer_peer = peer
	print("[SERVER] Server started. Waiting for connections...")

func connect_to_server(address: String) -> void:
	print("[CLIENT] Connecting to ", address, ":", SERVER_PORT)
	var peer = ENetMultiplayerPeer.new()
	var err = peer.create_client(address, SERVER_PORT)
	if err != OK:
		push_error("[CLIENT] Failed to create client: " + str(err))
		return
	multiplayer.multiplayer_peer = peer

# ── Multiplayer callbacks ──────────────────────────────────────────────────────
func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	print("[SERVER] Peer connected: ", id)
	_spawn_player(id)

func _on_peer_disconnected(id: int) -> void:
	print("[SERVER/CLIENT] Peer disconnected: ", id)
	if multiplayer.is_server():
		_despawn_player(id)

func _on_connected_to_server() -> void:
	print("[CLIENT] Connected! My peer ID: ", multiplayer.get_unique_id())

func _on_connection_failed() -> void:
	push_error("[CLIENT] Connection failed. Retrying in 3 s…")
	await get_tree().create_timer(3.0).timeout
	connect_to_server(SERVER_ADDRESS)

func _on_server_disconnected() -> void:
	push_error("[CLIENT] Server disconnected. Retrying in 3 s…")
	multiplayer.multiplayer_peer = null
	await get_tree().create_timer(3.0).timeout
	connect_to_server(SERVER_ADDRESS)

# ── Player spawning ────────────────────────────────────────────────────────────
func _spawn_player(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	var world = _get_world()
	if not world:
		# World still not ready – retry next frame
		push_error("[SERVER] World not ready for peer %d, retrying next frame…" % peer_id)
		await get_tree().process_frame
		_spawn_player(peer_id)
		return

	# Avoid double-spawning
	if peer_id in players:
		return

	var player = player_scene.instantiate()
	player.name   = str(peer_id)

	var spawn_index        = players.size()
	player.target_pos      = Vector3(spawn_index * 2.0, 4.0, 0.0)

	player.set_multiplayer_authority(peer_id)
	world.add_child(player, true)
	players[peer_id] = player
	print("[SERVER] Spawned player for peer %d at %s" % [peer_id, player.target_pos])

func _despawn_player(peer_id: int) -> void:
	if peer_id in players:
		if is_instance_valid(players[peer_id]):
			players[peer_id].queue_free()
		players.erase(peer_id)
		print("[SERVER] Despawned player for peer ", peer_id)
