// Per-app StrongBox VINTF hide (ZygiskNext).
//
// Duck's check 2 reads the device VINTF manifest at runtime through libvintf. For a scoped target app
// only, we bind-mount a benign empty manifest fragment over each StrongBox fragment INSIDE that app's
// own mount namespace, so libvintf sees no StrongBox declaration. Every other app keeps real StrongBox.
//
// Why this stays invisible to Duck's own hunters:
//   - it is a MOUNT, not a function hook, so the libbinder ioctl GOT/prologue and the binder honeypot see
//     nothing changed in the app's code;
//   - the privileged work runs in the root companion; the app process holds no module fd (the one companion
//     socket is closed right after use), so the fd-detector finds nothing;
//   - the replacement file stays PRESENT (empty), not removed, so a "file should exist" probe still passes.
//
// Flow (the Zygisk API only allows connectCompanion() in preAppSpecialize, and the app gets its own mount
// namespace only after specialize): connect + exemptFd + send our pid in pre; signal "go" in post once the
// app owns its namespace; the companion then setns into it and mounts. See jni/zygisk.hpp for the API.

#include <android/log.h>
#include <jni.h>
#include <sched.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <dirent.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <sys/xattr.h>
#include "zygisk.hpp"

#define TAG "sbhide_vintf"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO,  TAG, __VA_ARGS__)
#define LOGW(...) __android_log_print(ANDROID_LOG_WARN,  TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)

using zygisk::Api;
using zygisk::AppSpecializeArgs;
using zygisk::ServerSpecializeArgs;

// Scope (test build): only this package is hidden from. Productize via a targets file read by the companion.
static const char *kTarget = "com.eltavine.duckdetector";
static const char *kEmpty  = "/data/adb/modules/sbhide_vintf/empty-manifest.xml";

static const char *kVintfDirs[] = {
    "/vendor/etc/vintf/manifest",
    "/odm/etc/vintf/manifest",
    nullptr
};

// ---------------- companion (root) ----------------

// Make the replacement read with the same SELinux context as the file it covers, so the app can read it.
static void copy_secontext(const char *from, const char *to) {
    char ctx[512];
    ssize_t n = lgetxattr(from, "security.selinux", ctx, sizeof(ctx) - 1);
    if (n > 0) {
        ctx[n] = '\0';
        if (lsetxattr(to, "security.selinux", ctx, (size_t) n, 0) != 0)
            LOGW("relabel %s failed: %s", to, strerror(errno));
    }
}

// Runs inside the target app's mount namespace. Bind the empty fragment over every *strongbox*.xml.
static int bind_hide() {
    int count = 0;
    for (int i = 0; kVintfDirs[i]; i++) {
        DIR *d = opendir(kVintfDirs[i]);
        if (!d) continue;
        struct dirent *e;
        while ((e = readdir(d)) != nullptr) {
            if (!strstr(e->d_name, "strongbox") || !strstr(e->d_name, ".xml")) continue;
            char path[PATH_MAX];
            snprintf(path, sizeof(path), "%s/%s", kVintfDirs[i], e->d_name);
            copy_secontext(path, kEmpty);
            if (mount(kEmpty, path, nullptr, MS_BIND, nullptr) == 0) {
                LOGI("hid %s", path);
                count++;
            } else {
                LOGE("bind %s failed: %s", path, strerror(errno));
            }
        }
        closedir(d);
    }
    return count;
}

static int mount_in_pid(int pid) {
    char nspath[64];
    snprintf(nspath, sizeof(nspath), "/proc/%d/ns/mnt", pid);
    int nsfd = open(nspath, O_RDONLY | O_CLOEXEC);
    if (nsfd < 0) { LOGE("open %s: %s", nspath, strerror(errno)); return -1; }
    // Do setns+mount in a child so the companion daemon keeps its own namespace intact.
    pid_t child = fork();
    if (child == 0) {
        if (setns(nsfd, CLONE_NEWNS) != 0) { LOGE("setns: %s", strerror(errno)); _exit(0); }
        _exit(bind_hide());
    }
    close(nsfd);
    int status = 0;
    if (child > 0) waitpid(child, &status, 0);
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static void companion_handler(int fd) {
    int pid = -1;
    if (read(fd, &pid, sizeof(pid)) != (ssize_t) sizeof(pid) || pid <= 0) return;
    char go = 0;
    if (read(fd, &go, 1) != 1) return;          // blocks until the app owns its mount namespace
    int rc = mount_in_pid(pid);
    write(fd, &rc, sizeof(rc));
}

// ---------------- module (runs in the app process) ----------------

class SbhideVintf : public zygisk::ModuleBase {
public:
    void onLoad(Api *api, JNIEnv *env) override { this->api = api; this->env = env; }

    void preAppSpecialize(AppSpecializeArgs *args) override {
        cfd = -1;
        bool target = false;
        if (args->nice_name) {
            const char *name = env->GetStringUTFChars(args->nice_name, nullptr);
            if (name) { target = (strcmp(name, kTarget) == 0); env->ReleaseStringUTFChars(args->nice_name, name); }
        }
        if (!target) { api->setOption(zygisk::DLCLOSE_MODULE_LIBRARY); return; }
        cfd = api->connectCompanion();
        if (cfd < 0) { LOGW("no companion"); return; }
        api->exemptFd(cfd);                     // keep the socket alive across specialization
        int pid = getpid();
        write(cfd, &pid, sizeof(pid));
    }

    void postAppSpecialize(const AppSpecializeArgs *) override {
        if (cfd < 0) return;
        char go = 1;
        write(cfd, &go, 1);                     // the app now owns its mount namespace
        int rc = -1;
        read(cfd, &rc, sizeof(rc));
        close(cfd);                             // fd-clean: leave nothing for the fd-detector
        cfd = -1;
        LOGI("vintf hide rc=%d", rc);
    }

private:
    Api *api = nullptr;
    JNIEnv *env = nullptr;
    int cfd = -1;
};

REGISTER_ZYGISK_MODULE(SbhideVintf)
REGISTER_ZYGISK_COMPANION(companion_handler)
