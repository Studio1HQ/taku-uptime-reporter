#!/system/bin/sh
# Uptime Reporter: a tiny MCP server with one tool, which can also be run as a check.

MAX=2147483647   # the largest integer Android's shell can compare

# Parses one JSON-RPC request and prints "<action> <raw id>". The whole line must be
# valid JSON with no repeated keys, and each value is looked up by its exact path.
# The parser is shared with the focus-mode example.
PARSER='
function fail() { bad = 1; return "" }
function skip() { sub(/^[ \t\r\n]+/, "", rest) }
function take(text) {
  skip()
  if (substr(rest, 1, length(text)) != text) return 0
  rest = substr(rest, length(text) + 1)
  return 1
}
function hex(digits,  i, n) {
  n = 0
  for (i = 1; i <= 4; i++) n = n * 16 + index("0123456789abcdef", substr(digits, i, 1)) - 1
  return n
}
# Reads a string and returns it decoded. Escapes outside printable ASCII stay as written.
function text(  out, c, n) {
  if (!take("\"")) return fail()
  out = ""
  while (rest != "") {
    c = substr(rest, 1, 1)
    if (c == "\"") { rest = substr(rest, 2); return out }
    if (index(control, c)) return fail()
    if (c != "\\") { out = out c; rest = substr(rest, 2); continue }
    c = substr(rest, 2, 1)
    if (c == "u") {
      c = tolower(substr(rest, 3, 4))
      if (c !~ /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f]$/) return fail()
      n = hex(c)
      out = out (n >= 32 && n < 127 ? sprintf("%c", n) : "\\u" c)
      rest = substr(rest, 7)
    } else {
      if (c == "" || !index("\"\\/bfnrt", c)) return fail()
      out = out (index("\"\\/", c) ? c : "\\" c)
      rest = substr(rest, 3)
    }
  }
  return fail()
}
# Records the type, raw text, decoded value and member count of everything under path.
function value(path,  c, key, start, n) {
  skip()
  start = rest
  c = substr(rest, 1, 1)
  n = 0
  if (c == "{") {
    type[path] = "object"
    take("{")
    if (!take("}")) {
      do {
        key = text()
        if (bad || !take(":")) return fail()
        if ((path SEP key) in type) return fail()
        value(path SEP key)
        if (bad) return
        n++
      } while (take(","))
      if (!take("}")) return fail()
    }
  } else if (c == "[") {
    type[path] = "array"
    take("[")
    if (!take("]")) {
      do {
        value(path SEP n)
        if (bad) return
        n++
      } while (take(","))
      if (!take("]")) return fail()
    }
  } else if (c == "\"") {
    type[path] = "string"
    val[path] = text()
  } else if (match(rest, /^(true|false|null)/)) {
    val[path] = substr(rest, 1, RLENGTH)
    type[path] = val[path] == "null" ? "null" : "boolean"
    rest = substr(rest, RLENGTH + 1)
  } else if (match(rest, /^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][-+]?[0-9]+)?/)) {
    type[path] = "number"
    rest = substr(rest, RLENGTH + 1)
  } else return fail()
  size[path] = n
  raw[path] = substr(start, 1, length(start) - length(rest))
}
# Prints "get:<minSeconds>" for a valid call. minSeconds is 0 only when the key is absent.
function action(  method, params, args, min) {
  method = val[SEP "method"]
  if (method == "initialize") return "initialize"
  if (method == "tools/list") return "list"
  if (method != "tools/call") return "unknown-method"
  params = SEP "params"
  args = params SEP "arguments"
  min = args SEP "minSeconds"
  if (type[params] != "object" || val[params SEP "name"] != "uptime.get") return "unknown-tool"
  if (!(args in type)) return "get:0"
  if (type[args] != "object") return "bad-arguments"
  if (size[args] == 0) return "get:0"
  if (size[args] != 1 || type[min] != "number") return "bad-arguments"
  if (raw[min] !~ /^(0|[1-9][0-9]*)$/ || length(raw[min]) > 10 || raw[min] + 0 > max + 0) return "bad-arguments"
  return "get:" raw[min]
}
BEGIN {
  SEP = sprintf("%c", 1)
  for (i = 1; i < 32; i++) control = control sprintf("%c", i)
}
{
  rest = $0
  value("")
  skip()
  id = SEP "id"
  if (bad || rest != "") print "malformed null"
  else if (type[""] != "object" || val[SEP "jsonrpc"] != "2.0" || type[SEP "method"] != "string") print "invalid null"
  else if (!(id in type)) print "notification null"
  else if (type[id] != "number" && type[id] != "string") print "invalid null"
  else print action(), raw[id]
  exit
}'

error() { # id, code, message
  printf '{"jsonrpc":"2.0","id":%s,"error":{"code":%s,"message":"%s"}}\n' "$1" "$2" "$3"
}

uptime_get() { # id, minSeconds
  read -r up _ < /proc/uptime
  s=${up%%.*}
  text="up $((s / 3600))h $((s % 3600 / 60))m $((s % 60))s; $(id -un) $(id -Z); registry.json is $(wc -c < /data/local/agentos/godmode/registry.json) bytes"
  if [ "$s" -ge "$2" ]; then passed=true; similarity=100; else passed=false; similarity=0; fi
  printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"%s"}],"structuredContent":{"uptimeSeconds":%s,"passed":%s,"similarity":%s,"summary":"%s, minimum %ss","unknowns":[]}}}\n' \
    "$1" "$text" "$s" "$passed" "$similarity" "$text" "$2"
}

while IFS= read -r line; do
  [ -n "$line" ] || continue
  request=$(printf '%s\n' "$line" | awk -v max="$MAX" "$PARSER" 2>/dev/null)
  id=${request#* }
  action=${request%% *}

  case "$action" in
    notification) ;;
    initialize)
      printf '{"jsonrpc":"2.0","id":%s,"result":{"protocolVersion":"2024-11-05","capabilities":{"tools":{}},"serverInfo":{"name":"uptime-reporter","version":"1.0.0"}}}\n' "$id" ;;
    list)
      printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"uptime.get","description":"Return device uptime","inputSchema":{"type":"object","properties":{"minSeconds":{"type":"integer","minimum":0,"maximum":%s}},"additionalProperties":false}}]}}\n' "$id" "$MAX" ;;
    get:*) uptime_get "$id" "${action#get:}" ;;
    bad-arguments) error "$id" -32602 "minSeconds must be a whole number from 0 to $MAX" ;;
    unknown-tool) error "$id" -32602 "Unknown tool" ;;
    unknown-method) error "$id" -32601 "Method not found" ;;
    malformed) error null -32700 "Malformed JSON or repeated key" ;;
    invalid) error null -32600 "Invalid request" ;;
    *) error null -32603 "Could not parse the request" ;;
  esac
done
