#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# main dependencies #
# 22 Aug 2024 - NOTE will trim this more down

# packages neeeded
dependencies=(
    build-essential
    cmake
    cmake-extras
    clang
    ddcutil # Needed for ExternalBrightness script
    llvm
    pkgconf
    curl
    findutils
    gawk
    gettext
    gir1.2-graphene-1.0
    git
    glslang-tools
    gobject-introspection
    golang
    hwdata
    jq
    libavcodec-dev
    libavformat-dev
    libavutil-dev
    libcairo2-dev
    libdeflate-dev
    libdrm-dev
    libegl-dev
    libegl1-mesa-dev
    libgbm-dev
    libgdk-pixbuf-2.0-dev
    libgdk-pixbuf2.0-bin
    libgirepository1.0-dev
    libgl-dev
    libglvnd-dev
    libglx-dev
    libgraphene-1.0-0
    libgraphene-1.0-dev
    libgtk-3-dev
    libgulkan-0.15-0t64
    libgulkan-dev
    libinih-dev
    libiniparser-dev
    libinput-dev
    libjbig-dev
    libjpeg-dev
    libjpeg62-turbo-dev
    liblerc-dev
    libliftoff-dev
    liblzma-dev
    libnotify-bin
    libopengl-dev
    mesa-common-dev
    libpam0g-dev
    libpango1.0-dev
    libpipewire-0.3-dev
    libqt6svg6
    libsdbus-c++-dev
    libseat-dev
    libstartup-notification0-dev
    libswresample-dev
    libsystemd-dev
    libtiff-dev
    libtiffxx6
    libtomlplusplus-dev
    libudev-dev
    libvkfft-dev
    libvulkan-dev
    libvulkan-volk-dev
    libwayland-dev
    libwayland-bin
    libwebp-dev
    libxcb-composite0-dev
    libxcb-cursor-dev
    libxcb-dri3-dev
    libxcb-ewmh-dev
    libxcb-icccm4-dev
    libxcb-present-dev
    libxcb-render-util0-dev
    libxcb-res0-dev
    libxcb-util-dev
    libxcb-xinerama0-dev
    libxcb-xinput-dev
    libxcb-xkb-dev
    libxkbcommon-dev
    libxkbcommon-x11-dev
    libxkbregistry-dev
    libxml2-dev
    libxxhash-dev
    meson
    network-manager # keep the daemon for nmcli/waybar network module (nm-applet GUI is optional, see README)
    ninja-build
    openssl
    psmisc
    python3-mako
    python3-markdown
    python3-markupsafe
    python3-pyquery
    python3-yaml
    qalculate-gtk # Needed for the SUPER ALT C calculator keybind
    qt6-base-dev
    rsync
    scdoc
    seatd
    socat # Needed for Tak0 scripts
    spirv-tools
    unzip
    util-linux # provides flock, needed by Hyprland-Dots RofiEmoji.sh
    vulkan-utility-libraries-dev
    vulkan-validationlayers
    xdg-desktop-portal
    xwayland
)

# hyprland dependencies
hyprland_dep=(
    bc
    lnav
    binutils
    libc6
    libcairo2-dev
    libcanberra-dev # Needed for the Hyprland v0.57+ bell backend (Canberra.cpp)
    libdrm2
    libeis-dev
    libexiv2-dev
    libgif-dev
    libjpeg-dev
    libjxl-dev
    libmagic-dev
    libmuparser-dev
    libpixman-1-dev
    libpugixml-dev
    libre2-dev
    librsvg2-dev
    libspng-dev
    libtomlplusplus-dev
    libwebp-dev
    libzip-dev
    libpam0g-dev
    libxcursor-dev
    libxcb-errors-dev
    libudis86-dev
    libinotify-ocaml-dev
    qt6-declarative-dev
    qt6-base-private-dev
    qt6-wayland-dev
    qt6-wayland-private-dev
)

build_dep=(
    wlroots
)

## WARNING: DO NOT EDIT BEYOND THIS LINE IF YOU DON'T KNOW WHAT YOU ARE DOING! ##
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Change the working directory to the parent directory of the script
PARENT_DIR="$SCRIPT_DIR/.."
cd "$PARENT_DIR" || {
    echo "${ERROR} Failed to change directory to $PARENT_DIR"
    exit 1
}

# Source the global functions script
if ! source "$(dirname "$(readlink -f "$0")")/Global_functions.sh"; then
    echo "Failed to source Global_functions.sh"
    exit 1
fi

# Set the name of the log file to include the current date and time
LOG="Install-Logs/install-$(date +%d-%H%M%S)_dependencies.log"

clang_major_version() {
    if ! command -v clang >/dev/null 2>&1; then
        echo 0
        return
    fi
    clang --version 2>/dev/null | awk '
        /version/ {
            for (i = 1; i <= NF; i++) {
                if ($i == "version") {
                    split($(i+1), v, ".")
                    print v[1]
                    exit
                }
            }
        }'
}

llvm_repo_available_for_suite() {
    local suite="$1"
    curl -fsI "https://apt.llvm.org/${suite}/dists/llvm-toolchain-${suite}-21/InRelease" >/dev/null 2>&1
}

ensure_clang_21() {
    local current_major
    current_major="$(clang_major_version)"
    if [ "${current_major:-0}" -ge 21 ]; then
        echo "${INFO} clang ${current_major} already available; skipping LLVM 21 setup." | tee -a "$LOG"
        return 0
    fi
    if command -v clang-21 >/dev/null 2>&1 && command -v clang++-21 >/dev/null 2>&1; then
        echo "${INFO} clang-21 already installed." | tee -a "$LOG"
        return 0
    fi

    local detected_suite=""
    if [ -f /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release || true
        detected_suite="${VERSION_CODENAME:-}"
    fi
    if [ -z "$detected_suite" ] && command -v lsb_release >/dev/null 2>&1; then
        detected_suite="$(lsb_release -sc 2>/dev/null || true)"
    fi

    local suites=()
    [ -n "$detected_suite" ] && suites+=("$detected_suite")
    suites+=(trixie bookworm sid unstable testing)

    local llvm_suite=""
    for suite in "${suites[@]}"; do
        llvm_repo_available_for_suite "$suite" && {
            llvm_suite="$suite"
            break
        }
    done

    if [ -z "$llvm_suite" ]; then
        echo "${WARN} LLVM 21 repo not available for detected/fallback suites; keeping distro clang (${current_major:-unknown})." | tee -a "$LOG"
        return 0
    fi

    echo "${INFO} Using apt.llvm.org suite '${llvm_suite}' for clang-21." | tee -a "$LOG"
    sudo install -d -m 0755 /etc/apt/keyrings >/dev/null 2>&1 || true
    if [ ! -f /etc/apt/keyrings/llvm.gpg ]; then
        if ! command -v gpg >/dev/null 2>&1; then
            sudo apt-get update 2>&1 | tee -a "$LOG"
            sudo apt-get install -y gnupg ca-certificates 2>&1 | tee -a "$LOG"
        fi
        curl -fsSL https://apt.llvm.org/llvm-snapshot.gpg.key |
            gpg --dearmor |
            sudo tee /etc/apt/keyrings/llvm.gpg >/dev/null
    fi

    cat <<EOF | sudo tee /etc/apt/sources.list.d/llvm-21.list >/dev/null
deb [signed-by=/etc/apt/keyrings/llvm.gpg] https://apt.llvm.org/${llvm_suite}/ llvm-toolchain-${llvm_suite}-21 main
EOF

    sudo apt-get update 2>&1 | tee -a "$LOG"
    sudo apt-get install -y clang-21 clang-tools-21 lld-21 llvm-21 2>&1 | tee -a "$LOG"
}
# Preflight checks for common build issues
preflight_checks() {
    # Warn on invalid custom suites (e.g., tyson)
    if grep -RqsE '^[[:space:]]*deb .*tyson' /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null ||
        grep -RqsE '^[[:space:]]*Suites:[[:space:]].*\btyson\b' /etc/apt/sources.list.d/*.sources 2>/dev/null; then
        echo "${WARN} Detected 'tyson' APT entries. These 404 and can break updates. Please remove/comment them." | tee -a "$LOG"
    fi

    # OpenGL headers/libs sanity (hard fail: required for builds)
    if [[ ! -f /usr/include/GL/gl.h ]]; then
        echo "${ERROR} Missing /usr/include/GL/gl.h (OpenGL headers). Install: libgl-dev libglvnd-dev libopengl-dev libglx-dev" | tee -a "$LOG"
        exit 1
    fi
    local gl_ok=0
    if command -v pkg-config >/dev/null 2>&1; then
        if pkg-config --exists gl || pkg-config --exists opengl; then
            gl_ok=1
        fi
    fi
    if [ "$gl_ok" -eq 0 ]; then
        local gl_paths=(
            /usr/lib/x86_64-linux-gnu/libGL.so
            /usr/lib/aarch64-linux-gnu/libGL.so
            /usr/lib64/libGL.so
            /usr/lib/libGL.so
        )
        local gl_path
        for gl_path in "${gl_paths[@]}"; do
            if [ -e "$gl_path" ]; then
                gl_ok=1
                break
            fi
        done
    fi
    if [ "$gl_ok" -eq 0 ]; then
        echo "${ERROR} OpenGL development files were not detected. Install: libopengl-dev libglvnd-dev libgl-dev" | tee -a "$LOG"
        exit 1
    fi

    # Qt6 QML modules commonly required by hyprsysteminfo
    local qml_pkgs=(
        qml6-module-qtquick
        qml6-module-qtquick-controls
        qml6-module-qtquick-templates
        qml6-module-qtquick-layouts
        qml6-module-qtquick-window
        qml6-module-qtquick-shapes
        qml6-module-qt-labs-qmlmodels
    )
    local missing=()
    for p in "${qml_pkgs[@]}"; do
        if ! dpkg -s "$p" >/dev/null 2>&1; then
            missing+=("$p")
        fi
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo "${WARN} Missing Qt6 QML modules: ${missing[*]}" | tee -a "$LOG"
        echo "${NOTE} Install with: sudo apt install -y ${missing[*]}" | tee -a "$LOG"
    fi

    # Quickshell (qs) is a required desktop component. install-scripts/quickshell.sh
    # installs the Debian package (trixie-backports on trixie, Debian archive elsewhere).
    if ! command -v qs >/dev/null 2>&1; then
        if apt-cache policy quickshell 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"; then
            echo "${INFO} quickshell is available in APT; install-scripts/quickshell.sh will install it." | tee -a "$LOG"
        else
            echo "${WARN} quickshell package is not available in APT sources. Enable trixie-backports on trixie or check your Debian mirrors; the installer requires Quickshell (qs)." | tee -a "$LOG"
        fi
    fi
}

# Installation of main dependencies
printf "\n%s - Installing ${SKY_BLUE}main dependencies....${RESET} \n" "${NOTE}"

install_dep() {
    local pkg="$1"
    if [ "${DEBIAN_SUITE:-}" = "trixie" ]; then
        case "$pkg" in
        libxkbcommon-dev | libxkbcommon-x11-dev | libxkbregistry-dev | libgtk-3-dev | qt6-base-private-dev)
            install_package_target "$pkg" "trixie-backports"
            return
            ;;
        esac
    fi
    # Keep re2/abseil ABI consistent with the active Debian suite to avoid link conflicts
    case "$pkg" in
    libabsl-dev | libabsl20240722 | libabsl20260107 | libre2-dev | libre2-11)
        if [ -n "${DEBIAN_SUITE:-}" ] && apt-cache policy "$pkg" 2>/dev/null | has_match " ${DEBIAN_SUITE}/"; then
            install_package_target "$pkg" "${DEBIAN_SUITE}"
            return
        fi
        ;;
    esac
    install_package "$pkg" "$LOG"
}
package_available() {
    local pkg="$1"
    apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"
}

install_if_available() {
    local pkg="$1"
    if package_available "$pkg"; then
        if [ "${DEBIAN_SUITE:-}" = "trixie" ] && apt-cache policy "$pkg" 2>/dev/null | has_match "trixie-backports"; then
            install_package_target "$pkg" "trixie-backports"
        else
            install_dep "$pkg"
        fi
        return 0
    fi
    echo "${WARN} $pkg is not available for suite '${DEBIAN_SUITE:-unknown}'." | tee -a "$LOG"
    return 1
}

install_first_available() {
    local label="$1"
    shift
    local pkg
    for pkg in "$@"; do
        if package_available "$pkg"; then
            install_if_available "$pkg"
            if dpkg -l | has_match -w "$pkg"; then
                echo "${INFO} Using ${pkg} for ${label}." | tee -a "$LOG"
                return 0
            fi
        fi
    done
    echo "${WARN} No ${label} package could be installed (tried: $*)." | tee -a "$LOG"
    return 1
}

install_libdisplay_info() {
    case "${DEBIAN_SUITE:-}" in
    sid | forky)
        install_first_available "libdisplay-info runtime" libdisplay-info3 libdisplay-info2 || return 1
        ;;
    *)
        install_first_available "libdisplay-info runtime" libdisplay-info2 libdisplay-info3 || return 1
        ;;
    esac
    install_if_available libdisplay-info-dev || true
    install_if_available libdisplay-info-bin || true
}
install_libdisplay_info

install_lua() {
    # Check for lua5.5 / liblua5.5-dev, fallback to lua5.4 / liblua5.4-dev on error
    local lua55_ok=0
    if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "ok installed" && \
       dpkg-query -W -f='${Status}' "liblua5.5-dev" 2>/dev/null | has_match "ok installed"; then
        lua55_ok=1
    elif package_available "lua5.5" && package_available "liblua5.5-dev"; then
        echo "${INFO} Checking for lua5.5 and liblua5.5-dev..." | tee -a "$LOG"
        install_if_available "lua5.5" || true
        install_if_available "liblua5.5-dev" || true
        if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "ok installed" && \
           dpkg-query -W -f='${Status}' "liblua5.5-dev" 2>/dev/null | has_match "ok installed"; then
            lua55_ok=1
        fi
    fi

    if [ "$lua55_ok" -eq 1 ]; then
        echo "${INFO} Using Lua 5.5 (lua5.5, liblua5.5-dev)." | tee -a "$LOG"
    else
        echo "${NOTE} Lua 5.5 not available or failed to install. Falling back to Lua 5.4." | tee -a "$LOG"
        install_dep "liblua5.4-dev"
        install_dep "lua5.4"
    fi
}
install_lua

for PKG1 in "${dependencies[@]}" "${hyprland_dep[@]}"; do
    install_dep "$PKG1"
done

printf "\n%.0s" {1..1}
# Ensure libre2 and libabsl-dev ABIs match to prevent hyprctl link failures
ensure_re2_absl_consistent() {
    local dep abi installed candidate re2_script
    # Drain apt-cache's output instead of exiting early: an early awk exit kills the
    # producer with SIGPIPE (141).
    dep="$(apt-cache depends libre2-11 2>/dev/null | awk '/Depends: libabsl[0-9]+/ && !found {print $2; found=1}' || true)"
    [ -z "$dep" ] && return 0
    abi="${dep#libabsl}"
    installed="$(dpkg-query -W -f='${Version}' libabsl-dev 2>/dev/null || true)"
    # libabsl-dev and the libabsl<ABI> runtime that libre2-11 links are separate binary
    # packages, so their version strings are not interchangeable: the runtime carries a
    # binNMU suffix the dev package does not, and the archive can hold a newer abseil than
    # the runtime's ABI (forky ships libabsl-dev 20260817 while libre2-11 still links
    # libabsl20260526). madison lists the versions the archive actually offers, so align to
    # one of those; when none matches the runtime's ABI, `libabsl-dev=<runtime version>` can
    # never install and RE2 has to come from source. Only the binary entries count - madison
    # also prints the `abseil` source package, whose version is not installable.
    candidate="$(apt-cache madison libabsl-dev 2>/dev/null | awk -F'|' '$3 ~ /Packages/ {gsub(/ /, "", $2); print $2}' | grep -E "^${abi}\\." | head -n1 || true)"
    if [ -z "$candidate" ]; then
        echo "${WARN} No libabsl-dev build matches $dep (installed: ${installed:-none}); falling back to RE2 source build." | tee -a "$LOG"
    elif [ "$installed" != "$candidate" ]; then
        echo "${WARN} libabsl-dev (${installed:-not installed}) does not match $dep ($candidate). Fixing to prevent linker conflicts..." | tee -a "$LOG"
        # Decide on the resulting package state, not the pipeline status: `tee` swallows
        # apt-get's exit code, and this module does not run with `set -o pipefail`, so the
        # pipe used to report success for a failed install and hold libabsl-dev at a version
        # that had never been installed.
        sudo apt-get install -y "libabsl-dev=${candidate}" 2>&1 | tee -a "$LOG" || true
        installed="$(dpkg-query -W -f='${Version}' libabsl-dev 2>/dev/null || true)"
        if [ "$installed" = "$candidate" ]; then
            sudo apt-mark hold libabsl-dev 2>&1 | tee -a "$LOG" || true
            return 0
        fi
        echo "${WARN} libabsl-dev is still ${installed:-not installed}, not ${candidate}; falling back to RE2 source build." | tee -a "$LOG"
    else
        return 0
    fi
    re2_script="$PARENT_DIR/install-scripts/re2.sh"
    if [ -x "$re2_script" ]; then
        "$re2_script" --force || true
    else
        echo "${WARN} RE2 helper script missing at $re2_script" | tee -a "$LOG"
    fi
}
ensure_re2_absl_consistent

for PKG1 in "${build_dep[@]}"; do
    build_dep "$PKG1" "$LOG"
done

# Run preflight checks after dependencies are installed
preflight_checks

# Hyprland v0.54+ benefits from LLVM/Clang 21.
# If apt.llvm.org does not publish the current codename, we safely keep distro clang.
ensure_clang_21

# Glaze (header-only JSON library)
# Hyprland >= 0.54 (hyprpm) requires Glaze >= 7.0.0 (uses glz::generic).
# Older releases like 4.4.3 fail compilation. If an outdated package or header directory
# is present, purge it so Hyprland CMake can fetch v7.2.0 via FetchContent.
# If a package satisfying >= 7.0.0 is available in APT (e.g. trixie-backports), install it.
local_glaze_ver="$(dpkg-query -W -f='${Version}' libglaze-dev 2>/dev/null || true)"
if [ -n "$local_glaze_ver" ] && dpkg --compare-versions "$local_glaze_ver" lt "7.0.0"; then
    echo "${WARN} Outdated libglaze-dev ($local_glaze_ver < 7.0.0) detected; purging..." | tee -a "$LOG"
    sudo apt-get purge -y libglaze-dev 2>&1 | tee -a "$LOG" || true
    sudo rm -rf /usr/include/glaze /usr/share/glaze 2>/dev/null || true
    local_glaze_ver=""
fi
if [ -z "$local_glaze_ver" ] && [ ! -d /usr/include/glaze ]; then
    if package_available "libglaze-dev"; then
        cand_glaze_ver="$(apt-cache policy libglaze-dev 2>/dev/null | awk '/Candidate:/ {print $2}' || true)"
        if [ -n "$cand_glaze_ver" ] && dpkg --compare-versions "$cand_glaze_ver" ge "7.0.0"; then
            echo "${INFO} Installing ${YELLOW}libglaze-dev${RESET} ($cand_glaze_ver) from repositories..." | tee -a "$LOG"
            install_dep "libglaze-dev"
        fi
    fi
fi

printf "\n%.0s" {1..2}
