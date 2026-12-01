# Submit to a module list

[README](../README.md) · **English**

Maintainer notes for listing this module in the KernelSU Modules Repo and the KernelSU Next modules list. Nothing here is submitted automatically.

## Before either one

1. **Pick a license** and add a `LICENSE` file and a `license:` line in `module.yaml`. Both lists need one and the repo has none yet. (RKP-Mfr-Auto-Match uses GPL-3.0, which is also what KernelSU Next uses.)
2. **Ship a full release.** Run Actions > Build & Deploy with mode `release` (or promote a pre-release). Submit only a `vX.Y.Z` release, never a `-pre` one. `update.json` is only written by full releases, and the WebUI update check also ignores pre-releases and drafts.
3. Run `node tests/submit.test.js` (or `SUBMIT=1 node tests/submit.test.js` to make warnings fail). It checks `module.prop`, `module.json`, `module.yaml`, `update.json`, and the zip layout when a zip is next to it.
4. Make the repo public. A private repo is hidden from both lists and its raw `updateJson` link stops working for devices.
5. Set the repo About description and a homepage / support link (your issues page).

## KernelSU Modules Repo ([modules.kernelsu.org](https://modules.kernelsu.org))

What the official example repository (`KernelSU-Modules-Repo/org.kernelsu.example`) says:

- You may only upload your own modules. Only the default branch is processed.
- **Module ID** is the repository name and must never change. This module's id is `omk_control`, which differs from this repo's name (`OhMyKeymint-webui-addon`). Check on the submission page how the repo name is handled.
- **Module name** comes from the repository description, **description** from `README.md`, and the **homepage URL** (required) should be a support page such as GitHub issues.
- `module.json` in the repo root (already added): `metamodule` (required, `false` here), optional `summary`, `sourceUrl`, `additionalAuthors`.
- Versions are GitHub releases. The version name and code are read from `module.prop` inside the zip attached to the release, and `versionCode` must go up with each version. A release marked "pre-release" is hidden by default.
- The organization uses **immutable releases**: tags and assets cannot be moved, replaced or deleted. Our workflows re-upload assets with `--clobber` and edit a pre-release into a full release on the same tag; that would fail there. Create the full release in one go and bump the version instead of redoing a tag.

I could not open the submission page itself when preparing this, so check it for the current steps.

## KernelSU Next ([KernelSU-Next-Modules-Repo](https://github.com/KernelSU-Next/KernelSU-Next-Modules-Repo))

Open a pull request that adds this entry to `modules.json` (open-source modules). The README of that repo does not describe the process, so look at recent merged PRs for what the maintainers expect.

```json
{
  "name": "OhMyKeymint-webui-addon",
  "description": "WebUI addon for the original Oh My Keymint by qwq233 (James Clef): edit target apps, trust values, device identity, filter and TEE/StrongBox keyboxes",
  "author": "Najip",
  "repoUrl": "https://github.com/Najip/OhMyKeymint-webui-addon",
  "license": "<your license id, e.g. GPL-3.0>"
}
```

`bannerUrl` is optional. Only the fields above are used by the existing entries.

## Things to keep true after listing

- Keep `id=omk_control` and the zip layout (`module.prop` at the zip root).
- Keep `versionCode` increasing. It is time based, so this happens by itself.
- The module needs the original qwq233/OhMyKeymint (author James Clef). Say so in the README, which is what the official list shows as the description (it already does).
