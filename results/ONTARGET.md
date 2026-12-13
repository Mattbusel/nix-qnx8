# nix test suite on QNX 8.0 (x86_64, QEMU/KVM)

VM: `QNX noname 8.0.0 2026/06/05-16:26:03EDT x86pc x86_64`

Binaries built by `scripts/build.ps1` (`cargo test --all-features --no-run --target x86_64-pc-nto-qnx800`), run on the VM by
`scripts/ontarget.sh` single-threaded. Full output: `results/ontarget.log`.

| binary | passed | failed | ignored | hung/crashed (skipped) | time |
|---|---:|---:|---:|---:|---:|
| nix | 11 | 0 | 0 | 0 | 0.0 s |
| test | 182 | 0 | 0 | 0 | 1.3 s |
| test_aio_drop | 0 | 0 | 0 | 0 | 0.0 s |
| test_clearenv | 1 | 0 | 0 | 0 | 0.0 s |
| test_prctl | 0 | 0 | 0 | 0 | 0.0 s |
| **total** | **194** | **0** | **0** | **0** | |
