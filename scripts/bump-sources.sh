#!/usr/bin/bash
#
# Moves the pins in packages/sources to each upstream's newest stable release,
# for one group of packages at a time. The bump workflow runs it, then builds
# and tests the result before anything is merged.
#
# Usage:
#   scripts/bump-sources.sh <group> [<sources-file>]
#
# The groups:
#   hyprland    the hyprwm libraries, Hyprland, its companions and glaze,
#               moved together because hyprutils changes its soname often and
#               the pieces are only known to work as a set
#   quickshell  cpptrace and QuickShell
#   omacom      gliff and Folio, Omarchy's own programs
#
# For each package in the group the newest release on GitHub is looked up
# ("releases/latest", which leaves out drafts and pre-releases). When it is
# newer than the pin, the version in the line and in its url is replaced, the
# tarball downloaded and its sha256 recorded, and a -DGIT_REVISION=<commit>
# flag, if the line has one, set to the release's commit. A tag that is not
# plain dotted numbers after an optional "v" (a release candidate published
# as a release) is left alone.
#
# Prints "<name> <old> <new>" for each package moved and nothing when the group
# is current. A package in the sources file that belongs to no group is an
# error, so a new line cannot quietly go without updates. GITHUB_API_TOKEN,
# when set, is sent with the API calls, which otherwise share a small hourly
# limit per address.
set -euo pipefail

cd "$(dirname "$0")/.."

GROUP="${1:-}"
SOURCES="${2:-packages/sources}"
API="https://api.github.com"

group_of() {  # $1: package name; prints its group, or nothing
    case "$1" in
        hyprwayland-scanner | hyprutils | hyprlang | hyprwire | hyprland-protocols | hyprcursor | \
            hyprgraphics | aquamarine | glaze | hyprland | hyprsunset | hyprpicker | hyprtoolkit | \
            xdg-desktop-portal-hyprland | hyprland-guiutils | hypridle | \
            hyprpaper)
            echo hyprland ;;
        cpptrace | quickshell) echo quickshell ;;
        gliff | folio) echo omacom ;;
    esac
}

case "${GROUP}" in
    hyprland | quickshell | omacom) ;;
    *)
        echo "usage: $0 hyprland|quickshell|omacom [<sources-file>]" >&2
        exit 2
        ;;
esac

api() {  # $1: path under the GitHub API; prints the JSON
    local auth=()
    if [ -n "${GITHUB_API_TOKEN:-}" ]; then
        auth=(-H "Authorization: Bearer ${GITHUB_API_TOKEN}")
    fi
    curl -fsSL --retry 3 -H "Accept: application/vnd.github+json" "${auth[@]}" "${API}/$1"
}

newer() {  # $1: old version, $2: new version; true when the new one sorts later
    [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$2" ]
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

while IFS= read -r line; do
    read -r name version image url _ flags <<< "${line}"
    if [[ "${line}" =~ ^[[:space:]]*(#|$) ]]; then
        printf '%s\n' "${line}"
        continue
    fi
    group="$(group_of "${name}")"
    if [ -z "${group}" ]; then
        echo "${name} is in no group: add it to group_of in $0" >&2
        exit 1
    fi
    if [ "${group}" != "${GROUP}" ]; then
        printf '%s\n' "${line}"
        continue
    fi

    repo="$(sed -n 's|^https://github\.com/\([^/]*/[^/]*\)/.*|\1|p' <<< "${url}")"
    if [ -z "${repo}" ]; then
        echo "${name}: not a GitHub url, cannot look up releases: ${url}" >&2
        exit 1
    fi
    tag="$(api "repos/${repo}/releases/latest" | jq -r .tag_name)"
    new="${tag#v}"
    if ! [[ "${new}" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
        echo "${name}: skipped release ${tag}, not a plain version" >&2
        printf '%s\n' "${line}"
        continue
    fi
    if ! newer "${version}" "${new}"; then
        printf '%s\n' "${line}"
        continue
    fi

    new_url="${url//"${version}"/"${new}"}"
    if [ "${new_url}" = "${url}" ]; then
        echo "${name}: the url does not hold the version ${version}: ${url}" >&2
        exit 1
    fi
    curl -fsSL --retry 3 -o "${WORK}/tarball" "${new_url}"
    new_sha256="$(sha256sum "${WORK}/tarball" | cut -d' ' -f1)"
    if [[ "${flags}" == *-DGIT_REVISION=* ]]; then
        commit="$(api "repos/${repo}/commits/${tag}" | jq -r .sha)"
        flags="$(sed "s/-DGIT_REVISION=[0-9a-f]*/-DGIT_REVISION=${commit}/" <<< "${flags}")"
    fi

    printf '%s\n' "${name} ${new} ${image} ${new_url} ${new_sha256}${flags:+ ${flags}}"
    echo "${name} ${version} ${new}" >> "${WORK}/moved"
done < "${SOURCES}" > "${WORK}/sources"

if [ -s "${WORK}/moved" ]; then
    cat "${WORK}/sources" > "${SOURCES}"
    cat "${WORK}/moved"
fi
