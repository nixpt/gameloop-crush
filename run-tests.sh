#!/usr/bin/env bash
# gameloop-crush checks:
#   1. zero-capability audit of the pure core (src/gameloop.crush)
#   2. the test suite, with crush-test v0.1.1 resolved by crush-pkg
#   3. crush-pkg check for the core, the runner capsule and the tests
#   4. real keys through term.read_key: examples/keys.crush fed key bytes on
#      stdin (skipped when crush-run has no --term)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
CRUSH_RUN="${CRUSH_RUN:-crush-run}"
CRUSH_PKG="${CRUSH_PKG:-crush-pkg}"
MAX_STEPS="${MAX_STEPS:-50000000}"

for tool in "$CRUSH_RUN" "$CRUSH_PKG"; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "FAIL: $tool is not on PATH (override with CRUSH_RUN / CRUSH_PKG)" >&2
        exit 1
    fi
done

echo "=== 1. zero-capability audit: src/gameloop.crush ==="
CAPS="$("$CRUSH_RUN" caps "$ROOT/src/gameloop.crush")"
echo "$CAPS"
if ! echo "$CAPS" | grep -q "needs no grants"; then
    echo "FAIL: the pure core must require zero capabilities" >&2
    exit 1
fi

echo ""
echo "=== 2. tests (crush-pkg run, crush-test v0.1.1) ==="
(cd "$ROOT/tests" && "$CRUSH_PKG" run --max-steps "$MAX_STEPS")

echo ""
echo "=== 3. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)
(cd "$ROOT/runner" && "$CRUSH_PKG" check)
(cd "$ROOT/tests" && "$CRUSH_PKG" check)

echo ""
echo "=== 4. real keys: examples/keys.crush with scripted key bytes (needs crush-run --term) ==="
if "$CRUSH_RUN" run --help 2>/dev/null | grep -q -- "--term"; then
    keys() { printf "$1" | timeout 30 "$CRUSH_RUN" run --term --time -L "$ROOT/src" -L "$ROOT/runner/src" "$ROOT/examples/keys.crush"; }
    expect() {
        local got; got="$(keys "$1" | tail -1)"
        if [ "$got" != "$2" ]; then
            echo "FAIL: keys '$1' gave '$got', want '$2'" >&2
            exit 1
        fi
        echo "ok: '$1' -> $2"
    }
    expect '\033[A\033[Cdjq' "at 6,2 after 4 moves"   # up, right (arrows), d, j, then q
    expect 'hh\003l' "at 2,2 after 2 moves"             # Ctrl-C quits; the l after it is never read
    expect 'kkkkkk\033' "at 4,0 after 6 moves"          # the wall holds; a lone Escape quits
else
    echo "skipped: $CRUSH_RUN has no --term (crush-ast 0.14 or later)"
fi

echo ""
echo "GAMELOOP-CRUSH CHECKS PASSED."
