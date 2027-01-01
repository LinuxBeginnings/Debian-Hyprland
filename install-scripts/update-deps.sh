#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# Update dependencies and summarize results

usage() {
  cat <<'EOF'
Usage: install-scripts/update-deps.sh [options]

Options:
  -d, --dry-run           Print scripts that would run, then exit.
  -p, --pre-cleanup       Run 0*-pre-cleanup.sh if present.
  -h, --help              Show this help and exit.

Env overrides:
  DEPENDENCIES_SCRIPT     Path to dependencies script
  PACKAGES_SCRIPT         Path to packages script
  WAYBAR_SCRIPT           Path to waybar script
  SWWW_SCRIPT             Path to swww/awww script
  NWG_DOCK_SCRIPT         Path to nwg-dock-hyprland script
  QUICKSHELL_SCRIPT       Path to quickshell script
  XDPH_SCRIPT             Path to xdph script
  QT_SUPPORT_SCRIPT       Path to hyprland-qt-support script
  WITTY_SCRIPT            Path to witty terminal script
  CHECK_SCRIPT            Path to final check script
EOF
}

DRY_RUN=0
INCLUDE_PRE_CLEANUP=0

while [ $# -gt 0 ]; do
  case "$1" in
  -d|--dry-run)
    DRY_RUN=1
    shift
    ;;
  -p|--pre-cleanup)
    INCLUDE_PRE_CLEANUP=1
    shift
    ;;
  -h|--help)
    usage
    exit 0
    ;;
  *)
    echo "Unknown option: $1"
    usage
    exit 1
    ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$SCRIPT_DIR/.."
LOG_DIR="$PARENT_DIR/Install-Logs"

mkdir -p "$LOG_DIR"
cd "$PARENT_DIR" || {
  echo "Failed to change directory to $PARENT_DIR"
  exit 1
}

mapfile -t scripts < <(ls "$SCRIPT_DIR"/0*-*.sh 2>/dev/null | sort)

pick_script() {
  local pattern="$1"
  local s
  for s in "${scripts[@]}"; do
    case "$s" in
      *"$pattern"*) echo "$s"; return 0 ;;
    esac
  done
  return 1
}

DEPENDENCIES_SCRIPT="${DEPENDENCIES_SCRIPT:-$(pick_script "dependencies" || pick_script "base")}"
PACKAGES_SCRIPT="${PACKAGES_SCRIPT:-$(pick_script "hypr-pkgs" || pick_script "pkgs")}"
CHECK_SCRIPT="${CHECK_SCRIPT:-$(pick_script "Final-Check" || pick_script "Final")}"
PRE_CLEANUP_SCRIPT="$(pick_script "pre-cleanup" || true)"
WAYBAR_SCRIPT="${WAYBAR_SCRIPT:-$SCRIPT_DIR/waybar.sh}"
SWWW_SCRIPT="${SWWW_SCRIPT:-$SCRIPT_DIR/swww.sh}"
NWG_DOCK_SCRIPT="${NWG_DOCK_SCRIPT:-$SCRIPT_DIR/nwg-dock-hyprland.sh}"
QUICKSHELL_SCRIPT="${QUICKSHELL_SCRIPT:-$SCRIPT_DIR/quickshell.sh}"
XDPH_SCRIPT="${XDPH_SCRIPT:-$SCRIPT_DIR/xdph.sh}"
QT_SUPPORT_SCRIPT="${QT_SUPPORT_SCRIPT:-$SCRIPT_DIR/hyprland-qt-support.sh}"
WITTY_SCRIPT="${WITTY_SCRIPT:-$SCRIPT_DIR/install-witty-terminal.sh}"

if [ -n "$DEPENDENCIES_SCRIPT" ] && [ ! -f "$DEPENDENCIES_SCRIPT" ]; then
  echo "Script not found: $DEPENDENCIES_SCRIPT"
  exit 1
fi
if [ -n "$PACKAGES_SCRIPT" ] && [ ! -f "$PACKAGES_SCRIPT" ]; then
  echo "Script not found: $PACKAGES_SCRIPT"
  exit 1
fi
if [ -n "$CHECK_SCRIPT" ] && [ ! -f "$CHECK_SCRIPT" ]; then
  echo "Script not found: $CHECK_SCRIPT"
  exit 1
fi
if [ "$INCLUDE_PRE_CLEANUP" -eq 1 ] && [ -n "$PRE_CLEANUP_SCRIPT" ] && [ ! -f "$PRE_CLEANUP_SCRIPT" ]; then
  echo "Script not found: $PRE_CLEANUP_SCRIPT"
  exit 1
fi
if [ -n "$WAYBAR_SCRIPT" ] && [ ! -f "$WAYBAR_SCRIPT" ]; then
  echo "Script not found: $WAYBAR_SCRIPT"
  exit 1
fi
if [ -n "$SWWW_SCRIPT" ] && [ ! -f "$SWWW_SCRIPT" ]; then
  echo "Script not found: $SWWW_SCRIPT"
  exit 1
fi
if [ -n "$NWG_DOCK_SCRIPT" ] && [ ! -f "$NWG_DOCK_SCRIPT" ]; then
  echo "Script not found: $NWG_DOCK_SCRIPT"
  exit 1
fi
if [ -n "$QUICKSHELL_SCRIPT" ] && [ ! -f "$QUICKSHELL_SCRIPT" ]; then
  echo "Script not found: $QUICKSHELL_SCRIPT"
  exit 1
fi
if [ -n "$XDPH_SCRIPT" ] && [ ! -f "$XDPH_SCRIPT" ]; then
  echo "Script not found: $XDPH_SCRIPT"
  exit 1
fi
if [ -n "$QT_SUPPORT_SCRIPT" ] && [ ! -f "$QT_SUPPORT_SCRIPT" ]; then
  echo "Script not found: $QT_SUPPORT_SCRIPT"
  exit 1
fi
if [ -n "$WITTY_SCRIPT" ] && [ ! -f "$WITTY_SCRIPT" ]; then
  echo "Script not found: $WITTY_SCRIPT"
  exit 1
fi

is_witty_installed() {
  command -v witty >/dev/null 2>&1 || [ -x /usr/local/bin/witty ]
}

get_witty_installed_version() {
  local bin="witty"
  if ! command -v witty >/dev/null 2>&1 && [ -x /usr/local/bin/witty ]; then
    bin="/usr/local/bin/witty"
  fi
  "$bin" --version 2>/dev/null | sed -nE 's/^[Ww]itty[[:space:]]+v?([0-9]+(\.[0-9]+)+).*/\1/p' | head -n1
}

get_witty_latest_version() {
  local tag=""
  local release_json=""
  release_json="$(curl -fsSL --connect-timeout 5 -m 10 "https://api.github.com/repos/witty-terminal/witty/releases/latest" 2>/dev/null)" || true
  if [ -n "$release_json" ]; then
    if command -v jq >/dev/null 2>&1; then
      tag="$(printf '%s' "$release_json" | jq -r '.tag_name // empty' 2>/dev/null)"
    elif command -v python3 >/dev/null 2>&1; then
      tag="$(printf '%s' "$release_json" | python3 -c 'import json, sys; data = json.load(sys.stdin); print(data.get("tag_name", ""))' 2>/dev/null)"
    fi
    if [ -z "$tag" ]; then
      tag="$(printf '%s' "$release_json" | sed -nE 's/.*"tag_name":[[:space:]]*"([^"]+)".*/\1/p' | head -n1)"
    fi
  fi
  if [ -z "$tag" ]; then
    local eff_url
    eff_url="$(curl -fsSLI --connect-timeout 5 -m 10 -o /dev/null -w "%{url_effective}" "https://github.com/witty-terminal/witty/releases/latest" 2>/dev/null)" || true
    if [ -n "$eff_url" ] && [ "$eff_url" != "https://github.com/witty-terminal/witty/releases/latest" ]; then
      tag="$(basename "$eff_url")"
    fi
  fi
  tag="${tag#v}"
  printf '%s' "$tag"
}

witty_needs_update() {
  if ! is_witty_installed; then
    return 1
  fi
  local installed_ver latest_ver
  installed_ver="$(get_witty_installed_version)"
  if [ -z "$installed_ver" ]; then
    return 0
  fi
  latest_ver="$(get_witty_latest_version)"
  if [ -z "$latest_ver" ]; then
    return 1
  fi
  if command -v dpkg >/dev/null 2>&1; then
    dpkg --compare-versions "$installed_ver" lt "$latest_ver"
    return $?
  fi
  if [ "$installed_ver" != "$latest_ver" ] && [ "$(printf '%s\n%s\n' "$installed_ver" "$latest_ver" | sort -V | head -n1)" = "$installed_ver" ]; then
    return 0
  fi
  return 1
}

# `grep -q` exits as soon as it matches, which can kill a streaming producer with SIGPIPE
# (141) and, under `set -o pipefail`, abort the run. `grep -c` reads its input to EOF and
# reports the same 0/1 status, so package checks use it and discard the count. This mirrors
# the helper in Global_functions.sh, which this orchestrator does not source because the
# module helpers install an ERR trap and create build directories.
has_match() { grep -c "$@" >/dev/null; }

# Quickshell is a critical requirement: run the installer when qs is missing,
# is a legacy /usr/local build, or is older than 0.3.1.
quickshell_needs_install() {
  local min_ver="0.3.1"
  if [ -e /usr/local/bin/quickshell ] || [ -e /usr/local/bin/qs ] || [ -e /usr/local/bin/qs-system ]; then
    return 0
  fi
  if ! command -v qs >/dev/null 2>&1; then
    return 0
  fi
  local ver
  ver="$(qs --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1)"
  if [ -z "$ver" ]; then
    return 0
  fi
  if [ "$(printf '%s\n%s\n' "$min_ver" "$ver" | sort -V | head -n1)" != "$min_ver" ]; then
    return 0
  fi
  return 1
}

is_xdph_installed() {
  if dpkg-query -W -f='${Status}' "xdg-desktop-portal-hyprland" 2>/dev/null | has_match "install ok installed"; then
    return 0
  fi
  local p
  for p in /usr/lib/xdg-desktop-portal-hyprland \
      /usr/libexec/xdg-desktop-portal-hyprland \
      /usr/local/libexec/xdg-desktop-portal-hyprland; do
    if [ -x "$p" ]; then
      for portal in /usr/share/xdg-desktop-portal/portals/hyprland.portal \
          /usr/local/share/xdg-desktop-portal/portals/hyprland.portal; do
        [ -f "$portal" ] && return 0
      done
    fi
  done
  return 1
}

is_qml_hyprland_style_loadable() {
  local dir
  for dir in /usr/lib/*/qt6/qml/org/hyprland/style \
      /usr/lib/qt6/qml/org/hyprland/style \
      /usr/local/lib/*/qt6/qml/org/hyprland/style \
      /usr/local/lib/qt6/qml/org/hyprland/style; do
    [ -d "$dir" ] || continue
    [ -f "$dir/qmldir" ] || continue
    compgen -G "$dir/*.qml" >/dev/null && return 0
  done
  return 1
}

is_lua_installed() {
  if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "install ok installed" && \
     dpkg-query -W -f='${Status}' "liblua5.5-dev" 2>/dev/null | has_match "install ok installed"; then
    return 0
  fi
  if dpkg-query -W -f='${Status}' "lua5.4" 2>/dev/null | has_match "install ok installed" && \
     dpkg-query -W -f='${Status}' "liblua5.4-dev" 2>/dev/null | has_match "install ok installed"; then
    return 0
  fi
  return 1
}

is_foot_installed() {
  command -v foot >/dev/null 2>&1 && \
    dpkg-query -W -f='${Status}' "foot-themes" 2>/dev/null | has_match "install ok installed"
}

ensure_lua() {
  if is_lua_installed; then
    return 0
  fi

  echo
  echo "Lua runtime or dev libraries missing. Checking for lua5.5 and liblua5.5-dev..."
  local lua55_ok=0
  if apt-cache policy "lua5.5" 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)" && \
     apt-cache policy "liblua5.5-dev" 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"; then
    if sudo apt-get install -y lua5.5 liblua5.5-dev 2>&1 | tee -a "$PACKAGES_LOG"; then
      if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "install ok installed" && \
         dpkg-query -W -f='${Status}' "liblua5.5-dev" 2>/dev/null | has_match "install ok installed"; then
        lua55_ok=1
        echo "Successfully installed Lua 5.5." | tee -a "$PACKAGES_LOG"
      fi
    fi
  fi

  if [ "$lua55_ok" -eq 0 ]; then
    echo "Lua 5.5 not available or failed to install. Falling back to Lua 5.4." | tee -a "$PACKAGES_LOG"
    if ! sudo apt-get install -y lua5.4 liblua5.4-dev 2>&1 | tee -a "$PACKAGES_LOG"; then
      echo "Failed to install Lua 5.4." | tee -a "$PACKAGES_LOG"
    fi
  fi
}

if [ "$DRY_RUN" -eq 1 ]; then
  echo "Dry run. Scripts that would execute:"
  [ -n "$DEPENDENCIES_SCRIPT" ] && echo "  dependencies: $DEPENDENCIES_SCRIPT"
  [ -n "$PACKAGES_SCRIPT" ] && echo "  packages: $PACKAGES_SCRIPT"
  [ "$INCLUDE_PRE_CLEANUP" -eq 1 ] && [ -n "$PRE_CLEANUP_SCRIPT" ] && echo "  pre-cleanup: $PRE_CLEANUP_SCRIPT"
  [ -n "$WAYBAR_SCRIPT" ] && echo "  waybar (source build): $WAYBAR_SCRIPT"
  if ! command -v awww >/dev/null 2>&1; then
    [ -n "$SWWW_SCRIPT" ] && echo "  swww/awww: $SWWW_SCRIPT (awww not installed)"
  else
    echo "  swww/awww: skipped (awww already installed at $(command -v awww))"
  fi
  if ! command -v nwg-dock-hyprland >/dev/null 2>&1; then
    [ -n "$NWG_DOCK_SCRIPT" ] && echo "  nwg-dock-hyprland: $NWG_DOCK_SCRIPT (nwg-dock-hyprland not installed)"
  else
    echo "  nwg-dock-hyprland: skipped (nwg-dock-hyprland already installed at $(command -v nwg-dock-hyprland))"
  fi
  if quickshell_needs_install; then
    if command -v qs >/dev/null 2>&1; then
      [ -n "$QUICKSHELL_SCRIPT" ] && echo "  quickshell: $QUICKSHELL_SCRIPT (outdated < 0.3.1 or legacy /usr/local build detected)"
    else
      [ -n "$QUICKSHELL_SCRIPT" ] && echo "  quickshell: $QUICKSHELL_SCRIPT (qs not installed)"
    fi
  else
    echo "  quickshell: skipped (already >= 0.3.1 at $(command -v qs))"
  fi
  if ! is_xdph_installed; then
    [ -n "$XDPH_SCRIPT" ] && echo "  xdg-desktop-portal-hyprland: $XDPH_SCRIPT (not installed or missing hyprland.portal)"
  else
    echo "  xdg-desktop-portal-hyprland: skipped (backend and hyprland.portal present)"
  fi
  if ! is_qml_hyprland_style_loadable; then
    [ -n "$QT_SUPPORT_SCRIPT" ] && echo "  hyprland-qt-support: $QT_SUPPORT_SCRIPT (org.hyprland.style QML module missing)"
  else
    echo "  hyprland-qt-support: skipped (org.hyprland.style present)"
  fi
  if ! is_lua_installed; then
    echo "  lua: not installed (will check for lua5.5/liblua5.5-dev, fallback to lua5.4/liblua5.4-dev)"
  else
    if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "install ok installed"; then
      echo "  lua: skipped (Lua 5.5 already installed)"
    else
      echo "  lua: skipped (Lua 5.4 already installed)"
    fi
  fi
  if ! is_foot_installed; then
    echo "  foot terminal / themes: not installed (will install foot foot-themes)"
  else
    echo "  foot terminal / themes: skipped (already installed at $(command -v foot))"
  fi
  if is_witty_installed; then
    local_witty_ver="$(get_witty_installed_version)"
    latest_witty_ver="$(get_witty_latest_version)"
    if witty_needs_update; then
      [ -n "$WITTY_SCRIPT" ] && echo "  witty terminal: $WITTY_SCRIPT (update available: ${local_witty_ver:-unknown} -> ${latest_witty_ver:-latest})"
    else
      echo "  witty terminal: skipped (already up-to-date at ${local_witty_ver:-unknown})"
    fi
  fi
  [ -n "$CHECK_SCRIPT" ] && echo "  final check: $CHECK_SCRIPT"
  exit 0
fi

RUN_STAMP="$(date +%d-%H%M%S)"
DEPENDENCIES_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_dependencies.log"
PACKAGES_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_packages.log"
PRE_CLEANUP_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_pre-cleanup.log"
WAYBAR_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_waybar.log"
SWWW_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_swww.log"
NWG_DOCK_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_nwg_dock.log"
QUICKSHELL_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_quickshell.log"
XDPH_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_xdph.log"
QT_SUPPORT_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_qt_support.log"
WITTY_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_witty.log"
CHECK_LOG="$LOG_DIR/update-deps-${RUN_STAMP}_check.log"

strip_ansi() {
  sed -r 's/\x1B\[[0-9;]*[mK]//g'
}

dependencies_status=0
packages_status=0
pre_cleanup_status=0
waybar_status=0
swww_status=0
nwg_dock_status=0
quickshell_status=0
xdph_status=0
qt_support_status=0
witty_status=0
witty_ran=0
check_status=0

if [ -n "$DEPENDENCIES_SCRIPT" ]; then
  echo "Running dependencies script: $(basename "$DEPENDENCIES_SCRIPT")"
  bash "$DEPENDENCIES_SCRIPT" 2>&1 | tee "$DEPENDENCIES_LOG"
  dependencies_status=${PIPESTATUS[0]}
fi

if [ -n "$PACKAGES_SCRIPT" ]; then
  echo
  echo "Running packages script: $(basename "$PACKAGES_SCRIPT")"
  bash "$PACKAGES_SCRIPT" 2>&1 | tee "$PACKAGES_LOG"
  packages_status=${PIPESTATUS[0]}
fi

# qalculate-gtk backs the SUPER ALT C calculator keybind and hypr-pkgs installs it, so this
# only repairs a partial or older run. Without it the keybind silently does nothing.
if ! command -v qalculate-gtk >/dev/null 2>&1; then
  echo
  echo "qalculate-gtk not found. Installing it for the SUPER ALT C calculator keybind."
  if ! sudo apt-get install -y qalculate-gtk 2>&1 | tee -a "$PACKAGES_LOG"; then
    echo "qalculate-gtk install failed; the SUPER ALT C calculator keybind will not work."
  fi
fi

# Ensure foot terminal and foot-themes are installed
if ! is_foot_installed; then
  echo
  echo "foot or foot-themes not found. Installing foot and foot-themes..."
  if ! sudo apt-get install -y foot foot-themes 2>&1 | tee -a "$PACKAGES_LOG"; then
    echo "foot / foot-themes install failed."
  fi
fi

# Ensure Lua is installed (check for lua5.5 / liblua5.5-dev, fallback to lua5.4 / liblua5.4-dev on error)
ensure_lua

if [ "$INCLUDE_PRE_CLEANUP" -eq 1 ] && [ -n "$PRE_CLEANUP_SCRIPT" ]; then
  echo
  echo "Running pre-cleanup script: $(basename "$PRE_CLEANUP_SCRIPT")"
  bash "$PRE_CLEANUP_SCRIPT" 2>&1 | tee "$PRE_CLEANUP_LOG"
  pre_cleanup_status=${PIPESTATUS[0]}
fi

if [ -n "$WAYBAR_SCRIPT" ]; then
  echo
  echo "Running waybar source build: $(basename "$WAYBAR_SCRIPT")"
  bash "$WAYBAR_SCRIPT" 2>&1 | tee "$WAYBAR_LOG"
  waybar_status=${PIPESTATUS[0]}
fi

if ! command -v awww >/dev/null 2>&1; then
  if [ -n "$SWWW_SCRIPT" ]; then
    echo
    echo "awww not found. Running swww/awww script: $(basename "$SWWW_SCRIPT")"
    bash "$SWWW_SCRIPT" 2>&1 | tee "$SWWW_LOG"
    swww_status=${PIPESTATUS[0]}
  fi
else
  echo
  echo "awww already installed ($(command -v awww)). Skipping swww/awww script."
fi

if ! command -v nwg-dock-hyprland >/dev/null 2>&1; then
  if [ -n "$NWG_DOCK_SCRIPT" ]; then
    echo
    echo "nwg-dock-hyprland not found. Running nwg-dock-hyprland script: $(basename "$NWG_DOCK_SCRIPT")"
    bash "$NWG_DOCK_SCRIPT" 2>&1 | tee "$NWG_DOCK_LOG"
    nwg_dock_status=${PIPESTATUS[0]}
  fi
else
  echo
  echo "nwg-dock-hyprland already installed ($(command -v nwg-dock-hyprland)). Skipping nwg-dock-hyprland script."
fi

if quickshell_needs_install; then
  if [ -n "$QUICKSHELL_SCRIPT" ]; then
    echo
    if command -v qs >/dev/null 2>&1; then
      echo "Quickshell is outdated (< 0.3.1 or legacy /usr/local/bin build). Running quickshell script: $(basename "$QUICKSHELL_SCRIPT")"
    else
      echo "Quickshell (qs) is not installed. Running quickshell script: $(basename "$QUICKSHELL_SCRIPT")"
    fi
    bash "$QUICKSHELL_SCRIPT" 2>&1 | tee "$QUICKSHELL_LOG"
    quickshell_status=${PIPESTATUS[0]}
  fi
else
  echo
  echo "Quickshell already up-to-date (>= 0.3.1 at $(command -v qs)). Skipping quickshell script."
fi

if ! is_xdph_installed; then
  if [ -n "$XDPH_SCRIPT" ]; then
    echo
    echo "xdg-desktop-portal-hyprland not installed or missing hyprland.portal. Running xdph script: $(basename "$XDPH_SCRIPT")"
    bash "$XDPH_SCRIPT" 2>&1 | tee "$XDPH_LOG"
    xdph_status=${PIPESTATUS[0]}
  fi
else
  echo "xdg-desktop-portal-hyprland already installed with registered portal. Skipping xdph script."
fi

if ! is_qml_hyprland_style_loadable; then
  if [ -n "$QT_SUPPORT_SCRIPT" ]; then
    echo
    echo "org.hyprland.style QML module not found. Running hyprland-qt-support script: $(basename "$QT_SUPPORT_SCRIPT")"
    bash "$QT_SUPPORT_SCRIPT" 2>&1 | tee "$QT_SUPPORT_LOG"
    qt_support_status=${PIPESTATUS[0]}
  fi
else
  echo "org.hyprland.style already installed and loadable. Skipping hyprland-qt-support script."
fi

if is_witty_installed; then
  installed_witty="$(get_witty_installed_version)"
  latest_witty="$(get_witty_latest_version)"
  if witty_needs_update; then
    if [ -n "$WITTY_SCRIPT" ]; then
      echo
      echo "Witty terminal update available (${installed_witty:-unknown} -> ${latest_witty:-latest}). Running witty terminal script: $(basename "$WITTY_SCRIPT")"
      bash "$WITTY_SCRIPT" --update 2>&1 | tee "$WITTY_LOG"
      witty_status=${PIPESTATUS[0]}
      witty_ran=1
    fi
  else
    echo
    echo "Witty terminal already up-to-date (${installed_witty:-unknown}). Skipping witty terminal script."
  fi
fi

if [ -n "$CHECK_SCRIPT" ]; then
  echo
  echo "Running final check: $(basename "$CHECK_SCRIPT")"
  bash "$CHECK_SCRIPT" 2>&1 | tee "$CHECK_LOG"
  check_status=${PIPESTATUS[0]}
fi

clean_dependencies_log="$(mktemp)"
clean_packages_log="$(mktemp)"
clean_swww_log="$(mktemp)"
clean_nwg_dock_log="$(mktemp)"
clean_xdph_log="$(mktemp)"
clean_qt_support_log="$(mktemp)"
clean_witty_log="$(mktemp)"
clean_quickshell_log="$(mktemp)"
clean_check_log="$(mktemp)"
if [ -f "$DEPENDENCIES_LOG" ]; then
  strip_ansi < "$DEPENDENCIES_LOG" > "$clean_dependencies_log"
fi
if [ -f "$PACKAGES_LOG" ]; then
  strip_ansi < "$PACKAGES_LOG" > "$clean_packages_log"
fi
if [ -f "$SWWW_LOG" ]; then
  strip_ansi < "$SWWW_LOG" > "$clean_swww_log"
fi
if [ -f "$NWG_DOCK_LOG" ]; then
  strip_ansi < "$NWG_DOCK_LOG" > "$clean_nwg_dock_log"
fi
if [ -f "$XDPH_LOG" ]; then
  strip_ansi < "$XDPH_LOG" > "$clean_xdph_log"
fi
if [ -f "$QT_SUPPORT_LOG" ]; then
  strip_ansi < "$QT_SUPPORT_LOG" > "$clean_qt_support_log"
fi
if [ -f "$WITTY_LOG" ]; then
  strip_ansi < "$WITTY_LOG" > "$clean_witty_log"
fi
if [ -f "$QUICKSHELL_LOG" ]; then
  strip_ansi < "$QUICKSHELL_LOG" > "$clean_quickshell_log"
fi
if [ -f "$CHECK_LOG" ]; then
  strip_ansi < "$CHECK_LOG" > "$clean_check_log"
fi

mapfile -t installed_pkgs < <(cat "$clean_packages_log" "$clean_swww_log" "$clean_nwg_dock_log" "$clean_xdph_log" "$clean_qt_support_log" "$clean_witty_log" "$clean_quickshell_log" 2>/dev/null | awk '/\[OK\] (Package |.*nwg-dock-hyprland|.*xdph|.*hyprland-qt-support)/{print $3}' | sort -u)
mapfile -t failed_pkgs < <(cat "$clean_packages_log" "$clean_swww_log" "$clean_nwg_dock_log" "$clean_xdph_log" "$clean_qt_support_log" "$clean_witty_log" "$clean_quickshell_log" 2>/dev/null | awk '/failed to install|Installation failed for/{print $2}' | sort -u)

latest_final_log="$(ls -t "$LOG_DIR"/00_CHECK-*_installed.log 2>/dev/null | head -n 1)"
missing_pkgs=()
if [ -n "$latest_final_log" ] && [ -f "$latest_final_log" ]; then
  # Missing entries are logged one per line, so keep multi-word ones ("waybar (source
  # build)", "NetworkManager (service not enabled)"). A clean run logs a single
  # "[OK] GREAT! ..." line instead, and the trailing note is tagged [NOTE], so those
  # prefixed lines must not be mistaken for missing entries.
  mapfile -t missing_pkgs < <(strip_ansi < "$latest_final_log" \
    | grep -vE '^[[:space:]]*(\[OK\]|\[NOTE\]|\[INFO\]|Missing packages logged at)' \
    | sed '/^[[:space:]]*$/d')
fi

rm -f "$clean_dependencies_log" "$clean_packages_log" "$clean_swww_log" "$clean_nwg_dock_log" "$clean_xdph_log" "$clean_qt_support_log" "$clean_witty_log" "$clean_quickshell_log" "$clean_check_log"

echo
echo "Summary"
echo "-------"
echo "Dependencies script: ${DEPENDENCIES_SCRIPT:-none}"
echo "Packages script: ${PACKAGES_SCRIPT:-none}"
if [ "$INCLUDE_PRE_CLEANUP" -eq 1 ]; then
  echo "Pre-cleanup script: ${PRE_CLEANUP_SCRIPT:-none}"
fi
echo "Waybar script: ${WAYBAR_SCRIPT:-none}"
if ! command -v awww >/dev/null 2>&1; then
  echo "SWWW/AWWW script: ${SWWW_SCRIPT:-none}"
else
  echo "SWWW/AWWW script: ${SWWW_SCRIPT:-none} (awww present)"
fi
if ! command -v nwg-dock-hyprland >/dev/null 2>&1; then
  echo "nwg-dock-hyprland script: ${NWG_DOCK_SCRIPT:-none}"
else
  echo "nwg-dock-hyprland script: ${NWG_DOCK_SCRIPT:-none} (nwg-dock-hyprland present)"
fi
if quickshell_needs_install; then
  if command -v qs >/dev/null 2>&1; then
    echo "Quickshell script: ${QUICKSHELL_SCRIPT:-none} (outdated < 0.3.1 or legacy build)"
  else
    echo "Quickshell script: ${QUICKSHELL_SCRIPT:-none} (qs not installed)"
  fi
  echo "Quickshell exit status: $quickshell_status"
else
  echo "Quickshell script: ${QUICKSHELL_SCRIPT:-none} (present and >= 0.3.1)"
fi
if ! is_xdph_installed; then
  echo "XDPH script: ${XDPH_SCRIPT:-none} (not installed or missing hyprland.portal)"
  echo "XDPH exit status: $xdph_status"
else
  echo "XDPH script: ${XDPH_SCRIPT:-none} (backend and hyprland.portal present)"
fi
if ! is_qml_hyprland_style_loadable; then
  echo "hyprland-qt-support script: ${QT_SUPPORT_SCRIPT:-none} (org.hyprland.style QML module missing)"
  echo "hyprland-qt-support exit status: $qt_support_status"
else
  echo "hyprland-qt-support script: ${QT_SUPPORT_SCRIPT:-none} (org.hyprland.style present)"
fi
if is_witty_installed; then
  local_witty_ver="$(get_witty_installed_version)"
  if [ "$witty_ran" -eq 1 ]; then
    echo "Witty terminal script: ${WITTY_SCRIPT:-none} (updated from ${local_witty_ver:-unknown} to ${latest_witty:-latest})"
    echo "Witty terminal exit status: $witty_status"
  else
    echo "Witty terminal: present and up-to-date (${local_witty_ver:-unknown})"
  fi
fi
if dpkg-query -W -f='${Status}' "lua5.5" 2>/dev/null | has_match "install ok installed"; then
  echo "Lua: present (Lua 5.5)"
elif dpkg-query -W -f='${Status}' "lua5.4" 2>/dev/null | has_match "install ok installed"; then
  echo "Lua: present (Lua 5.4)"
else
  echo "Lua: missing"
fi
if is_foot_installed; then
  echo "Foot terminal & themes: present"
else
  echo "Foot terminal & themes: missing"
fi
echo "Final check script: ${CHECK_SCRIPT:-none}"
echo "Dependencies exit status: $dependencies_status"
echo "Packages exit status: $packages_status"
if [ "$INCLUDE_PRE_CLEANUP" -eq 1 ]; then
  echo "Pre-cleanup exit status: $pre_cleanup_status"
fi
echo "Waybar exit status: $waybar_status"
echo "SWWW/AWWW exit status: $swww_status"
echo "nwg-dock-hyprland exit status: $nwg_dock_status"
echo "Check exit status: $check_status"
echo

if [ ${#installed_pkgs[@]} -gt 0 ]; then
  echo "Installed packages (${#installed_pkgs[@]}): ${installed_pkgs[*]}"
else
  echo "Installed packages: none detected"
fi

if [ ${#failed_pkgs[@]} -gt 0 ]; then
  echo "Failed installs (${#failed_pkgs[@]}): ${failed_pkgs[*]}"
else
  echo "Failed installs: none detected"
fi

if [ ${#missing_pkgs[@]} -gt 0 ]; then
  echo "Missing packages from final check (${#missing_pkgs[@]}): ${missing_pkgs[*]}"
else
  echo "Missing packages from final check: none detected"
fi

# Anything the final check reports is needed for the desktop to work, so a non-empty
# missing list fails the run instead of scroll-by in the summary. NetworkManager is
# called out first because it also kills the waybar network module and nmcli.
network_manager_issue=""
for entry in "${missing_pkgs[@]}"; do
  case "$entry" in
  network-manager | NetworkManager*) network_manager_issue="$entry" ;;
  esac
done

if [ -n "$network_manager_issue" ]; then
  echo
  echo "NETWORK-MANAGER: FAILED - ${network_manager_issue}"
  echo
  echo "  Networking is required by Hyprland, the waybar network module and nmcli."
  echo "  Fix with:"
  echo "    sudo apt install -y network-manager"
  echo "    sudo systemctl enable --now NetworkManager"
fi

if [ ${#missing_pkgs[@]} -gt 0 ]; then
  echo
  echo "FINAL CHECK: FAILED - ${#missing_pkgs[@]} item(s) still missing"
  printf '  - %s\n' "${missing_pkgs[@]}"
  echo
  echo "  Re-run ./install.sh, or the matching script under install-scripts/, to install them."
  echo "  Entries noting a service need: sudo systemctl enable --now <unit>"
  echo
  exit 1
fi
