# Build and release

[README](../README.md) · **English** · [简体中文](zh-CN/build.md) · [Bahasa Indonesia](id/build.md)

The flashable module lives in `module/`, CI scripts in `.github/`. Local build: `./build.sh` gives `OhMyKeymint-webui-addon-<version>.zip`.

| Trigger | Result |
| --- | --- |
| Push to `main` or a pull request | Canary build, uploaded as a workflow artifact only |
| Actions > Build & Deploy > Run, mode `pre` | Pre-release `vX.Y.Z-pre.N` with the zip attached |
| Actions > Build & Deploy > Run, mode `release` | Full release, then `update.json` and `changelog.md` are updated on `main` |
| Push a `v*` tag | Pre-release if the tag has a `-`, otherwise a full release |
| Actions > Promote Build | Re-publishes an existing CI artifact or pre-release as `pre` or `release` without rebuilding (has a dry run) |

`versionCode` is time based (`.github/scripts/version_code.sh`), and a build is refused if it would not be higher than the one in `update.json`. Release notes come from commit subjects since the previous tag.

`module.prop` has an `updateJson` link, which only works on devices while the repo is public (raw links of private repos are not reachable). `module.yaml` has no license yet; add the one you want. To list the module in the KernelSU Modules Repo or the KernelSU Next list, see [Submit to a module list](submit.md).
