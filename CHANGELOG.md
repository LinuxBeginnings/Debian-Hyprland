## CHANGELOG


## Jan 2027

- Added:
    - ButterRepo repository management script
        - added `install-scripts/butterrepo.sh` to configure and manage the Debian ButterRepo community APT repository (https://apt.justaguy.dev)
        - supported CLI options: `-h/--help`, `-i/--install`, `-s/--status`, `-u/--uninstall`, `-m/--migrate`, and `-d/--dry-run`
        - incorporated migration check from `migrate.sh` to automatically detect legacy Codeberg address (`https://justaguylinux.codeberg.page/butterrepo`) and migrate it to canonical address (`https://apt.justaguy.dev`)
        - added cleanup of deprecated `helium-deb-repo` and `zen-deb-repo` sources and keyrings
        - installs verified GPG signing key to `/usr/share/keyrings/butterrepo.gpg` and creates `/etc/apt/sources.list.d/butterrepo.list`
    - Foot terminal and foot-themes packages
        - added `foot` and `foot-themes` to `hypr_package` in `install-scripts/01-hypr-pkgs.sh`
        - added foot terminal and foot-themes verification and automatic installation to `install-scripts/update-deps.sh`


## Dec 2026

- Added:
    - Witty terminal installation, dependency update tracking, and installer menu option
        - added `install-scripts/install-witty-terminal.sh` to fetch and install current version from https://github.com/witty-terminal/witty GitHub releases (x86_64 and aarch64)
        - added CLI options `-h/--help`, `-i/--install`, `-u/--update`, `-r/--remove`, and `-s/--status` to `install-witty-terminal.sh`
        - updated `install-scripts/update-deps.sh` to check for newer releases and update Witty terminal if currently installed
        - added "witty" ("Install witty terminal?") option to interactive whiptail and TTY checklist menus in `install.sh` and preset configuration in `preset.sh`
        - added Witty terminal removal support in `uninstall.sh`
    - Quickshell (`qs`) is now a critical requirement across the installer, dependency checks and `update-deps.sh`
        - `install.sh` now stops with an error when `install-scripts/quickshell.sh` fails instead of warning and falling back to AGS
        - `install-scripts/00-dependencies.sh` preflight now reports whether the `quickshell` package is available in APT
        - `install-scripts/03-Final-Check.sh` now checks the `quickshell` package, the `qs` binary, and that `qs` is the distro build >= 0.3.1 (not a legacy `/usr/local` build)
        - `install-scripts/update-deps.sh` now runs `quickshell.sh` when `qs` is missing (previously it only ran when `qs` existed but was outdated), reports quickshell in dry-run and summary output, and includes its log in installed/failed package detection
    - Noctalia Luciole file manager with the Noctalia APT repository
        - `install-scripts/01-hypr-pkgs.sh` now configures the Noctalia repository from
        - https://pkg.noctalia.dev/deb/nickh-archive-keyring.deb and the suite-matching sources file
        - Debian trixie uses https://pkg.noctalia.dev/deb/noctalia-trixie.sources
        - Debian forky/SID use https://pkg.noctalia.dev/deb/noctalia-unstable.sources
        - because the trixie luciole package depends on `libxml2`, which forky/SID replaced
        - with `libxml2-16`, so the trixie package failed with `libxml2 is not installable`
        - `noctalia_repo_channel()` selects the channel from the Debian codename or
        - `VERSION_ID` (13 = trixie, 14 = unstable), then from the installed libxml2 package name
        - the other suite's Noctalia sources file is removed so both are never enabled together
        - the repository file is rewritten for `amd64 arm64`, and `apt-get update` runs after setup
        - added `luciole` to the installed packages in `install-scripts/01-hypr-pkgs.sh` and
        - to the final verification list in `install-scripts/03-Final-Check.sh`
        - repository setup is skipped on other architectures and during `DRY_RUN=1`
    - build script and integration for `hyprtoolkit-lua` main branch (custom decorations)
        - added `install-scripts/hyprtoolkit-lua.sh` supporting source build via CMake and `--dry-run`
        - pulls from upstream `main` branch (`HYPRTOOLKIT_LUA_TAG=main`)
        - checks for `lua5.5` / `liblua5.5-dev` with dynamic fallback to `lua5.4` / `liblua5.4-dev` on error or when unavailable
        - applies Lua 5.4 compatibility shims to CMakeLists.txt and pkg-config when falling back to Lua 5.4
        - registered `HYPRTOOLKIT_LUA_TAG=main` in `hypr-tags.env`, `update-hyprland.sh`,
        - `refresh-hypr-tags.sh`, `dry-run-build.sh`, `install.sh`, and `uninstall.sh`
        - enables custom window decorations via hyprtoolkit in Lua config (https://wiki.hypr.land/configuring/core/advanced-configuration/custom-decorations/)
    - build script and integration for `hypriv` v0.1.0 (Wayland image viewer)
        - added `install-scripts/hypriv.sh` supporting source build via CMake and `--dry-run`
        - added `libexiv2-dev` dependency to `install-scripts/hypriv.sh` and
        - `install-scripts/00-dependencies.sh`
        - registered `HYPRIV_TAG=v0.1.0` in `hypr-tags.env`, `update-hyprland.sh`,
        - `refresh-hypr-tags.sh`, `install.sh`, and `uninstall.sh`
    - verified `hyprscreenshot` release v0.1.0 builds successfully against `hyprtoolkit` v0.8.0

- Fixed:
    - swww.sh clones with --depth 1, retries up to 3 times from Codeberg, and falls back to GitHub mirror
        - Codeberg can time out or return server errors on full git clones
        - swww.sh now uses HTTP/1.1 and shallow clone with 3 retries, cleaning partial directories between attempts
        - falls back to https://github.com/LinuxBeginnings/awww.git if Codeberg remains unreachable
        - when updating an existing checkout, a failed git pull warns and continues building existing source instead of aborting
    - input group and GTK themes enabled by default and removed from options menu and presets
        - GTK themes (`gtk_themes.sh`) and input group setup (`InputGroup.sh`) are now executed unconditionally in the default desktop stack
        - removed `gtk_themes` and `input_group` from whiptail and TTY checklist menus and from `preset.sh`
        - updated input group whiptail dialog message to "Adding you to input group for waybar features"
        - cleaned up remaining `ags`, `rog`, `gtk_themes`, and `input_group` defaults, preset entries, and `case "$option" in` execution handlers in `install.sh`
    - `install-scripts/quickshell.sh` ignored NOPASSWD sudoers rules causing timeout
        - running `sudo -v` unconditionally prompted for password on setups with NOPASSWD rules when non-interactive
        - now tests `sudo -n true` and `sudo -n apt-get --version` non-interactively before invoking `sudo -v`, and only prompts when an interactive terminal is available
    - removed obsolete "ags" and "rog" options from install.sh whiptail and TTY menus
        - Quickshell (`qs`) is already installed by default for desktop overview
        - removed `ags` and `rog` checklist entries from interactive whiptail and TTY selection menus in `install.sh`
    - outdated libglaze-dev package broke Hyprland compilation (hyprpm missing glz::generic)
        - upstream Hyprland v0.57+ (hyprpm) requires Glaze >= 7.0.0 (specifically v7.2.0 via FetchContent)
        - systems with an older vendor asset or Debian package (`libglaze-dev` 4.4.3) satisfied the root
        - CMake `find_package(glaze QUIET)` check without a version requirement, but failed in `hyprpm`
        - with `error: no member named 'generic' in namespace 'glz'`
        - `install.sh` now includes `ensure_libglaze_min_version` to detect and purge installed `libglaze*`
        - packages or header trees older than 7.0.0 during pre-cleanup and dependency checks
        - updated `install-scripts/00-dependencies.sh` to purge outdated Glaze packages and only install
        - repository packages if they satisfy >= 7.0.0, avoiding the legacy 4.4.3 vendor package
        - added `-DCMAKE_DISABLE_FIND_PACKAGE_glaze=ON` to `install-scripts/hyprland.sh` to guarantee
        - Hyprland and hyprpm always build against the tested Glaze v7.2.0 headers via FetchContent
    - quickshell failed to install on Debian forky/SID when the ButterRepo third-party repository was enabled
        - `install-scripts/quickshell.sh` ran `apt install quickshell` without a version, so APT
        - selected `0.3.2-1~butter1` from ButterRepo (priority 500) instead of Debian's `0.3.2-1` (priority 100)
        - the ButterRepo build depends on `qt6-base-private-abi (= 6.8.2)` and failed dependency resolution
        - the script now pins the version from the Debian archive (`quickshell=<version>` via `apt-cache madison`)
        - and skips third-party candidates on trixie-backports fallbacks and other suites
        - it also verifies the package is installed before checking for `qs`, so an APT failure no longer reports a misleading missing-`qs` error
    - hyprtavern failed to build after `HYPRWIRE_TAG` was reset to `v0.3.1`
        - `hypr-tags.env` carried `HYPRWIRE_TAG=v0.3.1` and `HYPRTOOLKIT_TAG=v0.9.0`
        - despite both tag scripts (`refresh-hypr-tags.sh`, `update-hyprland.sh`)
        - preserving non-version branch pins, so the pin had been changed outside them
        - hyprwire v0.3.1 lacks the `bindProtocolAsync`, `setNewClientHandler`,
        - `setDisconnectHandler` and `setProtocolFilter` APIs that hyprtavern `main` uses,
        - failing the compile with `class Hyprwire::IServerClient has no member named ...`
        - restored `HYPRWIRE_TAG=main` in `hypr-tags.env`, kept `HYPRTOOLKIT_TAG=v0.9.0`
        - (hyprtoolkit v0.9.0 provides the pkg-config module hyprtavern needs), rebuilt
        - hyprwire, hyprwire-protocols and hyprtavern; all three report `INSTALLED`
    - hyprland failed to build when clang was upgraded mid-build
        - the build started with `clang 21.1.8-15` and built the CMake PCH, then an
        - external `apt upgrade` installed `clang 21.1.8-16` at 08:19:02; the next
        - translation unit failed with `PCH file ... built from a different branch
        - ((15)) than the compiler ((16))` and the module reported FAIL
        - `install-scripts/hyprland.sh` now detects that PCH branch mismatch, reconfigures
        - with `-DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON`, and rebuilds instead of aborting
    - `HYPRWIRE_TAG=vr01.3.1` in `hypr-tags.env` broke the hyprwire build and then hyprtavern
        - `vr01.3.1` is not an upstream tag (it looks like a mangled `v0.3.1`), so
        - `install-scripts/hyprwire.sh` could not clone it and logged
        - `[ERROR] Download failed for hyprwire vr01.3.1`, leaving the previously installed
        - hyprwire untouched
        - that hyprwire was v0.3.1, the newest upstream release, and it lacks the APIs
        - `hyprtavern` needs (`bindProtocolAsync`, `setDisconnectHandler`,
        - `setProtocolFilter`, `setNewClientHandler`), so `hyprtavern` failed to compile
        - with `class Hyprwire::IServerClient has no member named 'setDisconnectHandler'`
        - and similar errors in `BusObject.cpp`, `Tavern.cpp`, `Barmaid.cpp`,
        - `PermissionBarmaid.cpp` and `KvBarmaid.cpp`
        - the failure was reported as `hyprtavern FAIL` while `hyprwire` still showed
        - `INSTALLED`, because `hyprwire.sh` logs the download error but exits 0
        - restored `HYPRWIRE_TAG=main` in `hypr-tags.env`, which the earlier hyprwire v0.3.1
        - entry above already required, and rebuilt `hyprwire`, `hyprwire-protocols`
        - (`hyprtavern` branch) and `hyprtavern`; the re-run reports all three `INSTALLED`
        - and `Build Run: SUCCESS`
        - note that upstream `main` still declares version `0.3.1`, so
        - `pkg-config --modversion hyprwire` cannot distinguish it from the release; only the
        - installed headers show whether the newer APIs are present
    - hyprtoolkit-lua and dependencies checked only a single Lua version
        - upstream `hyprtoolkit-lua` targets Lua 5.5, but Debian Trixie only packages Lua 5.4 (`lua5.4` and `liblua5.4-dev`)
        - `install-scripts/hyprtoolkit-lua.sh`, `install-scripts/00-dependencies.sh`, `install-scripts/01-hypr-pkgs.sh`,
        - and `install-scripts/update-deps.sh` now dynamically check for `lua5.5` and `liblua5.5-dev`,
        - falling back to `lua5.4` and `liblua5.4-dev` on error or when unavailable
        - when falling back to Lua 5.4, `hyprtoolkit-lua.sh` applies compatibility shims for CMakeLists.txt and pkg-config to find and link Lua 5.4
        - updated `03-Final-Check.sh` to accept either Lua 5.5 or Lua 5.4
        - updated documentation in `install-scripts/Hyprland-Build-Scripts.md`

    - hyprland-guiutils failed to configure and compile in update-hyprland.sh
        - `install-scripts/hyprland-guiutils.sh` hardcoded `PKG_CONFIG_PATH="/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/share/pkgconfig"`
        - and `CMAKE_PREFIX_PATH="/usr"`, preventing pkg-config and CMake from finding source-built Hyprland
        - ecosystem libraries in `/usr/local` (including `hyprtoolkit`, `hyprutils`, `hyprlang`, and `hyprgraphics`)
        - stale unowned legacy artifacts under `/usr/lib/x86_64-linux-gnu/pkgconfig/hyprgraphics.pc` (v0.5.1)
        - caused `hyprgraphics >= 0.8.0` requirement checks via `hyprtoolkit` to fail during CMake configuration
        - `hyprland-guiutils.sh` also retained obsolete Qt6 dependencies (`libqt6core5compat6`, `qt6-base-dev`, etc.)
        - despite upstream v0.2.0+ migrating from Qt6 to `hyprtoolkit` and `pixman-1`/`libdrm`/`xkbcommon`
        - updated `install-scripts/hyprland-guiutils.sh` to prefer `/usr/local` in `PKG_CONFIG_PATH` and
        - `CMAKE_PREFIX_PATH` (matching other source modules), updated dependency list to `libdrm-dev`,
        - `libpixman-1-dev`, and `libxkbcommon-dev`, and cleaned up obsolete system `/usr` artifacts
        - improved error handling in `hyprland-guiutils.sh` by failing fast (`exit 1`) on CMake/build errors
        - updated `install-scripts/Hyprland-Build-Scripts.md` documentation to reflect the `hyprtoolkit` architecture
    - hyprland-qt-support source build omitted org.hyprland.style QML module
        - upstream hyprland-qt-support skips installing QML modules if `INSTALL_QMLDIR` is unset,
        - emitting a warning that neither `INSTALL_QMLDIR` nor `INSTALL_QML_PREFIX` is set
        - because `install-scripts/01-hypr-pkgs.sh` skips the Debian `qml6-module-org-hyprland-style`
        - package on source builds to avoid re-mixing Debian Hypr libraries, `03-Final-Check.sh`
        - reported `qml6-module-org-hyprland-style (org.hyprland.style not loadable)` as missing
        - `install-scripts/hyprland-qt-support.sh` now detects the Qt6 QML directory via `qmake6`
        - or `dpkg-architecture` and configures with `-DINSTALL_QMLDIR`, properly installing
        - `org.hyprland.style` (qmldir, QML files, and style plugin) to the Qt6 imports path
        - updated `install-scripts/update-deps.sh` to check `is_qml_hyprland_style_loadable` and
        - trigger `hyprland-qt-support.sh` when the QML module is missing
    - hypriv v0.1.0 failed to compile against hyprutils v0.14.4
        - `hypriv` v0.1.0 uses `CArgumentParser::registerPositionalArgs` and `getPositionalArgs`,
        - which were added to upstream `hyprutils` after the v0.14.4 release
        - compilation failed with `class CArgumentParser has no member named 'registerPositionalArgs'`
        - set `HYPRUTILS_TAG=main` in `hypr-tags.env` to build `hyprutils` from `main`
        - verified full stack build succeeds with all modules `INSTALLED` and `Build Run: SUCCESS`
    - `install-scripts/update-deps.sh` did not include `xdph.sh` in the update sequence
        - `03-Final-Check.sh` reported `xdg-desktop-portal-hyprland` missing when updating
        - dependencies on systems where the portal backend or descriptor was not yet built
        - added `XDPH_SCRIPT` configuration, `is_xdph_installed` check, and automatic
        - execution of `xdph.sh` to `install-scripts/update-deps.sh`
        - verified dry-run and final check succeed without missing portal errors
    - hyprgraphics failed to compile on Debian Trixie (GCC 14 / libstdc++)
        - upstream `hyprgraphics` (v0.8.0) used `result.append_range(data)` in `src/image/Image.cpp`
        - `std::vector::append_range` is a C++23 feature not yet implemented in GCC 14's libstdc++
        - compilation failed with `‘class std::vector<unsigned char>’ has no member named ‘append_range’`
        - added a compatibility shim in `install-scripts/hyprgraphics.sh` to substitute
        - `result.insert(result.end(), data.begin(), data.end())` after checkout
        - unblocks `hyprgraphics` and downstream dependents (`hyprtoolkit`, `hyprland`, `hyprlock`, etc.)
        - verified full stack build passes with `Build Run: SUCCESS` on Debian Trixie
    - hyprgraphics v0.8.0 failed to build due to missing `libgif-dev` dependency
        - upstream `hyprgraphics` v0.8.0 added animated GIF support and introduced
        - `find_package(GIF REQUIRED)` in its `CMakeLists.txt`
        - systems lacking `libgif-dev` failed at CMake configuration
        - added `libgif-dev` to `install-scripts/hyprgraphics.sh` and
        - `install-scripts/00-dependencies.sh`
        - verified full stack build passes with `Build Run: SUCCESS` on Debian Sid
    - hyprtavern failed to build when hyprwire was tested at v0.3.1
        - `HYPRWIRE_TAG` was temporarily set to `v0.3.1` in `hypr-tags.env`, causing `hyprwire`
        - v0.3.1 to be installed to `/usr/local`
        - `hyprtavern` requires newer APIs introduced after v0.3.1 (`bindProtocolAsync`,
        - `setDisconnectHandler`, `setProtocolFilter`, `setNewClientHandler`, and
        - `getPeerCredentials`), failing compilation across multiple source files
        - restored `HYPRWIRE_TAG=main` in `hypr-tags.env` and rebuilt `hyprwire`,
        - `hyprwire-protocols` (`hyprtavern` branch), and `hyprtavern` successfully
        - verified full stack build passes with `Build Run: SUCCESS`
    - hyprlock failed to build against hyprgraphics v0.8.0
        - `hyprgraphics` v0.8.0 added `Hyprgraphics::CImage`, which collides with hyprlock's
        - widget `class CImage` because `src/defines.hpp` imported the whole namespace with
        - `using namespace Hyprgraphics;`, so `Image.cpp` stopped with
        - `reference to 'CImage' is ambiguous` and the `hyprlock` target failed to build
        - the fix is upstream commit `5a8cc099` ("defines: remove using namespace Hyprgraphcs"),
        - which drops the namespace import and fully qualifies the `Hyprgraphics::` types
        - that commit is only on upstream `main`; the newest release (v0.9.7) still clashes,
        - so `hypr-tags.env` now sets `HYPRLOCK_TAG=main` to build a working hyprlock
    - `update-hyprland.sh` removed the Qt style module as a silent side effect of a purge
        - `remove_deb_hypr_packages()` selected packages with the `hypr*`/`libhypr*` globs, so
        - `qml6-module-org-hyprland-style` only disappeared because it depends on the Debian
        - `libhyprlang2`/`libhyprutils13` those globs match: apt dropped it as a reverse
        - dependency and the `Purging Debian Hyprland packages:` line never named it
        - The module is now part of the queried set, so the removal is deliberate and visible
        - in the log, and source mode replaces it through its own hyprland-qt-support build
    - `install-scripts/01-hypr-pkgs.sh` reinstalled the Debian Qt style module on source hosts
        - The optional list installed `qml6-module-org-hyprland-style` unconditionally, so the
        - next `install-scripts/update-deps.sh` run after a source update pulled the Debian
        - package back in - together with the Debian `libhyprlang2`/`libhyprutils13` the source
        - update had just purged - and reported it under `Installed packages` on every run
        - The package now follows the install mode: it is skipped when `HYPR_INSTALL_MODE` is
        - `source` or a source Hyprland is installed under `/usr/local`, where the source-built
        - `hyprland-qt-support` provides the module, and is still installed in Debian package mode
    - `install-scripts/update-deps.sh` aborted its portal check with `has_match: command not found`
        - `is_xdph_installed()` piped `dpkg-query` into `has_match`, but the helper only exists
        - in `Global_functions.sh`, which this orchestrator does not source (the module helpers
        - install an `ERR` trap and create build directories), so the check failed and fell back
        - to the filesystem probes on every run
        - `update-deps.sh` now defines the same `grep -c` helper locally
    - The re2/abseil alignment check forced an uninstallable version and held the package
        - `ensure_re2_absl_consistent()` (`update-hyprland.sh`, `00-dependencies.sh` and
        - `hyprland.sh`) listed available `libabsl-dev` versions with
        - `apt-cache policy … | awk '/^[[:space:]]+[0-9]/{print $1}'`, which matches the priority
        - column (`500 http://…`) rather than a version, so it never found a candidate and
        - always fell back to the runtime package's own version string
        - libabsl-dev and the libabsl<ABI> runtime that libre2-11 links are separate binary
        - packages, so those strings are not interchangeable: forky ships libabsl-dev 20260817
        - while libre2-11 still links libabsl20260526, and `apt-get install
        - libabsl-dev=20260526.0-2+b1` (the runtime's binNMU version) can never install
        - Versions now come from `apt-cache madison` (binary entries only, since madison also
        - lists the `abseil` source package), the check aligns to a libabsl-dev the archive
        - actually offers, and when none matches the runtime's ABI it goes straight to the RE2
        - source build instead of attempting an impossible install
        - The install step also stopped trusting the pipeline status: `sudo apt-get … | tee`
        - returns tee's exit code, and the module scripts do not set `pipefail`, so a failed
        - install took the success branch and ran `apt-mark hold libabsl-dev` on a version
        - that had never been installed, skipping the RE2 fallback entirely
        - It now re-reads the installed version after the install and holds the package only
        - when the version actually changed

- Updated:
    - `refresh-hypr-tags.sh` and `update-hyprland.sh` no longer overwrite non-version pins
        - version-style values (`vX.Y.Z`, or a bare `X.Y` such as wayland-protocols' `1.50`)
        - and keys set to `auto`/`latest` (or unset) are still refreshed to the latest release
        - non-version pins such as `HYPRWIRE_TAG=main`, `HYPRLOCK_TAG=main` and
        - `HYPRWIRE_PROTOCOLS_TAG=hyprtavern` are now left untouched even with
        - `FORCE=1`/`--force-update`, and any newer upstream release is printed separately
        - under "Notice: Update available in pinned releases"
        - `update-hyprland.sh`'s `fetch_latest_tags()` (used by `--fetch-latest` and the
        - automatic refresh during `--install`) shares the same rule and notice

## Nov 2026

- Removed:
    - the unused `install-hyprmod.sh` module from `install-scripts/`
        - The script only piped the upstream `BlueManCZ/hyprmod` remote installer into `sh`,
        - and nothing invoked it: `install.sh`, `update-hyprland.sh` and `dry-run-build.sh`
        - all name their modules explicitly, and no menu, tag, doc or `preset.sh` entry
        - referred to it, so it was dead weight in the module directory
        - Removing it leaves the installed module set unchanged

- Added:
    - design document for building, testing and publishing `.deb` packages
        - new `assets/Build-Deb-Pkgs-Pla.md` describes a per-suite build in a
        - `debian:trixie|forky|sid` container, a clean-container install gate, and
        - publishing to GitHub Releases (`debs-<suite>` rolling tag plus dated tags)
        - documents the full Debian build/runtime dependency sets, package naming,
        - version scheme, suggested repository/artifact layouts, and the planned
        - `update-hyprland.sh --mode prebuilt` consumer
- Fixed:
    - hyprpaper and hyprtavern failures left no usable build log
        - both scripts only sent the install step to `Install-Logs`, so `cmake` configure/build
        - output (where the compiler errors actually appear) was discarded, and a failed
        - hyprtavern run produced no log file at all
        - configure/build now append to an `Install-Logs/install-*_<module>2.log` file anchored to
        - `$PARENT_DIR`, failures print that path and exit non-zero, and the fragile
        - relative `mv "$MLOG"` of an in-source log is gone
    - `update-hyprland.sh` reported FAIL for hyprtoolkit on Debian 13
        - hyprtoolkit v0.7.0's layout elements call `std::optional<Vector2D>::value_or({ 0, 0 })`;
        - a braced-init-list cannot deduce libstdc++ 14's `_Up` template parameter, so
        - `ColumnLayout.cpp` and `RowLayout.cpp` failed to compile with GCC 14 / clang + libstdc++ 14
        - `hyprtoolkit.sh` now spells the type out (`value_or(Vector2D{ 0, 0 })`) as part of its
        - existing source fixes, which run before configure
    - Hyprland v0.57.2 and hyprpaper v0.8.5 failed while generating the hyprpaper protocol
        - both tags vendor `hw-protocols/hyprpaper_core.xml` with the `failed` argument pointing
        - at `hyprpaper_wallpaper_application_error`, an enum the file never declares (it defines
        - `applying_error`), so hyprwayland-scanner/hyprwire-scanner abort with
        - `references unknown enum` and the build stops
        - `hyprland.sh` and `hyprpaper.sh` now rename the reference to `applying_error`, matching
        - the fix already present on upstream main
    - hyprtavern did not compile against hyprwire main
        - hyprwire's scanner now types enum arguments as the generated C++ enums, while hyprtavern
        - still converts them through `uint32_t` (`toWire()`, `sc<uint32_t>`), and GCC rejects the
        - implicit integer->enum conversions in `BusObject.cpp`, `ConnectionPrincipal.cpp`,
        - `KvProtocol.cpp` and the other protocol units
        - `hyprtavern.sh` now passes `-fpermissive` when compiling with GCC, and merges it with the
        - existing `append_range` shim instead of overwriting `CMAKE_CXX_FLAGS`
    - `zsh_pokemon.sh`, `hyprsysteminfo.sh` and `gtk_themes.sh` lost their log writes after entering a source tree
        - `LOG` was relative to the repo root, but each of these scripts `cd`s into a source or build directory before writing it
        - The redirect then failed and `set -e` aborted the module: the `.zshrc` lines were never written, `hyprsysteminfo` stopped when `xxd` was missing, and the murrine fallback in `gtk_themes.sh` always returned 1
        - `LOG` is now anchored to `$PARENT_DIR/Install-Logs`
    - `update-hyprland.sh` exited silently right after the libinput version check
        - `ensure_re2_absl_consistent()` ended `apt-cache depends` early with
        - `awk '{print $2; exit}'`, so apt-cache died of SIGPIPE (exit 141) and
        - `set -o pipefail` aborted the run; a warm page cache usually wins that
        - race, which is why re-running the script appeared to fix it
        - The pipeline now drains apt-cache's output (`&& !found {print $2; found=1}`)
        - and tolerates its exit status (`|| true`); the same fix was applied in
        - `install.sh`, `install-scripts/hyprland.sh` and `00-dependencies.sh`
    - A `set -e` abort gave no clue about which command failed
        - `update-hyprland.sh` and `install-scripts/Global_functions.sh` (sourced by
        - every module script) now install an `ERR` trap that names the failing
        - command, its `file:line` and the function it ran in, and appends the same
        - to the run log
    - Module topic headers printed a literal `\n` instead of a blank line
        - `update-hyprland.sh` and `dry-run-build.sh` used `echo "\n=== <module> ==="`
        - bash's builtin `echo` only expands `\n` when given `-e`, so the two characters
        - `\` and `n` were written to the console and to `Install-Logs/update-hypr-*.log`
        - Both now use `printf '\n=== %s ===\n' "$mod"` (and the `(DRY RUN)` variant)
    - Log lines carried a literal `ESC(B` (`^[(B`) after the `[ERROR]` prefix
        - The colour variables in `install.sh`, `auto-install.sh`, `uninstall.sh` and
        - `install-scripts/Global_functions.sh` ended with `tput sgr0`, which emits a
        - charset switch (`ESC(B`) before the real reset (`ESC[m`). A terminal hides it,
        - but every log file and captured pipe printed it
        - They now use a single `\e[0m` reset and only emit escapes when stdout is a
        - terminal (`NO_COLOR` and `TERM=dumb` also disable them), so logs stay plain
        - `tput civis`/`tput cnorm` failures in the spinner no longer abort the run
    - A failed `clear` could abort `install-scripts/dotfiles.sh`
        - Module scripts inherit `set -e` from `Global_functions.sh`, and `clear`
        - exits 1 when `TERM` is unknown, so the module died (ERR trap reporting it)
        - right after a successful dots download
        - `dotfiles.sh`, `install.sh` and `uninstall.sh` now call
        - `clear 2>/dev/null || true`, matching the guarded `tput` calls
    - `dpkg -l | grep -q …` could kill `dpkg` with SIGPIPE (exit 141)
        - `grep -q` exits at the first match while `dpkg -l` is still writing, so any
        - caller running under `set -o pipefail` aborted
        - Package checks in 15 scripts now pipe into `has_match` (`grep -c`), which
        - drains the input and returns the same 0/1 status; `lspci … | head -n2` and
        - `find … | head -n 1` use draining consumers too
    - `install-scripts/hyprwayland-scanner.sh` asked for a package that does not exist
        - Its `scan_depend` listed `wayland`, which `apt-cache policy` cannot resolve, so
        - every run printed `[ERROR] wayland failed to install` before building anyway
        - The dependency is `libwayland-dev`
    - `DRY_RUN=1` still reached apt through the Global_functions helpers
        - `install_package`, `re_install_package` and `build_dep` now log
        - `DRY RUN: skipping …` and return 0, so a compile-only run never installs or
        - reinstalls a package; previously a module dry run could touch the apt database
    - `dry-run-build.sh` referenced the removed `hyprland-qtutils` module
        - The default stack now lists `hyprland-guiutils`, detected via the
        - `/usr/local/bin/hyprland-dialog` it installs, instead of reporting it missing
    - `update-deps.sh` ignored NetworkManager problems
        - The missing-package parser dropped multi-word log entries, and a missing
        - NetworkManager was only a note; it now reports `NETWORK-MANAGER: FAILED` with
        - the fix commands and exits 1, because Hyprland cannot reach the network without it
    - `update-deps.sh` only failed for NetworkManager
        - Any item the final check reports missing now fails the run: the full list is
        - printed with a pointer to the installer, and the NetworkManager guidance still
        - comes first when that is the entry
    - `HYPRLAND_QTUTILS_TAG` outlived the module it tracked
        - Upstream `hyprland-qtutils` became `hyprland-guiutils`, but the tag stayed in
        - `hypr-tags.env`, the default-tags block, the `--set` mapping and the repo map of
        - `update-hyprland.sh`/`refresh-hypr-tags.sh`, plus the tag examples in both
        - `Debian-Hyprland-Install-Upgrade*.md` guides; removed from all of them
    - `update-deps.sh` counted the final check's success line as a missing package
        - A clean check logs a single `[OK] GREAT! …` line, and every unprefixed log
        - line was treated as a missing entry, so a healthy run failed and listed that
        - success message as the missing package
        - `[OK]`/`[NOTE]`/`[INFO]`-prefixed lines are now ignored, so neither the success
        - line nor the trailing timestamp note can inflate the count
    - `update-hyprland.sh` tripped two shellcheck findings
        - Both tag-export loops used `export "$_k"`, which exports a variable's *name*
        - rather than its value (SC2163); they now use `export "${_k?}"`, which behaves
        - the same but fails loudly on an empty key
        - `ensure_trixie_backports_repo()` also carried an unused `local desired=…` that
        - duplicated the line its heredoc already writes (SC2034); the script now passes
        - `shellcheck -S warning` with no findings

- Updated:
    - `HYPRTOOLKIT_TAG` pin survives refreshes, and hyprwire stays on `main` on purpose
        - `refresh-hypr-tags.sh` forced `HYPRWIRE_TAG=main` unconditionally and
        - `update-hyprland.sh --fetch-latest` forced both hyprwire and hyprtoolkit back to
        - `main`, so a pinned hyprtoolkit tag was silently discarded on every refresh
        - Both forced overrides are gone, hyprwire is now in both repo maps, and
        - `HYPRTOOLKIT_TAG=v0.7.0` is kept (verified with hyprpaper and Hyprland builds)
        - hyprwire is deliberately left at `main`: v0.3.1 is the newest release but lacks
        - `setNewClientHandler`, `bindProtocolAsync`, `setDisconnectHandler` and
        - `setProtocolFilter`, so pinning it fails the hyprtavern build (tested)
    - Refreshed `hypr-tags.env` to the latest upstream tags
        - Hyprland v0.57.2

- Added:
    - `qalculate-gtk` is a required package instead of an optional extra
        - The `SUPER ALT C` keybind now opens the Qalculate! window (class
        - `qalculate`) instead of the `RofiCalc.sh` prompt backed by `qalc`
        - `00-dependencies.sh` installs it, `03-Final-Check.sh` verifies it, and
        - `update-deps.sh` installs it when a partial or older run left it out
        - A missing calculator now fails the run instead of leaving a dead keybind
    - `update-hyprland.sh --self-check`
        - Scans the repo scripts for `| awk … exit` pipelines that can kill their
        - producer, proves the detector works with a negative control, then runs
        - every live `apt-cache | awk` pipeline 15 times
    - `dry-run-build.sh` runs that self-check first and prints
        - `Pipeline self-check: PASS|SKIP` in its summary; `--no-self-check` skips it
    - The self-check now covers early-exit consumers beyond `awk … exit`
        - It also scans `head`, `grep -q` and `grep -m1` pipelines fed by streaming
        - commands (`apt-cache`, `dpkg -l`, `find`, `git ls-remote`, …)
        - Adds a second negative control for the `head` shape and probes the
        - `dpkg -l | grep -c` pipeline the package checks rely on
        - Also fails on `clear`/`tput` calls with no `|| true` guard, with a
        - synthetic negative control, so a new bare call cannot land unnoticed
    - `install-scripts/03-Final-Check.sh` verifies NetworkManager and the portal stack
        - Fails when the `network-manager` service is missing, not enabled or not active
        - (the systemd probes are skipped where `/run/systemd/system` is absent, so
        - chroots and containers still pass), when `xdg-desktop-portal` or
        - `xdg-desktop-portal-gtk` is missing, or when no XDPH install ships the
        - `hyprland.portal` descriptor — a source build without it breaks screen sharing
        - Accepts a Debian package or a source build under `/usr/lib` or `/usr/local/lib`,
        - and audits seven core runtime tools (grim, slurp, swappy, brightnessctl,
        - pavucontrol, polkit-kde-agent-1, xdg-utils)
    - `install-scripts/00-dependencies.sh` installs the `network-manager` daemon
        - The GNOME applet (`network-manager-gnome`) stays optional, as documented in
        - `README.md`, because restarting NetworkManager mid-install drops connectivity
    - Documented that `qml6-module-org-hyprland-style` is required, not leftover
        - `README.md` now states that the package ships the `org.hyprland.style` QML
        - module the dotfiles load via `QT_QUICK_CONTROLS_STYLE`, and that it is a
        - separate package rather than a `hyprland-guiutils` dependency, so a future
        - package cleanup cannot drop it by mistake
    - `install-scripts/03-Final-Check.sh` now verifies `qml6-module-org-hyprland-style`
        - The package is a separate requirement, not a `hyprland-guiutils` dependency, so
        - a missing module is reported by name at install time instead of surfacing later
        - as unthemed Qt dialogs
    - The Qt style module check now tests loadability, not just the dpkg entry
        - The package is file-only, so `03-Final-Check.sh` requires a `qmldir` manifest
        - and at least one `.qml` file under `org/hyprland/style` - the layout that
        - `QT_QUICK_CONTROLS_STYLE=org.hyprland.style` actually resolves
        - A removed or half-copied module now fails the check instead of passing because
        - dpkg still lists the package
    - The final check flags the obsolete `hyprland-qtutils` dummy package
        - `hyprland-guiutils` Breaks/Replaces it, so finding it installed means the
        - rename never completed and `hyprland-dialog` is missing underneath
    - Audited the checked packages for other installed-but-unusable entries
        - `imagemagick` ships no binary itself (it is a metapackage), and the polkit agent
        - and both portal backends install into `libexec`, so a dpkg hit proved nothing
        - They now need `magick`/`convert` or their libexec backend to exist; the GL
        - `-dev` entries were already content-checked via `/usr/include/GL/gl.h`, and the
        - QML style module through its loadability test
    - Both install/upgrade guides explain why the module must stay
        - `Debian-Hyprland-Install-Upgrade.md` and its Spanish translation gained a
        - "keep this package" note in the Debian package-mode section

## Oct 2026

- Fixed:
    - Hyprland v0.57 failed to build: `libcanberra` was not found
        - v0.57 adds a libcanberra bell backend (`src/bell/impl/Canberra.cpp`) and
        - requires the `libcanberra` pkg-config module (`CMakeLists.txt:289`)
        - Only that module was missing, so CMake configure aborted before compiling
        - Added `libcanberra-dev` to the `hyprland_dep` array in `00-dependencies.sh`
        - Added `libcanberra` to `REQUIRED_PKGCONFIG_MODULES` in `hyprland.sh`, so the
        - module verifies (and installs) the dev package before configure instead of
        - stopping with a raw `Package 'libcanberra' not found` error
    - Hyprland v0.57.0 failed to build on trixie: C++26 standard-library APIs
        - `src/ipc/s1/S1.cpp` calls `std::string::subview` and `src/keybinds/Key.cpp`
        - calls the C++26 member `std::variant::visit` (P2637R3, `__cpp_lib_variant`
        - `>= 202306L`). Neither is a typo: v0.57 sets `CMAKE_CXX_STANDARD 26` itself
        - trixie ships GCC 14 / libstdc++ 14, which has neither API, so clang (the
        - compiler `hyprland.sh` prefers) failed with
        - `no member named 'subview' in 'std::basic_string<char>'` and
        - `no member named 'visit' in 'std::variant<...>'`
        - forky/sid default to GCC 16 / libstdc++ 16 and build v0.57 unmodified;
        - libstdc++ 15 provides the member `visit` but still has no `subview`
        - Added `assets/0003-fix-hyprland-s1-subview.patch` (`subview` -> `substr`) and
        - `assets/0004-fix-hyprland-key-visit.patch` (`ev.visit(...)` ->
        - `std::visit(..., ev)`); both are applied to the pristine clone before
        - configure and skipped when they no longer apply
        - `hyprland.sh` no longer passes `-DCMAKE_CXX_STANDARD=23`, which Hyprland's own
        - `set(CMAKE_CXX_STANDARD 26)` overrode and which wrongly implied a C++23 build
    - Redundant `-DCMAKE_CXX_STANDARD=23` removed from `hyprpaper.sh`, `hyprwire.sh`,
        - `hyprtavern.sh` and `hyprpwcenter.sh`
        - every upstream `CMakeLists.txt` sets `CMAKE_CXX_STANDARD 23` itself, which
        - shadows the cache value, so the flag never had any effect
    - Addded binary check for waybar
        - Earlier source builds were not ABI compatible
        - Causing waybar to crash
    - Source builds failing with `cannot find -lhyprutils` / `-lhyprlang` / `-laquamarine` / `-lhyprgraphics`
        - Switching to Debian package mode deleted the source libraries from `/usr/local/lib`
        - but left their pkg-config `.pc` files behind
        - `/usr/local/lib/pkgconfig` is on pkg-config's *default* search path, so CMake
        - configure succeeded and only the link step failed
        - `remove_source_hyprland_artifacts` (`install.sh`) and `remove_source_hypr_artifacts`
        - (`update-hyprland.sh`) now remove the matching `.pc` files together with the libraries
    - `hyprland.sh` reported a false PASS when the build or install failed
        - `run_logged_command` read `$?` after an `if`, losing the real exit code
        - (logged as `[ERROR] Hyprland CMake build failed (exit 0)`)
        - The `cmake --install` step was piped into `tee`, masking failures and still
        - printing "installed successfully"
        - Version-header extraction could abort the module under `set -e`
        - Removed the dead `BUILD_HYPRCTL` / `INSTALL_HYPRCTL` flags; upstream defines no
        - such options and `hyprctl` / `hyprpm` are always built and required
    - `hyprgraphics.sh` required the non-existent Debian package `libmagic`
        - `libmagic` is not a package in trixie, forky or sid; the `file` source builds
        - `libmagic-dev`, `libmagic-mgc` and the t64 runtime `libmagic1t64` (`libmagic1`
        - stops at bookworm), so the old name could never install on a supported suite
        - Corrected to `libmagic-dev`, matching `00-dependencies.sh`, `hyprlock.sh` and
        - `hyprpaper.sh`, which already used it
        - The dependency is now verified with `dpkg-query` instead of `$?` (which only
        - ever inspected `tee`), and an unavailable package is reported as
        - "not available for suite <suite>" instead of "failed to install"
    - `hyprcursor.sh` ignored `--dry-run` and installed anyway
    - `hyprsysteminfo.sh` emitted `grep: src/CMakeLists.txt: No such file or directory`
- Added:
    - Verified `lua5.4` and `hyprland-guiutils` dependencies
    - Added `lua5.4` package check and `luac` / `hyprland-dialog` binary checks to `03-Final-Check.sh`
    - `install-scripts/pkgconfig-preflight.sh`
        - Detects (and with `--prune` removes) pkg-config metadata in `/usr/local` whose
        - libraries are missing, so the "configure passes, link fails" trap is reported early
        - Wired into `install.sh` (prune before the source build), `update-hyprland.sh`
        - (prune on install, report on dry-run) and `dry-run-build.sh` (report only)
        - `dry-run-build.sh` now warns when the core Hypr libraries are not installed,
        - because a dry run compiles only and cannot bootstrap them
- Updated:
    - `HYPRTOOLKIT_TAG` pinned to `v0.6.0` instead of tracking `main`
        - `refresh-hypr-tags.sh` no longer forces `HYPRTOOLKIT_TAG=main`, which silently
        - discarded the pin on every refresh; only `HYPRWIRE_TAG` is still forced to
        - `main`, because hyprwire publishes no release tags
        - The default tag template written by `refresh-hypr-tags.sh` now seeds `v0.6.0`

## Sep 2026

- Fixed:
    - Build issues with hyprland-protocols
    - Build complete
    - Resolved hyprtoolkit build issues
- Updated banner date to just `Hyprland Installer`
- Updated `quickshell` to v0.3.1
    - No longer builds from source
    - Added version check
- Removed:
    - quickshell and Hyprland Desktop portal from menu
        - now installed by default
- Added:
    - Dependency check for `flock` part of `utils-linux`

## Aug 2026

- Added:
    - `install-scripts/nwg-dock-hyprland.sh`
        - Builds hyprland doc from source
    - `install-scripts/nwg-dock-hyprland.sh`
        - Builds from source, there is no deb package

- Updated:
    - Hyprpolkitagent was pinned to v0.1.3, older QT release
        - Now pointing to hyprtolkit v0.2.0+
    - Changed banner from Oct 2025 to just "Hyprland installer"
    - Due to LUA compatibility waybar builds from source
    - `install.sh` and `update-hyprland.sh` scripts default build from source

- Fixed:
    - Restored `debs` directory I removed by mistake
    - Set install from Hyprland source as default
        - You have manually change to Debian Hyprland pkgs
            - Debian Hyprland pkgs are older versions of Hyprland
    - Missing dependencies for `awww`
    - SDDM theme is now preserved from repo
        - In future just need update repo to change default SDDM background
    - Build issues for HL v0.56.2
    - Duplicate trixie-backports warning errors
    - Build errors for waybar
    - Build errors for rofi

## Jul 2026

- Updated:
    - `install.sh` and `update-hyprland.sh`
        - Now builds Hyprland v0.56.1
- waybar now builds from source
    - Needed for LUA compatibility
    - `update-deps.sh` now calls `waybar.sh` if the source version isn't installed

- Fixed:
    - `rofi-wayland.sh` wasn't getting called
    - `swww.sh` could fail silently and not install
    - Final check was looking for `swww` not `awww`
    - `--package-cleanup` flag prompted to install deb pkgs instead
        - Which is not correct behavior
    - `dry-run` caused errors
    - `swww` doesn't build anymore
        - Replaced `swww` with `awww`
        - `swww.sh` script now builds `awww` `awww-daemon`
        - Removes `swww`
        - `update-hyprland.sh` build issue
        - patched hyprland to build v0.56
- Added:
    - `hyprpaper` added to package deps
    - Option to build from source or debian pkgs
        - Currently Trixie is v0.55.2 from trixie-backports
        - Testing+ is v0.55.4
    - Quickshell v0.3.0 debian package
        - Not wired in yet still testing
    - `--source` and `--deb-pkg` flags to bypass propmpt
- Updated:
    - HOWTO guides to include all the new flags / options
    - Aquamarine - v13.0
    - XDPH - v1.4.0
    - hyprutils - v14.0
    - hyprsunset - v0.4.0

## Jun 2026

- Fixed:
    - Build issue with `hypertookkit`
        - `install.sh` script
        - Was failing on `trixie` due to issues handling `triie-backports` repo
        - `install.sh` wasn't showing CLI options with `-h/--help`
    - Verified `update.sh` follows this fix and added more defensive code

- Updated:
- Hyprland v0.55.4
- Aquamarine v12.1
- Wayland Protocols v1.49
- Wayland Scanner v1.25
    - Re-ordered build sequence to build Wayland scanner before Wayland Protocols\
- Issue with QT variables that prevented apps like KDENLINE from running
    - Added qml6-module-org-hyprland-style to Debian package-mode optional install list.
    - Added it to purge list used when removing Debian Hyprland packages.
    - update-hyprland.sh
    - Added qml6-module-org-hyprland-style to Debian package-mode optional install list.
    - Added it to package cleanup/purge list.
    - install-scripts/02-pre-cleanup.sh
    - Added qml6-module-org-hyprland-style to uninstall list.
    - For trixie if pkg not found check `trixie-backports`
    - Run: `install-scripts/update-deps.sh`

## Added:

- `install.sh` and `update-hyprland.sh` have menus
    - They now check
        - debian pkg version of hyprland
        - local repo version, defined in `hypr-tags.env` file
        - Checks hyprland Github for most current version
    - You then can select which you wish to install or upgrade to
    - Currently `trixie` and `forky` are at v55.2
    - `SID` is at v55.4

## May 2026

### Added:

- Installer for `yazi` and my `yazi` cfg files
    - Wired in the `yazi` installer into install and check process
    - Updated to new repo with debian/ubuntu specific versions
    - Also check for static binaries in `/usr/local/bin` and removes them
- New depdencies to fix build errors in `Trixie`
- Debian version package awareness to ``00-depdencies.sh`
    - Stops failed install errors as I tried to install all versions of some pkgs
    - This framework will allow future pkg issues to be quickly resolved
- `install-scripts/update-deps.sh`
    - Updates packages w/o having to re-install everything
    - Needed for LUA migration
- Missing depdendencies for Hyprland v0.55.0
- New dependencies for LUA
- `socat` for `Tak0 scripts`

### Fixed:

- Not all scripts used `#!/usr/bin/env bash`
- Some scritps not executable
- LUA pkg name in trixie, fixinng installation failure errors
- hardcode username is `hyprtoolkit`
- Fixed compile issue `hyprtoolkit`
- `auto-install.sh`
    - The script would got a git pull if Distro-Hyprland directory exsited
    - If user started with JakooLit installer it would not get updated code
    - Changed to remove `Distro-Hyprland` and do fresh git clone

- Updated:
    - Hyprland build to v0.55.2
    - `hyprpicker`

## 29 April 2026

- Ported fix for hyprsysteminfo from `lua-cfg-test` branch
    - The `#embed` polyfill:
    - Added the fallback script that checks for missing `#embed`
    - support on older toolchains and uses xxd + awk to convert the hyprlandlogo.svg
    - to an inline bytes header (hyprlandlogo.bytes.inc).
    - C++ standard library linkage (extern "C"): Added the perl snippet to wrap
    - `#include <pci/pci.h>` with `extern "C"` in `SystemInfo.cpp` so it links correctly.
    - PCI dependencies and linker flags: Added `libpci-dev` to the install check loop
    - (re_install_package) and injected `-lpci` linker flags across the CMake configuration.
- Downloaded `libasl-dev`
    - Causes ABI version mismatch build failure
    - `apt-mark hold` set also
- Also set whiptail to dark contrasting colors
    - Previous version often left menu unreadable
    - Will do same for the other installers
- Fixed some scripts changing ownership of files/directories
- Fixed build script for `hyprsysteminfo`
    - Needed `qt6 WaylandClientPrivate`
- Fixed build script for `hyprsysteminfo`
    - Needed `qt6 WaylandClientPrivate`
- Fixed bad substitusion in `install.sh` script
- Fixed `install-ags.sh`
    - Debian Trixie has old version of `tsc`
    - Removed it from apt depdendencies added it with `npm`
- Fixed preflight depdendencies check during install
    - It was called before the pkgs were installed
- Fixed long standing bug in fastfetch copy
    - The `install.sh` script was overwritting `config.jsonc`
- Updated:
    - Install script to support `deb822` format
    - Documentation and screen prompts to reflect this change
- Update `hyprlock` to `v0.9.5`
- Fixed issues install with debian packages
    - Fixed several "failed to install package" errors
- Fixed polkit issues
    - Added missing QT kvantum packages
    - This prevented the escalation dialog from running

    ```bash
      sudo apt install libqt5quick5 libqt5qml5 qt6-declarative-dev
    ```

- Improved: Error handling in the `install.sh` script
    - Thank you `@moukhtar22` for finding this and filing an issue
- Removed invalid QT packages
    - Thank you `@moukhtar22` for finding this and filing an issue
- Fixed `ags.sh` script
    - Failed to build
- Fixed library conflict when using debian pkgs after building from source
    - Updated script to remove them
- Fixed refresh tags script
- Updated `hyprutils`
- Added `hyprshutdown`
    - Need to implement in HL dots it more gracefully terminals apps
- Added menu option to build from source (recommended) or debian pkgs
    - Currently Debian has HL v0.54.3 no iden when/if they will update it
    - Source builds can keep up to date
    - You can switch from debian package to source and vice-versa with `install.sh` script
- Fixed `ags.sh` install script
- Added option to build Hyprland from deb packages
    - Faster install
    - Potentially more stable
    - Won't be updated as often
    - `update-hyprland.sh` can switch between source and pkgs
- Updated output format of the output of `update-hyprland.sh`
- Fixed wallpaper issue
- Switching to Hyprland package build left behind source built binaries
    - Caused hyprland to crash at startup with missing library
- Fixed `refresh-tags.sh`
    - Wasn't updating properly
    - Added fallback to `git ls-remote`
        - For 403/404 errors
        - Also fixed repeating 403/404 errors
        - Added option for GitHub token to avoid rate limits
    - Added `wayland-protocols` to hyprland tags
        - It wasn't getting updated and was three revs behind
- Fixed `refresh-tags.sh`
    - Wasn't updating properly
    - Added fallback to `git ls-remote`
        - For 403/404 errors
        - Also fixed repeating 403/404 errors
        - Added option for GitHub token to avoid rate limits
    - Added `wayland-protocols` to hyprland tags
        - It wasn't getting updated and was three revs behind

## 29 March 2026

- Major refactor of Hyprland build process
    - Thanks to `@Bombatomica64`
        - Updates the Debian Hyprland stack installer scripts to better support Hyprland v0.54+
        - Changes:
            - Add orphaned-file cleanup with preview + confirmation and
            - Introduce a `--clean` flag in `update-hyprland.sh`.
            - Standardize multiple module install prefixes to `/usr/local` (`CMake` + `Meson`).
            - Add `Clang 21` installation via `LLVM` APT repo (signed-by keyring)
            - Set prference to `clang-21` in the Hyprland build.

## 27 March 2026

- Fixed issues with policy kit
    - Which prevented permission esclation
    - Added `mate polkit` as backup
    - Added `gnome-polkit` as primary
        - Found corner cases where it otherwise failed
    - Added missing `kvantum` packages breaking `kde polkit`
- Updated Hyprland tags
    - Hyprland v0.54.3

## 12 March 2026

- Added `ldconfig path detection` in `00-dependencies.sh` to avoid false libGL cache failures when /usr/sbin isn’t in PATH
- Updated `update-hyprland.sh` to include `hyprcursor` in default module order and Hyprland prerequisite checks (ensures it builds before Hyprland)
- Added `hyprcurso`r to the default dry-run stack in `dry-run-build.sh`
- Modified `hyprshutdown` to fetch its bundled Glaze version to avoid system Glaze API mismatches

## 06 March 2026

- Updated build tags to Hyprland v0.54.2
- Added presence and version check for rofi
    - To prevent removal and re-install when rofi was built from source

## 03 March 2026

- Updated build tags to Hyprland v0.54.1

## 28 February 2026

- Added colored status results when buildng Hyprland
- Added additional checks in `00-depdendencies.sh`
    - Recent custom debian distro had mixed testing/forky repos
    - Caused issues building Hyprland b/c of QT/OpenGL libs and missing headers
    - If checks find issues preventing build completion, the script will exit
    - It will display an error and suggested course of action

## 27 February 2026

- Fixed `update-hyprland` script to properly build Hyprland v0.54

## 21 February 2026

- Enhanced Hyprland debian package cleanup in `install.sh`
    - Some Hyprland packages weren't getting removed
- Added `--pacakge-cleanup` option to `update-hyprland.sh`
    - Source building is the supported method because:
        - deb packages could be removed from testing/unstable at anytime w/o notice
        - The packages might not updated for some time
        - Not currently available for debian 13 stable branch
- Updated documentation

## 13 February 2026

- Updated Discord Link
- Removed JakooLit ko-fi, wallet, etc
- Removed stargazer star graph
- Updated `uninstall.sh` to remove compiled pkgs as well as deb pkgs
- Updated hyprwire to v0.3.0

## 11 February 2026

- Moved hyprland dependencies to 00-dependencies script
- Added additional check for build tools before starting compile

## 10 February 2026

### To get ready for next major Hyprland Update

- Added/Updated:
    - `hyprsunset`
    - `hyprsysteminfo`
    - `hyprlock`
    - `hypridle`
    - `hyprshutdown`
    - `hyprpicker`
    - `hyprpwcemter`
    - `hyprtavern`
    - `hyprwire`
    - `hyprwire-protocols`
    - `hyprlauncher`
    - `hyprpaper`

- Fixed build issues for `trixie`. `testing` and `unstable`
- Added additional required pacakges to install script
- Fixed duplicates in `apt` sources
- Enable `deb-src` if not already enabled
- Added fallback for `gtk2-engines-murrine`

## 07 February 2026

- Improved `nvidia.sh` script
    - Checks for current kernel headers
    - Improved menu with help
    - `install.sh` checks for deb source and non-free repos
- Improved `install.sh`
    - Removed installing pkgs then build from source later
    - Removed `wayland-protocol` pkg install since we build from source
    - Removed forced re-install of imagick
        - Not sure why that was there but added --force-reinstall flag in case
- Updated `rofi` to v2.00
    - Supports X11 and Wayland
- Added path and version checks:
    - wallust
    - swww
        - Both were compiled on every run of `install.sh`
- Removed XDG Hyprland portal from insall menu, it's installed by default
- Added `-tty` fallback menu to `install.sh` to bypass whiptail
- Added `-h/--help` to `install.sh`
- Fixed `wezterm` crashing in Hyprland.
    - The meson build script was missing two library paths
    - Causing wezterm to panic on startup
- Made open source driver for NVIDIA the default option
    - Open source is required for current gen cards
    - It works better than propriertary
        - Lowers CPU overhead with GSP enhancements
- Improved messaging in the script and in `HOWTO-Install-NVIDIA-Drivers-in-Debian.md` doc
- Created Spanish translation of `HOWTO-Install-NVIDIA-Drivers-in-Debian.es.md`

## 05 February 2026

- Updated `nvidia.sh`
    - Options to install:
        - Debian drivers (older NVIDIA GPUs)
        - For more recent NVIDIA GPUs
            - NVIDIA propriertary drivers
            - NVIDIA open drivers
                - You can switch between them later
    - Read `HOWTO-Install-NVIDIA-Drivers-in-Debian.md`

## 04 February 2026

- Updated Hyprland to current revision
    - AQUAMARINE_TAG=v0.10.0
    - HYPRGRAPHICS_TAG=v0.5.0
    - HYPRLAND_GUIUTILS_TAG=v0.2.1
    - HYPRLAND_PROTOCOLS_TAG=v0.7.0
    - HYPRLAND_QT_SUPPORT_TAG=v0.1.0
    - HYPRLAND_QTUTILS_TAG=v0.1.5
    - HYPRLAND_TAG=v0.53.3
    - HYPRLANG_TAG=v0.6.8
    - HYPRTOOLKIT_TAG=v0.5.3
    - HYPRUTILS_TAG=v0.11.0
    - HYPRWAYLAND_SCANNER_TAG=v0.4.5
    - HYPRWIRE_TAG=v0.3.0
    - WAYLAND_PROTOCOLS_TAG=1.46
- Updated `uninstall.sh` to remove source built binaries
- Fixed build issues with Debian Trixie
- Fixed installation path handling
- Removed old code related to debian packages for Hyprland

## 27 January 2026

### Fixed build issue with Debian stable (trixie)

- All references to `Nix::`, `Nix.hpp`, `Nix.cpp`, `--no-nixgl`, and `nixGL` in the built Hyprland sources are removed via assets/0002-start-hyprland-no-nixgl.patch.
- The patch:
    - Drops the Nix include and logic from `start/src/core/Instance.cpp`, `start/src/core/State.hpp`, and `start/src/main.cpp`.
    - Removes the `--no-nixgl` flag and the Nix environment checks.
    - Now `start-hyprland` starts `Hyprland` directly, with no `nixGL` wrapper or Nix environment inspection.

## 24 January 2026

- Updated Hyprland version to v0.53.3
- Fixes `hyprpm` issues
- All other packages remain at the same version

## 23 January 2026

- New layout for building Hyprland Source
    - The `build` directory will hold the source and compiler output
    - Now you can just remove the build directory after install
- Updated the default Hyprland version to `v0.53.2`
- Updated the documentation on the new directory layout
- Fixed issue of Fastfetch reading old hyprland version file

## 21 January 2026

### Important Note for Debian `Trixie` users.

- If you later upgrade Debian to `Forky` or `SID` you **MUST** recompile Hyprland!!
    - Run `update-hyprland --install --with-deps`
    - Reboot after
    - Failure to do so will prevent Hyprland from starting
    - You will be returned to the login manager

## 15 January 2026

- Updated README
    - Added not about not supporting `Kali` Linux
    - Update info on NVIDIA GPUs
    - Cleaning up some formatting

## 02 January 2026

### > Note: Support for Hyprland v0.53.2 is now available for Debian Stable (Trixie)

### > At this time it should be considered BETA, not for production use

### > Testing with NVIDIA has not yet been done

### > Only Intel, AMD, and in VMs

- Updated:
    - Default Hyprland stack versions now target 0.53.2 (see `hypr-tags.env`)
    - Added trixie compatibility mode flags:
        - `--build-trixie` / `--no-trixie` (auto-detected on Debian 13)
    - Added `--force-update` to refresh pinned package versions
    - `update-hyprland.sh` added `-/--help`
    - Documentation for updating hyprland
- Added:
    - Version refresh improvements for `refresh-hypr-tags.sh` (accepts `--get-latest`, retries transient GitHub errors)
- Fixed:
    - `--force-update` implies `--fetch-latest`

## 10 December 2025

- Updated:
    - Hyprland Build to v0.52.2
    - Thanks entirely to @sdegler
- Fixed:
    - `qt5-style-kvantum-themes` failed to install
        - Wrong package name it's `qt-style-kvantume-themes`
    - `libdisplay-info2` failed to install
        - New package name: `libdisplay-info3`

## 10 October 2025

### Hyprland 0.51.x install support

-     Hyprland builds 0.51.x from source
-     Added documentation for upgrading from 0.49/0.50.x to 0.51.1.

### New scripts and modules

    - update-hyprland.sh: Manage the Hyprland stack with:
      - --install / --dry-run build modes
      - --only and --skip for selective components
      - --with-deps to (re)install build deps
      - --set {KEY=TAG} and --restore tag backup support
      - --fetch-latest to pull latest GitHub release tags
      - --via-helper to delegate summary-only dry-runs
    - dry-run-build.sh: Compile-only helper with summary output
    - install-scripts/wayland-protocols-src.sh: Build wayland-protocols from
      source (>= 1.45) to satisfy Hyprland 0.51.x requirements

### Core features

    - Centralized tag management via hypr-tags.env; tags exported to all
      modules. Environment overrides remain first priority.
    - Automatic dependency ordering for Hyprland 0.51.x:
      wayland-protocols-src → hyprland-protocols → hyprutils → hyprlang →
      aquamarine → hyprland
    - Optional auto-fetch of latest tags on install runs that include
      hyprland (can be disabled via --no-fetch)
    - Selective updates for targeted components and skip lists
    - Dry-run mode to validate builds without installing

### Installer integration

    - install.sh reads hypr-tags.env and optionally refreshes tags.
    - Ensures wayland-protocols-src is built before Hyprland.
    - Maintains proper sequencing for the Hyprland dependencies.

### Docs

    - Debian-Hyprland-Install-Upgrade.md and .es.md:
      - Add explicit section: Upgrade 0.49/0.50.x → 0.51.1
      - Recommend: `./update-hyprland.sh --install --only hyprland`
      - Provide optional `--with-deps` and `--dry-run` flows
    - Full install via install.sh is not required for this
      upgrade unless optional modules need refresh

### Usage highlights

    - Pin and upgrade to 0.51.1:
      ./update-hyprland.sh --set HYPRLAND=v0.51.1
      ./update-hyprland.sh --install --only hyprland
    - Optional:
      ./update-hyprland.sh --with-deps --install --only hyprland
      ./update-hyprland.sh --dry-run --only hyprland

### Notes

    - Target OS remains Debian Trixie/Testing/SID
    - Run as sudo-capable user (not root)
    - Ensure deb-src entries are enabled.

## 22 July 2025

- Updated sddm theme and script to work with the updated simple_sddm_2 theme
- Manual building process

## 21 June 2025

- Added a warning message that support is now very limited

## 08 June 2025

- updated SDDM theme.

## 20 March 2025

- added findutils as dependencies

## 11 March 2025

- Added uninstall script
- forked AGS v1 into JakooLit repo. This is just incase Aylur decide to take down v1

## 10 March 2025

- Dropped pyprland in favor of hyprland built in tool for a drop down like terminal and Desktop magnifier

## 06 March 2025

- Switched to whiptail version for Y & N questions
- switched eza to lsd

## 23 Feb 2025

- added Victor Mono Font for proper hyprlock font rendering for Dots v2.3.12
- added Fantasque Sans Mono Nerd for Kitty

## 22 Feb 2025

- replaced eog with loupe
- changed url for installing oh-my-zsh to get wider coverage. Some countries are blocking github raw url's

## 18 Feb 2025

- Change default zsh theme to adnosterzak
- pokemon coloscript integrated with fastfetch when opted with pokemon to add some bling
- additional external oh-my-zsh theme

## 06 Feb 2025

- added semi-unattended function.
- move all the initial questions at the beginning

## 04 Feb 2025

- Re-coded for better visibility
- Offered a new SDDM theme.
- script will automatically detect if you have nvidia but script still offer if you want to set up for user

## 30 Jan 2025

- AGS (aylur's GTK shell) v1 for desktop overview is now optional

## 12 Jan 2025

- switch to final version of aylurs-gtk-shell-v1

## 01 Jan 2025

- Switched to download dots from KooL's Hyprland dots specific branch

## 26 Dec 2024

- Removal of Bibata Ice cursor on assets since its integrated in the GTK Themes and Icons extract from a separate repo

## 10 Dec 2024

- updated swww.sh to download from version v0.9.5

## 24 Nov 2024

- switched to download rofi-wayland from releases instead from upstream

## 20 Sep 2024

- User will be ask if they want to set Thunar as default file manager if they decided to install it

## 19 Sep 2024

- updated xdph installation since it is now in Debian Repo
- Added fastfetch on tty. However, will be disabled if user decided to install pokemon colorscripts

## 14 Sep 2024

- Added Essential Packages final check in lieu of errors from Install log files in Install-Logs directory
- nwg-look is now in Debian Repo

## 10 Sep 2024

- added background check of known login managers if they are active if user chose to install sddm

## 08 Sep 2024

- Added final error checks on install-logs

## 07 Sep 2024

- Fix installation issue on hyprlock and xdph
- disabled imagemagick compilation from source
- dotfiles adjusted so it will be compatible for imagemagick v6

## 04 Sep 2024

- added a function to check if it is Ubuntu or Based on Ubuntu and script will exit

## 28 Aug 2024

- Added final check if hyprland is installed and will give an error to user

## 24 Aug 2024

- Created a newer and compatible Hyprland-Dots repo
-

## 23 Aug 2024

- Moved Ubuntu-Hyprland on a separate Github Repo

## 22 Aug 2024

- refactor Debian-Hyprland script. As Hyprland is now in official repo

## 07 Jul 2024

- added eza (ls replacement for tty). Note only on .zshrc

## 06 July 2024

- Version bumps for Debian (Hyprland v0.41.2)

## 11 June 2024

- adjusted script to install only Hyprland-Dots v2.2.14

## 10 June 2024

- changed behaviour of rofi-wayland.sh. To redownload a new rofi-wayland from repo instead of pulling changes. (It proves giving issue)

## 04 June 2024

- switched over to source install for imagemagick
- removal of fzf for Debian and Ubuntu (headache)

## 26 May 2024

- Added fzf for zsh (CTRL R to invoke FZF history)

## 23 May 2024

- added qalculate-gtk to work with rofi-calc. Default keybinds (SUPER ALT C)
- added power-profiles-daemon for ROG laptops. Note, I cant add to all since it conflicts with TLP, CPU-Auto-frequency etc.
- Note: Fastfetch configs will be added from Hyprland-Dots v2.2.12. However, you need to install from Fastfetch github page

## 19 May 2024

- Disabled the auto-login in .zprofile as it causes auto-login to Hyprland if any wayland was chosen. Can enabled if only using hyprland

## 15 May 2025

- Backed down hyprland version to install as v0.40.0 is failing to install
- removed from waybar-git to install. Instead to install from official repo
- cliphist install script is removed as it is now on Debian repo
- dependencies cleaned up and added

## 10 May 2024

- added wallust-git and remove python-pywal for migration to wallust on Hyprland-Dots v2.2.11

## 07 May 2024

- added ags.sh for upcoming ags overview for next Hyprland-Dots release. Will be installed form source
- added manual installation of waybar since Debian is very slow in updating their packages

## 03 May 2024

- Bump swww to v0.9.5
- added python3-pyquery for new weather-waybar python based on Hyprland-Dots

## 02 May 2024

- Added pyprland (hyprland plugin) - warning, I cant make it to properly run. Drop Down terminal not working, zoom is hit and miss

## 30 Apr 2024

- Updated hyprland.sh to install v0.39.1 Hyprland
- adding hypridle and hyprlock
- dropping swaylock-effects and swayidle
- adjusted to work with current Hyprland-Dots

## 22 Apr 2024

- Change dotfiles to specific version only as Debian and Ubuntu cant keep up with Hyprland development

## 20 Apr 2024

- Change default Oh-my-zsh theme to xiong-chiamiov-plus

## 11 Jan 2024

- dropped wlsunset
- added hyprlang build and install

## 02 Jan 2024

- Readme updated for cliphist instruction for ubuntu 23.10 users
- Created cliphist.sh for ubuntu 23.10 users (disabled by default and needs to be enabled on install.sh if desired)

## 30 December 2023

- Code Cleaned up.
- Pokemon Color Scripts now offered as optional

## 29 December 2023

- Remove dunst in favor of swaync. NOTE: Part of the script is to also uninstall mako and dunst (if installed) as on my experience, dunst is sometimes taking over the notification even if it is not set to start

## 16 Dec 2023

- zsh theme switched to `agnoster` theme by default
- pywal tty color change disabled by default

## 13 Dec 2023

- Added a script / function to force install packages. Some users reported that it is not installed.

## 11 Dec 2023

- Changing over to zsh automatically if user opted
- If chose to install zsh and have no login manager, zsh auto login will auto start Hyprland
- added as optional, with zsh, pokemon colorscripts
- improved zsh install scripts, so even the existing zsh users of can still opt for zsh and oh-my-zsh installation :)

## 03 Dec 2023

- Added kvantum for qt apps theming
- return of wlogout due to theming issues of rofi-power

## 1 Dec 2023

- replace the Hyprland to specific branch/version as newest needed some new libraries and debian dont have those yet

## 26 Nov 2023

- nvidia - Move to normal hyprland package as nvidia patches are doing nothing see [`commit`](https://github.com/hyprwm/Hyprland/commit/cd96ceecc551c25631783499bd92c6662c5d3616)

## 25 Nov 2023

- drop wlogout since Hyprland-Dots v2.1.9 uses rofi-power

## 23-Nov-2023

- Added Bibata cursor to install if opted for GTK Themes. However, it is not pre-applied. Use nwg-look utility to apply

## 19-Nov-2023

- Adjust dotfiles script to download from releases instead of from upstream

## 14-Oct-2023

- initial release. Added swappy for screenshots

## 12-Oct-2023

- BETA release
