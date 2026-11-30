## gliff.spec - builds gliff, Omarchy's remote desktop for Hyprland over
## ssh (https://github.com/omacom/gliff), a Rust project, into one RPM:
## the client (gliff), the server it starts over ssh (gliff-server), the
## hardware probe (gliff-probe), its launcher entry and icon.
##
## packages/build-rpms.sh passes the same defines as for cmake-project.spec,
## and pkg_vendor: the crates Cargo.lock pins, downloaded by its vendor step,
## so the build needs no network. --locked --offline makes any crate outside
## that set an error.

%global debug_package %{nil}

Name:           %{pkg_name}
Version:        %{pkg_version}
Release:        1.niwaniwa%{?dist}
Summary:        Remote desktop for Hyprland over ssh
License:        MIT AND BSD-2-Clause
URL:            %{pkg_url}
Source0:        %{pkg_source}
Source1:        %{pkg_vendor}

%description
gliff mirrors a screen of a remote Hyprland session, or gives a private one,
over ssh, with H.264 video in 4:4:4 colour, a shared clipboard and the local
keyboard layout. Built from its upstream release for the niwaniwa image.

%prep
%setup -q -T -c
tar --strip-components=1 -xf %{SOURCE0}
tar -xf %{SOURCE1}
mkdir -p .cargo
printf '%%s\n' \
    '[source.crates-io]' \
    'replace-with = "vendored-sources"' \
    '[source.vendored-sources]' \
    'directory = "vendor"' \
    > .cargo/config.toml

%build
## Cargo's own folder: HOME in the bootc builder does not exist (see
## build-rpms.sh vendor).
export CARGO_HOME="$PWD/.cargo-home"
cargo build --release --locked --offline

%install
install -Dm755 target/release/gliff %{buildroot}%{_bindir}/gliff
install -Dm755 target/release/gliff-server %{buildroot}%{_bindir}/gliff-server
install -Dm755 target/release/gliff-probe %{buildroot}%{_bindir}/gliff-probe
install -Dm644 pkgbuild/gliff.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/gliff.svg
install -Dm644 pkgbuild/gliff.desktop %{buildroot}%{_datadir}/applications/gliff.desktop

%files
%license LICENSE NOTICE
%doc README.md docs/hardware-quirks.md
%{_bindir}/gliff
%{_bindir}/gliff-server
%{_bindir}/gliff-probe
%{_datadir}/icons/hicolor/scalable/apps/gliff.svg
%{_datadir}/applications/gliff.desktop
