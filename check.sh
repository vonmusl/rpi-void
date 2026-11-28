#!/bin/sh
#
# check.sh — enforce CONVENTIONS.md before committing.
#
# Usage: ./check.sh [-q]
#
# Checks:
#   1. the repo's scripts (check.sh, bin/*) use #!/bin/sh and are executable
#   2. shellcheck reports nothing for them, nor for the hooks
#      (overlay/rice.sh)
#   3. overlay/rice.toml names this rice
#
# Exit status: 0 if everything passes, 1 otherwise.

deps() {
    printf 'shellcheck\n'
}

if [ "${1-}" = '-q' ]; then
    deps
    exit 0
fi

missing=
for dep in $(deps); do
    command -v "$dep" >/dev/null 2>&1 || missing="$missing $dep"
done
if [ -n "$missing" ]; then
    printf '%s: commands not found:%s\n' "${0##*/}" "$missing" >&2
    exit 1
fi

cd "$(dirname "$0")" || exit 1

failed=0
fail() {
    printf 'FAIL  %s\n' "$*"
    failed=1
}
pass() {
    printf 'ok    %s\n' "$*"
}

# 1: shebang and mode
for f in check.sh bin/*; do
    IFS= read -r first <"$f"
    [ "$first" = '#!/bin/sh' ] || fail "$f: shebang is '$first', expected #!/bin/sh"
    [ -x "$f" ] || fail "$f: not executable"
done
pass 'shebangs and modes checked'

# 2: shellcheck
if shellcheck check.sh bin/* && shellcheck overlay/rice.sh; then
    pass 'shellcheck clean'
else
    fail 'shellcheck reported issues (see above)'
fi

# 3: rice.toml
if grep -q '^name = "rpi-void"$' overlay/rice.toml 2>/dev/null; then
    pass 'overlay/rice.toml names rpi-void'
else
    fail 'overlay/rice.toml is missing or does not say name = "rpi-void"'
fi

exit "$failed"
