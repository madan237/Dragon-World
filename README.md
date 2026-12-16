# Dragon Kingdom

A mobile-first Roblox dragon-collecting and kingdom-building game: steal eggs
from sleeping guardians across a 15-region wilderness, hatch 300 unique dragons,
train at your own kingdom, battle in the Colosseum, and discover the Secret
Divine Realm.

## Run it in Studio

1. Open `build/DragonKingdom.rbxlx` (or sync the source into an open place with
   `node scripts/sync_studio.mjs`).
2. Press Play.

## Build from source

Requires [Rojo](https://rojo.space):

```
rojo build -o build/DragonKingdom.rbxlx
```

## Repository

- `src/` — game source (shared data, server systems, client UI/renderer)
- `docs/` — architecture, game design, art direction, catalogue, ledger
- `assets/` — original Blender sources/exports, UI icons, audio, thumbnails
- `evidence/` — Studio captures
- `scripts/` — Studio sync and MCP helpers

See `docs/ARCHITECTURE.md`, `docs/GAME_DESIGN.md` and `docs/MASTER_LEDGER.md`.
