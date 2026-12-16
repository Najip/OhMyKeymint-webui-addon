# Technical reference

[README](../README.md) · [Troubleshooting](troubleshooting.md)

This document specifies the design of OhMyKeymint-webui-addon at the level needed to review it, reproduce its
behaviour, or extend it. It is written for readers who already know Android's keystore stack, POSIX shell semantics
and the systemless-module model of KernelSU, APatch and Magisk. The user guides in this folder say *what to press*;
this document says *what holds, and why*.

Statements marked **(I-n)** are invariants the implementation is tested against. Statements marked **(L-n)** are known
limitations. Section 10 describes how the invariants are checked and what the checks do not cover.

## Contents

1. [Scope and non-goals](#1-scope-and-non-goals)
2. [Background: attestation and the position of Oh My Keymint](#2-background-attestation-and-the-position-of-oh-my-keymint)
3. [System model](#3-system-model)
4. [Configuration as shared state](#4-configuration-as-shared-state)
5. [WebUI binding to the Oh My Keymint card](#5-webui-binding-to-the-oh-my-keymint-card)
6. [Keybox handling](#6-keybox-handling)
7. [Distribution and update integrity](#7-distribution-and-update-integrity)
8. [Target-list maintenance](#8-target-list-maintenance)
9. [Health check as a decision procedure](#9-health-check-as-a-decision-procedure)
10. [Verification](#10-verification)
11. [Limitations and open problems](#11-limitations-and-open-problems)
12. [References](#12-references)

## 1. Scope and non-goals

The addon is a control plane for [Oh My Keymint](https://github.com/qwq233/OhMyKeymint) (OMK). OMK is the data plane:
a user-space KeyMint implementation together with an injector that routes selected apps' keystore traffic to it. The
addon never takes part in a keystore transaction. It reads and edits OMK's two configuration files, manages the
keybox files OMK loads, installs and updates modules through the root manager's own installer, and reports state.

Non-goals, by design:

- **No native code, no mounts, no Zygisk.** The module consists of POSIX shell scripts, a WebUI (HTML, CSS, JavaScript
  without a build step or third-party library) and one small Java class run by `app_process` for HTTPS downloads.
  It therefore has no in-process presence in any app and nothing for a detector to find in a process image.
- **No verdict engineering.** The addon does not model, predict or optimise any attestation verifier's decision. It
  exposes OMK's documented settings and checks that the *setup* is internally consistent (section 9). Whether a given
  verifier accepts the result is outside the system described here.
- **No secret handling beyond transport.** OMK's seeds (`[crypto]` in `config.toml`) and keybox private keys pass
  through file copies. They are never parsed for their value, logged, or included in a diagnostic.

## 2. Background: attestation and the position of Oh My Keymint

Android key attestation lets a relying party verify that a key pair lives in hardware-backed storage and learn the
state of the device that generated it [1][2]. `keystore2` asks the KeyMint HAL of the requested security level to
generate a key; the HAL returns an X.509 chain whose leaf carries the `KeyDescription` extension. That extension binds
the challenge, the key's authorisations and a `RootOfTrust` (verified-boot key, lock state, boot state, patch levels)
under a signature that chains to a root the verifier trusts. The signing key is either a factory-provisioned batch key
or, since Android 12, a short-lived key obtained through Remote Key Provisioning [3].

OMK substitutes the KeyMint implementation for the apps in its *scoop* list. For those apps the attestation chain is
produced in user space and signed with the key material of a *keybox*: an XML container holding, per algorithm, a
private key and its certificate chain. The fields of `RootOfTrust` and the attested identifiers are taken from
`config.toml` (`[trust]`, `[device]`). Three consequences matter for this addon:

1. **The keybox is the attestation identity.** OMK derives an identity digest from the key material and chains of
   the loaded keybox. Client keys whose certificates were issued under that identity are *bound* to it.
2. **Client keys live in OMK's own database**, not in the secure hardware. Their lifetime is governed by OMK's
   policy, not by the TEE.
3. **Identity rotation has a retirement policy.** With `main.retire_stale_keybox_bound_keys = true` (OMK's default,
   available from OMK 1.2.5), OMK deletes every client key bound to an identity other than the active one when it
   observes a different identity for that security level, and again at service start. Section 4.4 specifies how the
   addon treats this setting.

## 3. System model

### 3.1 Principals and privilege domains

| Principal | Domain | Role |
| --- | --- | --- |
| Root manager (KernelSU, APatch, Magisk and forks) | app, with a root shell broker | Hosts the WebUI in a WebView, runs module installers, executes shell commands for the page |
| WebUI page | untrusted renderer inside the manager | Presents state, composes shell commands; has no direct file access |
| Module scripts | root, manager's SELinux domain | Every read and write on the device |
| OMK (`keymint` daemon, injector) | its own domains, `keystore` uid for its files | Owns `config.toml`, `injector.toml`, the key database; watches its config and keybox files |
| GitHub | remote | Release metadata and assets, fetched over HTTPS only |

The trust boundary of interest is between the page and the shell. The page is the only component that handles remote
content (release notes, a keybox fetched from a URL, a repository page shown in a frame). It can do nothing except
through `ksu.exec`. All arguments it passes are single-quoted by one function (`q`: wrap in `'…'`, rewrite each `'`
as `'\''`), and scripts that accept a path or URL validate it again on their side (sections 6.4 and 7).

### 3.2 The command bridge and its consequences

`ksu.exec(cmd, opts, callback)` runs `cmd` in a root shell and reports `(errno, stdout, stderr)`. Three properties of
real managers shape the design:

- **Serial, blocking execution.** Commands run on the page's thread in at least one widely used manager; the page
  cannot paint until a command returns. Cost is therefore counted in *shell round trips* and *processes started*, not
  in JavaScript time. Startup batches independent reads into one script whose parts are delimited by markers
  (`@@OMK:<name>@@ … @@OMK-RC:<code>@@`) and demultiplexed in the page. Long operations run detached, with the page
  polling an exit-code file every 500 ms.
- **End-of-command detection by marker.** The broker learns that a command finished from a marker printed after it.
  A command that calls `exit` closes the shell before the marker and is reported as failed although its effects
  happened. No command composed by the page may contain a bare `exit`; a subshell `(exit $rc)` sets the status
  instead. This is enforced by a test over the page's source.
- **Unreliable status.** A broker may report failure, with empty `stderr`, for a command that completed. Hence:

  **(I-1) Writes are judged by state, not by status.** After any write that reports failure, the destination is read
  back (twice, a moment apart) and compared with the intended content, ignoring trailing newlines the broker strips.
  Equality counts as success.

Scripts are written for the intersection of mksh (Android's `/system/bin/sh`, used for page commands and boot
scripts) and BusyBox ash (the installer environment). Hot paths use parameter expansion and `case` patterns in place
of `grep | sed | cut` pipelines, because on the devices of interest a `fork`+`exec` costs milliseconds and a
per-module pipeline multiplies by the number of installed modules.

### 3.3 Process model

Nothing of this module runs between events except one polling loop (section 8) and, at the start of each boot, one
common post-fs-data script (the provider update guard, section 7.1). `service.sh` runs once per boot: it restores the
WebUI binding (section 5), re-applies the provider pick (section 7), snapshots which provider modules are enabled,
puts that boot script in place and records the provider state it compares with, applies the two guarded edits of
section 4.4 if armed, and refreshes the status line in `module.prop`. `customize.sh` runs at install and update.
Everything else is on demand from the page.

## 4. Configuration as shared state

OMK creates `/data/misc/keystore/omk/config.toml` and `injector.toml` at its first start, fills `[crypto]` with
generated seeds, rewrites the files itself on migration, and reloads them on change through a file watcher. The files
are therefore shared mutable state between two writers that do not coordinate. The addon's rules:

**(I-2) The addon never creates these files.** Until OMK has produced them, every editing surface is locked. A file
created by the addon would lack the seeds, and OMK treats a version-less file as a first start.

**(I-3) Edits are minimal and format-preserving.** The page does not parse TOML into a tree and serialise it back.
It locates one key inside one `[section]` and rewrites that value in place; comments, ordering, unknown keys and
whitespace survive byte for byte. A setting is written only when its control changed, onto the file *as it is at save
time*, re-read immediately before the write. A concurrent change by OMK to another key is thus preserved.

**(I-4) Every write is preceded by a backup** named `<file>.<UTC timestamp>` in `/data/adb/omk_control/backup`
(mode 700). The newest 20 per file are kept. Backups hold secrets and are removed on uninstall.

### 4.1 Write protocols

Two protocols are used, chosen by what the reader on the other side tolerates.

*In-place overwrite* (config files): the new content is staged in a sibling file and copied **into the existing
inode**, so owner, mode and SELinux label remain exactly what OMK set.

*Atomic replace* (keybox files): the new content is written to `<name>.incoming.tmp` in the same directory, given the
old file's mode, owner and label, and renamed over the destination. OMK's watcher then observes a single complete
file, which is the procedure OMK's own documentation prescribes for keyboxes.

### 4.2 Why OMK's reader makes in-place writes safe at run time

OMK's reload path parses the changed file and, on a missing file, a read error or a parse error, logs and *keeps the
running configuration*. A file observed mid-write therefore cannot corrupt the running state. A version-less or
older-version file is rejected at reload with "requires a keymint restart to migrate" rather than migrated. The
residual risk is at OMK *start*, discussed under (L-1).

### 4.3 The injector guard

The original OMK rejects the whole `injector.toml` when it contains one key it does not document; request routing
then stays disabled while every status indicator looks healthy. Such keys are left behind by forks. `omk_guard.sh`
holds the documented schema as an allow-list, removes anything outside it (whole tables, single keys, multi-line
arrays), and restarts the injector and the Play services processes that cache attestation results. It acts only when
the installed OMK is the original (module id, author and update URL are checked); a fork's file is never touched.

### 4.4 The single-word edit of `config.toml`

The addon makes exactly one unsolicited change to `config.toml`: once per OMK installation it sets
`main.retire_stale_keybox_bound_keys` to `false`, so that a keybox rotation no longer deletes the client keys of
section 2.

*Once per installation* is decided by a fingerprint. Let seed(*F*) be the `root_kek_seed` line of the `[crypto]`
table of *F* (OMK generates it when it first creates the file, section 4.1), and fp(*F*) the first 16 hexadecimal
characters of SHA-256 over that line (`none` when the line is absent). The addon keeps a record *D* =
(fp, by) in `/data/adb/omk_control/keepkeys_done`, with by ∈ {`addon`, `user`}. The trigger `first` runs at install,
at every boot, and once per WebUI session before the configuration is read:

- if *D* exists and *D*.fp = fp(*F*), nothing is read further or written (`kept`): the current value is the user's;
- otherwise the edit below is attempted, and *D* := (fp(*F*), `addon`) is recorded only when the resulting state is
  `off` (results `switched` and `off`). For `absent`, `odd`, `failed` and a missing file no record is made, so the
  next trigger tries again.

When the user changes the setting in the WebUI (last card of the Settings tab, folded, behind an acknowledgement
tick when switching it on),
the WebUI writes the file and then records *D* := (fp(*F*), `user`). Consequences: the edit happens at most once
per seed; a user's later choice is never overwritten by an update, a reboot or a WebUI visit; an OMK that was wiped
and installed again (new seed, default `true`) is treated as new. The seed is piped from the file into the hash
program and never stored, placed on a command line, or shown; the truncated digest of a 256-bit random value
discloses nothing about it.

The edit itself is specified as a function on files:

Let *F* be the file as a sequence of lines. A line is a *header* if, after removing leading blanks and a trailing
carriage return, it starts with `[`; the header *selects main* iff its text up to a `#`, right-trimmed, equals
`[main]`. A line is a *hit* iff the most recent header selects main, and the text before its first `=`, trimmed,
equals the key. The *value* of a hit is the text after `=` up to a `#`, trimmed.

- state(*F*) = `on` if there is exactly one hit and its value is `true`; `off` if exactly one hit with value
  `false`; `absent` if there is none; `odd` otherwise (two hits, or any other value).
- apply(*F*) is defined only for state `on`: the file equal to *F* except that, on the hit line, the four
  characters `true` of the value are replaced by `false`. Blanks, comments and line endings on that line, and every
  other line, are unchanged.

**(I-5)** For every *F*: if state(*F*) ≠ `on` the file is not written. If state(*F*) = `on`, the result is
apply(*F*), a backup equal to *F* exists, and the destination inode is unchanged.

**(I-6)** The destination holds a complete configuration at every instant of the write. The new text is written
over the old without truncation (`1<>`), which is sound because apply(*F*) is strictly longer than *F*. A failed
write is detected by re-reading and answered by restoring the backup.

**(I-7)** Nothing is added. A file without the key (an OMK older than 1.2.5) stays as it is and no record *D* is
made, so the edit is attempted again at the next trigger, and happens at the first one at which OMK itself has
written the key. After a recorded edit the user's later choice stands for as long as the seed is the same.

The same function, parametrised by key, withdraws an option that an erroneously published test build may have set.
It is not used for anything else.

### 4.5 Patch dates that follow the Play Integrity provider

The provider spoofs a security patch in the processes of Play services (the `Build.VERSION.SECURITY_PATCH` field and
the `ro.build.version.security_patch` property); OMK attests its own patch levels and, for a dated `security_patch`,
sets that property itself. The two have to agree, and the provider's date changes with every new print (its WebUI,
its action, an update, a switch to the other provider). Play Integrity Fork's own `autopif4.sh` leaves OMK to be set
by hand. Every patch date of the Trust tab (`security_patch`, `os_patchlevel`, `vendor_patchlevel`,
`boot_patchlevel`) therefore has the preset **PIF**, which, once saved, *follows* the provider's date.

*Source* (`pif_check.sh`, `PIF_PATCH`). Let *W* be the providers at work: loaded at this boot (section 7), not paused
by a hot swap, and not in a script-only mode of their own (PIF Inject's `/data/adb/pif_script_only` when the addon did
not set it, Play Integrity Fork's `scripts-only-mode`). The source provider is the pick if it is in *W*, else the
summarised provider if it is in *W*, else the first of *W*; with *W* empty it is the summarised provider and
`PIF_PATCH_LIVE=0`. The file is the first existing one of that provider's own search order, the order its companion
uses; when that file sets no date the provider spoofs none, and no other file is consulted:

| Provider (by variant; `playintegrityfix` without `migrate.sh` counts as KOWX712 / chiteroman) | Search order |
| --- | --- |
| Play Integrity Fork (osm0sis), either id | `<dir>/custom.pif.prop`, `custom.pif.json`, `pif.prop`, `pif.json` |
| PIF Inject, `-inject-s` (the bundled `<dir>/pif.prop` exists) | `/data/adb/pif.prop`, `<dir>/pif.prop` |
| KOWX712 / chiteroman, JSON builds | `/data/adb/pif.json`, `<dir>/custom.pif.json`, `<dir>/pif.json` |
| any other | `<dir>` only, in the Fork's order, then `custom.pif`, `pif.custom` |

`<dir>` is the live module folder, or `modules_update/<id>` while only a staged first install exists. The files in
`/data/adb` are read by the KOWX712 / chiteroman builds alone, so a print PIF Inject left there is never taken for the
date of Play Integrity Fork while the Fork is at work. That was the defect fixed here: the earlier lookup took the
newest of a fixed list that included `/data/adb/pif.prop` for every provider and omitted `custom.pif.prop`. The date is
the uncommented `SECURITY_PATCH` field, else the uncommented `*.security_patch` property (a `.json` is split at `,`,
`{` and `}` first, so a one-line file reads the same; lines starting with `#`, `//` or `"//` do not count), and must
be `YYYY-MM-DD`. `PIF_PATCH_SRC`, `PIF_PATCH_ID` and `PIF_PATCH_LIVE` name the file and provider for the page and the
debug log; `PIF_PATCH_WATCH` lists the search paths of every installed provider plus `/data/adb/pif_script_only` and
the pick file.

*PIF Inject's state* (`PIF_INJECT`): `paused` (hot swap), `scriptonly` (its own switch), `off` (not loaded at this
boot), else `failed` when its live `module.prop` description carries its own failure status (`Injection failed`), else
`injecting`; empty when it is not installed. The Play Integrity status and the Main card add a warning while PIF
Inject is loaded and switched on but `scriptonly` or `failed`, because the manager shows it as on either way.

*Follow state.* *S* = `/data/adb/omk_control/patch_follow`, a set of lines `key=last`, where *last* is the date this
addon wrote last or saw in step. After a save the page calls `patch_sync.sh set k₁ … kₙ` with the keys whose choice is
**PIF**; each is recorded with its value as just written if that value is a date. No key removes *S*.

*Synchronisation* (`patch_sync.sh sync`). Let *p* be `PIF_PATCH` (∅ if not a valid date: month 01–12, day 01–31, as
OMK's `is_security_patch_date`). For each (*k*, *l*) ∈ *S*, with *c* the value of *k* in `[trust]` under the reading
of section 4.4 (one hit, one quoted value: `auto`, `latest`, a date, or for `boot_patchlevel` up to ten digits):

1. *c* not such a value: untouched, still followed (`odd`);
2. *p* ≠ ∅ and *c* = *p*: in step, whoever wrote it; *l* := *p*;
3. *l* ≠ ∅ and *c* ≠ *l*: another writer chose *c* (a hand edit, a restored backup, another tool); *k* leaves *S*;
4. *p* ≠ ∅: *k* is written to *p*; *l* := *p*;
5. otherwise unchanged (`nopif`).

All writes of one run form a single edit: **(I-9)** the result equals the file as read, except for the quoted values of the
written keys inside `[trust]`; comments, other lines and line endings stay byte for byte; a backup precedes it; the new
text is never shorter (a ten-character date replaces a value of at most ten characters), so it goes over the old one
without truncation as in (I-6), and is re-read and answered by restoring the backup on any difference. **(I-10)** The
follower never contends with another writer: rule 3 ends following on the first value it did not write, unless that
value is already the provider's date. OMK applies patch levels on reload (section 4.2), so no restart follows. Runs are
serialised by a lock directory holding the owner's pid; a lock whose pid is gone is taken over at once.

*Triggers.* (a) The page, whenever it has read `pif_check.sh` (opening, refresh, a provider switch or install), if a
followed key differs from *p*. (b) The new-app monitor (section 8): on its first look after start (boot, hot install)
and whenever `stat -c '%n %i %s %y'` over `PIF_PATCH_WATCH` ∪ {`config.toml`} differs from the previous look, i.e.
within one interval (20 s) of a new print. That is one `stat` per look while *S* is non-empty and nothing otherwise.

## 5. WebUI binding to the Oh My Keymint card

A root manager opens `<module dir>/webroot` for the card of that module. OMK ships no WebUI. `link.sh` can place a
symbolic link `oh_my_keymint/webroot → omk_control/webui`, so the addon opens from OMK's card. The state machine has
three obligations:

- **Reversibility.** Whatever occupied the entry before (nothing, a link owned by another module, or a real folder) is
  recorded and reinstated by `off` and by uninstall. A link is recreated only while its target exists.
- **Reachability.** While bound, the addon's own folder is named `webui` so its own card shows no second entry point;
  `off`, and `sync` when OMK has disappeared, rename it back, so the WebUI can never be left without a card.
- **Non-interference.** A WebUI that the OMK module ships itself (a real `webroot` with an `index.html`, as some forks
  do) is never replaced. A competing binder that reappears is detected on its absent→present edge and wins once.

## 6. Keybox handling

### 6.1 Canonical form

Input may be plain XML, base64 of XML, or the hexadecimal encoding of base64 (a format other tools exchange). The
decoder tries the three in that order and accepts the first whose result contains an `AndroidAttestation` element.
The text is then parsed, required to have `AndroidAttestation` as document element with at least one `Keybox`,
stripped of comment nodes, and re-serialised. Comments are removed because injected comment "watermarks" inside PEM
bodies are a common cause of keyboxes that parse as XML but fail OMK's key/chain consistency check.

### 6.2 Inspection

Inspection is offline and dependency-free. A minimal DER reader walks each certificate far enough to extract the
serial number and the `Validity` pair, accepting both `UTCTime` (two-digit years pivoted at 50) and
`GeneralizedTime` [4][5]. From these it computes a verdict:

| Verdict | Condition |
| --- | --- |
| `unreadable` | No `Key` element, or a certificate that does not decode, or no `notAfter` at all |
| `expired` | The earliest `notAfter` over all certificates of all keys is in the past |
| `incomplete` | A `Key` without a private key or without certificates |
| `valid` | None of the above |

The verdict is a *necessary* condition only. It says nothing about revocation, about whether the chain verifies, or
about whether the private key matches the leaf; OMK checks the latter on load. A non-`valid` keybox is stored in the
library but not applied automatically.

### 6.3 Library and identity

Keyboxes are stored per security level under `/data/adb/omk_control`. The entry in use is identified by comparing
SHA-256 digests of library files with the file OMK reads, not by name, so the association survives a manual
replacement. Duplicates by digest collapse to one entry. Automatic clean-up removes entries unused for 30 days and
those beyond a per-library cap, never the entry in use nor the one just added, and never by age when a timestamp is
implausible (clock not set).

### 6.4 The file chooser

Android's document picker filters by the MIME type the provider recorded, not by name or content; a keybox saved by a
messenger as `application/octet-stream` cannot be selected. The addon therefore enumerates storage itself
(`filepick.sh`) under a confinement rule:

**(I-8)** Every directory argument is resolved to its physical path (`cd` then `pwd -P`) and accepted only if that
path is the shared-storage root or below it, and not under `Android/data` or `Android/obb`. A symbolic link whose
target leaves the root resolves outside and is rejected. Enumeration uses `find -type d`/`-type f`, which do not
match links. A file is read only if its parent passes the rule, it is a regular file and not a link, and it is at
most 1 MiB.

Listing costs two `find` invocations per directory regardless of its size: one hands all names to a single `stat`,
the other hands candidate files to a single `grep -l` for the keybox marker, so content-based identification does not
depend on the extension. Bytes are transferred as base64 and decoded in the page as UTF-8, or UTF-16 when a byte-order
mark says so.

## 7. Distribution and update integrity

Three channels are derived from one release list: *release* (highest full version), *pre-release* (highest full or
pre-release version) and *canary* (the rolling build of `main`). Versions are ordered numerically on
major.minor.patch; a pre-release sorts below the full release with the same numbers; pre-release identifiers compare
field by field, numeric fields numerically and before alphanumeric ones.

An update or install proceeds as: obtain the asset URL from the GitHub API; require the URL to start with the fixed
`https://github.com/<owner>/<repo>/releases/download/` prefix of the one repository that operation is for; download
over HTTPS only, every redirect included; verify the SHA-256 digest published by the API when a hashing tool exists
on the device; open the archive and require `module.prop` to carry the expected module id (and, for OMK itself, the
expected author and update URL); only then hand the file to the root manager's own installer.

The downloader exists because stock Android offers shell scripts neither `curl` nor `wget`. It is one Java class run
by `app_process`, using the platform's TLS stack and trust store. It refuses non-HTTPS URLs and redirects, bounds
the redirect count and the size, and writes to a `.part` file that is renamed on completion.

Installation is *hot*: the module has no component that must be loaded at boot, so `customize.sh` swaps the WebUI
through a staging directory (the old one stays if the swap fails), copies the scripts, writes `module.prop` last and
clears the manager's pending-update marker. OMK itself has a native service and always requires a reboot.

The Play Integrity providers (PIF Inject by KOWX712, Play Integrity Fork by osm0sis) follow the same path with their own
trust anchors. The accepted URL prefixes are the maintainer's `releases/download/` and the `releases/download/Canary/` of
the two Canary forks; the prefix fixes the module id the archive must carry (`playintegrityfix` for KOWX712's line,
either id for osm0sis's, who renamed it after v19), its `name` must contain "Play Integrity", and an `updateJson`, when
present, must be one of the maintainer's or the Canary release's. The Canary forks build the maintainer's commit
unchanged except `module.prop` (version, a date-based versionCode, and `updateJson` set before compiling, since PIF
Inject regenerates `module.prop` from values compiled into its library); the release notes carry
`<!-- canary:sha=<commit> code=<versionCode> -->` and a bounded history whose links the WebUI keeps only when they point
into the maintainer's repository. Activation differs from this addon: a provider's Zygisk library is mapped into zygote
at boot, whereas its payload (`classes.dex`) and fingerprint are read from the module directory by its companion on
every specialization of a target process. Hence an update whose `zygisk/` tree is byte-identical to the live one is
activated by copying the manager's staged tree over the live one, clearing the pending marker, updating the boot
snapshot that `pif_check.sh` compares against, and killing `com.google.android.gms.unstable` and `com.android.vending`;
any difference in `zygisk/`, or a change of module id (a directory zygote never loaded), defers to the next boot.

Two providers can be kept installed and exchanged without a reboot (`pif_pick.sh`), which rests on three facts about
state that outlives the request. First, *loaded* is a property of the boot, not of the markers: a provider enabled at
boot has its library in zygote whatever `disable`, `remove` or pause state it has since, and one enabled later has
not. `pif_check.sh` therefore reports `loaded` from its boot snapshot beside `enabled` and `paused`, and the decisions
depend on `loaded`, not on the `disable` marker: an update is copied in place only for a provider that is not loaded,
a loaded one (running or paused) goes through the `zygisk/` comparison above, and a pick of a provider that is not
loaded is recorded but not executed, so the running provider is never paused in favour of one that cannot yet run;
`sync boot` executes it. A snapshot taken after the boot (the addon installed without a reboot) records a provider as
enabled only when the module itself is in the live directory, since a first install leaves just its `module.prop`
there. Second, the pause is file state that the providers poll (PIF Inject its script-only flag, Play Integrity Fork
the presence of `classes.dex`), so it survives updates only if it is re-applied after every installer run and at boot;
at the same two points a pause found without a pick is cleared. Third, the two modules are not symmetric: Play
Integrity Fork, since its rename to `playintegrityfork`, creates `modules/playintegrityfix/remove` from
`common_setup.sh`, which both its installer and its `post-fs-data.sh` source, and `playintegrityfix` is the id PIF
Inject ships under. Whether that marker can be revoked depends on when the root manager consumes markers. KernelSU and
APatch prune marked modules once, before any `post-fs-data.sh` runs, so a marker written during that stage is inert
until the next boot, and `service.sh` removes it while a pick records that both are kept; a marker found on a
still-existing module at that stage cannot be the user's, because the user's was consumed before the scripts ran.
Magisk collects modules a second time immediately after the `post-fs-data` scripts and prunes again, so there the
marker takes effect within the same boot in which Play Integrity Fork runs, and loading the two side by side is not
achievable from a module; `pif_check.sh` reports this as `PIF_KEEP2=0`, and the WebUI installs a second provider as a
replacement that takes over at the next boot instead. The installer path has the same asymmetry and the same remedy:
`selfupdate.sh` records which other providers were unmarked before it invokes the manager and revokes any marker that
appeared, except when the new provider was installed to take over (`switch`) or the marked module is the same
provider's copy under its former id. Finally, because an archive is always extracted to the id it carries, an archive
whose id is occupied by a provider of another kind (Play Integrity Fork up to v19 on `playintegrityfix`) is refused
(UPD-10) unless the request says `replace`.

Oh My Keymint itself has the same two channels. Its Canary comes from the fork Najip/OhMyKeymint, built from qwq233's
commit with only `template/module.prop` changed before `build.py` runs (a `-Canary` suffix on the version and the
Canary `updateJson`; the versionCode stays the commit count), and `omk_check.sh` treats that `updateJson` with the
original author as the original. OMK's daemons restart KeyMint and the keystore injector when
`/data/adb/omk/restart.all` appears and start the binary from the module directory again, so an OMK update whose
boot-time parts (`sepolicy.rule`, `post-fs-data.sh`, `service.sh`, `daemon`, `daemon-injector`) are byte-identical
and whose daemon is alive is activated by copying the staged tree into place, clearing the pending marker, and
requesting that restart, which is confirmed by the daemons consuming the marker files; anything else defers to the
next boot.

A release is promoted from a build of `main` only: the promotion workflow selects builds of `main` and refuses any
commit that is not an ancestor of `main`.

### 7.1 Provider updates made outside the addon

The same installer runs when a provider is updated with the root manager's own **Update** button (the `updateJson` of
its `module.prop`), or its zip is installed there, and then nothing of `selfupdate.sh` runs. Three effects of that
installer contradict the state the addon keeps: Play Integrity Fork's `common_setup.sh` marks `playintegrityfix` for
removal; the installer deletes the `disable` and `remove` markers of the module it installs (`installer.sh` of
KernelSU, APatch and Magisk, after the module's `customize.sh`), which switches a provider on that was off; and the
staged copy of a paused Fork carries its `classes.dex`. The first is fatal under the boot order above: the marker is
consumed at the next boot before `service.sh` could revoke it, so PIF Inject was deleted. `pif_guard.sh` repairs such
an update against a record *R* (`/data/adb/omk_control/pif_guard.base`), one tuple (id, placed, disable, remove,
staged, update) per installed provider: *placed* when its files are in the live folder, the two markers of the live
folder, the inode and mtime of `modules_update/<id>`, and the mtime of the live `update` marker. *R* is written at boot
after `sync boot`, after every provider operation of `selfupdate.sh`, and after every look.

- An *external update* of *x* is a staged copy `modules_update/x` where *R* has *x* placed (an update, not a first
  installation) and the live `update` marker of *x* has an mtime other than the one in *R*, at least two seconds ago.
  The installer touches that marker after the provider's `customize.sh` and immediately before it deletes the markers
  of *x*. A staged copy that differs from *R* without a new marker is therefore an installation in progress: the look
  reports `busy`, changes and records nothing, and the monitor repeats it at its next look. Every marker change made by
  an installation is thus compared with the state from before it. A staged folder changed by anything else counts as
  nothing new once it is two minutes old.
- For each external update *x*: if *R* has *x* disabled and its live folder has no `disable`, the marker is written to
  the live and the staged folder (the managers carry a live `disable` over to the new copy when they apply it). For
  every other provider *y* with remove = 0 in *R* and a `remove` marker now, the marker is deleted, unless kind(*y*) =
  kind(*x*) under the classification of `pif_pick.sh`: a copy of the same provider under its former id, which the
  update is meant to replace. With a pick, `pif_pick.sh sync` pauses the staged copy.
- Without a record (the guard was installed after the update), every staged copy of a placed provider with an update
  marker counts as an external update. Nothing is known about a switch before it, so no `disable` is written, and a
  `remove` marker on *y* counts as the installer's only when its mtime lies within that installation: from 300 s before
  the update marker of *x* to 5 s after it.

**(I-11)** After an external update of a provider that was installed before, every other provider that was not marked
for removal before the update is still installed after the next boot, and a provider that was switched off before it is
still switched off; provided the addon is enabled. A first installation from the manager is not an update and is left
as its installer leaves it.

Two points act. The *look* runs in the new-app monitor (section 8): `pg_sig`, sourced once into the monitor's shell,
builds a string from file tests on the markers of the providers in *R* and the names of all staged modules, without
starting a process; only a change starts `pif_guard.sh look`. Because the user may reboot within one interval, the
same repair also runs from a common post-fs-data script, `/data/adb/post-fs-data.d/omk_control_pif_guard.sh`. KernelSU
and APatch run those first in their post-fs-data handler, before `handle_updated_modules` and `prune_modules`; Magisk
runs them before `upgrade_modules` and the collection of modules that deletes marked ones. At that point only the
staged copy of a provider that is not picked is paused (`pif_pick.sh pause`); `service.sh` applies the pick in full
later in the same boot. The script exits while the addon is disabled or marked for removal, and deletes itself once
both the module folder and `/data/adb/omk_control` are gone (the module folder alone can be missing that early on old
managers that mount it later). While `selfupdate.sh` runs the manager's installer itself, it holds the guard
(`pif_guard.hold`, its pid, valid while that process is a `selfupdate` process) and repairs as described above; it
runs a look first, so a pending external update is repaired before an operation of the addon builds on the markers.
Predicate 13 of the health check (section 9) reports whether these parts are in place and deploys them.

## 8. Target-list maintenance

OMK routes exactly the packages in the top-level `scoop` array of `injector.toml`. The optional monitor
(`autotarget.sh`) adds newly installed third-party packages. It is edge-triggered on the modification time of
`/data/system/packages.list`, sampled every 20 s, and diff-based against a recorded baseline: the first observation
only records, so no package that existed before the switch was turned on is ever added. The array is edited by a
small `awk` program that understands the array's multi-line form and its comments; the rest of the file is copied
through. Packages named in `exclude.list` are never added.

## 9. Health check as a decision procedure

The health check answers one question: *is the setup internally consistent?* It is deliberately not a verdict
predictor. It evaluates thirteen predicates over local state, each yielding `ok`, `warn`, `bad` or `info` with a stable
code:

1. OMK installed, and whether it is the original
2. OMK running
3. both configuration files present
4. a TEE keybox set and structurally complete
5. the optional StrongBox keybox, structurally complete when present (evaluated and shown only when one is set)
6. exactly one keystore injector enabled
7. exactly one Play Integrity provider enabled
8. where this WebUI is bound
9. a working downloader
10. module files complete
11. the companion module and what it reports
12. OMK accepts its `injector.toml` (section 4.3)
13. the provider update guard of section 7.1 is in place: its boot script current, the monitor running with it, its record
    present, and no external update waiting for a repair (evaluated and shown only while a provider is installed)

Predicates 6 and 7 encode a mutual-exclusion requirement: two modules that hook the same interface produce
order-dependent results. Remedies are restricted to the root manager's own toggle (an empty `disable` file), are
recorded in a change list, and are reversible until the next boot. Nothing is ever uninstalled or deleted by a remedy.
The remedy of predicate 13 (`pif_guard.sh deploy`) is idempotent and switches nothing: it writes the boot script, runs
a look (which repairs a pending external update and records *R*), and restarts the monitor when the one running did
not load the guard; the monitor proves that it did by writing its pid to `pif_guard.mon`.

## 10. Verification

| Method | Subject | What it establishes |
| --- | --- | --- |
| Fixture tests (29 files, run in CI) | every script, the TOML helpers, version ordering, i18n completeness | Stated behaviour on constructed inputs, including failure injection (unwritable file, a write that fails midway) |
| Fixture tests of section 4.5 | the patch source and the follower | The source provider and file for both providers in hot-swap states, script-only modes, a pick not yet loaded, the Fork's and KOWX712's file formats (commented, one-line JSON, first-file-wins); the follower's rules 1–5, (I-9) on a file with comments, secrets and a CRLF line, a stale lock, and the monitor following a new print. Also run under mksh, BusyBox ash and toybox tools |
| Fixture tests against a modelled manager | keeping two providers (section 7) | With the installer and the boot order of KernelSU / APatch and of Magisk modelled after their sources, and Play Integrity Fork's removal marker reproduced: both providers survive repeated boots where that is achievable, a provider that is not loaded never displaces the running one before a boot, and an update never enables or removes a provider |
| Fixture tests against a modelled manager | provider updates made in the manager (section 7.1) | With the same models, common post-fs-data scripts first: an update of Play Integrity Fork made in the manager keeps PIF Inject (picked or paused) and keeps the paused copy paused, and an update keeps a switched-off provider off, both with a look before the reboot and with a reboot right after it; a removal asked for before or after such an update is kept; a first installation, the Fork's former id, an installation still in progress, a disabled addon and the addon's own provider operations are left alone; the monitor repairs an update within a few looks; without a record the installer's removal is told by its time; `status` names each missing part and `deploy` puts all of them in place. Also run under mksh and BusyBox ash |
| Differential testing | the edit of section 4.4 | For randomly generated files, the script's state, result and backup equal those of an independent reference implementation written in another language. Thousands of files per run, in two shells |
| Differential testing against the previous revision | the built-in rewrites of section 3.2 | For randomly generated module sets, the optimised scripts print byte-identical output to the pipelines they replaced |
| Headless-browser tests | the WebUI | Every tab renders without script errors against a simulated bridge; the file chooser runs against the real `filepick.sh` on a constructed storage tree, including confinement (I-8) |
| Process accounting (`strace -f -e execve`) | startup and health check | The number of processes started, before and after optimisation |

What this does **not** establish is listed next.

## 11. Limitations and open problems

- **(L-1) Truncating config writes.** The page's save path for `config.toml` and `injector.toml` copies the staged
  file into the destination with a truncating redirection. For a moment the file is empty. OMK's *reload* path
  rejects that state (section 4.2), but an OMK process that *starts* in that window would read a version-less file.
  The edit of section 4.4 already avoids truncation (I-6); moving the page's save path to the same discipline is
  open work.
- **(L-2) Shell coverage.** CI and local runs use dash and bash. The scripts target mksh and BusyBox ash and avoid
  constructs outside POSIX, but no automated run executes them under those shells. On-device self-check scripts
  exist for that purpose; their results are not part of CI.
- **(L-3) No concurrency control with OMK.** (I-3) narrows the read-modify-write window to milliseconds but does not
  close it. A lock that OMK honours does not exist.
- **(L-4) Inspection is not validation.** Section 6.2 checks dates and structure. Chain verification, key/leaf
  correspondence and revocation status are not evaluated by the addon.
- **(L-5) Retained keys keep their original chain.** With retirement off (section 4.4), a client key created under a
  previous keybox continues to exist with the certificate chain issued then. A relying party that re-fetches and
  re-verifies that chain sees the old identity. Whether an app does so is app-specific and not observable from here.
- **(L-6) Storage enumeration depends on the mount namespace.** The chooser takes the first of the usual storage
  roots that can be listed. Where none can, it falls back to the platform picker with its MIME limitation.
- **(L-7) Digest verification is conditional.** On a device without any `sha256sum` the asset is checked by module
  id only.
- **(L-8) Keeping two providers depends on this addon running at boot.** The pause of the provider that is not picked
  is file state, and the removal marker of section 7 is revoked by `service.sh`. When the manager does not run that
  script (the addon switched off in the manager), the pause stays as it was and the marker takes effect at the
  following boot. Uninstalling the addon restores the plain state first (`pif_pick.sh release`); switching it off cannot.
  The guard of section 7.1 does nothing in that state either. On Magisk the two providers cannot be loaded side by side
  at all.
- **(L-9) Following PIF sees only the files of section 4.5.** A provider that keeps its print anywhere else is not
  followed, and a change is seen within one monitor interval, not at once. The follower relies on the new-app monitor
  running; with the addon switched off in the manager, dates catch up when the WebUI is next opened.
- **(L-10) The guard of section 7.1 tells the installer's markers from the user's by time, not by origin.** A removal
  or a switch-on that the user makes in the manager after an external update and before the next look (one interval,
  20 s), or before a reboot within that time, is taken for the installer's and undone; the user can make it again
  afterwards; without a record, a removal made within five minutes before the update counts as the installer's. A
  first installation from the manager is not guarded: Play Integrity Fork installed there beside PIF Inject still
  replaces it at the next boot, as its installer says. A manager that does not run common post-fs-data scripts before
  it deletes marked modules is covered by the look alone.

## 12. References

1. Android Open Source Project, *Key and ID attestation*. <https://source.android.com/docs/security/keystore/attestation>
2. Android Developers, *Verify hardware-backed key pairs with key attestation*. <https://developer.android.com/privacy-and-security/security-key-attestation>
3. Android Open Source Project, *Remote Key Provisioning*. <https://source.android.com/docs/core/ota/modular-system/remote-key-provisioning>
4. D. Cooper et al., *Internet X.509 Public Key Infrastructure Certificate and CRL Profile*, RFC 5280. <https://www.rfc-editor.org/rfc/rfc5280>
5. ITU-T, *Recommendation X.690: ASN.1 encoding rules (BER, CER, DER)*. <https://www.itu.int/rec/T-REC-X.690>
6. Oh My Keymint, *Configuration* and *FAQ*. <https://github.com/qwq233/OhMyKeymint/tree/master/docs>
7. T. Preston-Werner et al., *TOML v1.0.0*. <https://toml.io/en/v1.0.0>
