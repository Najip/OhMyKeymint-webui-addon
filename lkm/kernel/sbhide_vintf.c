// SPDX-License-Identifier: GPL-2.0
/*
 * sbhide_vintf - make the StrongBox VINTF device-manifest fragments disappear
 * from directory listings seen by chosen apps, so their VINTF StrongBox check
 * reads "absent", while the rest of the system keeps a real StrongBox HAL.
 *
 * Scope is the two exact fragment file NAMES below, and only for the app-ids in
 * the `appids` parameter. These names are globally unique, so matching the name
 * is equivalent to matching the two full paths. Every other fragment in the
 * directory, and the directory itself, stays visible.
 *
 * One kretprobe on the arm64 getdents64 syscall. libvintf discovers fragments
 * by listing /vendor/etc/vintf/manifest, so dropping the two entries from that
 * listing is enough. No inode_permission / vfs_getattr / stat / open hooks:
 * those sit on the hot per-access path and stall a detector's attestation scan.
 *
 * getdents64 buffer-filter adapted from PathMask (GPL-2.0, Andrea-lyz). Loaded
 * on GKI via lkmloader (maxsteeel), which patches vermagic and resolves kernel
 * symbols from /proc/kallsyms at load time.
 */
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/kprobes.h>
#include <linux/cred.h>
#include <linux/dirent.h>
#include <linux/slab.h>
#include <linux/string.h>
#include <linux/uidgid.h>
#include <linux/uaccess.h>

#define LOG "sbhide_vintf: "
#define ANDROID_USER_OFFSET 100000u
#define GETDENTS_BUF_LIMIT (1u << 20)
#define MAX_APPIDS 64
#define APP_UID_MIN 10000u
#define APP_UID_MAX 19999u

/*
 * Comma-separated app-ids (uid % 100000) to hide the fragments from, or "all"
 * for every regular app (10000-19999). The addon rewrites this and reloads the
 * module whenever the chosen apps change. Default is Duck Detector's app-id.
 */
static char appids[256] = "10497";
module_param_string(appids, appids, sizeof(appids), 0644);
MODULE_PARM_DESC(appids, "comma-separated app-ids to hide from, or 'all'");

static uid_t g_appids[MAX_APPIDS];
static int g_appid_count;
static bool g_all;

/* The two device-manifest fragments that declare StrongBox. Exact-name match. */
static const char *const kHideNames[] = {
	"android.hardware.security.keymint-service.strongbox.nxp.xml",
	"android.hardware.security.sharedsecret-service.strongbox.nxp.xml",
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

static inline bool name_is_hidden(const char *name)
{
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(kHideNames); i++)
		if (!strcmp(name, kHideNames[i]))
			return true;
	return false;
}

/*
 * __arm64_sys_getdents64(const struct pt_regs *regs): real args live in the
 * user pt_regs passed as x0 -> fd=regs[0], dirp=regs[1], count=regs[2].
 */
struct gd_data {
	struct linux_dirent64 __user *dirent;
	void *kbuf;
	size_t kbuf_len;
	bool scoped;
};

static struct kretprobe kp_getdents;

static int gd_entry(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct gd_data *d = (struct gd_data *)ri->data;
	struct pt_regs *uregs = (struct pt_regs *)regs->regs[0];
	unsigned int count;

	d->dirent = NULL;
	d->kbuf = NULL;
	d->kbuf_len = 0;
	d->scoped = current_is_target();

	if (!d->scoped || !uregs)
		return 0;

	count = (unsigned int)uregs->regs[2];
	d->dirent = (struct linux_dirent64 __user *)uregs->regs[1];

	count = min(count, GETDENTS_BUF_LIMIT);
	if (!count)
		return 0;

	d->kbuf = kmalloc(count, GFP_KERNEL);
	if (d->kbuf)
		d->kbuf_len = count;
	return 0;
}

static int gd_exit(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	struct gd_data *d = (struct gd_data *)ri->data;
	long ret = regs->regs[0];			/* bytes the syscall wrote */
	struct linux_dirent64 *kbuf, *prev, *cur;
	long bpos, new_len;
	const size_t hdr_off = offsetof(struct linux_dirent64, d_name);
	const size_t min_reclen = offsetof(struct linux_dirent64, d_name) + 1;
	bool modified = false;

	if (ret <= 0 || !d->scoped || !d->dirent || !d->kbuf)
		goto out;
	if ((size_t)ret > d->kbuf_len)
		goto out;
	if (copy_from_user(d->kbuf, d->dirent, ret))
		goto out;

	kbuf = d->kbuf;
	prev = NULL;
	bpos = 0;
	new_len = ret;

	while (bpos + (long)hdr_off < new_len) {
		unsigned short reclen;

		cur = (struct linux_dirent64 *)((char *)kbuf + bpos);
		reclen = cur->d_reclen;

		if (reclen < min_reclen || reclen > new_len - bpos)
			break;

		if (name_is_hidden(cur->d_name)) {
			modified = true;
			if (prev &&
			    (unsigned int)prev->d_reclen + reclen <= 65535u) {
				prev->d_reclen += reclen;
				bpos += reclen;
				continue;
			}
			new_len -= reclen;
			if (new_len > bpos)
				memmove(cur, (char *)cur + reclen, new_len - bpos);
			continue;
		}

		prev = cur;
		bpos += reclen;
	}

	if (modified) {
		if (!copy_to_user(d->dirent, kbuf, new_len))
			regs->regs[0] = new_len;
	}

out:
	kfree(d->kbuf);
	d->kbuf = NULL;
	d->kbuf_len = 0;
	return 0;
}

static int __init sbhide_init(void)
{
	int ret;

	parse_appids();

	kp_getdents.kp.symbol_name = "__arm64_sys_getdents64";
	kp_getdents.entry_handler = gd_entry;
	kp_getdents.handler = gd_exit;
	kp_getdents.data_size = sizeof(struct gd_data);
	kp_getdents.maxactive = 20;

	ret = register_kretprobe(&kp_getdents);
	if (ret) {
		pr_err(LOG "register_kretprobe(__arm64_sys_getdents64) failed: %d\n",
		       ret);
		return ret;
	}

	pr_info(LOG "loaded; appids=\"%s\" (all=%d, count=%d)\n",
		appids, g_all, g_appid_count);
	return 0;
}

static void __exit sbhide_exit(void)
{
	unregister_kretprobe(&kp_getdents);
	pr_info(LOG "unloaded\n");
}

module_init(sbhide_init);
module_exit(sbhide_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Najip");
MODULE_DESCRIPTION("Hide StrongBox VINTF fragments from chosen apps via getdents64 filtering");
MODULE_VERSION("0.2");
