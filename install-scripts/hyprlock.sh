#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# hyprlock #
# Component: hyprlock
# Function: Fast, GPU-accelerated Wayland screen locker with PAM authentication and rich widget support
# GitHub: https://github.com/hyprwm/hyprlock
# Depends on: hyprgraphics, hyprlang, hyprutils, hyprwayland-scanner, libpam0g-dev, libgbm-dev, libdrm-dev, libmagic-dev, libaudit-dev, libsdbus-c++-dev, libcairo2-dev, libpango1.0-dev
# Dependency of: Hyprland desktop session screen locking

lock=(
	libpam0g-dev
	libgbm-dev
	libdrm-dev
    libmagic-dev
    libaudit-dev
    libsdbus-c++-dev
)

build_dep=(
    pam
)

#specific branch or release (fallback)
tag_default="v0.9.1"
# Override from centralized tags if available
if [ -z "${HYPRLOCK_TAG:-}" ]; then
  TAGS_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/hypr-tags.env"
  [ -f "$TAGS_FILE" ] && source "$TAGS_FILE"
fi
TAG_SRC="${HYPRLOCK_TAG:-$tag_default}"
# Respect auto/latest by not forcing a branch/tag
if [[ "$TAG_SRC" =~ ^(auto|latest)$ ]]; then
  git_ref=""
else
  git_ref="$TAG_SRC"
fi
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

# Set the name of the log file to include the current date and time
LOG="Install-Logs/install-$(date +%d-%H%M%S)_hyprlock.log"
MLOG="install-$(date +%d-%H%M%S)_hyprlock2.log"

# Installation of dependencies
printf "\n%s - Installing ${YELLOW}hyprlock dependencies${RESET} .... \n" "${INFO}"

for PKG1 in "${lock[@]}"; do
  re_install_package "$PKG1" "$LOG"
done

for PKG1 in "${build_dep[@]}"; do
  build_dep "$PKG1" "$LOG"
done

# Check if hyprlock directory exists and remove it (under build/src)
SRC_DIR="$SRC_ROOT/hyprlock"
if [ -d "$SRC_DIR" ]; then
    rm -rf "$SRC_DIR"
fi

# Clone and build hyprlock
printf "${INFO} Installing ${YELLOW}hyprlock ${git_ref:-default-branch}${RESET} ...\n"
if git clone --recursive ${git_ref:+-b "$git_ref"} https://github.com/hyprwm/hyprlock.git "$SRC_DIR"; then
    cd "$SRC_DIR" || exit 1
    # Compatibility: Hyprutils shared pointers now use explicit bool conversion.
    # Older code returning shared pointers directly from bool functions fails.
    SEAT_CPP="src/core/Seat.cpp"
    if [ -f "$SEAT_CPP" ] && grep -q 'return[[:space:]]*m_pSeat[[:space:]]*;' "$SEAT_CPP"; then
        echo "${NOTE} Applying hyprlock shared-pointer bool compatibility patch."
        sed -ri 's/return[[:space:]]*m_pSeat[[:space:]]*;/return static_cast<bool>(m_pSeat);/g' "$SEAT_CPP"
    fi
    BUILD_DIR="$BUILD_ROOT/hyprlock"
    rm -rf "$BUILD_DIR" && mkdir -p "$BUILD_DIR"
	cmake --no-warn-unused-cli -DCMAKE_BUILD_TYPE:STRING=Release -S . -B "$BUILD_DIR"
	cmake --build "$BUILD_DIR" --config Release --target hyprlock -j`nproc 2>/dev/null || getconf _NPROCESSORS_CONF`
    if [ $DO_INSTALL -eq 1 ]; then
        if sudo cmake --install "$BUILD_DIR" 2>&1 | tee -a "$MLOG" ; then
            printf "${OK} ${YELLOW}hyprlock ${git_ref:-default}${RESET} installed successfully.\n" 2>&1 | tee -a "$MLOG"
        else
            echo -e "${ERROR} Installation failed for ${YELLOW}hyprlock ${git_ref:-default}${RESET}" 2>&1 | tee -a "$MLOG"
        fi
    else
        echo "${NOTE} DRY RUN: Skipping installation of hyprlock." | tee -a "$MLOG"
    fi
    #moving the addional logs to Install-Logs directory
    mv $MLOG "$PARENT_DIR/Install-Logs/" || true 
    cd ..
else
    echo -e "${ERROR} Download failed for ${YELLOW}hyprlock $tag${RESET}" 2>&1 | tee -a "$LOG"
fi

printf "\n%.0s" {1..2}
