# Portal Demo - Multiplayer Setup

This patch switches the project to explicit RPC-based spawning instead of `MultiplayerSpawner`/runtime `MultiplayerSynchronizer` because the previous setup produced gray-screen/no-camera behavior and unreliable client spawn replication.

## What changed
- `GameManager.gd`: explicit server-authoritative spawn/despawn with RPC replication to clients.
- `Player.gd`: creates and activates a local camera only for the owning peer.
- `World.tscn`: removed `MultiplayerSpawner` node.

## Configuration
Edit `GameManager.gd`:
```gdscript
const SERVER_ADDRESS = "127.0.0.1"
const SERVER_PORT = 7777
```

## Running
### Dedicated server
```bash
./portal_demo_server.x86_64 --headless
```

### Client
Run the desktop build normally; it auto-connects.
