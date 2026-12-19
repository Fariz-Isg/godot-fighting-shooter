#!/usr/bin/env bash
set -euo pipefail

GODOT_BIN="${GODOT_BIN:-/home/katana/Applications/Godot_v4.8-stable_linux.x86_64}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

cd "$PROJECT_DIR"
rm -rf build_web build_web.zip
mkdir -p build_web

echo "[1/2] Exporting Web build (Compatibility, Single-Threaded)..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-release "Web" "$PROJECT_DIR/build_web/index.html"

echo "[2/2] Zipping build_web/ -> build_web.zip (index.html at zip root)..."
(cd build_web && zip -r ../build_web.zip .)

echo "Done! Upload $PROJECT_DIR/build_web.zip to itch.io (HTML5)."
