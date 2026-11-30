## Containerfile - the recipe for your bootable container image.
##
## Everything happens in three stages:
##   1. "ctx" holds the build scripts and package lists, so they are available
##      during the build but never end up inside the finished image.
##   2. "packages-build" compiles the packages built from source into RPMs,
##      and "packages" holds just those RPMs.
##   3. The real image: your base image + whatever build.sh does to it.

## The base image, used by both the package builder and the image itself, so the
## RPMs are built against exactly the libraries they will run with.
ARG BASE_IMAGE=quay.io/fedora/fedora-bootc:45

## Where the RPMs built from source come from. By default the "packages" stage
## below, which compiles them. CI passes a published packages image instead
## (ghcr.io/<owner>/niwaniwa-packages:<key>, see scripts/packages-key.sh), and
## podman then skips the compile stage altogether.
ARG PACKAGES_IMAGE=packages

## Stage 1: build context. FROM scratch means "empty image" - it only carries files.
FROM scratch AS ctx
COPY build_files /
## build_files/ carries the signing public key too (build_files/cosign.pub,
## installed by build.sh section 9c) - it needs no line of its own here.

## Stage 2: packages built from source - Hyprland and its libraries, QuickShell
## and the rest of packages/sources - each made into an RPM by
## packages/build-rpms.sh. Compilers and -devel packages stay in this stage;
## the image takes only the finished RPMs.
##
## The download (sources, and the crates a Rust project pins) and the build
## are separate steps so that the build can run with no network at all:
## anything that tries to fetch more at build time fails here instead of
## quietly pulling in something unpinned. The cache
## mount keeps finished RPMs between local builds, so a change near the end of
## packages/sources rebuilds only what comes after it.
##
## build-requires is copied on its own first, so that editing the other files
## in packages/ does not reinstall every compiler.
FROM ${BASE_IMAGE} AS packages-build
COPY packages/build-requires /packages/build-requires
RUN --mount=type=cache,dst=/var/cache/libdnf5 \
    dnf -y install --setopt=install_weak_deps=False \
        $(grep -vE '^[[:space:]]*(#|$)' /packages/build-requires)
COPY packages /packages
RUN /packages/build-rpms.sh fetch /sources && /packages/build-rpms.sh vendor /sources
RUN --network=none \
    --mount=type=cache,id=niwaniwa-rpms,dst=/var/cache/niwaniwa-rpms \
    /packages/build-rpms.sh build /sources /rpms /var/cache/niwaniwa-rpms

## Only the finished RPMs, as a small image of their own: what CI publishes as
## the packages image, and what the image stage reads when PACKAGES_IMAGE is
## left at its default.
FROM scratch AS packages
COPY --from=packages-build /rpms /rpms

FROM ${PACKAGES_IMAGE} AS rpms

## Stage 3: the image itself.
##
## The base image is BASE_IMAGE at the top of this file. Niwaniwa builds on
## fedora-bootc and assembles its desktop itself rather than inheriting one;
## the alternatives are listed for reference.
##
## Fedora Atomic Desktops - a full desktop, and what this template is written
## around. Same base, different session:
##
##   quay.io/fedora-ostree-desktops/silverblue:44        GNOME
##   quay.io/fedora-ostree-desktops/kinoite:44           KDE Plasma
##   quay.io/fedora-ostree-desktops/cosmic-atomic:44     COSMIC
##   quay.io/fedora-ostree-desktops/sway-atomic:44       Sway
##   quay.io/fedora-ostree-desktops/xfce-atomic:44       Xfce
##   quay.io/fedora-ostree-desktops/budgie-atomic:44     Budgie
##   quay.io/fedora-ostree-desktops/lxqt-atomic:44       LXQt
##   quay.io/fedora-ostree-desktops/base-atomic:44       no desktop session
##
## Server and minimal bases - no desktop at all, so a desktop image built on one
## of these is yours to assemble:
##
##   quay.io/fedora/fedora-bootc:45                      Fedora  (niwaniwa)
##   quay.io/centos-bootc/centos-bootc:stream10          CentOS Stream
##   quay.io/almalinuxorg/almalinux-bootc:10             AlmaLinux
##   quay.io/hummingbird-community/bootc-os:latest       Project Hummingbird
##
## Niwaniwa needs a Fedora base of release 45 or later: the packages built from
## source want gcc 16, Lua 5.5 and Qt 6.11, and CentOS, AlmaLinux and
## Hummingbird carry none of those at that version. fedora-bootc has no tuned,
## firewalld, cron or plymouth of its own, but all four are in Fedora's
## repositories, so section 8 and section 9b install them.
##
## Deliberately absent: Red Hat's rhel-bootc images. They would work - same
## dnf, rpm and dracut - but they need a subscription to pull and an entitlement
## certificate to install from, and an image layered on one carries RHEL content
## that is not freely redistributable. That sits badly with a template whose
## whole shape is "push to a public ghcr.io package and let machines upgrade
## from it". AlmaLinux and Rocky are the RHEL-compatible route with none of
## that: free to pull, free to publish.

FROM ${BASE_IMAGE}

## The repository this image gets published to, passed in by the workflow.
## build.sh section 9c checks the scope of the signature policy it writes
## against this, so a policy that guards a repository you never publish to
## cannot slip through. Empty for local builds, which skip that check.
ARG IMAGE_REPO=""

## Run the build script.
##
##   --mount=type=bind,from=ctx  makes /ctx/build.sh and /ctx/rpm_packages readable
##                               without copying them into a layer
##   --mount=type=cache          keeps dnf's cache and logs out of the image
##   --mount=type=tmpfs,dst=/tmp gives the build a scratch dir that is discarded
##   --mount=type=bind,from=rpms  makes the RPMs built in stage 2 readable
##                               at /rpms, for build.sh section 3a
##   --mount=type=secret,id=github_token  a GitHub token for build.sh section
##                               5a's release lookups, given by CI with
##                               --secret; absent in a local build. A secret
##                               mount never lands in a layer.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=rpms,source=/rpms,target=/rpms \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=secret,id=github_token \
    /ctx/build.sh

## Sanity check: fails the build if the image is not a valid bootable container.
##
## lint's fatal checks fail the build here; its warnings do not. That split is
## deliberate, and it was briefly the other way round.
##
## The warnings are worth reading - they describe a system that boots and then
## misbehaves, most often a directory written to /var that no tmpfiles.d rule
## recreates, so it is silently empty on every machine that installs the image.
## But they fire on ordinary packages, not on mistakes: add cups and postgresql
## to rpm_packages and you get /run/cups and /var/lib/pgsql, which is simply
## what those packages are. With --fatal-warnings that is a failed build for
## doing the one thing this template exists to let you do.
##
## So they are reported rather than enforced: the workflow lifts them onto the
## run summary next to the skipped-package list, where they are hard to miss
## and cost nothing when you decide a given one does not matter.
##
## To enforce them anyway, add --fatal-warnings below - and expect to pair it
## with "--skip <name>" as your package list grows. "bootc container lint
## --list" names every check and says which are fatal and which warn.
RUN bootc container lint
