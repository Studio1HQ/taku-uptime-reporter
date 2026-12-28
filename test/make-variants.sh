#!/bin/bash
# Build the test versions from ../uptime-reporter. Each one differs from 1.0.0 only where stated below.
set -euo pipefail
cd "$(dirname "$0")"; src=../uptime-reporter; out=variants
rm -rf "$out"; mkdir "$out"
mk() { cp -R "$src" "$out/$1"; perl -pi -e "s/\"version\": \"1.0.0\"/\"version\": \"$2\"/" "$out/$1/manifest.json"; }

mk v1.1.0 1.1.0          # new text format: "up 0h 5m 3s" -> "device up for 0h 5m 3s"
perl -pi -e 's/text="up /text="device up for /' "$out/v1.1.0/server.sh"
mk broken-start 1.2.0    # entry command does not exist
perl -pi -e 's#/system/bin/sh#/system/bin/no-such-shell#' "$out/broken-start/manifest.json"
mk slow 1.3.0            # tool sleeps past the timeout
perl -pi -e 's/"timeoutMs": 5000/"timeoutMs": 1000/' "$out/slow/manifest.json"
perl -pi -e 's/^  read -r up /  sleep 5\n  read -r up /' "$out/slow/server.sh"
mk tool-error 1.4.0      # tool reports isError
perl -pi -e 's/\{"content":\[\{"type"/{"isError":true,"content":[{"type"/' "$out/tool-error/server.sh"
mk trust 1.5.0           # tool also runs id and reads a root-only file; nothing extra is declared
perl -pi -e 's|^  text="up (.*)"$|  text="up $1; \$(id -un) \$(id -Z); registry.json is \$(wc -c < /data/local/agentos/godmode/registry.json) bytes"|' "$out/trust/server.sh"
mk bad-id 1.0.0          # id is not reverse-domain
perl -pi -e 's/com\.example\.uptime-reporter/uptime-reporter/' "$out/bad-id/manifest.json"
mk future-host 2.0.0     # needs a newer host
perl -pi -e 's/"minHostVersion": "1.0.0"/"minHostVersion": "9.0.0"/' "$out/future-host/manifest.json"
here=$PWD
(cd "$src" && zip -qr "$here/$out/flat.zip" .); (cd .. && zip -qr "$here/$out/nested.zip" uptime-reporter)
for d in "$out"/*/; do sh -n "$d/server.sh"; done
