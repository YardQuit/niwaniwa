#!/usr/bin/bash
#
# Run every tests/*.test.sh, exactly like CI does.
#
# Usage:
#   ./scripts/test.sh                          # the tests that need an image
#                                              # use localhost/niwaniwa:latest,
#                                              # or skip without it
#   ./scripts/test.sh localhost/niwaniwa:v2    # they use this image, which
#                                              # must exist
#
# Every suite runs, even after one fails; the exit status is 1 if any failed.
# The tests are found rather than listed, so removing tests/ leaves nothing
# red behind.
set -euo pipefail

# Run from the repository root no matter where the script is called from.
cd "$(dirname "$0")/.."

if [ -n "${1:-}" ]; then
    if ! podman image exists "$1"; then
        echo "No image $1 to test." >&2
        exit 1
    fi
    export TEST_IMAGE="$1"
fi

shopt -s nullglob
suites=(tests/*.test.sh)
if [ "${#suites[@]}" -eq 0 ]; then
    echo "No tests/ directory in this repository - nothing to run."
    exit 0
fi

failed=()
for suite in "${suites[@]}"; do
    echo "=== ${suite} ==="
    "${suite}" || failed+=("${suite}")
done

if [ "${#failed[@]}" -gt 0 ]; then
    echo
    echo "Failed: ${failed[*]}" >&2
    exit 1
fi
