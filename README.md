# Uptime Reporter for Taku OS

A small [God Mode host plugin](https://github.com/Taku-OS/taku-os/blob/main/docs/plugins/README.md) for [Taku OS](https://github.com/Taku-OS/taku-os). It provides one tool, `uptime.get`, which returns how long the device has been running and can also be run as a pass or fail check.

This repository is the sample code for the tutorial *How to build your first God Mode plugin for Taku OS*. It contains the finished plugin along with the test versions and scripts we used to try out upgrades, rollbacks, timeouts, and failed reloads.

![Terminal showing the plugin returning the device uptime](docs/call-tool.png)

> [!WARNING]
> God Mode plugins run as root and [without a sandbox](https://github.com/Taku-OS/taku-os/blob/main/docs/plugins/README.md#socket-access-control-and-trust-boundary). Use an emulator or a dedicated test device, and read the source of any plugin before you install it.

## Requirements

- A Taku OS emulator or development device, connected over `adb` ([emulator guide](https://docs.taku.ai/os/install/emulator/))
- A clone of [taku-os](https://github.com/Taku-OS/taku-os) and Node.js 20 or later, if you want to validate the manifest

## Install

Copy the plugin to the device and install it. Replace `emulator-5580` with your own serial from `adb devices`.

```bash
git clone https://github.com/daveclinton/taku-uptime-reporter.git
cd taku-uptime-reporter
adb -s emulator-5580 push uptime-reporter /data/local/tmp/uptime-reporter
adb -s emulator-5580 shell taku-plugin godmode install /data/local/tmp/uptime-reporter
```

## Use

Open a shell with `adb -s emulator-5580 shell`, then call the tool:

```bash
taku-plugin godmode call-tool com.example.uptime-reporter uptime.get '{}'
```

To run it as a check, pass the minimum uptime in seconds. The result contains `"passed": false` if the device has been running for less time than that.

```bash
taku-plugin godmode run-check com.example.uptime-reporter uptime.get '{"minSeconds":3600}'
```

`minSeconds` defaults to 0 when it is left out. If it is supplied, it must be a whole number from 0 to 2147483647. Any other value, including a string, a negative number or a fraction, returns a `-32602` error instead of a result.

Remove the plugin when you have finished:

```bash
taku-plugin godmode remove com.example.uptime-reporter
```

## How it works

![Diagram of the command line, the taku_godmode host, and the plugin script](docs/architecture.png)

The host starts `server.sh` and communicates with it over standard input and output using the [Model Context Protocol](https://modelcontextprotocol.io/). The script reads `/proc/uptime` and needs nothing beyond the shell tools included with Android.

| File | Purpose |
| --- | --- |
| [`uptime-reporter/manifest.json`](uptime-reporter/manifest.json) | Plugin identity, roles, start command, and check definition |
| [`uptime-reporter/server.sh`](uptime-reporter/server.sh) | The plugin itself |

If you change the manifest, validate it from the root of your `taku-os` clone:

```bash
node sdk/plugins/validate.mjs /path/to/taku-uptime-reporter/uptime-reporter/manifest.json
```

## Tests

`python3 test/protocol-test.py` checks the plugin's replies on your computer, without a device.

The scripts in [`test`](test) run against a connected emulator and record each command and its output in [`test/logs`](test/logs). They need `bash`, `perl`, `python3`, and `zip` on your computer.

```bash
test/lifecycle.sh emulator-5580   # install, upgrade, reload, rollback, errors, remove
test/reboot.sh emulator-5580      # restarts the device twice
```

> [!CAUTION]
> Both scripts install and remove `com.example.uptime-reporter`, and they damage its installed files on purpose to test recovery. Run them only on an emulator.

`make-variants.sh` builds the versions used by the tests from `uptime-reporter`:

| Version | What it tests |
| --- | --- |
| `v1.1.0` | A normal upgrade with different output |
| `broken-start` (1.2.0) | An upgrade whose start command does not exist |
| `slow` (1.3.0) | A tool that takes longer than its timeout |
| `tool-error` (1.4.0) | A tool that reports an error |
| `trust` (1.5.0) | What a plugin can read when it declares no permissions |
| `bad-id`, `future-host`, `nested.zip` | Packages that the host rejects |
| `flat.zip` | Version 1.0.0 packaged as a zip file |

[`test/app-probe`](test/app-probe) is a small Android app that contacts the host without permission and is refused with `PERMISSION_DENIED`. Building it requires the Android SDK and a JDK.

The included logs come from Taku OS 1.4.4 on the ARM64 emulator, build `TakuOS1.4.4-20261215110900`, with SELinux enforcing. They were recorded before the stricter `minSeconds` checking was added.

## License

[Apache-2.0](LICENSE). `server.sh` is modeled on the [`hello-world` example](https://github.com/Taku-OS/taku-os/tree/main/examples/godmode/hello-world) from Taku OS, and its JSON parser comes from the [`focus-mode` example](https://github.com/Taku-OS/taku-os/tree/main/examples/godmode/focus-mode). Both use the same license.
