// StrongBox Hider - per-app Zygisk module.
//
// Goal: make the apps the user selects (e.g. Duck Detector, Play Integrity's DroidGuard in GMS) see
// NO StrongBox, while StrongBox keeps working system-wide for every other app (banking, wallets).
//
// Duck Detector cross-checks four sources and flags StrongBox when they disagree:
//   1. PackageManager.hasSystemFeature(strongbox)           - binder to system_server
//   2. the VINTF manifest files (read in the app's process)  - java.io -> openat
//   3. ServiceManager has IKeyMintDevice/strongbox           - binder to servicemanager
//   4. keystore2 getSecurityLevel(STRONGBOX)                 - binder to keystore2
//
// A system-wide file+HAL module can only reach 1 and 3 (proven on-device: checks 2 and 4 are decided
// before such a module runs, and check 2's detector reads the files in its own process where a
// post-boot bind mount is not visible). So the reliable route is to intercept, inside each target
// app's own process, what that app sees.
//
// v0.1 (this file): check 2 only. We PLT-hook openat in the app and return a blank manifest for the
// StrongBox VINTF files, so the app's own file read finds no StrongBox declaration. This is the one
// check a system-wide module could not touch, and it proves per-app hooking works on the device.
//
// v0.2 (planned): checks 1, 3, 4 need Java-method hooks (hasSystemFeature, ServiceManager.*,
// the keystore2 AIDL proxy). Those use LSPlant+Dobby and are added once v0.1 is confirmed on-device.
//
// The root companion discovers the StrongBox VINTF paths and the target package list and hands them
// to the module; the module only hooks when the process package is a target.

#include <jni.h>
#include <string>
#include <vector>
#include <cstring>
#include <cstdarg>
#include <cstdio>
#include <unistd.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/mman.h>
#include <android/log.h>

#include "zygisk.hpp"

#define LOG_TAG "SBHide"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

using zygisk::Api;
using zygisk::AppSpecializeArgs;
using zygisk::ServerSpecializeArgs;

static const char BLANK_MANIFEST[] = "<manifest version=\"1.0\" type=\"device\" />\n";

// ---- the openat hook ----
// The VINTF paths this app should see as empty (filled from the companion, per device).
static std::vector<std::string> g_mask_paths;

using openat_t = int (*)(int, const char *, int, ...);
static openat_t orig_openat = nullptr;

static bool should_mask(const char *path) {
    if (!path) return false;
    for (const auto &p : g_mask_paths) {
        if (p == path) return true;
    }
    return false;
}

static int blank_fd() {
    // a read-only in-memory copy of a blank (StrongBox-free) manifest
    int fd = memfd_create("sbhide", MFD_CLOEXEC);
    if (fd < 0) return -1;
    if (write(fd, BLANK_MANIFEST, sizeof(BLANK_MANIFEST) - 1) < 0) { close(fd); return -1; }
    lseek(fd, 0, SEEK_SET);
    return fd;
}

static int my_openat(int dirfd, const char *path, int flags, ...) {
    mode_t mode = 0;
    if (flags & (O_CREAT | O_TMPFILE)) {
        va_list ap; va_start(ap, flags); mode = (mode_t) va_arg(ap, int); va_end(ap);
    }
    if (should_mask(path)) {
        int fd = blank_fd();
        LOGI("masked %s -> fd %d", path, fd);
        if (fd >= 0) return fd;
    }
    return orig_openat(dirfd, path, flags, mode);
}

// ---- find a loaded library's dev/inode, to target its PLT ----
static bool lib_dev_inode(const char *suffix, dev_t *dev, ino_t *ino) {
    FILE *maps = fopen("/proc/self/maps", "re");
    if (!maps) return false;
    char line[1024];
    bool found = false;
    while (fgets(line, sizeof(line), maps)) {
        // only executable file-backed mappings
        if (!strstr(line, " r-xp ")) continue;
        const char *slash = strrchr(line, '/');
        if (!slash) continue;
        if (strstr(slash, suffix)) {
            struct stat st{};
            char *path = strchr(line, '/');
            // trim trailing newline
            char *nl = strchr(path, '\n'); if (nl) *nl = '\0';
            if (path && stat(path, &st) == 0) { *dev = st.st_dev; *ino = st.st_ino; found = true; break; }
        }
    }
    fclose(maps);
    return found;
}

class SBHide : public zygisk::ModuleBase {
public:
    void onLoad(Api *api, JNIEnv *env) override {
        this->api = api;
        this->env = env;
    }

    void preAppSpecialize(AppSpecializeArgs *args) override {
        // decide, while we still can read fields, whether this process is a target app
        is_target = false;
        g_mask_paths.clear();
        const char *process = args->nice_name ? env->GetStringUTFChars(args->nice_name, nullptr) : nullptr;
        if (process) {
            // ask the root companion: "is <process> a target? if so, which paths to mask?"
            int fd = api->connectCompanion();
            if (fd >= 0) {
                uint32_t len = strlen(process);
                write(fd, &len, sizeof(len));
                write(fd, process, len);
                uint32_t n = 0;
                if (read(fd, &n, sizeof(n)) == (ssize_t) sizeof(n) && n > 0 && n < 4096) {
                    is_target = true;
                    for (uint32_t i = 0; i < n; i++) {
                        uint32_t l = 0;
                        if (read(fd, &l, sizeof(l)) != (ssize_t) sizeof(l) || l == 0 || l > 1024) break;
                        std::string s(l, '\0');
                        if (read(fd, &s[0], l) != (ssize_t) l) break;
                        g_mask_paths.push_back(s);
                    }
                }
                close(fd);
            }
            env->ReleaseStringUTFChars(args->nice_name, process);
        }
        if (!is_target || g_mask_paths.empty()) {
            // not a target: do nothing, and let Zygisk unload us from this process
            api->setOption(zygisk::DLCLOSE_MODULE_LIBRARY);
            return;
        }
        // hook openat in the library that performs Java file reads
        dev_t dev = 0; ino_t ino = 0;
        const char *libs[] = {"/libjavacore.so", "/libopenjdk.so", "/libc.so"};
        bool hooked = false;
        for (const char *lib : libs) {
            if (lib_dev_inode(lib, &dev, &ino)) {
                api->pltHookRegister(dev, ino, "openat", (void *) my_openat, (void **) &orig_openat);
                hooked = true;
            }
        }
        if (hooked && api->pltHookCommit()) {
            LOGI("hooked openat for %d path(s)", (int) g_mask_paths.size());
        } else {
            LOGE("pltHookCommit failed");
        }
    }

    void postAppSpecialize(const AppSpecializeArgs *) override {
        if (!is_target) api->setOption(zygisk::DLCLOSE_MODULE_LIBRARY);
    }

    void preServerSpecialize(ServerSpecializeArgs *) override {
        api->setOption(zygisk::DLCLOSE_MODULE_LIBRARY);
    }

private:
    Api *api = nullptr;
    JNIEnv *env = nullptr;
    bool is_target = false;
};

// ---- root companion: discovers target packages + StrongBox VINTF paths from the config ----
// config: /data/adb/omk_control/sbhide/config  (targets=pkg1,pkg2  and  hide=1 as the master gate)
// It replies to the module with the list of VINTF paths to mask (empty if the process is not a target
// or the check is off).

static std::string read_file(const char *path) {
    std::string out;
    FILE *f = fopen(path, "re");
    if (!f) return out;
    char buf[4096]; size_t n;
    while ((n = fread(buf, 1, sizeof(buf), f)) > 0) out.append(buf, n);
    fclose(f);
    return out;
}

static std::string cfg_value(const std::string &cfg, const std::string &key) {
    std::string needle = key + "=";
    size_t pos = 0;
    while ((pos = cfg.find(needle, pos)) != std::string::npos) {
        if (pos == 0 || cfg[pos - 1] == '\n') {
            size_t start = pos + needle.size();
            size_t end = cfg.find('\n', start);
            return cfg.substr(start, end == std::string::npos ? std::string::npos : end - start);
        }
        pos += needle.size();
    }
    return "";
}

// StrongBox VINTF fragments: files under the vintf manifest dirs that declare only StrongBox HALs.
static std::vector<std::string> discover_vintf() {
    std::vector<std::string> paths;
    const char *dirs[] = {
        "/vendor/etc/vintf/manifest", "/odm/etc/vintf/manifest",
        "/vendor/etc/vintf", "/odm/etc/vintf",
    };
    for (const char *d : dirs) {
        std::string cmd = std::string("for f in ") + d + "/*.xml; do [ -f \"$f\" ] || continue; "
            "grep -qi strongbox \"$f\" || continue; "
            "if grep -i '<fqname>' \"$f\" | grep -qvi strongbox; then :; else echo \"$f\"; fi; done 2>/dev/null";
        FILE *p = popen(cmd.c_str(), "re");
        if (!p) continue;
        char line[1024];
        while (fgets(line, sizeof(line), p)) {
            char *nl = strchr(line, '\n'); if (nl) *nl = '\0';
            if (line[0]) paths.emplace_back(line);
        }
        pclose(p);
    }
    return paths;
}

static void companion_handler(int fd) {
    // read the process name the module is asking about
    uint32_t len = 0;
    if (read(fd, &len, sizeof(len)) != (ssize_t) sizeof(len) || len == 0 || len > 1024) {
        uint32_t zero = 0; write(fd, &zero, sizeof(zero)); return;
    }
    std::string process(len, '\0');
    if (read(fd, &process[0], len) != (ssize_t) len) {
        uint32_t zero = 0; write(fd, &zero, sizeof(zero)); return;
    }

    std::string cfg = read_file("/data/adb/omk_control/sbhide/config");
    std::string targets = cfg_value(cfg, "targets");
    // Master gate is the Hide StrongBox toggle (hide=1). Per-app VINTF masking runs only while it is on.
    bool hide_on = cfg_value(cfg, "hide") == "1";

    // is this process one of the comma-separated targets?
    bool is_target = false;
    size_t start = 0;
    while (start <= targets.size()) {
        size_t comma = targets.find(',', start);
        std::string t = targets.substr(start, comma == std::string::npos ? std::string::npos : comma - start);
        // trim spaces
        while (!t.empty() && (t.front() == ' ')) t.erase(t.begin());
        while (!t.empty() && (t.back() == ' ' || t.back() == '\r')) t.pop_back();
        if (!t.empty() && t == process) { is_target = true; break; }
        if (comma == std::string::npos) break;
        start = comma + 1;
    }

    if (!is_target || !hide_on) {
        uint32_t zero = 0; write(fd, &zero, sizeof(zero));
        return;
    }

    std::vector<std::string> paths = discover_vintf();
    uint32_t n = paths.size();
    write(fd, &n, sizeof(n));
    for (const auto &p : paths) {
        uint32_t l = p.size();
        write(fd, &l, sizeof(l));
        write(fd, p.data(), l);
    }
}

REGISTER_ZYGISK_MODULE(SBHide)
REGISTER_ZYGISK_COMPANION(companion_handler)
