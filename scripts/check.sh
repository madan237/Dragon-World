#!/bin/sh
# Offline checks that need no Studio:
#   1. install Wally packages if missing (ProfileStore, Ripple)
#   2. lint with selene (Roblox std; warnings reported, only errors fail)
#   3. build the place with Rojo
set -e
cd "$(dirname "$0")/.."

if [ ! -f ServerPackages/ProfileStore.lua ] || [ ! -f Packages/Ripple.lua ]; then
	wally install
fi

selene --allow-warnings src
rojo build -o build/DragonKingdom.rbxlx
python3 scripts/audit.py
echo "[check] lint + build + audit passed"
