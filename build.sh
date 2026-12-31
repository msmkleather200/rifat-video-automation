#!/usr/bin/env bash
# Builds the clone engine app, applies our logo and signs the arm64 APK with the key in signing/.
set -euo pipefail

ROOT="$PWD"
ENGINE_REPO=https://github.com/LamPPKK/NewBlackbox.git
ENGINE_REF=6e6d90137213148af5a19df3f3ffd60cbf2700f3

git clone "$ENGINE_REPO" engine
cd engine
git checkout "$ENGINE_REF"
git submodule update --init --recursive

# Launcher logo (adaptive icon)
RES=app/src/main/res
mkdir -p "$RES/drawable-v26" "$RES/mipmap-anydpi-v26"

cat > "$RES/drawable-v26/cloner_bg.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android">
    <gradient android:angle="315" android:startColor="#6D28D9" android:endColor="#0EA5E9" />
</shape>
XML

cat > "$RES/drawable-v26/cloner_fg.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#80FFFFFF"
        android:pathData="M38,30h24a8,8 0,0 1,8 8v24a8,8 0,0 1,-8 8h-24a8,8 0,0 1,-8 -8v-24a8,8 0,0 1,8 -8z" />
    <path android:fillColor="#FFFFFF"
        android:pathData="M46,38h24a8,8 0,0 1,8 8v24a8,8 0,0 1,-8 8h-24a8,8 0,0 1,-8 -8v-24a8,8 0,0 1,8 -8z" />
    <path android:strokeColor="#6D28D9" android:strokeWidth="5" android:strokeLineCap="round"
        android:pathData="M58,49v18M49,58h18" />
</vector>
XML

for NAME in ic_launcher ic_launcher_round; do
cat > "$RES/mipmap-anydpi-v26/$NAME.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/cloner_bg" />
    <foreground android:drawable="@drawable/cloner_fg" />
</adaptive-icon>
XML
done

# The original splash wraps the icon in <bitmap>, which crashes with an adaptive icon
cat > "$RES/drawable/splash.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item>
        <shape android:shape="rectangle">
            <solid android:color="@android:color/white" />
        </shape>
    </item>
    <item
        android:width="96dp"
        android:height="96dp"
        android:gravity="center"
        android:drawable="@mipmap/ic_launcher" />
</layer-list>
XML

# Diagnostics: 20 seconds after start, save this app's own log to Downloads
APP_DIR=app/src/main/java/top/niunaijun/blackboxa/app
cat > "$APP_DIR/LogDump.kt" <<'KT'
package top.niunaijun.blackboxa.app

import android.app.Application
import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Looper
import android.os.Process
import android.provider.MediaStore
import android.util.Log

object LogDump {
    fun start(context: Context) {
        if (Build.VERSION.SDK_INT < 29) return
        if (Application.getProcessName() != context.packageName) return
        Thread {
            try {
                Thread.sleep(20000)
                val stack = Looper.getMainLooper().thread.stackTrace.joinToString("\n")
                val logcat = Runtime.getRuntime()
                    .exec(arrayOf("logcat", "-d", "-t", "3000", "--pid=" + Process.myPid()))
                    .inputStream.bufferedReader().readText()
                val values = ContentValues()
                values.put(MediaStore.Downloads.DISPLAY_NAME, "cloner-log-" + System.currentTimeMillis() + ".txt")
                values.put(MediaStore.Downloads.MIME_TYPE, "text/plain")
                val resolver = context.contentResolver
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return@Thread
                resolver.openOutputStream(uri)?.use {
                    it.write(("MAIN THREAD\n$stack\n\nLOG\n$logcat").toByteArray())
                }
            } catch (e: Throwable) {
                Log.e("LogDump", "failed", e)
            }
        }.start()
    }
}
KT
sed -i '/super.attachBaseContext(base)/a\            if (base != null) LogDump.start(base)' "$APP_DIR/App.kt"
grep -q 'LogDump.start' "$APP_DIR/App.kt"

source "$ROOT/patches.sh"

(yes || true) | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "platforms;android-36" "ndk;28.2.13676358" > /dev/null

chmod +x gradlew
./gradlew :app:assembleDebug --stacktrace

TOOLS=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
openssl pkcs8 -topk8 -nocrypt -in "$ROOT/signing/key.pem" -outform DER -out "$ROOT/key.pk8"

mkdir -p "$ROOT/out"
for APK in app/build/outputs/apk/debug/*arm64-v8a*.apk; do
  OUT="$ROOT/out/$(basename "$APK")"
  "$TOOLS/apksigner" sign --key "$ROOT/key.pk8" --cert "$ROOT/signing/cert.pem" --out "$OUT" "$APK"
  "$TOOLS/apksigner" verify --print-certs "$OUT"
done
