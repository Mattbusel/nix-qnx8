"""Summarise results/ontarget.log (from scripts/ontarget.sh) into results/ONTARGET.md and results/numbers.json.
Usage: python tools/summarize_ontarget.py results/ontarget.log results/manifest.txt results/
"""
import json, re, sys
from pathlib import Path

log, manifest, outdir = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
text = log.read_text(encoding="utf-8", errors="replace")
vm = (re.search(r"^@@VM (.*)$", text, re.M) or [None, "?"])[1]
bins = [dict(zip(("label", "path"), l.split(None, 1))) for l in manifest.read_text().splitlines() if l.strip()]
RES = re.compile(r"^test result: (\w+)\. (\d+) passed; (\d+) failed; (\d+) ignored; (\d+) measured; (\d+) filtered out; finished in ([\d.]+)s", re.M)
rows, skips, tot = [], {}, dict(passed=0, failed=0, ignored=0, skipped=0)
for b in bins:
    lab = b["label"]
    attempts = re.findall(rf"^@@BEGIN {re.escape(lab)} attempt=\d+\n(.*?)^@@END {re.escape(lab)}$", text, re.M | re.S)
    last = attempts[-1] if attempts else ""
    m = RES.search(last)
    sk = [(t, k) for t, k in re.findall(rf"^@@SKIPPED {re.escape(lab)} (\S+) (\w+)$", text, re.M)]
    failed = re.findall(r"^test (\S+) \.\.\. FAILED$", last, re.M)
    r = dict(label=lab, attempts=len(attempts), skipped=sk, failed=failed)
    if m:
        r.update(status=m[1], passed=int(m[2]), failed_n=int(m[3]), ignored=int(m[4]), filtered=int(m[6]), secs=float(m[7]))
        for k, v in (("passed", r["passed"]), ("failed", r["failed_n"]), ("ignored", r["ignored"])):
            tot[k] += v
    else:
        r.update(status="no-result")
    tot["skipped"] += len(sk)
    skips[lab] = [t for t, _ in sk]
    rows.append(r)
ran = tot["passed"] + tot["failed"]
say = (f"{tot['passed']} of {ran + tot['skipped']} tests pass on Q.N.X." if ran else "")
md = ["# nix test suite on QNX 8.0 (x86_64, QEMU/KVM)", "", f"VM: `{vm}`", "",
      "Binaries built by `scripts/build.ps1` (`cargo test --all-features --no-run --target x86_64-pc-nto-qnx800`), run on the VM by",
      "`scripts/ontarget.sh` single-threaded. Full output: `results/ontarget.log`.", "",
      "| binary | passed | failed | ignored | hung/crashed (skipped) | time |", "|---|---:|---:|---:|---:|---:|"]
for r in rows:
    if r["status"] == "no-result":
        md.append(f"| {r['label']} | - | - | - | {len(r['skipped'])} | no libtest result |")
    else:
        md.append(f"| {r['label']} | {r['passed']} | {r['failed_n']} | {r['ignored']} | {len(r['skipped'])} | {r['secs']:.1f} s |")
md += [f"| **total** | **{tot['passed']}** | **{tot['failed']}** | **{tot['ignored']}** | **{tot['skipped']}** | |", ""]
for r in rows:
    if r["failed"]:
        md += [f"Failed in `{r['label']}`:", ""] + [f"- `{t}`" for t in r["failed"]] + [""]
    if r["skipped"]:
        md += [f"Hung or crashed in `{r['label']}` (run again with `--skip <name> --exact`):", ""] + [f"- `{t}` ({k})" for t, k in r["skipped"]] + [""]
(outdir / "ONTARGET.md").write_text("\n".join(md), encoding="utf-8")
(outdir / "numbers.json").write_text(json.dumps(dict(vm=vm, totals=tot, rows=rows, skips=skips, bins=bins, say=say), indent=1), encoding="utf-8")
print("\n".join(md))
