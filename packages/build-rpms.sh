#!/usr/bin/bash
#
# Builds every package in packages/sources into RPMs, in order, using
# packages/<name>.spec when there is one (gliff.spec, a Rust project) and
# packages/cmake-project.spec for the rest. Runs in the Containerfile's
# builder stage.
#
# Usage:
#   build-rpms.sh fetch <sources-dir>
#       Download every tarball into <sources-dir> and check its sha256.
#   build-rpms.sh vendor <sources-dir>
#       For each package with a spec of its own whose source has a
#       Cargo.lock, download the crates it pins (cargo checks each against
#       the lock file's hash) into <sources-dir>/<name>-<version>-vendor.tar.gz.
#       fetch and vendor are the only steps that need a network.
#   build-rpms.sh build <sources-dir> <out-dir> [<cache-dir>]
#       Build each package and install it (with its -devel half) into the
#       builder, so the packages after it can use it. The RPMs meant for the
#       image are copied to <out-dir>. Needs no network.
#
# With <cache-dir>, a package whose inputs have not changed is taken from the
# cache instead of built again. Its key covers its line in packages/sources,
# the spec, the build requirements, the Qt version in the builder (QuickShell
# uses Qt's private API) and the key of the package before it, so a change
# anywhere rebuilds that package and everything after it.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SOURCES_LIST="${HERE}/sources"
spec_for() {  # $1: package name; prints the spec that builds it
    if [ -f "${HERE}/$1.spec" ]; then echo "${HERE}/$1.spec"; else echo "${HERE}/cmake-project.spec"; fi
}

entries() {  # prints the non-comment lines of packages/sources
    grep -vE '^[[:space:]]*(#|$)' "${SOURCES_LIST}"
}

fetch() {  # $1: directory to download into
    local dir="$1" name version image url sha256 flags file
    mkdir -p "${dir}"
    while read -r name version image url sha256 flags; do
        file="${dir}/${name}-${version}.tar.gz"
        curl -fsSL --retry 3 -o "${file}" "${url}"
        echo "${sha256}  ${file}" | sha256sum -c -
    done < <(entries)
}

vendor() {  # $1: the directory fetch downloaded into
    local dir="$1" name version image url sha256 flags work
    while read -r name version image url sha256 flags; do
        [ -f "${HERE}/${name}.spec" ] || continue
        ## Unpacked first and then looked at: "tar -t | grep -q" would stop
        ## tar mid-listing, which pipefail counts as a failure.
        work="$(mktemp -d)"
        tar --strip-components=1 -xzf "${dir}/${name}-${version}.tar.gz" -C "${work}"
        if [ ! -f "${work}/Cargo.lock" ]; then
            rm -rf "${work}"
            continue
        fi
        ## Cargo keeps its cache and lock in CARGO_HOME, by default under HOME,
        ## which in a bootc builder is /root, a link to a /var/roothome that
        ## does not exist yet; so it gets a folder of its own.
        (cd "${work}" && CARGO_HOME="${work}/.cargo-home" cargo vendor --locked --versioned-dirs vendor >/dev/null)
        tar -czf "${dir}/${name}-${version}-vendor.tar.gz" -C "${work}" vendor
        rm -rf "${work}"
    done < <(entries)
}

build() {  # $1: sources dir, $2: output dir, $3: optional cache dir
    local src="$1" out="$2" cache="${3:-}"
    local name version image url sha256 flags cmake_flags key="" qt topdir rpms spec vendored vendor_define
    qt="$(rpm -q --qf '%{VERSION}-%{RELEASE}' qt6-qtbase)"
    mkdir -p "${out}"
    while read -r name version image url sha256 flags; do
        spec="$(spec_for "${name}")"
        vendored="${name}-${version}-vendor.tar.gz"
        [ -f "${src}/${vendored}" ] || vendored=""
        key="$(printf '%s\n' "${key}" "${name} ${version} ${image} ${url} ${sha256} ${flags}" "${qt}" \
                   | cat - "${spec}" "${HERE}/build-requires" | sha256sum | cut -c1-16)"
        topdir="$(mktemp -d)"
        if [ -n "${cache}" ] && [ -d "${cache}/${name}-${version}-${key}" ]; then
            echo "== ${name} ${version}: unchanged, taken from the cache"
            mkdir -p "${topdir}/RPMS"
            cp "${cache}/${name}-${version}-${key}"/*.rpm "${topdir}/RPMS/"
        else
            echo "== ${name} ${version}: building"
            ## rpm refuses a define with an empty body, so no flags is %{nil}.
            cmake_flags="${flags:-}"
            [ -n "${cmake_flags}" ] || cmake_flags='%{nil}'
            vendor_define="${vendored}"
            [ -n "${vendor_define}" ] || vendor_define='%{nil}'
            mkdir -p "${topdir}/SOURCES"
            cp "${src}/${name}-${version}.tar.gz" "${topdir}/SOURCES/"
            [ -z "${vendored}" ] || cp "${src}/${vendored}" "${topdir}/SOURCES/"
            rpmbuild -bb "${spec}" \
                --define "_topdir ${topdir}" \
                --define "_rpmdir ${topdir}/RPMS" \
                --define "_build_name_fmt %%{NAME}-%%{VERSION}-%%{RELEASE}.%%{ARCH}.rpm" \
                --define "pkg_name ${name}" \
                --define "pkg_version ${version}" \
                --define "pkg_url ${url}" \
                --define "pkg_source ${name}-${version}.tar.gz" \
                --define "pkg_vendor ${vendor_define}" \
                --define "pkg_cmake_flags ${cmake_flags}"
            if [ -n "${cache}" ]; then
                rm -rf "${cache:?}/${name}-${version}-"*
                mkdir -p "${cache}/${name}-${version}-${key}"
                cp "${topdir}/RPMS"/*.rpm "${cache}/${name}-${version}-${key}/"
            fi
        fi
        ## Fedora's rpm refuses unsigned packages. These were built a moment ago
        ## in this same stage, so a signature would vouch for nothing; the image
        ## that ships them is signed as a whole. dnf in the image stage accepts
        ## them with a warning.
        rpms=("${topdir}/RPMS"/*.rpm)
        rpm -U --replacepkgs --nosignature "${rpms[@]}"
        if [ "${image}" = "yes" ]; then
            cp "${topdir}/RPMS/${name}-${version}-"*.rpm "${out}/"
        fi
        rm -rf "${topdir}"
    done < <(entries)
}

case "${1:-}" in
    fetch) fetch "$2" ;;
    vendor) vendor "$2" ;;
    build) build "$2" "$3" "${4:-}" ;;
    *) echo "Usage: $0 fetch <sources-dir> | vendor <sources-dir> | build <sources-dir> <out-dir> [<cache-dir>]" >&2
       exit 2 ;;
esac
