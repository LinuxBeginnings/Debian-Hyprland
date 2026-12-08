#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# hyprpaper (build from source)
# Component: hyprpaper
# Function: Fast wallpaper utility with multi-monitor support and runtime IPC socket control
# GitHub: https://github.com/hyprwm/hyprpaper
# Depends on: hyprgraphics, hyprland-protocols, hyprlang, hyprtoolkit, hyprutils, hyprwayland-scanner, hyprwire, wayland-protocols-src, libwayland-dev, libxkbcommon-dev, libpixman-1-dev, libdrm-dev, libmagic-dev
# Dependency of: Desktop wallpaper daemon in Hyprland sessions

#specific branch or release (fallback)
tag_default="v0.8.4"
if [ -z "${HYPRPAPER_TAG:-}" ]; then
  TAGS_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/hypr-tags.env"
  [ -f "$TAGS_FILE" ] && source "$TAGS_FILE"
fi
TAG_SRC="${HYPRPAPER_TAG:-$tag_default}"
[[ "$TAG_SRC" =~ ^(auto|latest)$ ]] && git_ref="" || git_ref="$TAG_SRC"

DO_INSTALL=1
[ "$1" = "--dry-run" ] || [ "${DRY_RUN}" = "1" ] || [ "${DRY_RUN}" = "true" ] && { DO_INSTALL=0; echo "${NOTE} DRY RUN: install step will be skipped."; }

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PARENT_DIR="$SCRIPT_DIR/.."
cd "$PARENT_DIR" || exit 1
source "$(dirname "$(readlink -f "$0")")/Global_functions.sh"

LOG="Install-Logs/install-$(date +%d-%H%M%S)_hyprpaper.log"
MLOG="$PARENT_DIR/Install-Logs/install-$(date +%d-%H%M%S)_hyprpaper2.log"

# Ensure toolchain & common deps for hypr* projects
COMMON_DEPS=(
  cmake
  ninja-build
  pkg-config
  build-essential
  libwayland-dev
  libxkbcommon-dev
  libpixman-1-dev
  libdrm-dev
  libmagic-dev
)
printf "\n%s - Ensuring ${YELLOW}common build dependencies${RESET} .... \n" "${INFO}"
for PKG in "${COMMON_DEPS[@]}"; do
  install_package "$PKG" 2>&1 | tee -a "$LOG"
  if [ $? -ne 0 ]; then
    echo -e "\e[1A\e[K${ERROR} - ${YELLOW}$PKG${RESET} installation failed; see logs"
    exit 1
  fi
done

# Prefer locally built hypr* libs and scanner when available
export PATH="/usr/local/bin:${PATH}"
if [[ ":${PKG_CONFIG_PATH:-}:" != *":/usr/local/share/pkgconfig:"* ]]; then
  export PKG_CONFIG_PATH="/usr/local/share/pkgconfig:${PKG_CONFIG_PATH:-}"
fi
if [[ ":${PKG_CONFIG_PATH}:" != *":/usr/local/lib/pkgconfig:"* ]]; then
  export PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:${PKG_CONFIG_PATH}"
fi
export CMAKE_PREFIX_PATH="/usr/local:${CMAKE_PREFIX_PATH:-}"

# Ensure hyprwayland-scanner is present
if ! command -v hyprwayland-scanner >/dev/null 2>&1; then
  if [ -x "$PARENT_DIR/install-scripts/hyprwayland-scanner.sh" ]; then
    echo "${NOTE} Installing missing hyprwayland-scanner from source..."
    "$PARENT_DIR/install-scripts/hyprwayland-scanner.sh"
  else
    echo "${WARN} hyprwayland-scanner not found and helper script missing; attempting to proceed."
  fi
fi

# Ensure required hypr* libs are installed (hyprlang, hyprutils, hyprgraphics, hyprtoolkit, hyprwire)
need_lang=0; need_utils=0; need_graphics=0; need_toolkit=0; need_wire=0
pkg-config --exists hyprlang || need_lang=1
pkg-config --exists hyprutils || need_utils=1
pkg-config --exists hyprgraphics || need_graphics=1
pkg-config --exists hyprtoolkit || need_toolkit=1
pkg-config --exists hyprwire || need_wire=1

if [ $need_lang -eq 1 ] && [ -x "$PARENT_DIR/install-scripts/hyprlang.sh" ]; then
  echo "${NOTE} Installing missing hyprlang..."; "$PARENT_DIR/install-scripts/hyprlang.sh"
fi
if [ $need_utils -eq 1 ] && [ -x "$PARENT_DIR/install-scripts/hyprutils.sh" ]; then
  echo "${NOTE} Installing missing hyprutils..."; "$PARENT_DIR/install-scripts/hyprutils.sh"
fi
if [ $need_graphics -eq 1 ] && [ -x "$PARENT_DIR/install-scripts/hyprgraphics.sh" ]; then
  echo "${NOTE} Installing missing hyprgraphics..."; "$PARENT_DIR/install-scripts/hyprgraphics.sh"
fi
if [ $need_toolkit -eq 1 ] && [ -x "$PARENT_DIR/install-scripts/hyprtoolkit.sh" ]; then
  echo "${NOTE} Installing missing hyprtoolkit..."; "$PARENT_DIR/install-scripts/hyprtoolkit.sh"
fi
if [ $need_wire -eq 1 ] && [ -x "$PARENT_DIR/install-scripts/hyprwire.sh" ]; then
  echo "${NOTE} Installing missing hyprwire..."; "$PARENT_DIR/install-scripts/hyprwire.sh"
fi

# Optional but recommended protocols availability
WL_PROTO_DIR=""
for d in /usr/local/share/wayland-protocols /usr/share/wayland-protocols; do [ -d "$d" ] && WL_PROTO_DIR="$d" && break; done
HYP_PROTO_DIR=""
for d in /usr/local/share/hyprland-protocols /usr/share/hyprland-protocols; do [ -d "$d" ] && HYP_PROTO_DIR="$d" && break; done
[ -n "$WL_PROTO_DIR" ]  && export WAYLAND_PROTOCOLS_DIR="$WL_PROTO_DIR"
[ -n "$HYP_PROTO_DIR" ] && export HYPRLAND_PROTOCOLS_DIR="$HYP_PROTO_DIR"

SRC_DIR="$SRC_ROOT/hyprpaper"
rm -rf "$SRC_DIR" 2>/dev/null || true
printf "${INFO} Installing ${YELLOW}hyprpaper ${git_ref:-default-branch}${RESET} ...\n"
if git clone --recursive ${git_ref:+-b "$git_ref"} https://github.com/hyprwm/hyprpaper.git "$SRC_DIR"; then
  cd "$SRC_DIR" || exit 1

  # Compatibility: GCC 14 libstdc++ does not yet provide std::vector::append_range
  MATCHER_CPP="src/config/WallpaperMatcher.cpp"
  if [ -f "$MATCHER_CPP" ] && grep -q 'append_range' "$MATCHER_CPP"; then
    echo "${NOTE} Applying hyprpaper append_range compatibility patch for GCC 14/Debian."
    sed -i 's/m_settings\.append_range(std::move(s));/for (auto\& ss : s) m_settings.emplace_back(std::move(ss));/g' "$MATCHER_CPP"
  fi

  # Compatibility: hyprpaper v0.8.5 ships hw-protocols/hyprpaper_core.xml with its
  # "failed" argument referencing hyprpaper_wallpaper_application_error, an enum the
  # file never declares (it defines applying_error). hyprwire-scanner refuses to
  # generate the protocol, which breaks the build.
  HYPRPAPER_PROTO_XML="hw-protocols/hyprpaper_core.xml"
  if [ -f "$HYPRPAPER_PROTO_XML" ] && grep -q 'hyprpaper_wallpaper_application_error' "$HYPRPAPER_PROTO_XML"; then
    echo "${NOTE} Applying hyprpaper protocol enum fix to $HYPRPAPER_PROTO_XML."
    sed -i 's/hyprpaper_wallpaper_application_error/applying_error/g' "$HYPRPAPER_PROTO_XML"
  fi

  BUILD_DIR="$BUILD_ROOT/hyprpaper"
  rm -rf "$BUILD_DIR" && mkdir -p "$BUILD_DIR"

  # Build with CMake
  CMAKE_FLAGS=(
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_PREFIX=/usr/local
    # No -DCMAKE_CXX_STANDARD here: upstream's CMakeLists sets CMAKE_CXX_STANDARD 23
    # itself, which overrides the cache value, so passing it was redundant.
  )
  [ -n "$WL_PROTO_DIR" ]  && CMAKE_FLAGS+=( -DWAYLAND_PROTOCOLS_DIR="$WL_PROTO_DIR" )
  [ -n "$HYP_PROTO_DIR" ] && CMAKE_FLAGS+=( -DHYPRLAND_PROTOCOLS_DIR="$HYP_PROTO_DIR" )

  if ! cmake -S . -B "$BUILD_DIR" "${CMAKE_FLAGS[@]}" >> "$MLOG" 2>&1; then
    echo -e "${ERROR} CMake configure failed for hyprpaper. See: $MLOG" | tee -a "$MLOG"
    exit 1
  fi
  if ! cmake --build "$BUILD_DIR" -j "$(nproc 2>/dev/null || getconf _NPROCESSORS_CONF)" >> "$MLOG" 2>&1; then
    echo -e "${ERROR} Build failed for hyprpaper. See: $MLOG" | tee -a "$MLOG"
    exit 1
  fi
  if [ $DO_INSTALL -eq 1 ]; then
    if sudo cmake --install "$BUILD_DIR" 2>&1 | tee -a "$MLOG" ; then
      printf "${OK} hyprpaper installed successfully.\n" 2>&1 | tee -a "$MLOG"
    else
      echo -e "${ERROR} Installation failed for hyprpaper." 2>&1 | tee -a "$MLOG"
    fi
  else
    echo "${NOTE} DRY RUN: Skipping installation of hyprpaper ${git_ref:-default-branch}." | tee -a "$MLOG"
  fi
else
  echo -e "${ERROR} Download failed for ${YELLOW}hyprpaper${RESET}" 2>&1 | tee -a "$LOG"
fi
printf "\n%.0s" {1..1}
