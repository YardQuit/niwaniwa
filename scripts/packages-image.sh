#!/usr/bin/bash
#
# Makes the packages image (the RPMs built from packages/sources) for this
# checkout available to podman, and prints its reference for
# "--build-arg PACKAGES_IMAGE=...".
#
# Usage:
#   scripts/packages-image.sh <repository> [--push]
#
# <repository> is where packages images are published, such as
# ghcr.io/<owner>/niwaniwa-packages; the tag is scripts/packages-key.sh's key.
# When an image with that tag can be pulled, it is, and nothing is compiled.
# Otherwise the Containerfile's packages stage is built, which takes the
# better part of an hour, and with --push the result is published for the
# builds after it. Pulling and pushing need a podman login to the registry
# first. Progress goes to stderr, the reference alone to stdout.
set -euo pipefail

cd "$(dirname "$0")/.."

REPOSITORY="${1:?usage: $0 <repository> [--push]}"
PUSH="${2:-}"

REF="${REPOSITORY}:$(./scripts/packages-key.sh)"
echo "Packages image: ${REF}" >&2

if podman pull --quiet "${REF}" > /dev/null 2>&1; then
    echo "Published already; the source packages are not compiled again." >&2
else
    echo "Not published yet; compiling the source packages." >&2
    podman build --file ./Containerfile --format docker --target packages --tag "${REF}" . >&2
    if [ "${PUSH}" = "--push" ]; then
        podman push "${REF}" >&2
    fi
    ## The compile stage leaves several GB of compilers and -devel packages
    ## behind as untagged layers; the image build needs the disk more.
    podman image prune --force > /dev/null
fi
echo "${REF}"
