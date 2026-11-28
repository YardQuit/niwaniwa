#!/usr/bin/bash
#
# Prints the tag under which the packages image (the RPMs built from
# packages/sources) is published. The tag changes whenever anything that goes
# into those RPMs changes, so a build can reuse a published packages image
# when the tag exists and must compile the packages again when it does not.
#
# Usage:
#   scripts/packages-key.sh [<base-image>]
#
# The key covers every file in packages/ (the pins, the spec, the build
# requirements and the build script), the base image name and the newest
# qt6-qtbase in that base's repositories. Qt is in the key because QuickShell
# uses Qt's private API and only works with the Qt it was built against, so a
# Qt update in Fedora must rebuild it even when no pin moved. Looking up Qt
# runs the base image once with podman and takes about half a minute.
set -euo pipefail

cd "$(dirname "$0")/.."

BASE_IMAGE="${1:-$(sed -n 's/^ARG BASE_IMAGE=//p' Containerfile)}"
if [ -z "${BASE_IMAGE}" ]; then
    echo "No base image given and none found in the Containerfile." >&2
    exit 1
fi

QT="$(podman run --rm "${BASE_IMAGE}" \
          dnf -q repoquery --latest-limit=1 --arch=x86_64 --qf '%{evr}\n' qt6-qtbase)"
if [ -z "${QT}" ]; then
    echo "Could not find qt6-qtbase in the repositories of ${BASE_IMAGE}." >&2
    exit 1
fi

{
    printf '%s\n' "${BASE_IMAGE}" "${QT}"
    find packages -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum
} | sha256sum | cut -c1-16
