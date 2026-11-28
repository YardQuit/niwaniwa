## cmake-project.spec - builds one upstream CMake project into RPMs: the
## package itself and, when it installs any, a -devel half (headers,
## pkg-config and CMake files, unversioned .so links, static libraries).
##
## Everything that differs between projects comes from packages/sources,
## passed in by packages/build-rpms.sh as defines:
##
##   pkg_name  pkg_version  pkg_url  pkg_source  pkg_cmake_flags
##
## The file lists are made from what "cmake --install" actually installs, so a
## new upstream release that adds or moves files needs no change here.

%{!?pkg_cmake_flags:%global pkg_cmake_flags %{nil}}

## Debug info is not shipped, and rpm's strip step still runs without it. LTO
## is off because Hyprland turns it off for its plugin ABI, and one setting for
## every package keeps the libraries alike.
%global debug_package %{nil}
%global _lto_cflags %{nil}

Name:           %{pkg_name}
Version:        %{pkg_version}
Release:        1.niwaniwa%{?dist}
Summary:        %{pkg_name}, built from its upstream release for niwaniwa
License:        LicenseRef-Upstream
URL:            %{pkg_url}
Source0:        %{pkg_source}

%description
%{pkg_name} %{pkg_version}, built from its upstream release tarball for the
niwaniwa image. The licence is the one in the upstream source.

%prep
%setup -q -T -c
tar --strip-components=1 -xf %{SOURCE0}

%build
## FETCHCONTENT_FULLY_DISCONNECTED makes a configure-time download fail rather
## than happen. The build step also runs without a network, so this only
## changes the error message into one that names the cause.
%cmake -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_TESTING=OFF \
    -DFETCHCONTENT_FULLY_DISCONNECTED=ON \
    %{pkg_cmake_flags}
%cmake_build

%install
%cmake_install
## rpm compresses man and info pages after this step, so they are listed with
## a trailing * to match whatever name compression gives them.
(cd %{buildroot} && find . \( -type f -o -type l \) | sed 's|^\.||' | sort) \
    | sed -E 's@^(%{_mandir}|%{_infodir})/.*@&*@' > all.list
grep -E '^%{_includedir}/|^%{_libdir}/(pkgconfig|cmake)/|^%{_datadir}/(pkgconfig|cmake)/|^%{_libdir}/[^/]+\.(so|a)$' \
    all.list > devel.list || true
grep -vxF -f devel.list all.list > main.list || true

## The -devel package is declared only when there is something to put in it:
## rpm refuses an empty file list, and programs such as the portal install no
## headers. A spec part written here is read as if it were in this file.
## printf rather than a heredoc: rpm would read a line of this file that
## begins with %package as the start of a new section, even inside a script.
if [ -s devel.list ]; then
    printf '%%s\n' \
        '%%package devel' \
        'Summary: Headers and build files for %{name}' \
        'Requires: %{name}%{?_isa} = %{version}-%{release}' \
        '' \
        '%%description devel' \
        'Headers, pkg-config and CMake files for building against %{name}.' \
        '' \
        '%%files devel -f devel.list' \
        > %{specpartsdir}/devel.specpart
fi

%files -f main.list
