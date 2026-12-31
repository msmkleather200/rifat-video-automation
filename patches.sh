# Extra changes to the engine. Sourced by build.sh from inside the engine folder.

# Remove the engine's VPN: no permission request and no VPN service in the APK
MAIN=app/src/main/java/top/niunaijun/blackboxa/view/main/MainActivity.kt
sed -i '/^[[:space:]]*checkVpnPermission()[[:space:]]*$/d' "$MAIN"

MANIFEST=app/src/main/AndroidManifest.xml
sed -i 's#</application>#    <service android:name="top.niunaijun.blackbox.proxy.ProxyVpnService" tools:node="remove" />\n    </application>#' "$MANIFEST"
grep -q 'ProxyVpnService' "$MANIFEST"
