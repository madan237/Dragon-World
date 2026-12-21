#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
BLENDER="/opt/homebrew/bin/blender"
MAGICK="/opt/homebrew/bin/magick"

if [[ ! -x "$BLENDER" ]]; then
  echo "ERROR: Blender not found at $BLENDER" >&2
  exit 1
fi
if [[ ! -x "$MAGICK" ]]; then
  echo "ERROR: ImageMagick not found at $MAGICK" >&2
  exit 1
fi

cd "$PROJECT_ROOT"

echo "=== [1/5] Generating pre-fractured egg & ground-slam shards ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/build_fractures.py"

echo "=== [2/5] Building Roblox-compatible skeletal rig & 4 animations ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/build_skeletal_rig.py"

echo "=== [3/5] Rendering 4x4 GPU particle flipbooks (Cycles CPU) & CA overlays ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/build_flipbooks.py"

echo "=== [4/5] Normalizing Nyxara.glb & optimizing 8 flagged GLBs (<10k tris) ==="
"$BLENDER" --background --factory-startup --python "$SCRIPT_DIR/optimize_exports.py"

echo "=== [5/5] Validating all GLB tri counts & writing VISUAL_PIPELINE_MANIFEST.json ==="
python3 "$SCRIPT_DIR/validate_manifest.py"

echo "=== Visual asset pipeline complete! ==="
