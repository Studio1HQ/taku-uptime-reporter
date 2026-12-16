#!/bin/bash
# Build and sign the probe APK with plain SDK tools. usage: build.sh OUT_DIR
set -euo pipefail
cd "$(dirname "$0")"; out=$1; mkdir -p "$out/c"; sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}
bt=$(ls -d "$sdk"/build-tools/* | sort -V | tail -1); jar=$(ls -d "$sdk"/platforms/*/android.jar | sort -V | tail -1)
"$bt/aapt2" link -o "$out/probe.apk" -I "$jar" --manifest AndroidManifest.xml
javac --release 11 -cp "$jar" -d "$out/c" src/Probe.java
"$bt/d8" --lib "$jar" --min-api 30 --output "$out" "$out"/c/com/example/godmodeprobe/*.class
(cd "$out" && zip -q probe.apk classes.dex); "$bt/zipalign" -f 4 "$out/probe.apk" "$out/aligned.apk"
[ -f "$out/k.jks" ] || keytool -genkeypair -keystore "$out/k.jks" -storepass android -alias k -keyalg RSA -dname CN=probe -validity 365 2>/dev/null
"$bt/apksigner" sign --ks "$out/k.jks" --ks-pass pass:android --out "$out/signed.apk" "$out/aligned.apk"
