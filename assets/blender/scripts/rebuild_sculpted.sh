#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
BLENDER="/opt/homebrew/bin/blender"

if [[ ! -x "$BLENDER" ]]; then
  echo "ERROR: Blender not found at $BLENDER" >&2
  exit 1
fi

cd "$PROJECT_ROOT"

echo "=== [1/6] Rebuilding 4 sculpted Divine Dragons (Aetherion, Nyxara, Verdanthea, Pyraxis) ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/build_divine.py"

echo "=== [2/6] Rebuilding 3 sculpted Wild Dragons (Mossmaw, Cinderpeak, Astraea) ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/build_wild.py"

echo "=== [3/6] Rebuilding 6 ornate filigree Dragon Eggs (Tiny -> Colossal) ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/build_eggs.py"

echo "=== [4/6] Rebuilding Architecture Kit + Divine_Summit_Nest ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/build_architecture.py"

echo "=== [5/6] Normalizing & optimizing all flagged GLBs (<10k tris for Roblox) ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/optimize_exports.py"

echo "=== [6/6] Validating manifest & tri counts ==="
python3 "$SCRIPT_DIR/validate_manifest.py"

echo "=== Done! Updated GLBs are in assets/blender/exports/ and assets/blender/exports/optimized/ ==="
