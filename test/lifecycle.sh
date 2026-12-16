#!/bin/bash
# Run the whole tutorial against a Taku OS emulator and log every command with its raw output.
# usage: lifecycle.sh [serial]
cd "$(dirname "$0")"; S=${1:-emulator-5580}; ID=com.example.uptime-reporter; T=/data/local/tmp
./make-variants.sh || exit 1
LOG=logs/lifecycle.log; mkdir -p logs; : > "$LOG"
say() { printf '\n## %s\n' "$*" | tee -a "$LOG"; }
sh_() { printf '\n$ %s\n' "$1" | tee -a "$LOG"; adb -s "$S" shell "$1" </dev/null 2>&1 | tee -a "$LOG"; printf '[exit %s]\n' "${PIPESTATUS[0]}" | tee -a "$LOG"; }
g() { sh_ "taku-plugin godmode $1"; }
gen() { adb -s "$S" shell "taku-plugin godmode show $ID" </dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["generation"])'; }
root() { g "local '{\"target\":\"local\",\"action\":\"shell\",\"command\":\"$1\"}'"; }

say setup
sh_ 'getprop ro.build.display.id; getprop ro.build.fingerprint; getenforce; id'
g ping; g list
adb -s "$S" shell "rm -rf $T/up; mkdir $T/up" </dev/null
adb -s "$S" push ../uptime-reporter variants/* $T/up/ >/dev/null

say install and call
g "install $T/up/uptime-reporter"; g list; g "show $ID"; g tools; g "tool $ID uptime.get"; g "checks $ID"
g "call-tool $ID uptime.get '{}'"
g "run-check $ID uptime.get '{}'"
g "run-check $ID uptime.get '{\"minSeconds\":999999}'"

say disable and enable
g "disable $ID"; g tools; g "call-tool $ID uptime.get '{}'"; g "run-check $ID uptime.get '{}'"; g "reload $ID"; g "rollback $ID"
g "enable $ID"; g tools

say install errors
g "install $T/up/uptime-reporter"; g "install $T/up/bad-id"; g "install $T/up/future-host"; g "install $T/up/nested.zip"; g "install $T/up/does-not-exist"
g "call-tool $ID no.such.tool '{}'"; g "show com.example.missing"; g "uninstall $ID"; g "tools a b"; g "shutdown"

say source edits are not picked up by reload
sh_ "sed -i 's/text=\"up /text=\"EDITED /' $T/up/uptime-reporter/server.sh; grep -c EDITED $T/up/uptime-reporter/server.sh"
g "reload $ID"; g "call-tool $ID uptime.get '{}'"

say upgrade
g "install $T/up/v1.1.0"; g "call-tool $ID uptime.get '{}'"
say broken upgrade
g "install $T/up/broken-start"; g list; g "call-tool $ID uptime.get '{}'"

say reload failure and recovery
G=$(gen); F=/data/local/agentos/godmode/installed/$G/server.sh
root "cp $F $T/up/saved.sh; echo exit 1 > $F; cat $F"
g "reload $ID"; g list; g "call-tool $ID uptime.get '{}'"
root "cp $T/up/saved.sh $F"
g "reload $ID"; g list

say rollback
g "rollback $ID"; g "call-tool $ID uptime.get '{}'"
g "rollback $ID"; g "call-tool $ID uptime.get '{}'"
g "install $T/up/flat.zip"

say timeout
g "install $T/up/slow"; g "call-tool $ID uptime.get '{}'"; g list; g tools; g "call-tool $ID uptime.get '{}'"
g "enable $ID"; g "call-tool $ID uptime.get '{}'"
g "reload $ID"; g tools; g "run-check $ID uptime.get '{}'"
g "disable $ID"; g "enable $ID"; g tools
say tool error
g "install $T/up/tool-error"; g "call-tool $ID uptime.get '{}'"; g "run-check $ID uptime.get '{}'"

say trust boundary
sh_ 'cat /data/local/agentos/godmode/registry.json'
g "install $T/up/trust"; g "call-tool $ID uptime.get '{}'"; g "show $ID"
sh_ 'ps -A -o USER,PID,PPID,LABEL,ARGS | grep -E "server.sh|AndroidServer" | grep -v grep'

say remove
g "remove $ID"; g list; g "call-tool $ID uptime.get '{}'"; g "remove $ID"
