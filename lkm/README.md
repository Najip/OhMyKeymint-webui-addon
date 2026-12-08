# Kernel helper (check 2 / VINTF)

Source for the small GKI arm64 kernel object the addon bundles for the Hide
StrongBox feature's VINTF check. It makes the two StrongBox VINTF device-manifest
fragments disappear from directory listings seen by the chosen apps (by app-id),
so those apps read StrongBox as absent while the rest of the system keeps a real
StrongBox HAL. One kretprobe on `__arm64_sys_getdents64`, nothing on the hot
per-access path.

- `kernel/` — module source (`sbhide_vintf.c`, `Kbuild`, `Makefile`).
- CI builds one object per GKI KMI into `module/lkm/ko/<kmi>.ko` and bundles the
  loader at `module/lkm/lkmloader`; the runtime side lives in
  `module/sbhide_lkm.sh`.

## Credits

- getdents64 buffer filtering adapted from
  [LKM-PathMask](https://github.com/Andrea-lyz/LKM-PathMask) (GPL-2.0).
- Loader: [lkmloader](https://github.com/maxsteeel/lkmloader) by maxsteeel —
  patches vermagic and resolves kernel symbols from `/proc/kallsyms` at load.

## License

GPL-2.0.
