# Extra changes to the engine. Sourced by build.sh from inside the engine folder.

# Remove the engine's VPN: no permission request and no VPN service in the APK
MAIN=app/src/main/java/top/niunaijun/blackboxa/view/main/MainActivity.kt
sed -i '/^[[:space:]]*checkVpnPermission()[[:space:]]*$/d' "$MAIN"

MANIFEST=app/src/main/AndroidManifest.xml
sed -i 's#</application>#    <service android:name="top.niunaijun.blackbox.proxy.ProxyVpnService" tools:node="remove" />\n    </application>#' "$MANIFEST"
grep -q 'ProxyVpnService' "$MANIFEST"

# Log every process of this app (cloned apps too), not only the main one
LOGDUMP=app/src/main/java/top/niunaijun/blackboxa/app/LogDump.kt
sed -i 's/, "--pid=" + Process.myPid()//; s/"3000"/"8000"/' "$LOGDUMP"

# Fix the crash ForegroundServiceDidNotStartInTimeException: always try startForeground()
python3 - <<'PY'
import pathlib, re
p = pathlib.Path("Bcore/src/main/java/top/niunaijun/blackbox/proxy/ProxyService.java")
s = p.read_text()
s, n = re.subn(r"if \(Build\.VERSION\.SDK_INT >= Build\.VERSION_CODES\.O\s*&& intent != null\s*&& intent\.getBooleanExtra\(EXTRA_REQUIRE_FOREGROUND, false\)\) \{", "if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {", s)
s, m = re.subn(r"\} catch \(RuntimeException e\) \{\s*stopSelf\(startId\);\s*return START_NOT_STICKY;\s*\}", "} catch (RuntimeException e) {\n                if (intent != null && intent.getBooleanExtra(EXTRA_REQUIRE_FOREGROUND, false)) {\n                    stopSelf(startId);\n                    return START_NOT_STICKY;\n                }\n            }", s)
assert n == 1 and m == 1
p.write_text(s)
PY

# One-tap home screen shortcut, with a Bangla message if it fails
cat > app/src/main/java/top/niunaijun/blackboxa/util/ShortcutUtil.kt <<'KT'
package top.niunaijun.blackboxa.util

import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import androidx.core.graphics.drawable.toBitmap
import com.afollestad.materialdialogs.MaterialDialog
import top.niunaijun.blackboxa.app.App
import top.niunaijun.blackboxa.bean.AppInfo
import top.niunaijun.blackboxa.util.ContextUtil.openAppSystemSettings
import top.niunaijun.blackboxa.view.main.ShortcutActivity

object ShortcutUtil {

    fun createShortcut(context: Context, userID: Int, info: AppInfo) {
        try {
            if (!ShortcutManagerCompat.isRequestPinShortcutSupported(context)) {
                showError(context, "আপনার হোম স্ক্রিন অ্যাপ শর্টকাট সাপোর্ট করে না।")
                return
            }
            val id = info.packageName + userID
            val label = info.name + " " + (userID + 1)
            val intent = Intent(context, ShortcutActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .putExtra("pkg", info.packageName)
                .putExtra("userId", userID)
            val shortcut = ShortcutInfoCompat.Builder(context, id)
                .setIntent(intent)
                .setShortLabel(label)
                .setLongLabel(label)
                .setIcon(IconCompat.createWithBitmap(info.icon!!.toBitmap(192, 192)))
                .build()
            if (!ShortcutManagerCompat.requestPinShortcut(context, shortcut, null)) {
                showError(context, "ফোন শর্টকাটের অনুরোধ গ্রহণ করেনি।")
                return
            }
            Handler(Looper.getMainLooper()).postDelayed({ verify(context, id) }, 8000)
        } catch (e: Exception) {
            Log.e("ShortcutUtil", "shortcut failed", e)
            showError(context, "শর্টকাট বানানো যায়নি।\nকারণ: " + e.javaClass.simpleName + ": " + e.message)
        }
    }

    private fun verify(context: Context, id: String) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(ShortcutManager::class.java) ?: return
        if (manager.pinnedShortcuts.none { it.id == id }) {
            showError(context, "হোম স্ক্রিনে এখনো যোগ হয়নি। অ্যাপ সেটিংসে গিয়ে Other permissions থেকে Home screen shortcuts চালু আছে কি না দেখুন, আর হোম স্ক্রিনে খালি জায়গা রাখুন।")
        }
    }

    private fun showError(context: Context, message: String) {
        try {
            MaterialDialog(context).show {
                title(text = "শর্টকাট সমস্যা")
                message(text = message)
                positiveButton(text = "ঠিক আছে")
                negativeButton(text = "সেটিংস") { App.getContext().openAppSystemSettings() }
            }
        } catch (e: Exception) {
            Log.e("ShortcutUtil", "cannot show error: $message", e)
        }
    }
}
KT
