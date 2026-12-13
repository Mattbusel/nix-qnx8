"""Generate nix's `mod consts` for QNX Neutrino (target_os = "nto") from the
QNX SDP 8.0 <errno.h> and the libc crate's nto constants. Usage:
  python gen_errno_nto.py <qnx errno.h> <libc nto mod.rs> <nix src/errno.rs> > out.rs
"""
import re, sys
hdr, libc_rs, nix_errno = (open(p, encoding="utf-8", errors="replace").read() for p in sys.argv[1:4])
libc_names = set(re.findall(r"^pub const (E[A-Z0-9]+): c_int", libc_rs, re.M))
defs = []  # (name, value-or-alias)
for name, val in re.findall(r"^#define\s+(E[A-Z0-9]+)\s+([A-Z0-9]+)", hdr, re.M):
    if name in ("EOK",) or name not in libc_names:
        continue
    defs.append((name, val))
# descriptions: reuse nix's own strings (first arm per name), own wording for QNX-only codes
nixdesc = {}
for n, s in re.findall(r"^\s+([A-Z][A-Z0-9]+) => \"([^\"]*)\",", nix_errno, re.M):
    nixdesc.setdefault(n, s)
qnx_only = {
    "ENOTSUP": "Operation not supported", "EFPOS": "File position error",
    "ENOREMOTE": "Operation must be done on the local node", "ENONDP": "Floating point unit required",
    "EBADFSYS": "Corrupted file system detected", "EMORE": "More data to transfer; send the message again",
    "ECTRLTERM": "Remap to the controlling terminal", "ENOLIC": "No license available",
    "ESRVRFAULT": "Server fault during message pass", "EENDIAN": "Endianness not supported",
    "ESECTYPEINVAL": "Invalid security type",
}
seen_vals, variants, aliases = {}, [], []
for name, val in defs:
    if val.isdigit():
        v = int(val)
        if v in seen_vals:
            aliases.append((name, seen_vals[v]))
        else:
            seen_vals[v] = name
            variants.append(name)
    else:
        aliases.append((name, val))
out = ['#[cfg(target_os = "nto")]', "mod consts {",
       "    #[derive(Clone, Copy, Debug, Eq, PartialEq)]", "    #[repr(i32)]", "    #[non_exhaustive]",
       "    pub enum Errno {", "        UnknownErrno = 0,"]
out += [f"        {n} = libc::{n}," for n in variants]
out += ["    }", "", "    impl Errno {"]
out += [f"        pub const {a}: Errno = Errno::{b};" for a, b in aliases]
out += ["    }", "", "    pub(crate) const fn from_i32(e: i32) -> Errno {", "        use self::Errno::*;", "", "        match e {"]
out += [f"            libc::{n} => {n}," for n in variants]
out += ["            _ => UnknownErrno,", "        }", "    }", "",
        "    pub(super) const fn desc(errno: Errno) -> &'static str {", "        use self::Errno::*;",
        "        match errno {", '            UnknownErrno => "Unknown errno",']
for n in variants:
    d = qnx_only.get(n) or nixdesc.get(n) or n
    out.append(f'            {n} => "{d}",')
out += ["        }", "    }", "}"]
print("\n".join(out))
print(f"// variants={len(variants)} aliases={aliases}", file=sys.stderr)
