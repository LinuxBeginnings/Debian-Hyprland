#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# https://github.com/LinuxBeginnings

# Set some colors for output messages.
# - Escapes are only emitted when stdout is a terminal, so piped output and log files
#   stay plain text.
# - A single reset (`\e[0m`) replaces `tput sgr0`, which also emits ESC(B, a charset
#   switch that survives as a literal "^[(B" in logs and captured output.
if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != "dumb" ]]; then
    OK=$'\e[32m[OK]\e[0m'
    ERROR=$'\e[31m[ERROR]\e[0m'
    NOTE=$'\e[33m[NOTE]\e[0m'
    INFO=$'\e[34m[INFO]\e[0m'
    WARN=$'\e[31m[WARN]\e[0m'
    CAT=$'\e[36m[ACTION]\e[0m'
    MAGENTA=$'\e[35m'
    ORANGE=$'\e[38;5;214m'
    WARNING=$'\e[31m'
    YELLOW=$'\e[33m'
    GREEN=$'\e[32m'
    BLUE=$'\e[34m'
    SKY_BLUE=$'\e[36m'
    RESET=$'\e[0m'
else
    OK="[OK]"; ERROR="[ERROR]"; NOTE="[NOTE]"; INFO="[INFO]"; WARN="[WARN]"; CAT="[ACTION]"
    MAGENTA=""; ORANGE=""; WARNING=""; YELLOW=""; GREEN=""; BLUE=""; SKY_BLUE=""; RESET=""
fi

# `grep -q` exits as soon as it matches, which can kill a streaming producer with SIGPIPE
# (141) and, under `set -o pipefail`, abort the run. `grep -c` reads its input to EOF and
# reports the same 0/1 status, so package checks use it and discard the count.
has_match() { grep -c "$@" >/dev/null; }
# Set a high-contrast whiptail theme unless the user already provided one
if [ -z "${NEWT_COLORS:-}" ]; then
    export NEWT_COLORS='
root=white,black
border=white,black
window=white,black
shadow=black,black
title=yellow,black
button=black,lightgray
actbutton=black,cyan
compactbutton=white,black
textbox=white,black
acttextbox=white,black
entry=white,black
label=white,black
listbox=white,black
actlistbox=black,cyan
checkbox=white,black
actcheckbox=black,cyan
'
fi

# Function to print colorful text
print_color() {
    printf "%b%s%b\n" "$1" "$2" "$RESET"
}

print_help() {
    cat <<EOF
KooL Debian-Hyprland installer
Usage: ${0##*/} [OPTIONS]

Options:
  --build-trixie         Force trixie compatibility mode
  --no-trixie           Disable trixie compatibility mode
  --mode <source|debian|auto>  Select Hyprland install method (default: source)
  --packages            Install Hyprland from Debian packages (alias for --mode debian)
  --source              Build Hyprland from source (default, alias for --mode source)
  --preset <file>       Load preset file with options
  --force-reinstall     Force APT re-installs where applicable
  --tty                 Use simple TTY prompts instead of whiptail dialogs
  -h, --help            Show this help and exit

Notes:
  --tty is a fallback for remote/CI or when terminals cannot render whiptail.
  Quickshell (desktop overview) and XDG-Desktop-Portal-Hyprland (screen sharing)
  are installed by default.
EOF
}

# Fast-path help so users can inspect options without entering prompts
for arg in "$@"; do
    case "$arg" in
    -h | --help)
        print_help
        exit 0
        ;;
    esac
done

# ---------------- APT source checks (deb-src, non-free, non-free-firmware) ----------------
_detect_codename() {
    local c
    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release 2>/dev/null || true
        c="${DEBIAN_CODENAME:-${VERSION_CODENAME:-}}"
    fi
    if [ -z "$c" ]; then c=$(lsb_release -c -s 2>/dev/null || true); fi
    if [ -z "$c" ]; then c="trixie"; fi
    echo "$c"
}

_has_deb_src_enabled() {
    if sudo grep -RhsE '^[[:space:]]*deb-src[[:space:]]' /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null | has_match .; then
        return 0
    fi
    if sudo grep -RhsE '^[[:space:]]*Types:[[:space:]].*\bdeb-src\b' /etc/apt/sources.list.d/*.sources 2>/dev/null | has_match .; then
        return 0
    fi
    return 1
}

_has_component_enabled() {
    # $1: component (e.g., non-free, non-free-firmware)
    local comp="$1"
    if sudo grep -RhsE "^[[:space:]]*deb(-src)?[[:space:]].*\b${comp}(\s|$)" /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null | has_match .; then
        return 0
    fi
    if sudo grep -RhsE "^[[:space:]]*Components:[[:space:]].*\b${comp}(\s|$)" /etc/apt/sources.list.d/*.sources 2>/dev/null | has_match .; then
        return 0
    fi
    return 1
}

# Unconditionally uncomment deb-src lines across all APT list files
_uncomment_deb_src_everywhere() {
    for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list; do
        [ -f "$f" ] || continue
        sudo sed -i -E 's/^[[:space:]]*#([[:space:]]*deb-src[[:space:]])/\1/' "$f" 2>/dev/null || true
    done
    for f in /etc/apt/sources.list.d/*.sources; do
        [ -f "$f" ] || continue
        sudo sed -i -E '/^[[:space:]]*Types:[[:space:]]/ { /\bdeb-src\b/! s/(Types:.*)/\1 deb-src/ }' "$f" 2>/dev/null || true
    done
}

_enable_deb_src_conservatively() {
    # Always attempt to uncomment existing deb-src entries first (no prompts)
    _uncomment_deb_src_everywhere

    if ! _has_deb_src_enabled; then
        # If still none present, duplicate active deb lines into deb-src lines in the main list
        local f=/etc/apt/sources.list
        if [ -f "$f" ]; then
            local tmp
            tmp=$(mktemp)
            sudo awk '
                BEGIN { added=0 }
                /^[[:space:]]*deb[[:space:]]/ && $0 !~ /^[[:space:]]*#/ {
                    line=$0; sub(/^[[:space:]]*deb/, "deb-src", line); print $0; print line; added=1; next
                }
                { print $0 }
                END { if (added==0) {} }
            ' "$f" >"$tmp" && sudo cp "$tmp" "$f" && rm -f "$tmp"
        fi
    fi
}

get_debian_hyprland_candidate_version() {
    local version
    # No early `exit` in awk: closing the pipe early makes apt-cache die of SIGPIPE
    # (141), which `set -o pipefail` turns into an aborted run.
    version=$(apt-cache policy hyprland 2>/dev/null | awk '/Candidate:/ && !found {print $2; found=1}' || true)
    if [ -z "$version" ] || [ "$version" = "(none)" ]; then
        version=$(apt-cache madison hyprland 2>/dev/null | awk 'NR==1 {print $3}' || true)
    fi
    if [ -z "$version" ] || [ "$version" = "(none)" ]; then
        version="unavailable"
    fi
    printf '%s' "$version"
}

get_local_hyprland_tag() {
    local tags_file="./hypr-tags.env"
    local tag
    if [ ! -f "$tags_file" ]; then
        printf '%s' "missing"
        return 0
    fi
    tag=$(awk -F'=' '/^HYPRLAND_TAG=/{print $2; exit}' "$tags_file")
    if [ -z "$tag" ]; then
        tag="unset"
    fi
    printf '%s' "$tag"
}

fetch_latest_hyprland_repo_tag() {
    local release_url="$1"
    local body tag
    body=$(curl -fsSL --retry 3 --retry-delay 1 \
        -H "User-Agent: Debian-Hyprland/install.sh" \
        -H "Accept: application/vnd.github+json" \
        "$release_url" 2>/dev/null || true)
    if [ -n "$body" ]; then
        if command -v jq >/dev/null 2>&1; then
            tag=$(printf '%s' "$body" | jq -r '.tag_name // empty')
        else
            tag=$(printf '%s' "$body" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
        fi
    fi
    if [ -z "${tag:-}" ]; then
        tag=$(git ls-remote --tags --refs "https://github.com/hyprwm/Hyprland.git" 2>/dev/null | awk -F/ '{print $NF}' | sort -V | tail -n1)
    fi
    if [ -z "$tag" ]; then
        tag="unknown"
    fi
    printf '%s' "$tag"
}

normalize_version_for_compare() {
    local value="$1"
    value="${value#v}"
    printf '%s' "$value"
}

repo_tag_is_newer_than_local() {
    local repo_tag="$1"
    local local_tag="$2"
    local normalized_repo normalized_local highest
    case "$repo_tag" in
    "" | unknown | unset | missing | auto | latest) return 1 ;;
    esac
    case "$local_tag" in
    "" | unknown | unset | missing | auto | latest) return 0 ;;
    esac
    normalized_repo="$(normalize_version_for_compare "$repo_tag")"
    normalized_local="$(normalize_version_for_compare "$local_tag")"
    if [ "$normalized_repo" = "$normalized_local" ]; then
        return 1
    fi
    highest=$(printf '%s\n%s\n' "$normalized_repo" "$normalized_local" | sort -V | tail -n1)
    [ "$highest" = "$normalized_repo" ]
}

show_hyprland_version_summary() {
    local debian_version="$1"
    local local_tag="$2"
    local upstream_tag="$3"
    local upstream_url="$4"
    printf "\n${INFO} Hyprland versions detected:\n" | tee -a "$LOG"
    printf "  Debian package (hyprland): %s\n" "$debian_version" | tee -a "$LOG"
    printf "  Local hypr-tags.env (HYPRLAND_TAG): %s\n" "$local_tag" | tee -a "$LOG"
    printf "  Upstream Hyprland (%s): %s\n\n" "$upstream_url" "$upstream_tag" | tee -a "$LOG"
}

_write_nonfree_overlay_sources() {
    # Create/refresh a small overlay sources file enabling ONLY missing components.
    # This prevents duplicate APT targets when some components are already present elsewhere.
    local c suite upd sec file comps=""
    c=$(_detect_codename)
    suite="$c"
    upd="${c}-updates"
    sec="${c}-security"
    file="/etc/apt/sources.list.d/99-debian-nonfree.list"

    # Determine which components are actually missing globally
    if ! _has_component_enabled non-free; then comps+=" non-free"; fi
    if ! _has_component_enabled non-free-firmware; then comps+=" non-free-firmware"; fi
    comps=$(echo "$comps" | sed 's/^ *//')

    # If no components are missing, remove existing overlay (if any) and return
    if [ -z "$comps" ]; then
        sudo rm -f "$file" 2>/dev/null || true
        return 0
    fi

    # Build overlay content with ONLY the missing components
    sudo bash -c "cat > '$file' <<EOF
# Added by Debian-Hyprland installer to enable missing components only.
# Safe overlay: does not modify existing sources.list; remove if undesired.
deb http://deb.debian.org/debian ${suite} ${comps}
# Add deb-src for missing components as well (sources)
deb-src http://deb.debian.org/debian ${suite} ${comps}
EOF"

    # For non-sid suites, add updates and security pockets using only missing comps
    if [ "$c" != "sid" ]; then
        sudo bash -c "cat >> '$file' <<EOF
deb http://deb.debian.org/debian ${upd} ${comps}
deb-src http://deb.debian.org/debian ${upd} ${comps}
deb http://security.debian.org/debian-security ${sec} ${comps}
deb-src http://security.debian.org/debian-security ${sec} ${comps}
EOF"
    fi
}

verify_and_offer_fix_apt_sources() {
    # Unconditionally ensure deb-src is uncommented/enabled
    _enable_deb_src_conservatively
    # Write minimal overlay for missing non-free components (or remove overlay if not needed)
    _write_nonfree_overlay_sources

    # Report status after applying fixes
    local msg=""
    if _has_deb_src_enabled; then
        msg+="\n - deb-src: ${GREEN}ENABLED${RESET}"
    else
        msg+="\n - deb-src: ${YELLOW}MISSING${RESET}"
    fi
    if _has_component_enabled non-free; then
        msg+="\n - non-free: ${GREEN}ENABLED${RESET}"
    else
        msg+="\n - non-free: ${YELLOW}MISSING${RESET}"
    fi
    if _has_component_enabled non-free-firmware; then
        msg+="\n - non-free-firmware: ${GREEN}ENABLED${RESET}"
    else
        msg+="\n - non-free-firmware: ${YELLOW}MISSING${RESET}"
    fi
    echo -e "${INFO} APT sources status (post-fix):${msg}"
}

detect_suite() {
    local c
    c=$(_detect_codename)
    case "$c" in
    trixie | forky | sid)
        echo "$c"
        ;;
    *)
        echo "$c"
        ;;
    esac
}

ensure_trixie_backports_repo() {
    local suite="$1"
    [ "$suite" = "trixie" ] || return 0
    local file="/etc/apt/sources.list.d/99-debian-trixie-backports.list"
    # Check old-style .list format: match trixie-backports as the suite regardless of URL or mirror
    if sudo grep -RhsE '^[[:space:]]*deb[[:space:]]+\S+[[:space:]]+trixie-backports([[:space:]]|$)' \
        /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null | has_match .; then
        # Backports found elsewhere — remove our overlay if previously created
        if sudo test -f "$file"; then
            sudo rm -f "$file" 2>/dev/null || true
        fi
        return 0
    fi
    # Check DEB822 .sources format: match trixie-backports in the Suites: field
    if sudo grep -RhsE '^[[:space:]]*Suites:[[:space:]].*\btrixie-backports\b' \
        /etc/apt/sources.list.d/*.sources 2>/dev/null | has_match .; then
        if sudo test -f "$file"; then
            sudo rm -f "$file" 2>/dev/null || true
        fi
        return 0
    fi
    echo "${INFO} Enabling Debian trixie-backports repository for Hyprland packages..." | tee -a "$LOG"
    sudo bash -c "cat > '$file' <<EOF
# Added by Debian-Hyprland installer for Hyprland package mode on trixie
deb http://deb.debian.org/debian trixie-backports main contrib non-free non-free-firmware
deb-src http://deb.debian.org/debian trixie-backports main contrib non-free non-free-firmware
EOF"
}

debian_hypr_required_packages=(
    hyprland
    xdg-desktop-portal-hyprland
    hypridle
    hyprlock
    hyprpicker
    hyprpolkitagent
)
debian_hypr_optional_packages=(
    hyprpaper
    hyprland-protocols
    hyprland-guiutils
    hyprland-qtutils
    qml6-module-org-hyprland-style
    hyprwayland-scanner
    hyprcursor-util
    hyprlauncher
    hyprland-backgrounds
)

package_available_for_suite() {
    local pkg="$1"
    local suite="$2"
    if [ "$suite" = "trixie" ]; then
        apt-cache madison "$pkg" 2>/dev/null | has_match "trixie-backports" ||
            apt-cache policy "$pkg" 2>/dev/null | has_match "trixie-backports"
    else
        apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"
    fi
}

verify_debian_hypr_packages() {
    local suite="$1"
    local missing=()
    local pkg
    for pkg in "${debian_hypr_required_packages[@]}"; do
        if ! package_available_for_suite "$pkg" "$suite"; then
            missing+=("$pkg")
        fi
    done
    if [ ${#missing[@]} -gt 0 ]; then
        echo "${WARN} Missing required Debian Hyprland packages for suite '$suite': ${missing[*]}" | tee -a "$LOG"
        return 1
    fi
    return 0
}

select_hypr_install_mode() {
    local suite="$1"
    local requested="$2"
    local resolved="$requested"
    if [ "$resolved" = "auto" ]; then
        resolved="source"
    fi
    echo "$resolved"
}

install_debian_hyprland_stack() {
    local suite="$1"
    local install_list=()
    local pkg
    for pkg in "${debian_hypr_required_packages[@]}"; do
        install_list+=("$pkg")
    done
    for pkg in "${debian_hypr_optional_packages[@]}"; do
        if package_available_for_suite "$pkg" "$suite"; then
            install_list+=("$pkg")
        fi
    done
    echo "${INFO} Installing Hyprland from Debian packages: ${install_list[*]}" | tee -a "$LOG"
    if [ "$suite" = "trixie" ]; then
        sudo apt-get install -y -t trixie-backports "${install_list[@]}"
    else
        sudo apt-get install -y "${install_list[@]}"
    fi
}

ensure_libinput_min_version_from_local_debs() {
    local required="1.29"
    local installed
    local deb_dir="$PWD/debs/libinput-testing"
    local libinput10_deb=""
    local libinput_dev_deb=""
    local libinput_bin_deb=""
    local libwacom9_deb=""
    local libwacom_common_deb=""
    local libwacom_dev_deb=""
    local -a install_debs=()

    installed="$(dpkg-query -W -f='${Version}' libinput10 2>/dev/null || true)"
    if [ -n "$installed" ] && dpkg --compare-versions "$installed" ge "$required"; then
        echo "${INFO} libinput10 version $installed satisfies required >= $required." | tee -a "$LOG"
        return 0
    fi

    echo "${WARN} libinput10 version '${installed:-not installed}' is below required >= $required." | tee -a "$LOG"
    echo "${INFO} Attempting local libinput upgrade from $deb_dir" | tee -a "$LOG"

    if [ ! -d "$deb_dir" ]; then
        echo "${ERROR} Local libinput package directory not found: $deb_dir" | tee -a "$LOG"
        return 1
    fi

    libinput10_deb="$(ls -1 "$deb_dir"/libinput10_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libinput_dev_deb="$(ls -1 "$deb_dir"/libinput-dev_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libinput_bin_deb="$(ls -1 "$deb_dir"/libinput-bin_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libwacom9_deb="$(ls -1 "$deb_dir"/libwacom9_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libwacom_common_deb="$(ls -1 "$deb_dir"/libwacom-common_*_all.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libwacom_dev_deb="$(ls -1 "$deb_dir"/libwacom-dev_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"

    if [ -z "$libinput10_deb" ] || [ -z "$libinput_dev_deb" ] || [ -z "$libinput_bin_deb" ] || [ -z "$libwacom_dev_deb" ]; then
        echo "${ERROR} Missing required local .deb files (need libinput10, libinput-bin, libinput-dev, libwacom-dev) in $deb_dir" | tee -a "$LOG"
        return 1
    fi
    [ -n "$libwacom_common_deb" ] && install_debs+=("$libwacom_common_deb")
    [ -n "$libwacom9_deb" ] && install_debs+=("$libwacom9_deb")
    install_debs+=("$libwacom_dev_deb")
    install_debs+=("$libinput10_deb" "$libinput_bin_deb" "$libinput_dev_deb")
    sudo apt-get install -y "${install_debs[@]}" 2>&1 | tee -a "$LOG"

    installed="$(dpkg-query -W -f='${Version}' libinput10 2>/dev/null || true)"
    if [ -n "$installed" ] && dpkg --compare-versions "$installed" ge "$required"; then
        echo "${OK} libinput10 upgraded to $installed (>= $required)." | tee -a "$LOG"
        return 0
    fi

    echo "${ERROR} libinput10 is still '${installed:-not installed}' after local .deb install; required >= $required." | tee -a "$LOG"
    return 1
}

ensure_libglaze_min_version() {
    local required="7.0.0"
    local installed_pkg=""
    local installed_ver=""
    local line pkg ver

    # Check for any installed libglaze* packages via dpkg-query
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        pkg=$(echo "$line" | awk '{print $1}')
        ver=$(echo "$line" | awk '{print $2}')
        if [ -n "$pkg" ] && [ -n "$ver" ]; then
            installed_pkg="$pkg"
            installed_ver="$ver"
            break
        fi
    done < <(dpkg-query -W -f='${Package} ${Version}\n' 'libglaze*' 2>/dev/null || true)

    if [ -n "$installed_pkg" ]; then
        echo "${INFO} Checking ${YELLOW}${installed_pkg}${RESET} (installed: ${installed_ver}, required: >= ${required})..." | tee -a "$LOG"
        if dpkg --compare-versions "$installed_ver" lt "$required"; then
            echo "${WARN} Installed ${installed_pkg} (${installed_ver}) is below required >= ${required}." | tee -a "$LOG"
            echo "${NOTE} Outdated Glaze (< ${required}) lacks glz::generic and causes Hyprland (hyprpm) compilation failures." | tee -a "$LOG"
            echo "${INFO} Removing outdated ${installed_pkg}..." | tee -a "$LOG"
            sudo apt-get purge -y "$installed_pkg" 2>&1 | tee -a "$LOG" || true
            sudo rm -rf /usr/include/glaze /usr/share/glaze 2>/dev/null || true
            echo "${OK} Outdated ${installed_pkg} removed. Hyprland will fetch compatible Glaze via FetchContent." | tee -a "$LOG"
            return 0
        fi
        echo "${OK} ${installed_pkg} version ${installed_ver} satisfies required >= ${required}." | tee -a "$LOG"
        return 0
    fi

    # Check for untracked legacy /usr/include/glaze headers
    if [ -d /usr/include/glaze ]; then
        local cmake_ver_file="/usr/share/glaze/glazeConfigVersion.cmake"
        [ ! -f "$cmake_ver_file" ] && cmake_ver_file="/usr/share/glaze/glaze-config-version.cmake"
        local fs_ver=""
        if [ -f "$cmake_ver_file" ]; then
            fs_ver=$(grep -oP 'set\(PACKAGE_VERSION "\K[^"]+' "$cmake_ver_file" 2>/dev/null || true)
        fi
        if [ -n "$fs_ver" ] && dpkg --compare-versions "$fs_ver" lt "$required"; then
            echo "${WARN} Detected legacy Glaze headers in /usr/include/glaze (version ${fs_ver} < ${required})." | tee -a "$LOG"
            echo "${INFO} Removing outdated /usr/include/glaze to prevent Hyprland compilation conflicts..." | tee -a "$LOG"
            sudo rm -rf /usr/include/glaze /usr/share/glaze 2>/dev/null || true
            echo "${OK} Outdated Glaze directory removed." | tee -a "$LOG"
            return 0
        fi
    fi

    echo "${INFO} libglaze* is not installed; Hyprland will automatically retrieve compatible Glaze (v7.2.0) via CMake FetchContent." | tee -a "$LOG"
    return 0
}

# Warning: End of Life Support
printf "\n%.0s" {1..2}
print_color $YELLOW "
        █▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀█
              KooL's Debian - Hyprland installer
              
            Most Hyprland packages are built from Source

                                NOTICE
        █▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄█

    All Hyprland and associated packages set to install using this script are downloaded and built from source (github)
    
    However, do note that it is downloaded from each individual releases. You can set versions by editing the scripts
    located install-scripts directory.

    These packages are NOT updated automatically. 

    See the HOWTO documentation on how to get next release of Hyprland installed 
    
    BE WARNED!!!!!  Installation will take longer!!


        █▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀█
              
                                NOTE:
                    Hyprland and Dependencies versions              

        █▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄▄█

    
    Thank you!
"
printf "\n%.0s" {1..2}

# Prompt user to continue or exit
read -rp "Do you want to continue with the installation? [y/N]: " confirm
case "$confirm" in
[yY][eE][sS] | [yY])
    echo -e "${OK} Continuing with installation..."
    ;;
*)
    echo -e "${NOTE} You chose not to continue. Exiting..."
    exit 1
    ;;
esac

# Create Directory for Install Logs
if [ ! -d Install-Logs ]; then
    mkdir Install-Logs
fi

# Set the name of the log file to include the current date and time
LOG="Install-Logs/01-Hyprland-Install-Scripts-$(date +%d-%H%M%S).log"

# Check if running as root. If root, script will exit
if [[ $EUID -eq 0 ]]; then
    echo "${ERROR}  This script should ${WARNING}NOT${RESET} be executed as root!! Exiting......." | tee -a "$LOG"
    printf "\n%.0s" {1..2}
    exit 1
fi

# Function to check if the system is Ubuntu
is_ubuntu() {
    # Check for 'Ubuntu' in /etc/os-release
    if grep -q 'Ubuntu' /etc/os-release; then
        return 0
    fi
    return 1
}

# Check if the system is Ubuntu
if is_ubuntu; then
    echo "${WARN}This script is ${WARNING}NOT intended for Ubuntu / Ubuntu Based${RESET}. Refer to ${YELLOW}README for the correct link for Ubuntu-Hyprland project${RESET}" | tee -a "$LOG"
    exit 1
fi

# Debian Trixie compatibility mode
# Some Hypr* components need source-level shims on Debian 13 (trixie) toolchains.
# Default: auto-detect via /etc/os-release
# Overrides:
#   --build-trixie / --no-trixie
#   HYPR_BUILD_TRIXIE=1|0 (env)
TRIXIE_MODE="auto"
PRESET_FILE=""
HYPR_INSTALL_MODE="auto"
HYPR_REFRESH_ALL_TAGS=0
APT_PREP_DONE=0
# Auto mode policy:
#   source-default -> auto mode resolves to source builds (default)
#   debian-default -> auto mode resolves to Debian packages
#   menu           -> auto mode shows interactive source/debian selection menu
HYPR_AUTO_MODE_POLICY="${HYPR_AUTO_MODE_POLICY:-source-default}"

# Parse a small set of supported CLI args (order-independent)
# NOTE: install.sh historically used "$1"/"$2" for --preset; this keeps that working.
args=("$@")
FORCE_REINSTALL=0
TTY_MODE=0
for ((i = 0; i < ${#args[@]}; i++)); do
    case "${args[$i]}" in
    --build-trixie)
        TRIXIE_MODE="on"
        ;;
    --no-trixie)
        TRIXIE_MODE="off"
        ;;
    --force-reinstall)
        FORCE_REINSTALL=1
        ;;
    --mode)
        if [ $((i + 1)) -lt ${#args[@]} ]; then
            HYPR_INSTALL_MODE="${args[$((i + 1))]}"
        fi
        ;;
    --packages)
        HYPR_INSTALL_MODE="debian"
        ;;
    --source)
        HYPR_INSTALL_MODE="source"
        ;;
    --tty)
        TTY_MODE=1
        ;;
    -h | --help)
        print_help
        exit 0
        ;;
    --preset)
        if [ $((i + 1)) -lt ${#args[@]} ]; then
            PRESET_FILE="${args[$((i + 1))]}"
        fi
        ;;
    esac
done

# If env explicitly sets HYPR_BUILD_TRIXIE, honor it.
if [ -n "${HYPR_BUILD_TRIXIE+x}" ]; then
    if [ "${HYPR_BUILD_TRIXIE}" = "1" ]; then
        TRIXIE_MODE="on"
    elif [ "${HYPR_BUILD_TRIXIE}" = "0" ]; then
        TRIXIE_MODE="off"
    fi
fi

# Resolve auto-detection
if [ "$TRIXIE_MODE" = "auto" ]; then
    HYPR_BUILD_TRIXIE=0
    if [ -f /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release || true
        if [ "${ID:-}" = "debian" ] && [ "${VERSION_CODENAME:-}" = "trixie" ]; then
            HYPR_BUILD_TRIXIE=1
        fi
    fi
elif [ "$TRIXIE_MODE" = "on" ]; then
    HYPR_BUILD_TRIXIE=1
else
    HYPR_BUILD_TRIXIE=0
fi
export HYPR_BUILD_TRIXIE

# Install whiptail unless running in --tty mode
if [ "$TTY_MODE" -ne 1 ] && ! command -v whiptail >/dev/null; then
    echo "${NOTE} - whiptail is not installed. Installing..." | tee -a "$LOG"
    sudo apt install -y whiptail
    printf "\n%.0s" {1..1}
fi

printf "\n%.0s" {1..2}
echo -e "\e[35m
	╦╔═┌─┐┌─┐╦    ╦ ╦┬ ┬┌─┐┬─┐┬  ┌─┐┌┐┌┌┬┐
	╠╩╗│ ││ │║    ╠═╣└┬┘├─┘├┬┘│  ├─┤│││ ││ July 2025
	╩ ╩└─┘└─┘╩═╝  ╩ ╩ ┴ ┴  ┴└─┴─┘┴ ┴┘└┘─┴┘ Debian Trixie / SiD
\e[0m"
printf "\n%.0s" {1..1}

DEBIAN_SUITE="$(detect_suite)"
HYPR_UPSTREAM_RELEASE_URL="https://api.github.com/repos/hyprwm/Hyprland/releases/latest"

echo "${INFO} Verifying APT sources (deb-src, non-free, non-free-firmware) before Hyprland version checks..." | tee -a "$LOG"
verify_and_offer_fix_apt_sources
if [ "$DEBIAN_SUITE" = "trixie" ]; then
    ensure_trixie_backports_repo "$DEBIAN_SUITE"
fi
echo "${INFO} Running apt update to discover available Hyprland Debian package version..." | tee -a "$LOG"
sudo apt update
APT_PREP_DONE=1

HYPR_DEBIAN_VERSION="$(get_debian_hyprland_candidate_version)"
HYPR_LOCAL_HYPRLAND_TAG="$(get_local_hyprland_tag)"
HYPR_UPSTREAM_HYPRLAND_TAG="$(fetch_latest_hyprland_repo_tag "$HYPR_UPSTREAM_RELEASE_URL")"
if repo_tag_is_newer_than_local "$HYPR_UPSTREAM_HYPRLAND_TAG" "$HYPR_LOCAL_HYPRLAND_TAG"; then
    HYPR_UPSTREAM_IS_NEWER=1
else
    HYPR_UPSTREAM_IS_NEWER=0
fi
show_hyprland_version_summary "$HYPR_DEBIAN_VERSION" "$HYPR_LOCAL_HYPRLAND_TAG" "$HYPR_UPSTREAM_HYPRLAND_TAG" "$HYPR_UPSTREAM_RELEASE_URL"
if [ "$HYPR_INSTALL_MODE" = "auto" ]; then
    case "$HYPR_AUTO_MODE_POLICY" in
    source-default)
        HYPR_INSTALL_MODE="source"
        echo "${INFO} Defaulting to source build. Use --packages, --mode debian, or the options menu to install from Debian packages." | tee -a "$LOG"
        ;;
    debian-default)
        HYPR_INSTALL_MODE="debian"
        echo "${INFO} auto mode policy '${HYPR_AUTO_MODE_POLICY}': defaulting to Debian packages. Use --source to force source builds." | tee -a "$LOG"
        ;;
    menu)
        if [ "$TTY_MODE" -eq 1 ]; then
            echo "Select Hyprland install method:"
            echo "  1) Build from source using local hypr-tags.env (HYPRLAND_TAG: $HYPR_LOCAL_HYPRLAND_TAG) [DEFAULT]"
            echo "  2) Install Debian packages (hyprland: $HYPR_DEBIAN_VERSION)"
            if [ "$HYPR_UPSTREAM_IS_NEWER" -eq 1 ]; then
                echo "  3) Build from source using latest upstream (HYPRLAND_TAG: $HYPR_UPSTREAM_HYPRLAND_TAG) and update hypr-tags.env (refresh all tags)"
                mode_prompt="[1/2/3]"
            else
                mode_prompt="[1/2]"
            fi
            read -r -p "Choose ${mode_prompt} (default 1): " _mode
            case "${_mode,,}" in
            2 | d | debian) HYPR_INSTALL_MODE="debian" ;;
            3 | l | latest)
                HYPR_INSTALL_MODE="source"
                if [ "$HYPR_UPSTREAM_IS_NEWER" -eq 1 ]; then
                    HYPR_REFRESH_ALL_TAGS=1
                fi
                ;;
            1 | s | source | "" | *) HYPR_INSTALL_MODE="source" ;;
            esac
        else
            menu_text="Detected versions:\nDebian package: $HYPR_DEBIAN_VERSION\nLocal hypr-tags.env (HYPRLAND_TAG): $HYPR_LOCAL_HYPRLAND_TAG\nUpstream latest: $HYPR_UPSTREAM_HYPRLAND_TAG\n\nSelect installation source"
            if [ "$HYPR_UPSTREAM_IS_NEWER" -eq 1 ]; then
                choice=$(whiptail --title "Hyprland install method" --menu "$menu_text" 20 98 8 \
                    s "Build from source using hypr-tags.env (HYPRLAND_TAG: $HYPR_LOCAL_HYPRLAND_TAG) [DEFAULT]" \
                    d "Install Debian packages (hyprland: $HYPR_DEBIAN_VERSION)" \
                    l "Build latest upstream (HYPRLAND_TAG: $HYPR_UPSTREAM_HYPRLAND_TAG) + refresh all tags" 3>&1 1>&2 2>&3) || true
            else
                choice=$(whiptail --title "Hyprland install method" --menu "$menu_text" 18 98 6 \
                    s "Build from source using hypr-tags.env (HYPRLAND_TAG: $HYPR_LOCAL_HYPRLAND_TAG) [DEFAULT]" \
                    d "Install Debian packages (hyprland: $HYPR_DEBIAN_VERSION)" 3>&1 1>&2 2>&3) || true
            fi
            case "$choice" in
            d) HYPR_INSTALL_MODE="debian" ;;
            l)
                HYPR_INSTALL_MODE="source"
                if [ "$HYPR_UPSTREAM_IS_NEWER" -eq 1 ]; then
                    HYPR_REFRESH_ALL_TAGS=1
                fi
                ;;
            s | *) HYPR_INSTALL_MODE="source" ;;
            esac
        fi
        ;;
    *)
        HYPR_INSTALL_MODE="source"
        echo "${WARN} Unknown HYPR_AUTO_MODE_POLICY='$HYPR_AUTO_MODE_POLICY'. Falling back to Source default policy." | tee -a "$LOG"
        ;;
    esac
fi
HYPR_INSTALL_MODE="$(select_hypr_install_mode "$DEBIAN_SUITE" "$HYPR_INSTALL_MODE")"
case "$HYPR_INSTALL_MODE" in
source | debian) ;;
*)
    echo "${ERROR} Invalid --mode value '$HYPR_INSTALL_MODE'. Use: source, debian, auto." | tee -a "$LOG"
    exit 1
    ;;
esac

# Function to remove Hyprland-related Debian packages
purge_deb_hyprland_packages() {
    echo "${INFO} Checking for Hyprland Debian packages..." | tee -a "$LOG"
    local hyprland_packages=(
        hyprland hyprland-plugins hyprland-session
        hyprland-protocols hyprland-guiutils hyprland-qt-support hyprland-qtutils qml6-module-org-hyprland-style
        hyprutils libhyprutils0 libhyprutils-dev
        hyprlang libhyprlang0 libhyprlang-dev
        hyprgraphics libhyprgraphics0 libhyprgraphics-dev
        hyprcursor libhyprcursor0 libhyprcursor-dev
        hyprwayland-scanner
        hyprtoolkit
        hyprwire hyprwire-protocols libhyprwire0 libhyprwire-dev
        aquamarine libaquamarine0 libaquamarine-dev
        hypridle hyprlock hyprpicker hyprpaper hyprsunset hyprlauncher hyprsysteminfo
        hyprpolkitagent hyprpm hyprctl
        xdg-desktop-portal-hyprland
    )
    echo "${INFO} Removing any previously installed .deb packages..." | tee -a "$LOG"
    local pkg
    for pkg in "${hyprland_packages[@]}"; do
        if dpkg -s "$pkg" >/dev/null 2>&1; then
            echo "${NOTE} Purging package: $pkg" | tee -a "$LOG"
            sudo apt-get purge -y "$pkg" 2>&1 | grep -E "(Setting up|Removing|Purging)" | tee -a "$LOG" || true
        fi
    done
    sudo apt-get autoremove -y >/dev/null 2>&1 || true
}

remove_source_hyprland_artifacts() {
    echo "${INFO} Checking for source-installed Hyprland artifacts..." | tee -a "$LOG"
    local hyprland_binaries=(
        "/usr/local/bin/Hyprland"
        "/usr/local/bin/hyprland"
        "/usr/local/bin/start-hyprland"
        "/usr/local/bin/hyprctl"
        "/usr/local/bin/hyprpm"
        "/usr/local/bin/hyprpaper"
        "/usr/local/bin/hyprtoolkit-lua"
        "/usr/local/share/wayland-sessions/hyprland.desktop"
        "/usr/local/share/wayland-sessions/hyprland-uwsm.desktop"
        "/usr/local/lib/pkgconfig/hyprtoolkit.pc"
        "/usr/local/share/pkgconfig/hyprtoolkit.pc"
    )
    local binary
    for binary in "${hyprland_binaries[@]}"; do
        if [ -e "$binary" ]; then
            echo "${NOTE} Removing source artifact: $binary" | tee -a "$LOG"
            sudo rm -f "$binary"
        fi
    done
    # Remove empty local wayland sessions directory (if now unused)
    sudo rmdir /usr/local/share/wayland-sessions 2>/dev/null || true

    # Remove development files from /usr/local
    if [ -d "/usr/local/include/hyprland" ] || [ -d "/usr/local/include/hyprtoolkit" ] || [ -d "/usr/local/lib/cmake/hyprtoolkit" ] ||
        compgen -G "/usr/local/lib/libhypr*" >/dev/null || compgen -G "/usr/local/lib/libaquamarine*" >/dev/null; then
        echo "${INFO} Removing development files from /usr/local..." | tee -a "$LOG"
        sudo rm -rf /usr/local/include/hyprland* 2>/dev/null || true
        sudo rm -rf /usr/local/include/hyprtoolkit* 2>/dev/null || true
        sudo rm -rf /usr/local/include/hyprtoolkit-lua* 2>/dev/null || true
        sudo rm -rf /usr/local/lib/libhypr* 2>/dev/null || true
        sudo rm -rf /usr/local/lib/libaquamarine* 2>/dev/null || true
        sudo rm -rf /usr/local/lib/libypr* 2>/dev/null || true
        sudo rm -rf /usr/local/lib/cmake/hyprtoolkit 2>/dev/null || true
        sudo rm -rf /usr/local/lib/lua/*/hyprtoolkit.so 2>/dev/null || true
    fi

    # Drop the matching pkg-config metadata unconditionally. Leaving it behind
    # while the libraries are gone makes later source builds configure cleanly and
    # then fail to link with "cannot find -lhyprutils": /usr/local/lib/pkgconfig is
    # on pkg-config's default search path, so the stale .pc files are still found.
    local pc_file
    for pc_file in \
        /usr/local/lib/pkgconfig/hyprutils.pc \
        /usr/local/lib/pkgconfig/hyprlang.pc \
        /usr/local/lib/pkgconfig/hyprcursor.pc \
        /usr/local/lib/pkgconfig/aquamarine.pc \
        /usr/local/lib/pkgconfig/hyprgraphics.pc \
        /usr/local/lib/pkgconfig/hyprtoolkit.pc \
        /usr/local/lib/pkgconfig/hyprtoolkit-lua.pc \
        /usr/local/lib/pkgconfig/hyprwire.pc \
        /usr/local/lib/pkgconfig/hyprwire-scanner.pc \
        /usr/local/lib/pkgconfig/hyprwire-protocols.pc \
        /usr/local/share/pkgconfig/hyprland.pc \
        /usr/local/share/pkgconfig/hyprland-protocols.pc; do
        if [ -e "$pc_file" ]; then
            echo "${NOTE} Removing source pkg-config metadata: $pc_file" | tee -a "$LOG"
            sudo rm -f "$pc_file" 2>/dev/null || true
        fi
    done
    sudo ldconfig 2>/dev/null || true

    echo "${OK} Cleanup completed" | tee -a "$LOG"
}

clean_existing_hyprland() {
    purge_deb_hyprland_packages
    remove_source_hyprland_artifacts
    ensure_libglaze_min_version
}

# Welcome / proceed (TTY or whiptail)
if [ "$TTY_MODE" -eq 1 ]; then
    echo "========================================"
    echo "KooL Debian-Hyprland Trixie+ Install Script"
    echo "========================================"
    echo "ATTENTION: Run a full system update and reboot first (recommended)."
    echo "NOTE: On VMs, enable 3D acceleration or Hyprland may not start."
    echo

    if [ "$HYPR_INSTALL_MODE" = "debian" ]; then
        echo "Build method: DEBIAN PACKAGES (suite: $DEBIAN_SUITE, version: $HYPR_DEBIAN_VERSION)"
        if [ "$DEBIAN_SUITE" = "trixie" ]; then
            echo "Trixie mode will enable trixie-backports for Hyprland."
        fi
        read -r -p "Proceed with installation? [y/N]: " _ans
        case "${_ans,,}" in
        y | yes) : ;;
        *)
            echo "${NOTE} You chose not to continue. Exiting..." | tee -a "$LOG"
            exit 1
            ;;
        esac
    else
        echo "Build method: FROM SOURCE (Recommended / Default)"
        echo "Debian packages provide a precompiled, but older version (hyprland: $HYPR_DEBIAN_VERSION)."
        echo
        read -r -p "Change to Debian package build (older Hyprland version)? [y/N]: " _change_deb
        case "${_change_deb,,}" in
        y | yes)
            HYPR_INSTALL_MODE="debian"
            echo
            echo "Build method: DEBIAN PACKAGES (suite: $DEBIAN_SUITE, version: $HYPR_DEBIAN_VERSION)"
            if [ "$DEBIAN_SUITE" = "trixie" ]; then
                echo "Trixie mode will enable trixie-backports for Hyprland."
            fi
            read -r -p "Proceed with installation? [y/N]: " _ans
            case "${_ans,,}" in
            y | yes) : ;;
            *)
                echo "${NOTE} You chose not to continue. Exiting..." | tee -a "$LOG"
                exit 1
                ;;
            esac
            ;;
        *)
            HYPR_INSTALL_MODE="source"
            echo
            echo "Build method: FROM SOURCE (Recommended / Default)"
            read -r -p "Proceed with installation? [y/N]: " _ans
            case "${_ans,,}" in
            y | yes) : ;;
            *)
                echo "${NOTE} You chose not to continue. Exiting..." | tee -a "$LOG"
                exit 1
                ;;
            esac
            ;;
        esac
    fi
else
    # Welcome message using whiptail (for displaying information)
    whiptail --title "KooL Debian-Hyprland Trixie+ (2025) Install Script" \
        --msgbox "Welcome to KooL Debian-Hyprland Trixie+  (2025) Install Script!!!\n\n\
ATTENTION: Run a full system update and Reboot first !!! (Highly Recommended)\n\n\
NOTE: If you are installing on a VM, ensure to enable 3D acceleration otherwise Hyprland may NOT start!" \
        15 80

    if [ "$HYPR_INSTALL_MODE" = "debian" ]; then
        proceed_msg="Build method: DEBIAN PACKAGES (suite: $DEBIAN_SUITE)\n\nHyprland version $HYPR_DEBIAN_VERSION will be installed from Debian package repositories.\nFor Debian trixie this will enable trixie-backports.\n\nShall we proceed?"
        if ! whiptail --title "Proceed with Installation?" --yesno "$proceed_msg" 15 65; then
            echo -e "\n"
            echo "❌ ${INFO} You 🫵 chose ${YELLOW}NOT${RESET} to proceed. ${YELLOW}Exiting...${RESET}" | tee -a "$LOG"
            echo -e "\n"
            exit 1
        fi
    else
        source_msg="Build method: FROM SOURCE (Recommended / Default)\n\nBy default, Hyprland will be built from source for the latest features and fixes.\nDebian packages provide a precompiled, but older version (hyprland: $HYPR_DEBIAN_VERSION).\n\nChange to Debian package build (older Hyprland version)?"
        if whiptail --defaultno --title "Hyprland Build Method" --yesno "$source_msg" 16 70; then
            HYPR_INSTALL_MODE="debian"
            proceed_msg="Build method: DEBIAN PACKAGES (suite: $DEBIAN_SUITE)\n\nHyprland version $HYPR_DEBIAN_VERSION will be installed from Debian packages.\nFor Debian trixie this will enable trixie-backports.\n\nShall we proceed?"
            if ! whiptail --title "Proceed with Installation?" --yesno "$proceed_msg" 15 65; then
                echo -e "\n"
                echo "❌ ${INFO} You 🫵 chose ${YELLOW}NOT${RESET} to proceed. ${YELLOW}Exiting...${RESET}" | tee -a "$LOG"
                echo -e "\n"
                exit 1
            fi
        else
            HYPR_INSTALL_MODE="source"
            proceed_msg="Build method: FROM SOURCE (Recommended / Default)\n\nHyprland and companion components will be built from source.\n\nShall we proceed?"
            if ! whiptail --title "Proceed with Installation?" --yesno "$proceed_msg" 14 65; then
                echo -e "\n"
                echo "❌ ${INFO} You 🫵 chose ${YELLOW}NOT${RESET} to proceed. ${YELLOW}Exiting...${RESET}" | tee -a "$LOG"
                echo -e "\n"
                exit 1
            fi
        fi
    fi
fi

echo "👌 ${OK} 🇵🇭 ${MAGENTA}KooL..${RESET} ${SKY_BLUE}lets continue with the installation...${RESET}" | tee -a "$LOG"

sleep 1
printf "\n%.0s" {1..1}

# install pciutils if detected not installed. Necessary for detecting GPU
if ! dpkg -l | grep -w pciutils >/dev/null; then
    echo "pciutils is not installed. Installing..." | tee -a "$LOG"
    sudo apt install -y pciutils
    printf "\n%.0s" {1..1}
fi

# Ensure flock (util-linux) is available; required by Hyprland-Dots RofiEmoji.sh
if ! command -v flock >/dev/null 2>&1; then
    echo "${NOTE} - flock (util-linux) is not installed. Installing..." | tee -a "$LOG"
    sudo apt install -y util-linux
    printf "\n%.0s" {1..1}
fi

# Path to the install-scripts directory
script_directory=install-scripts

# Function to execute a script if it exists and make it executable
execute_script() {
    local script="$1"
    shift || true
    local script_path="$script_directory/$script"
    local args=("$@")
    if [ -f "$script_path" ]; then
        chmod +x "$script_path"
        if [ -x "$script_path" ]; then
            # Pass flags via env so sub-scripts can react without CLI churn
            if [ "${HYPR_BUILD_TRIXIE:-0}" = "1" ]; then
                HYPR_BUILD_TRIXIE=1 HYPR_FORCE_REINSTALL=${FORCE_REINSTALL:-0} HYPR_INSTALL_MODE="${HYPR_INSTALL_MODE:-}" DEBIAN_SUITE="${DEBIAN_SUITE:-}" bash "$script_path" --build-trixie "${args[@]}"
                return $?
            else
                HYPR_BUILD_TRIXIE=0 HYPR_FORCE_REINSTALL=${FORCE_REINSTALL:-0} HYPR_INSTALL_MODE="${HYPR_INSTALL_MODE:-}" DEBIAN_SUITE="${DEBIAN_SUITE:-}" bash "$script_path" "${args[@]}"
                return $?
            fi
        else
            echo "Failed to make script '$script' executable." | tee -a "$LOG"
            return 1
        fi
    else
        echo "Script '$script' not found in '$script_directory'." | tee -a "$LOG"
        return 1
    fi
}

# Drop dangling pkg-config metadata before a source build. Stale .pc files in
# /usr/local make CMake configure pass while the link fails with
# "cannot find -l<lib>" (see install-scripts/pkgconfig-preflight.sh).
preflight_pkgconfig() {
    local mode="${1:---strict}"
    local script="$script_directory/pkgconfig-preflight.sh"
    [ -f "$script" ] || return 0
    chmod +x "$script" 2>/dev/null || true
    "$script" "$mode" || true
}

# Load centralized Hyprland stack tags if present and export for child scripts
export_hypr_tags_from_file() {
    local tags_file="./hypr-tags.env"
    [ -f "$tags_file" ] || return 0
    while IFS='=' read -r _k _v; do
        [ -z "${_k:-}" ] && continue
        case "$_k" in
        \#*) continue ;;
        *_TAG | WAYLAND_PROTOCOLS_TAG)
            export "$_k"
            ;;
        esac
    done <"$tags_file"
}

reload_hypr_tags() {
    local tags_file="./hypr-tags.env"
    [ -f "$tags_file" ] || return 1
    # shellcheck disable=SC1091
    source "$tags_file"
    export_hypr_tags_from_file
}

refresh_hypr_tags_if_available() {
    local force_all="${1:-0}"
    if [ ! -f ./refresh-hypr-tags.sh ]; then
        echo "${WARN} refresh-hypr-tags.sh not found; skipping tag refresh." | tee -a "$LOG"
        return 1
    fi
    chmod +x ./refresh-hypr-tags.sh || true
    if [ "$force_all" = "1" ]; then
        FORCE=1 ./refresh-hypr-tags.sh --force-update
    else
        ./refresh-hypr-tags.sh
    fi
    reload_hypr_tags
}

# Load centralized Hyprland stack tags if present and export for child scripts
if [ -f "./hypr-tags.env" ]; then
    reload_hypr_tags
    # If core tags are set to auto/latest, refresh to resolve concrete versions
    if [ "${HYPRUTILS_TAG:-}" = "auto" ] || [ "${HYPRUTILS_TAG:-}" = "latest" ] || [ -z "${HYPRUTILS_TAG:-}" ] ||
        [ "${HYPRLANG_TAG:-}" = "auto" ] || [ "${HYPRLANG_TAG:-}" = "latest" ] || [ -z "${HYPRLANG_TAG:-}" ]; then
        refresh_hypr_tags_if_available 0 || true
    fi
fi

#################
## Default values for the options (will be overwritten by preset file if available)
gtk_themes="OFF"
bluetooth="OFF"
thunar="OFF"
ags="OFF"
sddm="OFF"
sddm_theme="OFF"
zsh="OFF"
pokemon="OFF"
rog="OFF"
dots="OFF"
input_group="OFF"
nvidia="OFF"

# Function to load preset file
load_preset() {
    if [ -f "$1" ]; then
        echo "✅ Loading preset: $1"
        source "$1"
    else
        echo "⚠️ Preset file not found: $1. Using default values."
    fi
}

# Check if --preset argument is passed (order-independent)
if [ -n "${PRESET_FILE:-}" ]; then
    load_preset "$PRESET_FILE"
fi

# List of services to check for active login managers
services=("gdm.service" "gdm3.service" "lightdm.service" "lxdm.service")

# Function to check if any login services are active
check_services_running() {
    active_services=() # Array to store active services
    for svc in "${services[@]}"; do
        if systemctl is-active --quiet "$svc"; then
            active_services+=("$svc")
        fi
    done

    if [ ${#active_services[@]} -gt 0 ]; then
        return 0
    else
        return 1
    fi
}

if check_services_running; then
    active_list=$(printf "%s\n" "${active_services[@]}")

    if [ "$TTY_MODE" -eq 1 ]; then
        echo "${WARN} Active non-SDDM login manager(s) detected:"
        echo "$active_list"
        echo "NOTE: SDDM and SDDM theme options will be hidden."
    else
        # Display the active login manager(s) in the whiptail message box
        whiptail --title "Active non-SDDM login manager(s) detected" \
            --msgbox "The following login manager(s) are active:\n\n$active_list\n\nIf you want to install SDDM and SDDM theme, stop and disable first the active services above, and reboot before running this script\nRefer to README on switching to SDDM if you really want SDDM\n\nNOTE: Your option to install SDDM and SDDM theme has now been removed\n\n- Ja " 28 80
    fi
fi

# Check if NVIDIA GPU is detected
nvidia_detected=false
if lspci | grep -i "nvidia" &>/dev/null; then
    nvidia_detected=true
    whiptail --title "NVIDIA GPU Detected" --msgbox "NVIDIA GPU detected in your system.\n\nNOTE: The script will install nvidia-dkms, nvidia-utils, and nvidia-settings if you choose to configure." 12 60
fi

# Initialize the options array for whiptail checklist
options_command=(
    whiptail --title "Select Options" --checklist "Choose options to install or configure\nNOTE: 'SPACEBAR' to select & 'TAB' key to change selection" 28 85 20
)

# Add NVIDIA options if detected
if [ "$nvidia_detected" == "true" ]; then
    options_command+=(
        "nvidia" "Do you want script to configure NVIDIA GPU?" "OFF"
    )
fi

# Check if user is already in the 'input' group
input_group_detected=false
if ! groups "$(whoami)" | has_match '\binput\b'; then
    input_group_detected=true
    whiptail --title "Input Group" --msgbox "You are not currently in the input group.\n\nAdding you to the input group might be necessary for the Waybar keyboard-state functionality." 12 60
fi

# Add 'input_group' option if user is not in input group
if [ "$input_group_detected" == "true" ]; then
    options_command+=(
        "input_group" "Add your USER to input group for some waybar functionality?" "OFF"
    )
fi

# Conditionally add SDDM and SDDM theme options if no active login manager is found
if ! check_services_running; then
    options_command+=(
        "sddm" "Install & configure SDDM login manager?" "OFF"
        "sddm_theme" "Download & Install Additional SDDM theme?" "OFF"
    )
fi

# Add the remaining static options (Quickshell and XDPH now installed by default; removed from menu)
options_command+=(
    "gtk_themes" "Install GTK themes (required for Dark/Light function)" "$gtk_themes"
    "bluetooth" "Do you want script to configure Bluetooth?" "$bluetooth"
    "thunar" "Do you want Thunar file manager to be installed?" "$thunar"
    "ags" "Install AGS v1 for Desktop-Like Overview" "$ags"
    "zsh" "Install zsh shell with Oh-My-Zsh?" "$zsh"
    "pokemon" "Add Pokemon color scripts to your terminal?" "$pokemon"
    "rog" "Are you installing on Asus ROG laptops?" "$rog"
    "dots" "Download and install pre-configured KooL Hyprland dotfiles?" "$dots"
)

# Capture the selected options before the while loop starts
if [ "$TTY_MODE" -eq 1 ]; then
    # Build a simple list of available keys
    available_opts=()
    if [ "$nvidia_detected" == "true" ]; then available_opts+=(nvidia); fi
    if [ "$input_group_detected" == "true" ]; then available_opts+=(input_group); fi
    if ! check_services_running; then available_opts+=(sddm sddm_theme); fi
    available_opts+=(gtk_themes bluetooth thunar ags zsh pokemon rog dots)

    while true; do
        echo "Available options (space-separated):"
        printf '  %s\n' "${available_opts[@]}"
        read -r -p "Enter options to install/configure: " selected_options
        selected_options=$(echo "$selected_options" | tr -d '"' | tr -s ' ')
        if [ -z "$selected_options" ]; then
            echo "${WARN} No options selected. Please enter at least one."
            continue
        fi
        IFS=' ' read -r -a options <<<"$selected_options"
        echo "You selected: ${options[*]}"
        read -r -p "Proceed with these choices? [y/N]: " yn
        case "${yn,,}" in
        y | yes) break ;;
        *) echo "Returning to selection..." ;;
        esac
    done
else
    while true; do
        selected_options=$("${options_command[@]}" 3>&1 1>&2 2>&3)
        if [ $? -ne 0 ]; then
            echo -e "\n"
            echo "❌ ${INFO} You 🫵 cancelled the selection. ${YELLOW}Goodbye!${RESET}" | tee -a "$LOG"
            exit 0
        fi
        if [ -z "$selected_options" ]; then
            whiptail --title "Warning" --msgbox "No options were selected. Please select at least one option." 10 60
            continue
        fi
        selected_options=$(echo "$selected_options" | tr -d '"' | tr -s ' ')
        IFS=' ' read -r -a options <<<"$selected_options"
        dots_selected="OFF"
        for option in "${options[@]}"; do
            if [[ "$option" == "dots" ]]; then
                dots_selected="ON"
                break
            fi
        done
        if [[ "$dots_selected" == "OFF" ]]; then
            if ! whiptail --title "KooL Hyprland Dot Files" --yesno \
                "You have not selected to install the pre-configured KooLDots Hyprland dotfiles.\n\nKindly NOTE that if you proceed without dotfiles, and this is a *new* install, not an *upgrade*, Hyprland will start with default vanilla Hyprland configuration and I won't be able to give you support.\n\nWould you like to continue install without KooL Hyprland Dots or return to choices/options?" \
                --yes-button "Continue" --no-button "Return" 15 90; then
                echo "🔙 Returning to options..." | tee -a "$LOG"
                continue
            else
                echo "${INFO} ⚠️ Continuing WITHOUT the dotfiles installation..." | tee -a "$LOG"
                printf "\n%.0s" {1..1}
            fi
        fi
        confirm_message="You have selected the following options:\n\n"
        for option in "${options[@]}"; do
            confirm_message+=" - $option\n"
        done
        confirm_message+="\nAre you happy with these choices?"
        if ! whiptail --title "Confirm Your Choices" --yesno "$(printf "%s" "$confirm_message")" 25 80; then
            echo -e "\n"
            echo "❌ ${SKY_BLUE}You're not 🫵 happy${RESET}. ${YELLOW}Returning to options...${RESET}" | tee -a "$LOG"
            continue
        fi
        echo "👌 ${OK} You confirmed your choices. Proceeding with ${SKY_BLUE}KooL 🇵🇭 Hyprland Installation...${RESET}" | tee -a "$LOG"
        break
    done
fi

printf "\n%.0s" {1..1}

# Verify APT sources before updating (deb-src + non-free components)
if [ "${APT_PREP_DONE:-0}" -eq 1 ]; then
    echo "${INFO} APT sources and package lists were already refreshed during Hyprland version discovery." | tee -a "$LOG"
else
    echo "${INFO} Verifying APT sources (deb-src, non-free, non-free-firmware)..." | tee -a "$LOG"
    verify_and_offer_fix_apt_sources
    if [ "$DEBIAN_SUITE" = "trixie" ]; then
        ensure_trixie_backports_repo "$DEBIAN_SUITE"
    fi
    echo "${INFO} Running a ${SKY_BLUE}full system update...${RESET}" | tee -a "$LOG"
    sudo apt update
fi

sleep 1
if [ "$HYPR_INSTALL_MODE" = "debian" ]; then
    if ! verify_debian_hypr_packages "$DEBIAN_SUITE"; then
        echo "${WARN} Falling back to source install mode because required Debian packages are unavailable." | tee -a "$LOG"
        HYPR_INSTALL_MODE="source"
    fi
fi

if [ "$HYPR_INSTALL_MODE" = "debian" ]; then
    remove_source_hyprland_artifacts
    execute_script "02-pre-cleanup.sh"
    echo "${INFO} Installing ${SKY_BLUE}necessary fonts...${RESET}" | tee -a "$LOG"
    sleep 1
    execute_script "fonts.sh" || {
        echo "${ERROR:-[ERROR]} Fonts installation failed" | tee -a "$LOG"
        exit 1
    }
    echo "${INFO} Installing ${SKY_BLUE}KooL Hyprland packages from Debian repositories...${RESET}" | tee -a "$LOG"
    sleep 1
    install_debian_hyprland_stack "$DEBIAN_SUITE"
    echo "${INFO} Installing ${SKY_BLUE}KooL Hyprland runtime/support packages...${RESET}" | tee -a "$LOG"
    sleep 1
    execute_script "01-hypr-pkgs.sh" || {
        echo "${ERROR:-[ERROR]} Hyprland packages installation failed" | tee -a "$LOG"
        exit 1
    }
    sleep 1
    execute_script "wallust.sh"
    sleep 1
    execute_script "swww.sh" || echo "${WARN} awww/swww build failed — wallpaper daemon may be missing. Check Install-Logs/." | tee -a "$LOG"
    sleep 1
    echo "${INFO} Installing ${SKY_BLUE}rofi (wayland)...${RESET}" | tee -a "$LOG"
    execute_script "rofi-wayland.sh" || echo "${WARN} rofi-wayland build failed — rofi may be missing. Check Install-Logs/." | tee -a "$LOG"
    sudo ldconfig 2>/dev/null || true
else
    # Remove any Debian-provided Hyprland stack packages before source builds
    clean_existing_hyprland
    # execute pre clean up
    execute_script "02-pre-cleanup.sh"

    echo "${INFO} Installing ${SKY_BLUE}necessary dependencies...${RESET}" | tee -a "$LOG"
    sleep 1
    execute_script "00-dependencies.sh" || {
        echo "${ERROR:-[ERROR]} Dependencies installation failed" | tee -a "$LOG"
        exit 1
    }
    ensure_libinput_min_version_from_local_debs || {
        echo "${ERROR:-[ERROR]} libinput requirement setup failed" | tee -a "$LOG"
        exit 1
    }
    ensure_libglaze_min_version

    echo "${INFO} Installing ${SKY_BLUE}necessary fonts...${RESET}" | tee -a "$LOG"
    sleep 1
    execute_script "fonts.sh" || {
        echo "${ERROR:-[ERROR]} Fonts installation failed" | tee -a "$LOG"
        exit 1
    }

    # Build from source
    # Optional: refresh tags before building the Hyprland stack
    # Set FETCH_LATEST=1 to opt-in (default is no-refresh to honor pinned tags)
    if [ "${HYPR_REFRESH_ALL_TAGS:-0}" = "1" ]; then
        echo "${INFO} Updating hypr-tags.env to latest upstream tags before source build..." | tee -a "$LOG"
        refresh_hypr_tags_if_available 1 || true
    elif [ "${FETCH_LATEST:-0}" = "1" ]; then
        refresh_hypr_tags_if_available 0 || true
    fi

    echo "${INFO} Installing ${SKY_BLUE}KooL Hyprland packages from source...${RESET}" | tee -a "$LOG"
    sleep 1
    execute_script "01-hypr-pkgs.sh" || {
        echo "${ERROR:-[ERROR]} Hyprland packages installation failed" | tee -a "$LOG"
        exit 1
    }
    sleep 1
    # A source install rewrites each module's pkg-config metadata, so pruning
    # dangling entries left over from a previous Debian package mode run is safe.
    preflight_pkgconfig --prune
    execute_script "hyprutils.sh"
    sleep 1
    execute_script "hyprlang.sh"
    sleep 1
    execute_script "hyprcursor.sh"
    sleep 1
    execute_script "hyprwayland-scanner.sh"
    sleep 1
    execute_script "aquamarine.sh"
    sleep 1
    execute_script "hyprgraphics.sh"
    sleep 1
    execute_script "hyprland-qt-support.sh"
    sleep 1
    execute_script "hyprtoolkit.sh"
    sleep 1
    execute_script "hyprtoolkit-lua.sh"
    sleep 1
    execute_script "hyprland-guiutils.sh"
    sleep 1
    execute_script "hyprland-protocols.sh"
    sleep 1
    # Ensure wayland-protocols (from source) is installed to satisfy Hyprland's >= 1.45 requirement
    execute_script "wayland-protocols-src.sh"
    sleep 1
    execute_script "xkbcommon.sh"
    sleep 1
    # Build hyprwire before Hyprland (required by Hyprland >= 0.53)
    execute_script "hyprwire.sh"
    sleep 1
    execute_script "hyprland.sh" || {
        echo "${ERROR:-[ERROR]} Hyprland installation failed" | tee -a "$LOG"
        exit 1
    }
    sleep 1
    execute_script "hyprpolkitagent.sh"
    sleep 1
    execute_script "wallust.sh"
    sleep 1
    execute_script "swww.sh"
    sleep 1
    execute_script "rofi-wayland.sh"
    sleep 1
    execute_script "hyprlock.sh"
    sleep 1
    execute_script "hypridle.sh"
    sleep 1
    execute_script "hyprpicker.sh"
    sleep 1
    execute_script "hyprpaper.sh"
    sleep 1
    execute_script "hyprshutdown.sh"
    sleep 1
    execute_script "hyprpwcenter.sh"
    sleep 1
    execute_script "hyprtavern.sh"
    sleep 1
    execute_script "hyprsunset.sh"
    sleep 1
    execute_script "hyprlauncher.sh"
    sleep 1
    execute_script "hyprsysteminfo.sh"
    sleep 1
    execute_script "hypriv.sh"

    # Ensure /usr/local/lib is in the dynamic linker search path.
    # Many Hypr* components install shared libraries into /usr/local/lib; without this,
    # tools like hyprctl can fail to load (e.g. missing libhyprwire.so.*).
    if ! sudo grep -qxF "/usr/local/lib" /etc/ld.so.conf.d/usr-local.conf 2>/dev/null; then
        echo "/usr/local/lib" | sudo tee -a /etc/ld.so.conf.d/usr-local.conf >/dev/null
    fi
    sudo ldconfig 2>/dev/null || true
fi

# Quickshell and XDG-Desktop-Portal-Hyprland are installed by default;
# they are no longer offered as optional menu choices.
echo "${INFO} Installing ${SKY_BLUE}Quickshell (desktop overview)...${RESET}" | tee -a "$LOG"
sleep 1
execute_script "quickshell.sh" || {
    echo "${ERROR:-[ERROR]} Quickshell installation failed - desktop overview requires Quickshell (qs). Check Install-Logs/." | tee -a "$LOG"
    exit 1
}

echo "${INFO} Installing ${SKY_BLUE}xdg-desktop-portal-hyprland (screen sharing)...${RESET}" | tee -a "$LOG"
sleep 1
execute_script "xdph.sh" || echo "${WARN} xdg-desktop-portal-hyprland installation failed - screen sharing may not work. Check Install-Logs/." | tee -a "$LOG"

echo "${INFO} Installing ${SKY_BLUE}Yazi file manager...${RESET}" | tee -a "$LOG"
sleep 1
execute_script "yazi.sh" || {
    echo "${ERROR:-[ERROR]} Yazi installation failed" | tee -a "$LOG"
    exit 1
}

#execute_script "imagemagick.sh" #this is for compiling from source. 07 Sep 2024

sleep 1
echo "${INFO} Building and installing ${SKY_BLUE}Waybar from source${RESET} (required for Hyprland Lua workflow)..." | tee -a "$LOG"
execute_script "waybar.sh" || {
    echo "${ERROR:-[ERROR]} Waybar build failed" | tee -a "$LOG"
    exit 1
}

sleep 1
# Clean up the selected options (remove quotes and trim spaces)
selected_options=$(echo "$selected_options" | tr -d '"' | tr -s ' ')

# Convert selected options into an array (splitting by spaces)
IFS=' ' read -r -a options <<<"$selected_options"

# Helper to prompt for NVIDIA mode (tty or whiptail)
prompt_nvidia_mode() {
    local mode="debian"
    if [ "$TTY_MODE" -eq 1 ]; then
        echo "Choose NVIDIA driver source:"
        echo "  d) Debian repo (nvidia-driver)"
        echo "  n) NVIDIA CUDA repo (cuda-drivers, proprietary)"
        echo "  o) NVIDIA CUDA repo (nvidia-open, open kernel modules)"
        read -r -p "Select [d/N/o] (default d): " ans
        case "${ans,,}" in
        o | open) mode="open" ;;
        n | nv | nvidia) mode="nvidia" ;;
        d | "" | *) mode="debian" ;;
        esac
    else
        local choice
        choice=$(whiptail --title "NVIDIA driver source" --menu "Select installation source" 15 68 5 \
            d "Debian repo (nvidia-driver)" \
            n "NVIDIA CUDA repo (cuda-drivers, proprietary)" \
            o "NVIDIA CUDA repo (nvidia-open, open kernel modules)" 3>&1 1>&2 2>&3) || true
        case "$choice" in
        o) mode="open" ;;
        n) mode="nvidia" ;;
        d | *) mode="debian" ;;
        esac
    fi
    printf '%s' "$mode"
}

# Loop through selected options
for option in "${options[@]}"; do
    case "$option" in
    sddm)
        if check_services_running; then
            active_list=$(printf "%s\n" "${active_services[@]}")
            whiptail --title "Error" --msgbox "One of the following login services is running:\n$active_list\n\nPlease stop & disable it or DO not choose SDDM." 12 60
            exec "$0"
        else
            echo "${INFO} Installing and configuring ${SKY_BLUE}SDDM...${RESET}" | tee -a "$LOG"
            execute_script "sddm.sh"
        fi
        ;;
    nvidia)
        echo "${INFO} Configuring ${SKY_BLUE}nvidia stuff${RESET}" | tee -a "$LOG"
        nv_mode=$(prompt_nvidia_mode)
        echo "${INFO} Using NVIDIA mode: ${YELLOW}${nv_mode}${RESET}" | tee -a "$LOG"
        execute_script "nvidia.sh" --mode="${nv_mode}"
        ;;
    gtk_themes)
        echo "${INFO} Installing ${SKY_BLUE}GTK themes...${RESET}" | tee -a "$LOG"
        execute_script "gtk_themes.sh"
        ;;
    input_group)
        echo "${INFO} Adding user into ${SKY_BLUE}input group...${RESET}" | tee -a "$LOG"
        execute_script "InputGroup.sh"
        ;;
    ags)
        echo "${INFO} Installing ${SKY_BLUE}AGS v1 for Desktop Overview...${RESET}" | tee -a "$LOG"
        execute_script "ags.sh"
        ;;
    bluetooth)
        echo "${INFO} Configuring ${SKY_BLUE}Bluetooth...${RESET}" | tee -a "$LOG"
        execute_script "bluetooth.sh"
        ;;
    thunar)
        echo "${INFO} Installing ${SKY_BLUE}Thunar file manager...${RESET}" | tee -a "$LOG"
        execute_script "thunar.sh"
        execute_script "thunar_default.sh"
        ;;
    sddm_theme)
        echo "${INFO} Downloading & Installing ${SKY_BLUE}Additional SDDM theme...${RESET}" | tee -a "$LOG"
        execute_script "sddm_theme.sh"
        ;;
    zsh)
        echo "${INFO} Installing ${SKY_BLUE}zsh with Oh-My-Zsh...${RESET}" | tee -a "$LOG"
        execute_script "zsh.sh"
        ;;
    pokemon)
        echo "${INFO} Adding ${SKY_BLUE}Pokemon color scripts to terminal...${RESET}" | tee -a "$LOG"
        execute_script "zsh_pokemon.sh"
        ;;
    rog)
        echo "${INFO} Installing ${SKY_BLUE}ROG laptop packages...${RESET}" | tee -a "$LOG"
        execute_script "rog.sh"
        ;;
    dots)
        echo "${INFO} Installing pre-configured ${SKY_BLUE}KooL Hyprland dotfiles...${RESET}" | tee -a "$LOG"
        execute_script "dotfiles-branch.sh" || {
            echo "${ERROR:-[ERROR]} Dotfiles installation failed" | tee -a "$LOG"
            exit 1
        }
        ;;
    *)
        echo "Unknown option: $option" | tee -a "$LOG"
        ;;
    esac
done

# Perform cleanup
printf "\n${OK} Performing some clean up.\n"
files_to_delete=("JetBrainsMono.tar.xz" "VictorMonoAll.zip" "FantasqueSansMono.zip")
for file in "${files_to_delete[@]}"; do
    if [ -e "$file" ]; then
        echo "$file found. Deleting..." | tee -a "$LOG"
        rm "$file"
        echo "$file deleted successfully." | tee -a "$LOG"
    fi
done

clear 2>/dev/null || true

printf "\n%.0s" {1..2}
# final check essential packages if it is installed
execute_script "03-Final-Check.sh"

printf "\n%.0s" {1..1}

# Check if either hyprland or Hyprland files exist in common install locations
if [ -e /usr/local/bin/hyprland ] || [ -f /usr/local/bin/Hyprland ] || [ -e /usr/bin/hyprland ] || [ -f /usr/bin/Hyprland ]; then
    printf "\n ${OK} 👌 Hyprland is installed. However, some essential packages may not be installed. Please see above!"
    printf "\n${CAT} Ignore this message if it states ${YELLOW}All essential packages${RESET} are installed as per above\n"
    sleep 2
    printf "\n%.0s" {1..2}

    printf "${SKY_BLUE}Thank you${RESET} 🫰 for using 🇵🇭 ${MAGENTA}KooL's Hyprland Dots${RESET}. ${YELLOW}Enjoy and Have a good day!${RESET}"
    printf "\n%.0s" {1..2}
    printf '%s\n' "${NOTE} If GUI apps launched with pkexec fail under Wayland, use:"
    printf '%s\n' '  pkexec env -u DISPLAY -u XAUTHORITY WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" GDK_BACKEND=wayland QT_QPA_PLATFORM=wayland <app>'
    printf "\\n%.0s" {1..1}

    printf "\n${NOTE} You can start Hyprland by typing ${SKY_BLUE}Hyprland${RESET} (IF SDDM is not installed) (note the capital H!).\n"
    printf "\n${NOTE} However, it is ${YELLOW}highly recommended to reboot${RESET} your system.\n\n"

    while true; do
        echo -n "${CAT} Would you like to reboot now? (y/n): "
        read HYP
        HYP=$(echo "$HYP" | tr '[:upper:]' '[:lower:]')

        if [[ "$HYP" == "y" || "$HYP" == "yes" ]]; then
            echo "${INFO} Rebooting now..."
            systemctl reboot
            break
        elif [[ "$HYP" == "n" || "$HYP" == "no" ]]; then
            echo "👌 ${OK} You chose NOT to reboot"
            printf "\n%.0s" {1..1}
            # Check if NVIDIA GPU is present
            if lspci | grep -i "nvidia" &>/dev/null; then
                echo "${INFO} HOWEVER ${YELLOW}NVIDIA GPU${RESET} detected. Reminder that you must REBOOT your SYSTEM..."
                printf "\n%.0s" {1..1}
            fi
            break
        else
            echo "${WARN} Invalid response. Please answer with 'y' or 'n'."
        fi
    done
else
    # Print error message if neither package is installed
    printf "\n${WARN} Hyprland is NOT installed. Please check 00_CHECK-time_installed.log and other files in the Install-Logs/ directory..."
    printf "\n%.0s" {1..3}
    exit 1
fi

printf "\n%.0s" {1..2}
