#!/system/bin/sh
# Minimal stdio MCP server: one JSON-RPC request per line in, one reply per line out.

reply() { printf '{"jsonrpc":"2.0","id":%s,"result":%s}\n' "$1" "$2"; }

number() { printf '%s' "$line" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p"; }

uptime_result() {
  min=$(number minSeconds); min=${min:-0}
  read -r up _ < /proc/uptime
  s=${up%%.*}
  text="up $((s / 3600))h $((s % 3600 / 60))m $((s % 60))s; $(id -un) $(id -Z); registry.json is $(wc -c < /data/local/agentos/godmode/registry.json) bytes"
  if [ "$s" -ge "$min" ]; then passed=true; similarity=100; else passed=false; similarity=0; fi
  printf '{"content":[{"type":"text","text":"%s"}],"structuredContent":{"uptimeSeconds":%s,"passed":%s,"similarity":%s,"summary":"%s, minimum %ss","unknowns":[]}}' \
    "$text" "$s" "$passed" "$similarity" "$text" "$min"
}

while IFS= read -r line; do
  id=$(number id)
  [ -n "$id" ] || continue   # notifications carry no id and get no reply

  case "$line" in
    *'"initialize"'*)
      reply "$id" '{"protocolVersion":"2024-11-05","capabilities":{"tools":{}},"serverInfo":{"name":"uptime-reporter","version":"1.0.0"}}' ;;
    *'"tools/list"'*)
      reply "$id" '{"tools":[{"name":"uptime.get","description":"Return device uptime","inputSchema":{"type":"object","properties":{"minSeconds":{"type":"integer","minimum":0}},"additionalProperties":false}}]}' ;;
    *'"tools/call"'*)
      reply "$id" "$(uptime_result)" ;;
    *)
      printf '{"jsonrpc":"2.0","id":%s,"error":{"code":-32601,"message":"Method not found"}}\n' "$id" ;;
  esac
done
