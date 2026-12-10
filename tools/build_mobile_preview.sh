#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
repo_root="$PWD"
godot_version=4.7
version_tag="$godot_version-stable"
editor_name="Godot_v${version_tag}_linux.x86_64"
release="https://github.com/godotengine/godot/releases/download/$version_tag"
build_temp=$(mktemp -d)
trap 'rm -rf -- "$build_temp"' EXIT

# Godot uses XDG data on Linux. Install only the two single-threaded Web
# templates in a build-specific location, without using an editor cache.
export XDG_DATA_HOME="$build_temp/data"
templates="$XDG_DATA_HOME/godot/export_templates/$godot_version.stable"
mkdir -p "$templates" "$repo_root/build/web"

# Optional offline input for testing with previously downloaded release archives.
archives="${CRESTBOUND_GODOT_ARCHIVES:-$build_temp}"
if [[ -z "${CRESTBOUND_GODOT_ARCHIVES:-}" ]]; then
  curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 \
    "$release/$editor_name.zip" -o "$archives/editor.zip"
  curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 \
    "$release/Godot_v${version_tag}_export_templates.tpz" -o "$archives/templates.zip"
fi
unzip -oq "$archives/editor.zip" "$editor_name" -d "$build_temp"
unzip -p "$archives/templates.zip" templates/web_nothreads_debug.zip > "$templates/web_nothreads_debug.zip"
unzip -p "$archives/templates.zip" templates/web_nothreads_release.zip > "$templates/web_nothreads_release.zip"
godot="$build_temp/$editor_name"
chmod +x "$godot"

python3 -m pip install --disable-pip-version-check --target "$build_temp/python" 'Pillow==11.3.0'
PYTHONPATH="$build_temp/python" python3 tools/materialize_overworld_v2.py
"$godot" --headless --path game --editor --import --quit 2>&1 | tee "$build_temp/import.log"
if grep -E 'SCRIPT ERROR: (Parse|Compile) Error|Failed to load script' "$build_temp/import.log"; then
  exit 1
fi

python3 tools/validate_godot_project.py
for suite in story progression presentation rejected; do
  log="$build_temp/$suite.log"
  timeout 60s "$godot" --headless --path game --fixed-fps 60 "res://scenes/tools/${suite}_smoke.tscn" > "$log" 2>&1 || {
    cat "$log"
    exit 1
  }
  grep -q "${suite^^}_SMOKE: 0 failures" "$log"
  if grep -E 'SCRIPT ERROR:|Failed to load script' "$log"; then
    exit 1
  fi
  printf '%s\n' "${suite^^}_SMOKE: 0 failures"
done
"$godot" --headless --path game --export-release Web "$repo_root/build/web/index.html"
for asset in index.html index.js index.wasm index.pck index.audio.worklet.js; do
  test -s "$repo_root/build/web/$asset"
done

revision="${VERCEL_GIT_COMMIT_SHA:-$(git rev-parse HEAD)}"
if [[ "$revision" =~ ^[0-9a-f]{40}$ ]]; then
  printf '{"revision":"%s"}\n' "$revision" > "$repo_root/build/web/version.json"
fi
