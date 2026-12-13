# Build nix for QNX 8.0 from upstream source plus this repo's patch.
#   scripts\build.ps1 [-Sdp $HOME\qnx\qnx800] [-Work .\work]
# Needs: QNX SDP 8.0 (non-commercial license) with the QNX Rust toolchain package
# (com.qnx.qnx800.host.win.x86_64.rust, rustc 1.85.1), rustup with cargo 1.85.0, git, python.
param([string]$Sdp = "$HOME\qnx\qnx800", [string]$Work = "$PSScriptRoot\..\work")
$ErrorActionPreference = "Continue"   # native tools write progress to stderr
if (-not $env:CARGO_BUILD_JOBS) { $env:CARGO_BUILD_JOBS = "1" }   # small RAM footprint
$Upstream = if ($env:NIX_UPSTREAM) { $env:NIX_UPSTREAM } else { "https://github.com/nix-rust/nix.git" }   # NIX_UPSTREAM: local clone for offline builds
$Commit = "d160098658225be1dc9242b5d009e8ac361089ea"   # nix master, 2026-11-16 (0.32.0)
$LibcVersion = "0.2.191"
New-Item -ItemType Directory -Force $Work | Out-Null
$Work = (Resolve-Path $Work).Path
if ($env:NIX_UPSTREAM_TREE) {
  # offline/sandboxed: a pristine export of upstream at $Commit (git archive), no git clone needed
  if (Test-Path "$Work\nix") { Remove-Item -Recurse -Force "$Work\nix" }
  Copy-Item -Recurse $env:NIX_UPSTREAM_TREE "$Work\nix"
} else {
  if (-not (Test-Path "$Work\nix")) { git -c core.autocrlf=false clone -q $Upstream "$Work\nix" }
  # work\nix is owned by this script: start from the pinned upstream commit every time
  git -C "$Work\nix" -c core.autocrlf=false reset -q --hard $Commit
}
$Patch = "$PSScriptRoot\..\patches\0001-Add-QNX-Neutrino-nto-support-for-QNX-SDP-8.0.patch"
Push-Location "$Work\nix"; git apply $Patch; Pop-Location; if ($LASTEXITCODE) { throw "patch does not apply" }
# libc >= 0.2.189 spells QNX 8 as target_os = "qnx"; the QNX-shipped rustc reports "nto"/"nto80".
if (-not (Test-Path "$Work\libc-qnx8")) {
  if (-not $env:CARGO_NET_OFFLINE) { Push-Location "$Work\nix"; cargo +1.85.0 fetch; Pop-Location }
  $src = Get-ChildItem "$HOME\.cargo\registry\src\*\libc-$LibcVersion" -Directory | Select-Object -First 1
  if (-not $src) { throw "fetch libc $LibcVersion first: cargo +1.85.0 fetch inside $Work\nix" }
  python -I "$PSScriptRoot\make_libc_compat.py" $src.FullName "$Work\libc-qnx8"
}
New-Item -ItemType Directory -Force "$Work\nix\.cargo" | Out-Null
"[patch.crates-io]`nlibc = { path = `"../libc-qnx8`" }" | Set-Content -Encoding ascii "$Work\nix\.cargo\config.toml"
cmd /c "call `"$Sdp\qnxsdp-env.bat`" >nul && set" | ForEach-Object { if ($_ -match '^(QNX_HOST|QNX_TARGET|PATH|MAKEFLAGS)=(.*)$') { Set-Item "env:$($matches[1])" $matches[2] } }
$env:RUSTC = "$env:QNX_HOST\usr\bin\rustc.exe"; $env:CARGO_INCREMENTAL = "0"; $env:CARGO_TARGET_DIR = "$Work\target"
Push-Location "$Work\nix"
foreach ($t in "x86_64-pc-nto-qnx800", "aarch64-unknown-nto-qnx800") {
  cargo +1.85.0 build --all-features --target $t; if ($LASTEXITCODE) { throw "build failed: $t" }
}
cargo +1.85.0 test --all-features --no-run --target x86_64-pc-nto-qnx800; if ($LASTEXITCODE) { throw "test build failed" }
Pop-Location
Write-Host "OK: nix builds for both QNX 8.0 targets; x86_64 test binaries are in $Work\target\x86_64-pc-nto-qnx800\debug\deps"
