#!/usr/bin/env bash
# gameloop-crush checks:
#   1. zero-capability audit of the pure core (src/gameloop.crush)
#   2. the test suite, with crush-test v0.1.1 resolved by crush-pkg
#   3. crush-pkg check for the core, the runner capsule and the tests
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
echo "GAMELOOP-CRUSH CHECKS PASSED."
