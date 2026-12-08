#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# hypriv #
# Component: hypriv
# Function: Lightweight, high-performance Wayland image viewer built with Hyprtoolkit
# GitHub: https://github.com/hyprwm/hypriv
# Depends on: hyprgraphics, hyprtoolkit, hyprutils, libexiv2-dev
# Dependency of: Desktop environment image viewer application

#specific branch or release (fallback)
tag_default="v0.1.0"
if [ -z "${HYPRIV_TAG:-}" ]; then
  TAGS_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/hypr-tags.env"
  [ -f "$TAGS_FILE" ] && source "$TAGS_FILE"
fi
TAG_SRC="${HYPRIV_TAG:-$tag_default}"
[[ "$TAG_SRC" =~ ^(auto|latest)$ ]] && git_ref="" || git_ref="$TAG_SRC"

DO_INSTALL=1
[ "$1" = "--dry-run" ] || [ "${DRY_RUN}" = "1" ] || [ "${DRY_RUN}" = "true" ] && { DO_INSTALL=0; echo "${NOTE} DRY RUN: install step will be skipped."; }

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PARENT_DIR="$SCRIPT_DIR/.."
cd "$PARENT_DIR" || exit 1
source "$(dirname "$(readlink -f "$0")")/Global_functions.sh"

LOG="Install-Logs/install-$(date +%d-%H%M%S)_hypriv.log"
MLOG="install-$(date +%d-%H%M%S)_hypriv2.log"

# Build dependencies for hypriv
hypriv_deps=(
  libexiv2-dev
)

printf "\n%s - Installing ${YELLOW}hypriv dependencies${RESET} .... \n" "${INFO}"
for PKG in "${hypriv_deps[@]}"; do
  install_package "$PKG" 2>&1 | tee -a "$LOG"
done

SRC_DIR="$SRC_ROOT/hypriv"
rm -rf "$SRC_DIR" 2>/dev/null || true
printf "${INFO} Installing ${YELLOW}hypriv ${git_ref:-default-branch}${RESET} ...\n"
if git clone --recursive ${git_ref:+-b "$git_ref"} https://github.com/hyprwm/hypriv.git "$SRC_DIR"; then
    cd "$SRC_DIR" || exit 1
    BUILD_DIR="$BUILD_ROOT/hypriv"
    rm -rf "$BUILD_DIR" && mkdir -p "$BUILD_DIR"
    if [ -f CMakeLists.txt ]; then
        cmake -S . -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE=Release
        cmake --build "$BUILD_DIR" -j "$(nproc 2>/dev/null || getconf _NPROCESSORS_CONF)"
        if [ $DO_INSTALL -eq 1 ]; then
            sudo cmake --install "$BUILD_DIR" 2>&1 | tee -a "$MLOG"
        else
            echo "${NOTE} DRY RUN: skip install" | tee -a "$MLOG"
        fi
    else
        echo "${ERROR} Unknown build system for hypriv" | tee -a "$MLOG"
    fi
    mv "$MLOG" "$PARENT_DIR/Install-Logs/" || true
else
    echo -e "${ERROR} Download failed for ${YELLOW}hypriv${RESET}" 2>&1 | tee -a "$LOG"
fi
printf "\n%.0s" {1..1}
