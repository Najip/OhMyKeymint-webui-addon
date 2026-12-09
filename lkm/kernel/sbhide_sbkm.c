// SPDX-License-Identifier: GPL-2.0
/*
 * sbhide_sbkm - per-app StrongBox hide at the binder layer.
 *
 * Makes the chosen apps (by app-id, e.g. the detector) see "no StrongBox" for
 * two of the four cross-checks, WITHOUT touching the StrongBox HAL or anything
 * global - so every other process (GMS / Play Integrity, banking apps,
 * keystore2) keeps a real, working StrongBox and hardware attestation. This is
 * what replaces the old global `killhal`, which took StrongBox away from the
 * whole device and collapsed Play Integrity to BASIC.
 *
 *   check 3 (ServiceManager): when a scoped app asks servicemanager (binder
 *       handle 0) isDeclared/getService/checkService for
 *       "android.hardware.security.keymint.IKeyMintDevice/strongbox", we flip
 *       one UTF-16 char of the name INSIDE that app's OUTGOING request parcel,
 *       so the lookup resolves to a service that does not exist -> "not found".
 *
 *   check 1 (PackageManager): when a scoped app calls
 *       hasSystemFeature("android.hardware.strongbox_keystore"), the feature
 *       name rides in the request to the package service; we flip one char of
 *       "strongbox_keystore" so PackageManager reports the feature absent.
 *       (Bounded to small parcels; if the app uses getSystemAvailableFeatures()
 *       instead, pair with the Zygisk feature hook - see lkm/DESIGN.md.)
 *
 * Only the request is edited, only for scoped callers, in that caller's own
 * binder_transaction context - no reply is touched, no binder object moves, the
 * name length is unchanged. check 2 (VINTF) is the getdents module
 * (sbhide_vintf); check 4 (Keystore2 getSecurityLevel) is the ks2 companion -
 * both already per-app.
 *
 * Scope: app-id (uid % 100000) in `appids` (csv, or "all" for 10000-19999),
 * the same format the addon feeds the VINTF module. Scope is checked FIRST, so
 * non-target processes return before any copy or scan - the detector's binder
 * timing honeypot only ever sees overhead on its own calls, so this can stay
 * loaded (no load/unload dance).
 *
 * Loaded on GKI via lkmloader (maxsteeel): vermagic patched, symbols resolved
 * from kallsyms at load. copy_from_user/copy_to_user are in the GKI KMI (the
 * *_nofault variants are not, so they are not used here).
 */
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/kprobes.h>
#include <linux/cred.h>
#include <linux/sched.h>
#include <linux/slab.h>
#include <linux/string.h>
#include <linux/uaccess.h>
#include <linux/uidgid.h>
#include <linux/ratelimit.h>
#include <linux/atomic.h>
#include <uapi/linux/android/binder.h>

#define LOG "sbhide_sbkm: "
#define ANDROID_USER_OFFSET 100000u
#define APP_UID_MIN 10000u
#define APP_UID_MAX 19999u
#define MAX_APPIDS 64
#define SCAN_LIMIT 8192u
#define PM_SCAN_MAX 512u	/* hasSystemFeature parcels are tiny; bound the #1 scan */

static char appids[256] = "10497";
module_param_string(appids, appids, sizeof(appids), 0644);
MODULE_PARM_DESC(appids, "comma-separated app-ids to hide StrongBox from, or 'all'");

static int dry_run;		/* 0 = act (default); 1 = log only */
module_param(dry_run, int, 0644);
MODULE_PARM_DESC(dry_run, "1: log only; 0 (default): neutralize the lookup");

static int debug;
module_param(debug, int, 0644);
MODULE_PARM_DESC(debug, "1: log matches; 2: also log every scoped binder call");

static uid_t g_appids[MAX_APPIDS];
static int g_appid_count;
static bool g_all;

/* needle = ASCII, matched as UTF-16LE; handle0 = must target servicemanager. */
struct sb_needle { const char *s; size_t len; bool handle0; };
static const struct sb_needle needles[] = {
	{ "IKeyMintDevice/strongbox", 24, true  },	/* check 3: ServiceManager  */
	{ "strongbox_keystore",       18, false },	/* check 1: PM feature name */
};

static void parse_appids(void)
{
	char buf[sizeof(appids)];
	char *p, *tok;

	g_appid_count = 0;
	g_all = false;
	strscpy(buf, appids, sizeof(buf));
	p = buf;
	while ((tok = strsep(&p, ",")) != NULL) {
		unsigned int v;

		while (*tok == ' ' || *tok == '\t')
			tok++;
		if (!*tok)
			continue;
		if (!strcmp(tok, "all")) {
			g_all = true;
			continue;
		}
		if (kstrtouint(tok, 10, &v) == 0 && g_appid_count < MAX_APPIDS)
			g_appids[g_appid_count++] = (uid_t)v;
	}
}

static inline bool appid_match(uid_t appid)
{
	int i;

	if (g_all)
		return appid >= APP_UID_MIN && appid <= APP_UID_MAX;
	for (i = 0; i < g_appid_count; i++)
		if (appid == g_appids[i])
			return true;
	return false;
}

static inline bool current_is_target(void)
{
	uid_t u = __kuid_val(current_uid())   % ANDROID_USER_OFFSET;
	uid_t e = __kuid_val(current_euid())  % ANDROID_USER_OFFSET;
	uid_t f = __kuid_val(current_fsuid()) % ANDROID_USER_OFFSET;

	return appid_match(u) || appid_match(e) || appid_match(f);
}

/* Find s (slen chars) encoded UTF-16LE in buf[0..buflen). Return byte offset or -1. */
static long find_utf16le(const u8 *buf, size_t buflen, const char *s, size_t slen)
{
	size_t i, j;

	if (buflen < slen * 2)
		return -1;
	for (i = 0; i + slen * 2 <= buflen; i++) {
		for (j = 0; j < slen; j++) {
			if (buf[i + j * 2] != (u8)s[j] || buf[i + j * 2 + 1] != 0)
				break;
		}
		if (j == slen)
			return (long)i;
	}
	return -1;
}

static struct kprobe kp_bt;

static int bt_pre(struct kprobe *p, struct pt_regs *regs)
{
	struct binder_transaction_data *tr;
	void __user *ubuf;
	size_t dsize;
	u8 *kbuf;
	int reply = (int)regs->regs[3];
	unsigned int i;
	bool handle0;

	if (reply != 0)				/* outgoing requests only */
		return 0;
	if (!current_is_target())		/* ONLY scoped apps pay any cost */
		return 0;

	tr = (struct binder_transaction_data *)regs->regs[2];
	if (!tr)
		return 0;

	handle0 = (tr->target.handle == 0);
	ubuf = (void __user *)(uintptr_t)tr->data.ptr.buffer;
	dsize = (size_t)tr->data_size;
	if (!ubuf || dsize < 4)
		return 0;
	if (dsize > SCAN_LIMIT)
		dsize = SCAN_LIMIT;

	if (debug >= 2)
		pr_info_ratelimited(LOG "dbg scoped uid=%u comm=%s handle=%u size=%zu\n",
				    __kuid_val(current_uid()), current->comm,
				    tr->target.handle, dsize);

	kbuf = kmalloc(dsize, GFP_ATOMIC);
	if (!kbuf)
		return 0;
	if (copy_from_user(kbuf, ubuf, dsize))
		goto out;

	for (i = 0; i < ARRAY_SIZE(needles); i++) {
		long off;
		u8 repl;

		if (needles[i].handle0 != handle0)
			continue;
		/* the PM feature query is tiny; skip large non-handle-0 parcels */
		if (!needles[i].handle0 && dsize > PM_SCAN_MAX)
			continue;

		off = find_utf16le(kbuf, dsize, needles[i].s, needles[i].len);
		if (off < 0)
			continue;

		if (debug)
			pr_info_ratelimited(LOG "FOUND \"%s\" uid=%u comm=%s code=%u%s\n",
					    needles[i].s, __kuid_val(current_uid()),
					    current->comm, tr->code,
					    dry_run ? " (dry_run)" : "");
		if (dry_run)
			continue;

		repl = kbuf[off] ^ 0x20;		/* first letter case-flip -> no such name */
		if (!copy_to_user((u8 __user *)ubuf + (size_t)off, &repl, 1))
			pr_info_ratelimited(LOG "neutralized \"%s\" uid=%u code=%u\n",
					    needles[i].s, __kuid_val(current_uid()),
					    tr->code);
	}
out:
	kfree(kbuf);
	return 0;
}

static int __init sbkm_init(void)
{
	int ret;

	parse_appids();

	kp_bt.symbol_name = "binder_transaction";
	kp_bt.pre_handler = bt_pre;
	ret = register_kprobe(&kp_bt);
	if (ret) {
		pr_err(LOG "register_kprobe(binder_transaction) failed: %d\n", ret);
		return ret;
	}
	pr_info(LOG "loaded v0.5; appids=\"%s\" (all=%d count=%d) dry_run=%d debug=%d\n",
		appids, g_all, g_appid_count, dry_run, debug);
	return 0;
}

static void __exit sbkm_exit(void)
{
	unregister_kprobe(&kp_bt);
	pr_info(LOG "unloaded\n");
}

module_init(sbkm_init);
module_exit(sbkm_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Najip");
MODULE_DESCRIPTION("Per-app StrongBox hide: neutralize ServiceManager + PackageManager lookups for scoped apps via binder request edit");
MODULE_VERSION("0.5");
