# nix on QNX 8.0: build and run

Port of [nix](https://github.com/nix-rust/nix) (the Rust bindings to the Unix/POSIX API that thousands of crates
depend on) to QNX Neutrino 8.0. Upstream project: https://github.com/nix-rust/nix, ported at commit
`d160098658225be1dc9242b5d009e8ac361089ea` (master, 2026-11-16, version 0.32.0; master was still at this commit on 2026-12-12). This repository holds only the
porting work: the patch, the build and test scripts, the errno generator and the results. It is not a fork.

## What you need

| | |
|---|---|
| QNX version | QNX SDP 8.0 (free non-commercial license, https://qnx.software/en/developers/get-started/qnx-everywhere) |
| Toolchain | QNX Rust toolchain package `com.qnx.qnx800.host.win.x86_64.rust` (rustc 1.85.1, installed with QNX Software Center), cargo 1.85.0 from rustup (`rustup toolchain install 1.85.0 --profile minimal`), qcc from the SDP as linker |
| Targets | `x86_64-pc-nto-qnx800` and `aarch64-unknown-nto-qnx800` (build); `x86_64-pc-nto-qnx800` on QEMU (run) |
| Host | Windows 11 (tested); the same steps work on a Linux host with `qnxsdp-env.sh` |
| Run target | QNX 8.0 x86_64 image made by `mkqnximage --type=qemu --arch=x86_64`, booted under QEMU/KVM in WSL2 Ubuntu 24.04 |

## Build

```powershell
git clone https://github.com/Mattbusel/nix-qnx8.git nix-qnx8
cd nix-qnx8
.\scripts\build.ps1 -Sdp $HOME\qnx\qnx800
```

The script clones upstream nix at the pinned commit, applies `patches/0001-*.patch`, makes a QNX 8.0 compatible
copy of libc 0.2.191 (`scripts/make_libc_compat.py`, see below), and runs:

```
cargo +1.85.0 build --all-features --target x86_64-pc-nto-qnx800
cargo +1.85.0 build --all-features --target aarch64-unknown-nto-qnx800
cargo +1.85.0 test  --all-features --no-run --target x86_64-pc-nto-qnx800
```

with `RUSTC` pointing at the QNX rustc (`%QNX_HOST%\usr\bin\rustc.exe`).

Why the libc copy: libc 0.2.189 and newer spell QNX 8.0 as `target_os = "qnx"` (the name upstream Rust uses after
renaming the targets), while the rustc that QNX ships in SDP 8.0 reports `target_os = "nto"`, `target_env = "nto80"`.
The copy adds a `qnx8_nto80` cfg so libc compiles its QNX 8 code for the QNX-shipped compiler.

## Run the test suite on QNX 8.0

Write a manifest of the x86_64 test binaries (one `<name> <WSL path>` line each, newest build per name), then run
them on the VM and summarise:

```powershell
Get-ChildItem work\target\x86_64-pc-nto-qnx800\debug\deps -File |
  Where-Object { $_.Name -match '^(nix|test|test_aio_drop|test_clearenv|test_prctl)-[0-9a-f]{16}$' } |
  Group-Object { $_.Name -replace '-[0-9a-f]{16}$' } |
  ForEach-Object { $f = $_.Group | Sort-Object LastWriteTime | Select-Object -Last 1
    "$($_.Name) /mnt/$($f.FullName.Substring(0,1).ToLower())$($f.FullName.Substring(2) -replace '\\','/')" } |
  Set-Content -Encoding ascii work\manifest.txt
wsl -d Ubuntu-24.04 -u root -- bash scripts/ontarget.sh work/manifest.txt > results/ontarget.log
python tools/summarize_ontarget.py results/ontarget.log work/manifest.txt results/
```

`scripts/ontarget.sh` boots the QNX 8.0 QEMU VM (`/root/qnx-vm-x86_64`, or `VM_DIR=<dir>`; made by
`mkqnximage --type=qemu --arch=x86_64 --ssh-ident=...`), copies each test binary to it over ssh and runs it there with
`--test-threads=1`. A test that hangs (no output for 60 s) or kills its binary is recorded, skipped with
`--skip <name> --exact`, and the binary runs again, so one bad test cannot hide the others.
`tools/summarize_ontarget.py` writes `results/ONTARGET.md`. Result: 194 of 194 tests pass on QNX 8.0.

**If the VM stops booting after a few dozen runs** (serial console: `mount: Can't mount /system (type qnx6)`,
`No system file system, giving up`): mkqnximage's `inputs/disk.vmdk` template has a `parentCID` line but no `CID`
line, and each time QEMU opens the disk it adds another `parentCID=` line to `output/disk-qemu.vmdk`, because its CID
update matches the "CID" inside "parentCID". The descriptor is cut at 512 bytes, so the extent line is eventually
lost and QEMU no longer maps the disk. The disk data (`output/disk-qemu`) is fine. Rewrite the descriptor with a `CID`
line ahead of `parentCID` and it stays fixed:

```
# Disk DescriptorFile
version=1
encoding="UTF-8"
CID=fffffffe
parentCID=ffffffff
isNativeSnapshot="no"
createType="monolithicFlat"

# Extent description
RW 303721 FLAT "disk-qemu" 0
```

(`303721` is `DISK_SECTORS` = boot + system + data sectors from `output/di.params`, plus 1.)

## Use it in your own project

```toml
[patch.crates-io]
nix = { path = "path/to/work/nix" }
libc = { path = "path/to/work/libc-qnx8" }
```

## License

The scripts, tools and documentation in this repository are MIT licensed (LICENSE). The patch in `patches/` modifies
nix, which is MIT licensed, Copyright (c) 2015 Carl Lerche + nix-rust Authors (https://github.com/nix-rust/nix/blob/master/LICENSE).
