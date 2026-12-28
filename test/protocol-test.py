#!/usr/bin/env python3
"""Offline protocol test for uptime-reporter/server.sh.

server.sh runs unchanged except that /proc/uptime points at a temporary file,
so this runs without a device and on macOS.
"""
import json
import pathlib
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
source = (root / "uptime-reporter/server.sh").read_text()
assert source.count("/proc/uptime") == 1

with tempfile.TemporaryDirectory() as tmp:
    uptime = pathlib.Path(tmp) / "uptime"
    uptime.write_text("4000.55 9000.10\n")
    server = pathlib.Path(tmp) / "server.sh"
    server.write_text(source.replace("/proc/uptime", str(uptime)))

    def call(lines):
        process = subprocess.run(["/bin/sh", str(server)], input="\n".join(lines) + "\n",
                                 text=True, capture_output=True, timeout=30, check=True)
        return [json.loads(line) for line in process.stdout.splitlines()]

    def get(arguments):
        """One call with the raw JSON text of its arguments, or None to leave them out."""
        extra = "" if arguments is None else f',"arguments":{arguments}'
        return f'{{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{{"name":"uptime.get"{extra}}}}}'

    replies = call([
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}',
        '{"jsonrpc":"2.0","method":"notifications/initialized"}',
        '{"jsonrpc":"2.0","id":"two","method":"tools/list"}',
        '{"jsonrpc":"2.0","id":3,"method":"resources/list"}',
        '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"other"}}',
        '{"jsonrpc":"2.0","id":5,"method"',
    ])
    assert [reply["id"] for reply in replies] == [1, "two", 3, 4, None]
    assert replies[0]["result"]["serverInfo"]["name"] == "uptime-reporter"
    assert replies[1]["result"]["tools"][0]["name"] == "uptime.get"
    assert [reply["error"]["code"] for reply in replies[2:]] == [-32601, -32602, -32700]

    # An omitted threshold defaults to zero. Supplied thresholds are compared with the uptime.
    valid = [(None, 0, True), ("{}", 0, True), ('{"minSeconds":0}', 0, True), ('{ "minSeconds" : 3600 }', 3600, True),
             ('{"minSeconds":4000}', 4000, True), ('{"minSeconds":4001}', 4001, False), ('{"minSeconds":2147483647}', 2147483647, False)]
    for (arguments, minimum, passed), reply in zip(valid, call([get(item[0]) for item in valid]), strict=True):
        assert reply["result"]["structuredContent"] == {
            "uptimeSeconds": 4000, "passed": passed, "similarity": 100 if passed else 0,
            "summary": f"up 1h 6m 40s, minimum {minimum}s", "unknowns": []}, arguments

    # Anything else is an error, never a pass.
    invalid = ['{"minSeconds":"3600"}', '{"minSeconds":-1}', '{"minSeconds":1.5}', '{"minSeconds":0.9}', '{"minSeconds":1e3}',
               '{"minSeconds":2147483648}', '{"minSeconds":99999999999999999999}', '{"minSeconds":null}', '{"minSeconds":true}',
               '{"minSeconds":[1]}', '{"minSeconds":{"minSeconds":1}}', '{"minseconds":3600}', '{"minSeconds":1,"extra":2}', '[]', 'null', '"3600"']
    for arguments, reply in zip(invalid, call([get(item) for item in invalid]), strict=True):
        assert reply.get("error", {}).get("code") == -32602, (arguments, reply)
    assert call([get('{"minSeconds":1,"minSeconds":2}')])[0]["error"]["code"] == -32700

print("PASS: Uptime Reporter plugin protocol")
