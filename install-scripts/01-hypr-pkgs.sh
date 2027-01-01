#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# Hyprland-Dots Packages #
# edit your packages desired here.
# WARNING! If you remove packages here, dotfiles may not work properly.
# and also, ensure that packages are present in Debian Official Repo

# add packages wanted here
Extra=(
    libpci-dev
)

# packages needed
hypr_package=(
    cliphist
    grim
    gvfs
    gvfs-backends
    glslang-dev   # Needed to build hyprland
    glslang-tools # Needed to build hyprland
    xxd           #  Needed to build Hyprland 0.55
    inxi
    ffmpeg
    7zip
    fd-find
    fzf
    imagemagick
    jq
    poppler-utils
    ripgrep
    zoxide
    kitty
    foot
    foot-themes
    luciole       # Noctalia file manager (from the Noctalia trixie APT repo)
    nano
    pavucontrol
    pulseaudio-utils
    playerctl
    mate-polkit
    polkit-kde-agent-1
    python3-requests
    python3-pip
    qt5ct
    libqt5quick5
    libqt5qml5
    qt6-declarative-dev
    qt-style-kvantum-themes
    qt-style-kvantum
    qt6ct
    slurp
    swappy
    sway-notification-center
    unzip
    wget
    wl-clipboard
    wlogout
    xdg-user-dirs
    xdg-utils
    xxd
    yad
)

# the following packages can be deleted. however, dotfiles may not work properly
hypr_package_2=(
    brightnessctl
    btop
    cava
    fastfetch
    loupe
    gnome-system-monitor
    mousepad
    mpv
    mpv-mpris
    nwg-look
    nwg-displays
    nvtop
    pamixer
    qalculate-gtk
)
# Optional packages used by some dotfiles/features.
# These are installed when available in current APT sources.
# qml6-module-org-hyprland-style belongs to the Debian Hyprland stack, so it is only
# installed when that stack owns Hyprland (see has_source_hyprland_artifacts below).
hypr_optional_package=(
    qml6-module-org-hyprland-style # Provides org.hyprland.style for QT_QUICK_CONTROLS_STYLE
)

# packages to force reinstall (only when HYPR_FORCE_REINSTALL=1)
force=(
    imagemagick
)

# List of packages to uninstall as it conflicts with swaync or causing swaync to not function properly
uninstall=(
    mako
    cargo
    rofi-wayland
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
LOG="Install-Logs/install-$(date +%d-%H%M%S)_hypr-pkgs.log"
# Detect installed rofi version (from PATH, including /usr/local builds)
get_rofi_version() {
    if command -v rofi >/dev/null 2>&1; then
        rofi -version 2>/dev/null | awk 'NR==1 {print $2}'
    fi
}

package_has_candidate() {
    apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"
}

detect_suite() {
    local c=""
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release 2>/dev/null || true
        c="${DEBIAN_CODENAME:-${VERSION_CODENAME:-}}"
    fi
    if [[ -z "$c" ]] && command -v lsb_release >/dev/null 2>&1; then
        c="$(lsb_release -cs 2>/dev/null || true)"
    fi
    printf '%s' "$c"
}

# A source build replaces the Debian Hyprland stack, including the org.hyprland.style QML
# module that hyprland-qt-support installs, so the Debian package must not be layered on
# top of it: it depends on the Debian libhyprlang2/libhyprutils13 that a source update
# purges, so it would re-mix the stack and be purged again on the next source update.
has_source_hyprland_artifacts() {
    [ -x /usr/local/bin/Hyprland ] || [ -x /usr/local/bin/hyprland ] ||
        [ -f /usr/local/share/wayland-sessions/hyprland.desktop ]
}

rofi_installed_ver="$(get_rofi_version || true)"
rofi_ok=0
if [ -n "$rofi_installed_ver" ]; then
    if version_ge "$rofi_installed_ver" "2.0.0"; then
        rofi_ok=1
        echo "${INFO} Detected rofi ${YELLOW}$rofi_installed_ver${RESET} (>= 2.0.0). Skipping rofi uninstall." | tee -a "$LOG"
    fi
fi

# conflicting packages removal
overall_failed=0
printf "\n%s - ${SKY_BLUE}Removing some packages${RESET} as it conflicts with KooL's Hyprland Dots \n" "${NOTE}"
for PKG in "${uninstall[@]}"; do
    if [ "$rofi_ok" -eq 1 ] && { [ "$PKG" = "rofi" ] || [ "$PKG" = "rofi-wayland" ]; }; then
        echo "${INFO} Skipping uninstall of ${YELLOW}$PKG${RESET} (rofi >= 2.0.0 detected)." | tee -a "$LOG"
        continue
    fi
    uninstall_package "$PKG" 2>&1 | tee -a "$LOG"
    if [ $? -ne 0 ]; then
        overall_failed=1
    fi
done

if [ $overall_failed -ne 0 ]; then
    echo -e "${ERROR} Some packages failed to uninstall. Please check the log."
fi

printf "\n%.0s" {1..1}

# Noctalia Luciole APT repository.
# Docs: https://docs.noctalia.dev/luciole/installation/
# The channel is chosen from the Debian version: trixie (13) uses the trixie URL;
# forky (14)/testing, sid/unstable use the unstable URL because the trixie luciole
# package needs the old libxml2 package, which forky/SID replaced with libxml2-16.
NOCTALIA_KEYRING_DEB_URL="https://pkg.noctalia.dev/deb/nickh-archive-keyring.deb"
NOCTALIA_KEYRING_FILE="/usr/share/keyrings/nickh-archive-keyring.gpg"

# Pick the Noctalia package channel that matches this Debian version.
# trixie (Debian 13) packages link against libxml2 (libxml2.so.2).
# forky/testing, sid/unstable and newer use libxml2-16 (libxml2.so.16).
noctalia_repo_channel() {
    local suite="$1" version_id=""
    case "$suite" in
    trixie) echo "trixie"; return 0 ;;
    forky | sid | testing | unstable) echo "unstable"; return 0 ;;
    esac

    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        ( . /etc/os-release 2>/dev/null; printf '%s' "${VERSION_ID:-}" )
    fi | {
        read -r version_id || true
        case "$version_id" in
        13) echo "trixie" ;;
        14) echo "unstable" ;;
        *)
            # Unknown codename: use the libxml2 package name on this system.
            if dpkg-query -W -f='${Status}' libxml2-16 2>/dev/null | has_match "ok installed"; then
                echo "unstable"
            elif apt-cache policy libxml2 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"; then
                echo "trixie"
            else
                echo "unstable"
            fi
            ;;
        esac
    }
}

ensure_noctalia_luciole_repo() {
    local arch tmp_dir keyring_deb suite channel sources_url sources_file other_file repo_label
    arch="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
    case "$arch" in
    amd64 | arm64) ;;
    *)
        echo "${WARN} Noctalia Luciole packages exist only for amd64 and arm64 (host: ${arch}). Skipping the Noctalia repository." | tee -a "$LOG"
        return 1
        ;;
    esac

    suite="${DEBIAN_SUITE:-$(detect_suite)}"
    channel="$(noctalia_repo_channel "$suite")"
    case "$channel" in
    trixie)
        sources_url="https://pkg.noctalia.dev/deb/noctalia-trixie.sources"
        sources_file="/etc/apt/sources.list.d/noctalia-trixie.sources"
        other_file="/etc/apt/sources.list.d/noctalia-unstable.sources"
        repo_label="Debian ${suite:-trixie} (trixie channel)"
        ;;
    *)
        sources_url="https://pkg.noctalia.dev/deb/noctalia-unstable.sources"
        sources_file="/etc/apt/sources.list.d/noctalia-unstable.sources"
        other_file="/etc/apt/sources.list.d/noctalia-trixie.sources"
        repo_label="Debian ${suite:-forky}/sid (unstable channel)"
        ;;
    esac

    if [ -f "$NOCTALIA_KEYRING_FILE" ] && sudo test -f "$sources_file" && ! sudo test -f "$other_file"; then
        echo "${INFO} Noctalia Luciole APT repository is already configured (${sources_file})." | tee -a "$LOG"
        return 0
    fi

    if [ "${DRY_RUN:-0}" = "1" ] || [ "${DRY_RUN:-}" = "true" ]; then
        echo "[DRY-RUN] sudo dpkg -i nickh-archive-keyring.deb (${NOCTALIA_KEYRING_DEB_URL})" | tee -a "$LOG"
        echo "[DRY-RUN] sudo curl -o ${sources_file} ${sources_url}" | tee -a "$LOG"
        echo "[DRY-RUN] sudo rm -f ${other_file} (conflicting suite file)" | tee -a "$LOG"
        return 0
    fi

    echo "${INFO} Configuring ${YELLOW}Noctalia Luciole${RESET} APT repository (${repo_label})..." | tee -a "$LOG"
    tmp_dir="$(mktemp -d)" || return 1
    keyring_deb="$tmp_dir/nickh-archive-keyring.deb"

    if [ ! -f "$NOCTALIA_KEYRING_FILE" ]; then
        if ! curl -fsSL --retry 3 --retry-delay 1 "$NOCTALIA_KEYRING_DEB_URL" -o "$keyring_deb" 2>&1 | tee -a "$LOG"; then
            echo "${ERROR} Failed to download the Noctalia keyring from $NOCTALIA_KEYRING_DEB_URL" | tee -a "$LOG"
            rm -rf "$tmp_dir"
            return 1
        fi
        if ! sudo dpkg -i "$keyring_deb" 2>&1 | tee -a "$LOG"; then
            echo "${ERROR} Failed to install the Noctalia keyring package." | tee -a "$LOG"
            rm -rf "$tmp_dir"
            return 1
        fi
    fi

    if ! sudo curl -fsSL --retry 3 --retry-delay 1 "$sources_url" -o "$sources_file" 2>&1 | tee -a "$LOG"; then
        echo "${ERROR} Failed to download the Noctalia sources file from $sources_url" | tee -a "$LOG"
        rm -rf "$tmp_dir"
        return 1
    fi
    # The published file lists amd64 only; the repository also ships arm64 packages.
    sudo sed -i -E 's/^Architectures:.*/Architectures: amd64 arm64/' "$sources_file" || true
    # Remove the other suite file so both suites cannot be enabled at the same time.
    if sudo test -f "$other_file"; then
        echo "${NOTE} Removing conflicting Noctalia repository file ${other_file}." | tee -a "$LOG"
        sudo rm -f "$other_file" || true
    fi
    rm -rf "$tmp_dir"

    sudo apt-get update 2>&1 | tee -a "$LOG" || true
    echo "${OK} Noctalia Luciole APT repository configured (${sources_file})." | tee -a "$LOG"

    if ! apt-cache policy luciole 2>/dev/null | has_match "${channel}"; then
        echo "${WARN} luciole is not available from the Noctalia ${channel} channel after apt update." | tee -a "$LOG"
        return 1
    fi
    return 0
}

ensure_noctalia_luciole_repo || true

# Installation of main components
printf "\n%s - Installing ${SKY_BLUE}KooL's hyprland necessary packages${RESET} .... \n" "${NOTE}"

for PKG1 in "${hypr_package[@]}" "${hypr_package_2[@]}" "${Extra[@]}"; do
    install_package "$PKG1" "$LOG"
done

# Install Lua (check for lua5.5 / liblua5.5-dev, fallback to lua5.4 / liblua5.4-dev on error)
install_lua() {
    local lua55_ok=0
    if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "ok installed" && \
       dpkg-query -W -f='${Status}' "liblua5.5-dev" 2>/dev/null | has_match "ok installed"; then
        lua55_ok=1
    elif package_has_candidate "lua5.5" && package_has_candidate "liblua5.5-dev"; then
        echo "${INFO} Checking for lua5.5 and liblua5.5-dev..." | tee -a "$LOG"
        install_package "lua5.5" "$LOG" || true
        install_package "liblua5.5-dev" "$LOG" || true
        if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "ok installed" && \
           dpkg-query -W -f='${Status}' "liblua5.5-dev" 2>/dev/null | has_match "ok installed"; then
            lua55_ok=1
        fi
    fi

    if [ "$lua55_ok" -eq 1 ]; then
        echo "${INFO} Using Lua 5.5 (lua5.5, liblua5.5-dev)." | tee -a "$LOG"
    else
        echo "${NOTE} Lua 5.5 not available or failed to install. Falling back to Lua 5.4." | tee -a "$LOG"
        install_package "lua5.4" "$LOG"
        install_package "liblua5.4-dev" "$LOG"
    fi
}
install_lua

# Optional package installs (non-fatal when unavailable in the current suite)
CURRENT_SUITE="${DEBIAN_SUITE:-$(detect_suite)}"
for PKG_OPT in "${hypr_optional_package[@]}"; do
    # Debian-stack optional packages follow the install mode: a source build provides the
    # same module, so installing the Debian package there only drags its Debian Hypr
    # dependencies back in. HYPR_INSTALL_MODE is set by install.sh; update-deps.sh sets no
    # mode, so a source Hyprland under /usr/local marks the host as a source install instead.
    if [ "$PKG_OPT" = "qml6-module-org-hyprland-style" ] &&
        { [ "${HYPR_INSTALL_MODE:-}" = "source" ] || has_source_hyprland_artifacts; }; then
        echo "${NOTE} Optional package ${YELLOW}$PKG_OPT${RESET} is provided by the source-built hyprland-qt-support. Skipping the Debian package." | tee -a "$LOG"
        continue
    fi
    if package_has_candidate "$PKG_OPT"; then
        if [ "${HYPR_INSTALL_MODE:-}" = "debian" ] && [ "${CURRENT_SUITE:-}" = "trixie" ] && target_release_available_for_pkg "$PKG_OPT" "trixie-backports"; then
            install_package_target "$PKG_OPT" "trixie-backports"
        else
            install_package "$PKG_OPT" "$LOG"
        fi
    elif [ "${CURRENT_SUITE:-}" = "trixie" ] && target_release_available_for_pkg "$PKG_OPT" "trixie-backports"; then
        echo "${INFO} Optional package ${YELLOW}$PKG_OPT${RESET} is not available in trixie main. Falling back to trixie-backports." | tee -a "$LOG"
        install_package_target "$PKG_OPT" "trixie-backports"
    else
        echo "${NOTE} Optional package ${YELLOW}$PKG_OPT${RESET} is not available in current APT sources. Skipping." | tee -a "$LOG"
    fi
done

printf "\n%.0s" {1..1}

if [ "${HYPR_FORCE_REINSTALL:-0}" = "1" ]; then
    for PKG2 in "${force[@]}"; do
        re_install_package "$PKG2" "$LOG"
    done
else
    echo "${INFO} Skipping forced reinstalls (enable with --force-reinstall)." | tee -a "$LOG"
fi

printf "\n%.0s" {1..1}
# Install yazi via dedicated repo script when missing (Debian repo may not include it)
if ! command -v yazi >/dev/null 2>&1; then
    YAZI_INSTALLER="$PARENT_DIR/install-scripts/yazi.sh"
    echo "${INFO} ${YELLOW}yazi${RESET} not found. Running dedicated yazi installer..." | tee -a "$LOG"
    if [ -x "$YAZI_INSTALLER" ]; then
        "$YAZI_INSTALLER"
    elif [ -f "$YAZI_INSTALLER" ]; then
        bash "$YAZI_INSTALLER"
    else
        echo "${ERROR} Could not find ${YELLOW}yazi.sh${RESET} at $YAZI_INSTALLER" | tee -a "$LOG"
        exit 1
    fi
else
    echo "${INFO} ${YELLOW}yazi${RESET} is already installed. Skipping dedicated installer." | tee -a "$LOG"
fi

# Install nwg-dock-hyprland via dedicated repo script when missing (no native Debian package)
if ! command -v nwg-dock-hyprland >/dev/null 2>&1; then
    NWG_DOCK_INSTALLER="$PARENT_DIR/install-scripts/nwg-dock-hyprland.sh"
    echo "${INFO} ${YELLOW}nwg-dock-hyprland${RESET} not found. Running dedicated nwg-dock-hyprland installer..." | tee -a "$LOG"
    if [ -x "$NWG_DOCK_INSTALLER" ]; then
        "$NWG_DOCK_INSTALLER"
    elif [ -f "$NWG_DOCK_INSTALLER" ]; then
        bash "$NWG_DOCK_INSTALLER"
    else
        echo "${ERROR} Could not find ${YELLOW}nwg-dock-hyprland.sh${RESET} at $NWG_DOCK_INSTALLER" | tee -a "$LOG"
        exit 1
    fi
else
    echo "${INFO} ${YELLOW}nwg-dock-hyprland${RESET} is already installed. Skipping dedicated installer." | tee -a "$LOG"
fi
# install YAD from assets. NOTE This is downloaded from SID repo and sometimes
# Trixie is removing YAD for some strange reasons
# Check if yad is installed
if ! command -v yad &>/dev/null; then
    echo "${INFO} Installing ${YELLOW}YAD from assets${RESET} ..."
    sudo dpkg -i assets/yad_0.40.0-1+b2_amd64.deb
    sudo apt install -f -y
    echo "${INFO} ${YELLOW}YAD from assets${RESET} succesfully installed ..."
fi

printf "\n%.0s" {1..2}

# Install up-to-date Rust
echo "${INFO} Installing most ${YELLOW}up to date Rust compiler${RESET} ..."
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y 2>&1 | tee -a "$LOG"
source "$HOME/.cargo/env"

## making brightnessctl work
sudo chmod +s $(which brightnessctl) 2>&1 | tee -a "$LOG" || true

printf "\n%.0s" {1..2}
