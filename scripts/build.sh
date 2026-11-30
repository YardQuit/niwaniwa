#!/usr/bin/bash
#
# Build the container image on your own machine, exactly like CI does.
#
# Usage:
#   ./scripts/build.sh                 # builds localhost/niwaniwa:latest
#   ./scripts/build.sh niwaniwa v2      # builds localhost/niwaniwa:v2
#   NO_CACHE=1 ./scripts/build.sh      # ignore cached layers
#
# PACKAGES_IMAGE takes the source-built RPMs from that image (see
# scripts/packages-image.sh) instead of compiling them in this build.
# GITHUB_API_TOKEN, when set, goes to build.sh's release lookups as the build
# secret github_token, as in CI.
set -euo pipefail

IMAGE_NAME="${1:-niwaniwa}"
TAG="${2:-latest}"

# Run from the repository root no matter where the script is called from.
cd "$(dirname "$0")/.."

ARGS=(--file ./Containerfile --tag "localhost/${IMAGE_NAME}:${TAG}")

# --format docker matches CI, so the local image is identical.
ARGS+=(--format docker)

if [ "${NO_CACHE:-0}" = "1" ]; then
    ARGS+=(--no-cache)
fi
if [ -n "${PACKAGES_IMAGE:-}" ]; then
    ARGS+=(--build-arg "PACKAGES_IMAGE=${PACKAGES_IMAGE}")
fi
if [ -n "${GITHUB_API_TOKEN:-}" ]; then
    ARGS+=(--secret "id=github_token,env=GITHUB_API_TOKEN")
fi

echo "Building localhost/${IMAGE_NAME}:${TAG} ..."
podman build "${ARGS[@]}" .

echo
echo "Done. Inspect it with:"
echo "  podman run --rm -it localhost/${IMAGE_NAME}:${TAG} /bin/bash"
