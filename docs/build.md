# Build and release

[README](../README.md) · **English** · [简体中文](zh-CN/build.md)

The flashable module lives in `module/`, CI scripts in `.github/`. Local build: `./build.sh` gives `OhMyKeymint-webui-addon-<version>.zip`.

| Trigger | Result |
| --- | --- |
| Push to `main` | Canary build `vX.Y.Z-canary-<commit>`: a workflow artifact, and also the public rolling **canary** pre-release the WebUI's Canary channel reads |
| Pull request | The same build, as a workflow artifact only (nothing is published) |
| Actions > Build & Deploy > Run, mode `pre` | Pre-release `vX.Y.Z-pre.N` with the zip attached |
| Actions > Build & Deploy > Run, mode `release` | Full release, then `update.json` and `changelog.md` are updated on `main` |
| Push a `v*` tag | Pre-release if the tag has a `-`, otherwise a full release |
| Actions > Promote Build | Re-publishes an existing CI artifact or pre-release as `pre` or `release` without rebuilding (has a dry run) |

`versionCode` is time based (`.github/scripts/version_code.sh`), and a build is refused if it would not be higher than the one in `update.json`. Release notes come from commit subjects since the previous tag.

`vX.Y.Z` is one step above the newest full release (`.github/scripts/base_version.sh`): after `v0.1.0`, the next canary, pre-release and release are all `v0.1.1`. To start a new minor or major line, set that version in `module/module.prop` once. A push that only changes the docs builds nothing.

`module.prop` has an `updateJson` link, which only works on devices while the repo is public (raw links of private repos are not reachable). `module.yaml` has no license yet; add the one you want. To list the module in the KernelSU Modules Repo or the KernelSU Next list, see [Submit to a module list](submit.md).
