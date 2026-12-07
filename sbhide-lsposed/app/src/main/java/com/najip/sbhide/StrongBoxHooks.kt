package com.najip.sbhide

import de.robv.android.xposed.IXposedHookLoadPackage
import de.robv.android.xposed.XC_MethodHook
import de.robv.android.xposed.XposedBridge
import de.robv.android.xposed.XposedHelpers
import de.robv.android.xposed.callbacks.XC_LoadPackage

/**
 * Per-app StrongBox hide. Scope to the detector app(s) in LSPosed Manager;
 * other apps are untouched and keep real StrongBox.
 *
 * Mirrors Duck Detector's four checks:
 *   1 PackageManager feature   2 VINTF (declared instances)
 *   3 servicemanager (running) 4 keystore2 getSecurityLevel
 *
 * Every lookup is wrapped: a method missing on this API level just logs and skips.
 */
class StrongBoxHooks : IXposedHookLoadPackage {

    private val FEATURE  = "android.hardware.strongbox_keystore"
    private val SB_INST  = "android.hardware.security.keymint.IKeyMintDevice/strongbox"
    private val KM_IFACE = "android.hardware.security.keymint.IKeyMintDevice"

    override fun handleLoadPackage(lp: XC_LoadPackage.LoadPackageParam) {
        val cl = lp.classLoader
        XposedBridge.log("sbhide: active in ${lp.packageName}")

        // ---- check 1: PackageManager feature ----
        val pm = "android.app.ApplicationPackageManager"
        val featHook = object : XC_MethodHook() {
            override fun beforeHookedMethod(p: MethodHookParam) {
                if (p.args.isNotEmpty() && p.args[0] == FEATURE) p.result = false
            }
        }
        hook(pm, cl, "hasSystemFeature", arrayOf(String::class.java), featHook)
        hook(pm, cl, "hasSystemFeature",
            arrayOf(String::class.java, Int::class.java), featHook)

        // ---- check 2: VINTF via declared instances ----
        val sm = "android.os.ServiceManager"
        hook(sm, cl, "isDeclared", arrayOf(String::class.java), object : XC_MethodHook() {
            override fun beforeHookedMethod(p: MethodHookParam) {
                if (p.args[0] == SB_INST) p.result = false
            }
        })
        hook(sm, cl, "getDeclaredInstances", arrayOf(String::class.java),
            object : XC_MethodHook() {
                @Suppress("UNCHECKED_CAST")
                override fun afterHookedMethod(p: MethodHookParam) {
                    if (p.args[0] == KM_IFACE) {
                        val r = p.result as? Array<String> ?: return
                        p.result = r.filter { it != "strongbox" }.toTypedArray()
                    }
                }
            })

        // ---- check 3: servicemanager registration ----
        val nullSb = object : XC_MethodHook() {
            override fun beforeHookedMethod(p: MethodHookParam) {
                if (p.args.isNotEmpty() && p.args[0] == SB_INST) p.result = null
            }
        }
        for (m in arrayOf("getService", "checkService", "waitForService"))
            hook(sm, cl, m, arrayOf(String::class.java), nullSb)
        hook(sm, cl, "listServices", arrayOf(), object : XC_MethodHook() {
            @Suppress("UNCHECKED_CAST")
            override fun afterHookedMethod(p: MethodHookParam) {
                val r = p.result as? Array<String> ?: return
                p.result = r.filter { it != SB_INST }.toTypedArray()
            }
        })

        // ---- check 4: keystore2 getSecurityLevel(STRONGBOX=2) -> unavailable ----
        // Duck asks IKeystoreService directly (binder txn 1). Mirror exactly what a
        // TEE-only / masked service returns: a service-specific exception, code -68.
        // Hooking the AIDL proxy also covers android.security.KeyStore2, which relays it.
        try {
            val sse = XposedHelpers.findClass("android.os.ServiceSpecificException", cl)
            XposedHelpers.findAndHookMethod(
                "android.system.keystore2.IKeystoreService\$Stub\$Proxy", cl,
                "getSecurityLevel", Int::class.javaPrimitiveType,
                object : XC_MethodHook() {
                    override fun beforeHookedMethod(p: MethodHookParam) {
                        if (p.args[0] == 2) {                       // STRONGBOX
                            p.throwable = XposedHelpers.newInstance(
                                sse, -68, "strongbox unavailable") as Throwable
                        }
                    }
                })
        } catch (t: Throwable) {
            XposedBridge.log("sbhide: ks2 proxy hook skipped (tune on-device): $t")
        }

        // ---- check 4 (real path): Duck GENERATES StrongBox keys, so stop them
        // from being created -> every request comes back TEE. Java-layer hook.
        val sbHook = object : XC_MethodHook() {
            override fun beforeHookedMethod(p: MethodHookParam) {
                if (p.args.isNotEmpty() && p.args[0] == true) p.args[0] = false
            }
        }
        for (c in arrayOf(
            "android.security.keystore.KeyGenParameterSpec\$Builder",
            "android.security.keystore.KeyProtection\$Builder")) {
            try {
                XposedHelpers.findAndHookMethod(
                    c, cl, "setIsStrongBoxBacked",
                    Boolean::class.javaPrimitiveType, sbHook)
            } catch (t: Throwable) {
                XposedBridge.log("sbhide: no $c.setIsStrongBoxBacked : $t")
            }
        }
    }

    private fun hook(cls: String, cl: ClassLoader, name: String,
                     params: Array<Class<*>>, cb: XC_MethodHook) {
        try {
            XposedHelpers.findAndHookMethod(cls, cl, name, *params, cb)
        } catch (t: Throwable) {
            XposedBridge.log("sbhide: no $cls.$name : $t")
        }
    }
}
