# Portal Demo - Multiplayer Setup

## Architecture
- **Dedicated Server**: Headless Godot instance that hosts the game
- **Clients**: Connect automatically to the server on startup
- Server port: `7777` (UDP via ENet)

## Configuration

### Changing the Server IP (for clients)
Open `GameManager.gd` and change:
```gdscript
const SERVER_ADDRESS = "127.0.0.1"  # <-- set your server's public IP here
```

### Changing the Port
In `GameManager.gd`:
```gdscript
const SERVER_PORT = 7777  # <-- change if needed (must match on server and client)
```

### Max Players
```gdscript
const MAX_PLAYERS = 16  # <-- adjust as needed
```

## How to Run

### Server (Linux headless)
Export with the "Linux/X11 - Dedicated Server" preset, then run:
```bash
./portal_demo_server.x86_64 --headless
```
Or with Godot editor:
```bash
godot --headless --path /path/to/project
```

### Client
Export with "Windows Desktop - Client" preset and launch normally.
Clients automatically connect to `SERVER_ADDRESS` on startup.
If connection fails, it retries every 3 seconds.

### Local Testing (editor)
1. Run one instance as server: `godot --headless`
2. Run second instance as client normally via editor play button
Both will connect on `127.0.0.1:7777`.

## What Was Changed
- **`GameManager.gd`** (NEW): Autoload singleton that detects server vs. client mode and handles ENet networking, player spawning/despawning
- **`Player.gd`**: Added `_setup_multiplayer_sync()` which creates a `MultiplayerSynchronizer` at runtime to sync position, rotation, velocity, and sprint state (~30Hz)
- **`World.tscn`**: Added `world` group to root node, added `MultiplayerSpawner` node, removed static Player instance (server spawns dynamically per-peer)
- **`project.godot`**: Added `GameManager` as autoload singleton
- **`export_presets.cfg`**: Added "Linux/X11 - Dedicated Server" and "Windows Desktop - Client" export presets

## Notes
- Each connected client gets their own `Player` node with `set_multiplayer_authority(peer_id)` so only they control their character
- The `is_multiplayer_authority()` checks in the original `Player.gd` ensure input is only processed by the owning client
- Portal teleportation is handled client-side for the authority player, and position sync propagates the result to others


## Fixes in v3
- Fixed MultiplayerSynchronizer property paths to use scene-root relative paths like `.:position` instead of invalid `CharacterBody3D:position`.
- Removed incorrect `root_path` override on runtime-created synchronizer.
