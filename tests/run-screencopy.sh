#!/bin/sh
# End-to-end check of the shell's wlr-screencopy: starts the shell offscreen,
# captures the whole screen and a region with a small C client, and checks
# the pictures' sizes. Needs a built shell, wayland-scanner and a C compiler.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'kill "$shell" 2>/dev/null; rm -rf "$work"' EXIT
xml=protocols/wlr-screencopy-unstable-v1.xml
wayland-scanner client-header "$xml" "$work/wlr-screencopy-unstable-v1-client-protocol.h"
wayland-scanner private-code "$xml" "$work/protocol.c"
cc -o "$work/client" -I"$work" tests/screencopy-client.c "$work/protocol.c" -lwayland-client
bin=${CARGO_TARGET_DIR:-target}/debug/mosaic-shell
XDG_CONFIG_HOME="$work/cfg" XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache" XDG_CURRENT_DESKTOP=test \
    QT_QPA_PLATFORM=offscreen "$bin" >"$work/shell.log" 2>&1 &
shell=$!
for _ in $(seq 1 50); do [ -S "$XDG_RUNTIME_DIR/mosaic-0" ] && break; sleep 0.2; done
sleep 3
export WAYLAND_DISPLAY=mosaic-0
whole=$("$work/client" "$work/whole.ppm")
region=$("$work/client" "$work/region.ppm" --region 0 0 216 480)
echo "whole: $whole, region: $region"
[ "$whole" = "432x960" ] && [ "$region" = "216x480" ] && [ -s "$work/whole.ppm" ]
cp "$work/whole.ppm" "${1:-/dev/null}" 2>/dev/null || true
echo ok
