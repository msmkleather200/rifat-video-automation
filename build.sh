#!/usr/bin/env bash
# Builds the clone engine app and signs every APK with the key in signing/.
set -euo pipefail

ROOT="$PWD"
ENGINE_REPO=https://github.com/LamPPKK/NewBlackbox.git
ENGINE_REF=6e6d90137213148af5a19df3f3ffd60cbf2700f3

git clone "$ENGINE_REPO" engine
cd engine
git checkout "$ENGINE_REF"
git submodule update --init --recursive

(yes || true) | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "platforms;android-36" "ndk;28.2.13676358" > /dev/null

chmod +x gradlew
./gradlew :app:assembleDebug --stacktrace

TOOLS=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
openssl pkcs8 -topk8 -nocrypt -in "$ROOT/signing/key.pem" -outform DER -out "$ROOT/key.pk8"

mkdir -p "$ROOT/out"
for APK in app/build/outputs/apk/debug/*.apk; do
  OUT="$ROOT/out/$(basename "$APK")"
  "$TOOLS/apksigner" sign --key "$ROOT/key.pk8" --cert "$ROOT/signing/cert.pem" --out "$OUT" "$APK"
  "$TOOLS/apksigner" verify --print-certs "$OUT"
done
