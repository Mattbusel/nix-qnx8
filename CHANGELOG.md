# Changelog

## 0.1.0 (2026-12-12)

- Patch adding QNX Neutrino (`target_os = "nto"`) support to nix master (0.32.0, commit d160098) for QNX SDP 8.0: builds with
  `--all-features` for `x86_64-pc-nto-qnx800` and `aarch64-unknown-nto-qnx800` with the QNX rustc 1.85.1, zero
  warnings; all 194 tests the suite builds for QNX pass on a QNX 8.0 x86_64 VM (0 failures, none skipped).
- Fixed after the first on-target run (162/192): `SockaddrLike::len()` reads `sa_len` on QNX (unix socket addresses
  had the wrong length), and the tests account for six QNX behaviours (docs/PORTING.md).
- `tools/gen_errno_nto.py`: generates nix's QNX `Errno` table from SDP 8.0 `<errno.h>` and the libc bindings.
- `scripts/build.ps1`: clone, patch and build from scratch; `scripts/ontarget.sh`: run the tests on a QNX 8.0 QEMU VM
  (a hanging or crashing test is recorded and skipped so the rest still run); `tools/summarize_ontarget.py`: results table.
