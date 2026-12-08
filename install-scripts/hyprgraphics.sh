#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# Hypr Ecosystem #
# hyprgraphics #
# Component: hyprgraphics
# Function: Intermediate 2D graphics, color space conversion, font handling, and image decoding utility library
# GitHub: https://github.com/hyprwm/hyprgraphics
# Depends on: hyprutils, libcairo2-dev, libmagic-dev, libjpeg-dev, libwebp-dev, libgif-dev, libspng-dev, libjxl-dev, libpango1.0-dev
# Dependency of: hyprland, hyprlock, hyprpaper, hyprpolkitagent, hyprtoolkit, hypriv

hyprgraphics=(
    libmagic-dev
    libjpeg-dev
    libwebp-dev
    libgif-dev
)

#specific branch or release
tag="v0.4.0"
# Auto-source centralized tags if env is unset
if [ -z "${HYPRGRAPHICS_TAG:-}" ]; then
  TAGS_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/hypr-tags.env"
  [ -f "$TAGS_FILE" ] && source "$TAGS_FILE"
fi
# Allow environment override
if [ -n "${HYPRGRAPHICS_TAG:-}" ]; then tag="$HYPRGRAPHICS_TAG"; fi

# Dry-run support
DO_INSTALL=1
if [ "$1" = "--dry-run" ] || [ "${DRY_RUN}" = "1" ] || [ "${DRY_RUN}" = "true" ]; then
    DO_INSTALL=0
    echo "${NOTE} DRY RUN: install step will be skipped."
fi

## WARNING: DO NOT EDIT BEYOND THIS LINE IF YOU DON'T KNOW WHAT YOU ARE DOING! ##
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# Change the working directory to the parent directory of the script
PARENT_DIR="$SCRIPT_DIR/.."
cd "$PARENT_DIR" || { echo "${ERROR} Failed to change directory to $PARENT_DIR"; exit 1; }

# Source the global functions script
if ! source "$(dirname "$(readlink -f "$0")")/Global_functions.sh"; then
  echo "Failed to source Global_functions.sh"
  exit 1
fi

# Prefer source-stack pkg-config metadata first to keep runtime ABI consistent.
export PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:/usr/local/share/pkgconfig:/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/share/pkgconfig"
export CMAKE_PREFIX_PATH="/usr/local:/usr"

# Set the name of the log file to include the current date and time
LOG="Install-Logs/install-$(date +%d-%H%M%S)_hyprgraphics.log"
MLOG="install-$(date +%d-%H%M%S)_hyprgraphics2.log"

# Installation of dependencies
printf "\n%s - Installing ${YELLOW}hyprgraphics dependencies${RESET} .... \n" "${INFO}"

# Resolve the running Debian suite for clearer multi-suite (trixie/forky/sid) messages
SUITE_NAME="${DEBIAN_SUITE:-}"
if [ -z "$SUITE_NAME" ] && [ -r /etc/os-release ]; then
  SUITE_NAME="$(. /etc/os-release 2>/dev/null; printf '%s' "${VERSION_CODENAME:-}")"
fi
[ -n "$SUITE_NAME" ] || SUITE_NAME="unknown"

for PKG1 in "${hyprgraphics[@]}"; do
  re_install_package "$PKG1" 2>&1 | tee -a "$LOG"
  # Verify the package directly: the previous $? check inspected tee, not
  # re_install_package, so a wrong or suite-specific package name only surfaced
  # much later as a confusing CMake failure.
  if dpkg-query -W -f='${Status}' "$PKG1" 2>/dev/null | has_match "ok installed"; then
    continue
  fi
  # Distinguish "not in this suite" from "install failed" so a package rename
  # across trixie/forky/sid reports the real cause.
  if apt-cache policy "$PKG1" 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"; then
    echo -e "\e[1A\e[K${ERROR} - ${YELLOW}$PKG1${RESET} failed to install, Please check the installation logs"
  else
    echo -e "\e[1A\e[K${ERROR} - ${YELLOW}$PKG1${RESET} is not available for suite '${SUITE_NAME}'"
    echo -e "\e[1A\e[K${NOTE} - hyprgraphics requires the libmagic development headers; install the suite equivalent manually"
  fi
  exit 1
done
printf "\n%.0s" {1..1}

# Check if hyprgraphics directory exists and remove it (under build/src)
SRC_DIR="$SRC_ROOT/hyprgraphics"
if [ -d "$SRC_DIR" ]; then
    rm -rf "$SRC_DIR"
fi

# Clone and build 
printf "${INFO} Installing ${YELLOW}hyprgraphics $tag${RESET} ...\n"
if git clone --recursive -b $tag https://github.com/hyprwm/hyprgraphics.git "$SRC_DIR"; then
    cd "$SRC_DIR" || exit 1
    # Compatibility shim for libstdc++ lacking C++23 std::vector::append_range
    if [ -f src/image/Image.cpp ]; then
        sed -i 's/result\.append_range(data);/result.insert(result.end(), data.begin(), data.end());/g' src/image/Image.cpp
    fi
    BUILD_DIR="$BUILD_ROOT/hyprgraphics"
    rm -rf "$BUILD_DIR" && mkdir -p "$BUILD_DIR"
    cmake --no-warn-unused-cli -DCMAKE_BUILD_TYPE:STRING=Release -DCMAKE_INSTALL_PREFIX:PATH=/usr/local -S . -B "$BUILD_DIR"
	cmake --build "$BUILD_DIR" --config Release --target hyprgraphics -j`nproc 2>/dev/null || getconf _NPROCESSORS_CONF`
    if [ $DO_INSTALL -eq 1 ]; then
        if sudo cmake --install "$BUILD_DIR" 2>&1 | tee -a "$MLOG" ; then
            printf "${OK} ${MAGENTA}hyprgraphics $tag${RESET} installed successfully.\n" 2>&1 | tee -a "$MLOG"
        else
            echo -e "${ERROR} Installation failed for ${YELLOW}hyprgraphics $tag${RESET}" 2>&1 | tee -a "$MLOG"
        fi
    else
        echo "${NOTE} DRY RUN: Skipping installation of hyprgraphics $tag."
    fi
    #moving the addional logs to Install-Logs directory
    [ -f "$MLOG" ] && mv "$MLOG" "$PARENT_DIR/Install-Logs/"
    cd ..
else
    echo -e "${ERROR} Download failed for ${YELLOW}hyprgraphics $tag${RESET}" 2>&1 | tee -a "$LOG"
fi

printf "\n%.0s" {1..2}
