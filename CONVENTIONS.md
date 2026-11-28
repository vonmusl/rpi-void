# Conventions

`./check.sh` enforces the mechanical ones.

- **The repo's own scripts** (`check.sh`, `bin/*`) and the hooks
  (`overlay/rice.sh`) are POSIX sh: `#!/bin/sh` for the scripts, no
  bashisms, and `shellcheck` reports nothing at its default severity. A
  `# shellcheck disable=` needs a reason on the same line.
- **Tools:** POSIX utilities, plus `mktemp` and `git`, plus the program a
  script exists to drive: `doas`, the `xbps-*` tools, `modprobe`, `mount`,
  `sha256sum` (hooks), `fastfetch` and `flatpak` (generated lists). Each
  script lists its tools in `deps()` (`-q` prints them) and checks them on
  start; the hooks list theirs in `overlay/rice.toml`'s `deps`.
- **Errors** go to stderr as `name: message`. Exit statuses mean something.
  `rm` only touches what the script created (`mktemp`).
- **`overlay/` holds system files, not repo code.** It changes only through
  `ricegen commit`, so it always matches a real system; the script rules
  above don't apply to it. The exceptions are its control files
  (`rice.toml`, `rice.sh`, `.riceinclude`, `.riceignore`), which are
  edited by hand or with `ricegen config`/`include`/`ignore`.
- **Generated files** (`packages.txt`, `flatpaks.txt`, `sysinfo.txt`) come
  only from `ricegen commit`. Don't edit them by hand.
- **No secrets.** `overlay/.riceignore` keeps them out; back them up
  elsewhere.
- **Docs:** every file starts with a header saying what it is. When
  behaviour changes, update `README.md` in the same commit.
