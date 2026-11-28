#!/usr/bin/bash
#
# Checks that packages/sources, the list of outside sources the image builds,
# is well formed.
#
# Usage:
#   ./tests/packages-sources.test.sh
#
# The file is edited by the bump job as well as by hand, and a slip in it does
# not fail where it was made: a missing hash or a "v" left on a version turns
# into a failed download, a failed rpmbuild or a package that never reaches the
# image, half an hour into a build. Each line is checked for:
#
#   at least five fields   name, version, image, url, sha256
#   a usable name          what rpm accepts as a package name
#   a bare version         digits and dots, no leading "v" (rpm's Version)
#   image yes or no        anything else would silently mean "no"
#   an https url           the fetch step has nothing else to vouch for it
#   a sha256               64 lowercase hex digits
#   flags that are options every extra field starts with -D
#   a unique name          a second line would overwrite the first's RPMs
#
# It also checks that packages/build-rpms.sh reads the same columns this test
# expects, by running its fetch step against a stub curl and sha256sum.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
SOURCES="packages/sources"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }

declare -A SEEN=()
LINENO_IN_FILE=0
while IFS= read -r line; do
    LINENO_IN_FILE=$((LINENO_IN_FILE + 1))
    [[ ${line} =~ ^[[:space:]]*(#|$) ]] && continue
    read -r name version image url sha256 flags <<<"${line}"
    where="line ${LINENO_IN_FILE} (${name:-?})"
    problems=()

    [ -n "${sha256:-}" ] || problems+=("fewer than five fields")
    [[ ${name} =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || problems+=("name '${name}' is not an rpm name")
    [[ ${version:-} =~ ^[0-9]+(\.[0-9]+)*$ ]] || problems+=("version '${version:-}' is not digits and dots")
    [[ ${image:-} =~ ^(yes|no)$ ]] || problems+=("image is '${image:-}', not yes or no")
    [[ ${url:-} =~ ^https:// ]] || problems+=("url does not start with https://")
    [[ ${sha256:-} =~ ^[0-9a-f]{64}$ ]] || problems+=("sha256 is not 64 lowercase hex digits")
    for flag in ${flags:-}; do
        [[ ${flag} =~ ^-D[A-Za-z0-9_]+=.+$ ]] || problems+=("flag '${flag}' is not a -DNAME=value option")
    done
    if [ -n "${SEEN[${name}]:-}" ]; then
        problems+=("name already used on line ${SEEN[${name}]}")
    fi
    SEEN[${name}]=${LINENO_IN_FILE}

    if [ "${#problems[@]}" -eq 0 ]; then
        ok "${where}"
    else
        fail "${where}: $(IFS=';'; echo "${problems[*]}")"
    fi
done < "${SOURCES}"

# The fetch step, with curl and sha256sum replaced by stubs that record their
# arguments: every line must turn into one download of its url, checked
# against its hash. Nothing touches the network.
STUBS="$(mktemp -d)"
trap 'rm -rf "${STUBS}"' EXIT
cat > "${STUBS}/curl" <<'STUB'
#!/usr/bin/bash
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        -*) shift ;;
        *) url="$1"; shift ;;
    esac
done
echo "${url}" >> "${STUB_LOG}.urls"
: > "${out}"
STUB
cat > "${STUBS}/sha256sum" <<'STUB'
#!/usr/bin/bash
cat >> "${STUB_LOG}.hashes"
STUB
chmod +x "${STUBS}/curl" "${STUBS}/sha256sum"

if STUB_LOG="${STUBS}/log" PATH="${STUBS}:${PATH}" packages/build-rpms.sh fetch "${STUBS}/dl" >/dev/null 2>&1; then
    expected_urls="$(grep -vE '^[[:space:]]*(#|$)' "${SOURCES}" | awk '{print $4}')"
    expected_hashes="$(grep -vE '^[[:space:]]*(#|$)' "${SOURCES}" | awk '{print $5}')"
    if [ "$(cat "${STUBS}/log.urls")" = "${expected_urls}" ] \
       && [ "$(awk '{print $1}' "${STUBS}/log.hashes")" = "${expected_hashes}" ]; then
        ok "build-rpms.sh fetch downloads each url and checks each hash, in order"
    else
        fail "build-rpms.sh fetch read the columns differently from this test"
    fi
else
    fail "build-rpms.sh fetch failed against the stubs"
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
