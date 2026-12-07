#!/usr/bin/bash
#
# Checks scripts/bump-sources.sh, which moves the pins in packages/sources.
#
# Usage:
#   ./tests/bump-sources.test.sh
#
# The bump workflow merges what this script writes once the build passes, so
# a wrong line is the failure that matters: a hash that is not the tarball's,
# a package moved with the wrong group, a release candidate taken for a
# release, or a QuickShell whose GIT_REVISION still names the old commit.
#
# It runs against fixed release data: a stub curl answers the GitHub API from
# a table the test writes and serves a made-up tarball for any other url, so
# no network is needed. Every file it edits is a copy in a temporary
# directory.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, then a command that must succeed
    local what="$1"
    shift
    if "$@"; then ok "${what}"; else fail "${what}"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

## The stub answers releases/latest from ${WORK}/releases ("owner/repo tag"
## lines, v0.0.1 for a repository not listed), commits/<tag> with a sha made
## from the tag, and any other url with a tarball whose content is its url.
mkdir -p "${WORK}/bin"
cat > "${WORK}/bin/curl" <<'EOF'
#!/usr/bin/bash
out=""
url=""
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift ;;
        -H) shift ;;
        -*) ;;
        *) url="$1" ;;
    esac
    shift
done
case "${url}" in
    https://api.github.com/repos/*/releases/latest)
        repo="${url#https://api.github.com/repos/}"
        repo="${repo%/releases/latest}"
        tag="$(awk -v r="${repo}" '$1 == r {print $2}' "${STUB_RELEASES}")"
        echo "{\"tag_name\": \"${tag:-v0.0.1}\"}" ;;
    https://api.github.com/repos/*/commits/*)
        echo "{\"sha\": \"$(printf '%s' "${url##*/}" | sha1sum | cut -d' ' -f1)\"}" ;;
    *)
        printf 'tarball of %s' "${url}" > "${out}" ;;
esac
EOF
chmod +x "${WORK}/bin/curl"
export STUB_RELEASES="${WORK}/releases"

bump() {  # $1: group, $2: sources file; prints the script's output
    PATH="${WORK}/bin:${PATH}" "${ROOT}/scripts/bump-sources.sh" "$1" "$2"
}
sha() { printf 'tarball of %s' "$1" | sha256sum | cut -d' ' -f1; }
rev() { printf '%s' "$1" | sha1sum | cut -d' ' -f1; }

cat > "${WORK}/fixture" <<'EOF'
# A comment, kept as it is.

hyprutils 0.14.4 yes https://github.com/hyprwm/hyprutils/archive/refs/tags/v0.14.4.tar.gz aaaa
glaze 7.2.0 no https://github.com/stephenberry/glaze/archive/refs/tags/v7.2.0.tar.gz bbbb -Dglaze_DEVELOPER_MODE=OFF -DBUILD_TESTING=OFF
hyprland 0.57.2 yes https://github.com/hyprwm/Hyprland/releases/download/v0.57.2/source-v0.57.2.tar.gz cccc
hypridle 0.1.8 yes https://github.com/hyprwm/hypridle/archive/refs/tags/v0.1.8.tar.gz dddd
cpptrace 1.0.4 yes https://github.com/jeremy-rifkin/cpptrace/archive/refs/tags/v1.0.4.tar.gz eeee -DBUILD_SHARED_LIBS=ON
quickshell 0.3.2 yes https://github.com/quickshell-mirror/quickshell/archive/refs/tags/v0.3.2.tar.gz ffff -DDISTRIBUTOR=niwaniwa -DGIT_REVISION=4f508be500dea6e5732cc3d50382a0048b17e7b1 -DX11=OFF
gliff 0.4.3 yes https://github.com/omacom/gliff/archive/refs/tags/v0.4.3.tar.gz 9999
EOF
cat > "${WORK}/releases" <<'EOF'
hyprwm/hyprutils v0.14.10
stephenberry/glaze v7.3.0
hyprwm/Hyprland v0.57.2
hyprwm/hypridle v0.1.7
jeremy-rifkin/cpptrace v1.1.0-rc1
quickshell-mirror/quickshell v0.3.3
omacom/gliff v0.4.3
EOF

echo "the Hyprland group"
cp "${WORK}/fixture" "${WORK}/sources"
out="$(bump hyprland "${WORK}/sources")"
check "it reports the packages it moved" \
    test "${out}" = $'hyprutils 0.14.4 0.14.10\nglaze 7.2.0 7.3.0'
url="https://github.com/hyprwm/hyprutils/archive/refs/tags/v0.14.10.tar.gz"
check "a moved line has the new version, url and the new tarball's sha256" \
    grep -qxF "hyprutils 0.14.10 yes ${url} $(sha "${url}")" "${WORK}/sources"
url="https://github.com/stephenberry/glaze/archive/refs/tags/v7.3.0.tar.gz"
check "a moved line keeps its CMake flags" \
    grep -qxF "glaze 7.3.0 no ${url} $(sha "${url}") -Dglaze_DEVELOPER_MODE=OFF -DBUILD_TESTING=OFF" \
    "${WORK}/sources"
check "a package already at the newest release stays as it was" \
    grep -qxF "$(grep '^hyprland ' "${WORK}/fixture")" "${WORK}/sources"
check "a release older than the pin is not taken" \
    grep -qxF "$(grep '^hypridle ' "${WORK}/fixture")" "${WORK}/sources"
check "the other groups and the comments are untouched" \
    test "$(grep -vE '^(hyprutils|glaze) ' "${WORK}/sources")" = "$(grep -vE '^(hyprutils|glaze) ' "${WORK}/fixture")"

echo "the QuickShell group"
cp "${WORK}/fixture" "${WORK}/sources"
out="$(bump quickshell "${WORK}/sources" 2> "${WORK}/err")"
check "a release candidate is skipped, with a note" \
    grep -q "cpptrace: skipped release v1.1.0-rc1" "${WORK}/err"
check "it reports only QuickShell" test "${out}" = "quickshell 0.3.2 0.3.3"
check "GIT_REVISION names the new release's commit" \
    grep -q "^quickshell 0.3.3 .* -DDISTRIBUTOR=niwaniwa -DGIT_REVISION=$(rev v0.3.3) -DX11=OFF$" "${WORK}/sources"

echo "a group with nothing new"
cp "${WORK}/fixture" "${WORK}/sources"
out="$(bump omacom "${WORK}/sources")"
check "it prints nothing" test -z "${out}"
check "the file is unchanged" cmp -s "${WORK}/fixture" "${WORK}/sources"

echo "mistakes"
{ cat "${WORK}/fixture"; echo "newthing 1.0 yes https://github.com/a/b/archive/refs/tags/v1.0.tar.gz 0000"; } \
    > "${WORK}/sources"
cp "${WORK}/sources" "${WORK}/before"
if bump omacom "${WORK}/sources" > /dev/null 2> "${WORK}/err"; then
    fail "a package in no group was accepted"
else
    check "a package in no group is an error naming it" grep -q "newthing is in no group" "${WORK}/err"
fi
check "after an error the file is unchanged" cmp -s "${WORK}/before" "${WORK}/sources"
if bump wayland "${WORK}/sources" > /dev/null 2>&1; then
    fail "an unknown group was accepted"
else
    ok "an unknown group is refused"
fi

echo "the repository's packages/sources"
: > "${WORK}/releases"
for group in hyprland quickshell omacom; do
    cp "${ROOT}/packages/sources" "${WORK}/sources"
    if out="$(bump "${group}" "${WORK}/sources" 2>&1)" && [ -z "${out}" ]; then
        ok "every ${group} package is in a group and its releases can be looked up"
    else
        fail "the ${group} group: ${out}"
    fi
done

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
