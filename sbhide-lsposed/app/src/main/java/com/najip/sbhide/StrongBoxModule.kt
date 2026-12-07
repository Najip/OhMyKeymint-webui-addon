package com.najip.sbhide

import android.util.Log
import io.github.libxposed.api.XposedInterface.ExceptionMode
import io.github.libxposed.api.XposedInterface.Hooker
import io.github.libxposed.api.XposedModule
import io.github.libxposed.api.XposedModuleInterface.PackageLoadedParam

/**
 * Per-app StrongBox hide on the modern libxposed API (102). Scope the detector app in LSPosed Manager;
 * every other app keeps real StrongBox. Mirrors Duck Detector's four StrongBox checks:
 *   1 PackageManager feature   2 VINTF declared instances
 *   3 servicemanager (running) 4 keystore2 getSecurityLevel / key generation
 *
 * Hooks use the interceptor chain: return a value to replace the result, call chain.proceed() to run the
 * original, or throw to propagate. Every lookup is wrapped: a method missing on this device just logs.
 */
class StrongBoxModule : XposedModule() {

    private val FEATURE = "android.hardware.strongbox_keystore"
    private val SB_INST = "android.hardware.security.keymint.IKeyMintDevice/strongbox"
    private val KM_IFACE = "android.hardware.security.keymint.IKeyMintDevice"

    override fun onPackageLoaded(param: PackageLoadedParam) {
        // The hooked methods are process-global framework APIs, so install once per process.
        if (!param.isFirstPackage) return
        val cl = param.defaultClassLoader
        log(Log.INFO, TAG, "active in ${param.packageName}")

        // ---- check 1: PackageManager feature ----
        val pmCls = "android.app.ApplicationPackageManager"
        val feat = Hooker { c ->
            if (c.args.isNotEmpty() && c.getArg(0) == FEATURE) false else c.proceed()
        }
        hookM(cl, pmCls, "hasSystemFeature", arrayOf(String::class.java), feat)
        hookM(cl, pmCls, "hasSystemFeature", arrayOf(String::class.java, Int::class.javaPrimitiveType!!), feat)

        // ---- check 2: VINTF via declared instances (Java path) ----
        val sm = "android.os.ServiceManager"
        hookM(cl, sm, "isDeclared", arrayOf(String::class.java), Hooker { c ->
            if (c.getArg(0) == SB_INST) false else c.proceed()
        })
        hookM(cl, sm, "getDeclaredInstances", arrayOf(String::class.java), Hooker { c ->
            val r = c.proceed()
            if (c.getArg(0) == KM_IFACE) dropFrom(r, "strongbox") else r
        })

        // ---- check 3: servicemanager registration ----
        val nullSb = Hooker { c ->
            if (c.args.isNotEmpty() && c.getArg(0) == SB_INST) null else c.proceed()
        }
        for (name in arrayOf("getService", "checkService", "waitForService"))
            hookM(cl, sm, name, arrayOf(String::class.java), nullSb)
        hookM(cl, sm, "listServices", arrayOf(), Hooker { c -> dropFrom(c.proceed(), SB_INST) })

        // ---- check 4: keystore2 getSecurityLevel(STRONGBOX=2) -> service-specific exception -68 ----
        // Mirror exactly what a TEE-only / masked service returns; this covers android.security.KeyStore2,
        // which relays through this AIDL proxy. ServiceSpecificException is not in the public SDK, so it is
        // built reflectively (the class exists in the framework at runtime).
        val sseCtor = try {
            cl.loadClass("android.os.ServiceSpecificException")
                .getConstructor(Int::class.javaPrimitiveType!!, String::class.java)
        } catch (t: Throwable) { log(Log.INFO, TAG, "no ServiceSpecificException: $t"); null }
        hookM(cl, "android.system.keystore2.IKeystoreService\$Stub\$Proxy", "getSecurityLevel",
            arrayOf(Int::class.javaPrimitiveType!!), Hooker { c ->
                if (c.getArg(0) == 2 && sseCtor != null)
                    throw sseCtor.newInstance(-68, "strongbox unavailable") as Throwable
                else c.proceed()
            }, passthrough = true)

        // ---- check 4 (generation path): block StrongBox key creation -> every request comes back TEE ----
        val noSb = Hooker { c ->
            if (c.args.isNotEmpty() && c.getArg(0) == true) c.proceed(arrayOf<Any?>(false)) else c.proceed()
        }
        for (cn in arrayOf(
            "android.security.keystore.KeyGenParameterSpec\$Builder",
            "android.security.keystore.KeyProtection\$Builder"))
            hookM(cl, cn, "setIsStrongBoxBacked", arrayOf(Boolean::class.javaPrimitiveType!!), noSb)
    }

    // Remove any element equal to `drop`, keeping the String[] type; pass through if it is not a String[].
    private fun dropFrom(result: Any?, drop: String): Any? {
        @Suppress("UNCHECKED_CAST")
        val arr = result as? Array<String> ?: return result
        return arr.filterNot { it == drop }.toTypedArray()
    }

    private fun hookM(cl: ClassLoader, className: String, method: String,
                      params: Array<Class<*>>, hooker: Hooker, passthrough: Boolean = false) {
        try {
            val c = cl.loadClass(className)
            val m = try { c.getDeclaredMethod(method, *params) }
                    catch (e: NoSuchMethodException) { c.getMethod(method, *params) }
            val b = hook(m)
            // Default mode (PROTECTIVE) swallows a hooker's throw and runs the original anyway; the
            // keystore2 hook opts into PASSTHROUGH so its "unavailable" throw reaches the caller.
            if (passthrough) b.setExceptionMode(ExceptionMode.PASSTHROUGH)
            b.intercept(hooker)
        } catch (t: Throwable) {
            log(Log.INFO, TAG, "skip $className.$method: $t")
        }
    }

    companion object { private const val TAG = "sbhide" }
}
