#!/usr/bin/env sh
# Admin → backend → Godot mini-game configuration flow on throwaway PostgreSQL and Redis.
# The backend e2e publishes through the signed admin API and writes the public /config document;
# the Godot test then validates, applies, and caches exactly that document.
set -eu
cd "$(dirname "$0")/.."
fixture="$(mktemp -d)/minigames-config.json"
trap 'rm -rf "$(dirname "$fixture")"' EXIT
OS43_MINIGAMES_FIXTURE="$fixture" backend/test/run-isolated.sh
"${GODOT_BIN:-godot}" --headless --path . --script res://tests/os43_minigame_sync.gd -- "$fixture"
