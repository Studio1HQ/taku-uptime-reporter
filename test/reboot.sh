#!/bin/bash
# Reboot behaviour, which lifecycle.sh does not cover.
cd "$(dirname "$0")"; S=${1:-emulator-5580}; ID=com.example.uptime-reporter; T=/data/local/tmp/up
./make-variants.sh || exit 1
LOG=logs/reboot.log; mkdir -p logs; : > "$LOG"
say() { printf '\n## %s\n' "$*" | tee -a "$LOG"; }
sh_() { printf '\n$ %s\n' "$1" | tee -a "$LOG"; adb -s "$S" shell "$1" </dev/null 2>&1 | tee -a "$LOG"; printf '[exit %s]\n' "${PIPESTATUS[0]}" | tee -a "$LOG"; }
g() { sh_ "taku-plugin godmode $1"; }
root() { g "local '{\"target\":\"local\",\"action\":\"shell\",\"command\":\"$1\"}'"; }
up() { adb -s "$S" wait-for-device; until [ "$(adb -s "$S" shell getprop sys.boot_completed </dev/null 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 1; done; }
adb -s "$S" shell "mkdir -p $T" </dev/null
adb -s "$S" push ../uptime-reporter variants/* $T/ >/dev/null

say reboot after a clean upgrade
g "install $T/uptime-reporter"; g "install $T/v1.1.0"
adb -s "$S" reboot; sleep 5; up
i=0; while [ $i -lt 12 ]; do r=$(adb -s "$S" shell taku-plugin godmode ping </dev/null 2>&1); echo "$r" | tee -a "$LOG"; case "$r" in *'"ok":true'*) break;; esac; i=$((i+1)); sleep 1; done
g list; g "call-tool $ID uptime.get '{}'"

say reboot after a failed reload
G=$(adb -s "$S" shell "taku-plugin godmode show $ID" </dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["generation"])')
root "echo exit 1 > /data/local/agentos/godmode/installed/$G/server.sh"
g "reload $ID"; g "call-tool $ID uptime.get '{}'"
adb -s "$S" reboot; sleep 5; up; sleep 3
g list; g "call-tool $ID uptime.get '{}'"; g "rollback $ID"; g "call-tool $ID uptime.get '{}'"; g "rollback $ID"; g list
g "remove $ID"; g list
