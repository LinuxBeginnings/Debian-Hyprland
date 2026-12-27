#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# Main Hyprland Package#
# Component: hyprland
# Function: Core dynamic tiling Wayland compositor and window manager
# GitHub: https://github.com/hyprwm/Hyprland
# Depends on: aquamarine, hyprcursor, hyprgraphics, hyprland-protocols, hyprlang, hyprutils, hyprwayland-scanner, hyprwire, wayland-protocols-src, libcairo2-dev, libdrm-dev, libgbm-dev, libinput-dev, libpango1.0-dev, libpixman-1-dev, libwayland-dev, libxkbcommon-dev, libre2-dev, libtomlplusplus-dev, libudis86-dev, lua5.5 (or lua5.4), liblua5.5-dev (or liblua5.4-dev)
# Dependency of: Root compositor for entire Hyprland desktop environment

#specific branch or release
tag="v0.53.3"
# Auto-source centralized tags if env is unset
if [ -z "${HYPRLAND_TAG:-}" ]; then
  TAGS_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/hypr-tags.env"
  [ -f "$TAGS_FILE" ] && source "$TAGS_FILE"
fi
# Allow environment override
if [ -n "${HYPRLAND_TAG:-}" ]; then tag="$HYPRLAND_TAG"; fi

# Dry-run support
DO_INSTALL=1
if [ "$1" = "--dry-run" ] || [ "${DRY_RUN}" = "1" ] || [ "${DRY_RUN}" = "true" ]; then
    DO_INSTALL=0
    echo "${NOTE} DRY RUN: install step will be skipped."
fi

#Saving Hyprland pacakge array for future needs
hyprland=()

## WARNING: DO NOT EDIT BEYOND THIS LINE IF YOU DON'T KNOW WHAT YOU ARE DOING! ##
# Determine the directory where the script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Change the working directory to the parent directory of the script
PARENT_DIR="$SCRIPT_DIR/.."
cd "$PARENT_DIR" || exit 1

source "$(dirname "$(readlink -f "$0")")/Global_functions.sh"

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

# Ensure hyprutils/hyprwire linker targets are available for tools built in this module.
ensure_hypr_link_libs() {
    local hu_link hw_link hl_link aq_link hu_script hw_script
    hu_link=""
    hw_link=""
    hl_link=""
    aq_link=""

    for p in /usr/local/lib/libhyprutils.so /usr/local/lib64/libhyprutils.so /usr/lib/x86_64-linux-gnu/libhyprutils.so; do
        [ -e "$p" ] && hu_link="$p" && break
    done
    for p in /usr/local/lib/libhyprwire.so /usr/local/lib64/libhyprwire.so /usr/lib/x86_64-linux-gnu/libhyprwire.so; do
        [ -e "$p" ] && hw_link="$p" && break
    done
    for p in /usr/local/lib/libhyprlang.so /usr/local/lib64/libhyprlang.so /usr/lib/x86_64-linux-gnu/libhyprlang.so; do
        [ -e "$p" ] && hl_link="$p" && break
    done
    for p in /usr/local/lib/libaquamarine.so /usr/local/lib64/libaquamarine.so /usr/lib/x86_64-linux-gnu/libaquamarine.so; do
        [ -e "$p" ] && aq_link="$p" && break
    done

    hu_script="$PARENT_DIR/install-scripts/hyprutils.sh"
    hw_script="$PARENT_DIR/install-scripts/hyprwire.sh"

    if [ -z "$hu_link" ] && [ -x "$hu_script" ]; then
        echo "${NOTE} Building hyprutils from source..." | tee -a "$LOG"
        "$hu_script" 2>&1 | tee -a "$LOG" || true
    fi
    if [ -z "$hw_link" ] && [ -x "$hw_script" ]; then
        echo "${NOTE} Building hyprwire from source..." | tee -a "$LOG"
        "$hw_script" 2>&1 | tee -a "$LOG" || true
    fi
}

# Set the name of the log file to include the current date and time
LOG="$PARENT_DIR/Install-Logs/install-$(date +%d-%H%M%S)_hyprland.log"
MLOG="$PARENT_DIR/Install-Logs/install-$(date +%d-%H%M%S)_hyprland2.log"


printf "\n%.0s" {1..1}


printf "\n%.0s" {1..1}
ensure_re2_absl_consistent
ensure_hypr_link_libs

# Clone, build, and install Hyprland using Cmake
printf "${NOTE} Cloning and Installing ${YELLOW}Hyprland $tag${RESET} ...\n"

# Check if Hyprland folder exists and remove it (under build/src)
SRC_DIR="$SRC_ROOT/Hyprland"
if [ -d "$SRC_DIR" ]; then
    printf "${NOTE} Removing existing Hyprland folder...\n"
    rm -rf "$SRC_DIR" 2>&1 | tee -a "$LOG"
fi

if git clone --recursive -b $tag "https://github.com/hyprwm/Hyprland" "$SRC_DIR"; then
    cd "$SRC_DIR" || exit 1
    BUILD_DIR="$BUILD_ROOT/hyprland"
    if [ -d "$BUILD_DIR" ]; then
        printf "${NOTE} Removing existing Hyprland build directory...\\n"
        rm -rf "$BUILD_DIR" 2>&1 | tee -a "$LOG"
    fi
    rm -rf "$BUILD_DIR" && mkdir -p "$BUILD_DIR"

    # Compatibility shim for toolchains without std::vector::{insert_range,append_range}
    RANGE_HDR="$(pwd)/hypr_range_compat.hpp"
    cat >"$RANGE_HDR" <<'EOF'
#pragma once
#include <iterator>
#include <ranges>
// insert at end using a range
#define INSERT_RANGE(vec, ...) (vec).insert((vec).end(), std::ranges::begin(__VA_ARGS__), std::ranges::end(__VA_ARGS__))
// insert at explicit position using a range
#define INSERT_RANGE_AT(vec, pos, ...) (vec).insert((vec).end() == (pos) ? (vec).end() : (pos), std::ranges::begin(__VA_ARGS__), std::ranges::end(__VA_ARGS__))
// append_range compatibility for containers expecting begin/end
#define APPEND_RANGE(vec, ...) (vec).insert((vec).end(), std::begin(__VA_ARGS__), std::end(__VA_ARGS__))
EOF
    # Rewrite calls:
    #   x.insert_range(pos, rng) -> INSERT_RANGE_AT(x, pos, rng)
    #   x.insert_range(rng)      -> INSERT_RANGE(x, rng)
    #   x.append_range(rng)      -> APPEND_RANGE(x, rng)
    PATCH_FILES=$(grep -REIl --exclude-dir=.git '\.\s*(insert_range|append_range)\s*\(' . || true)
    if [ -n "$PATCH_FILES" ]; then
        # Two-arg form first (pos, rng)
        perl -0777 -pi -e 's/([A-Za-z_][[:alnum:]_:.>\-]*?)\s*\.\s*insert_range\s*\(\s*([^,]+?)\s*,\s*/INSERT_RANGE_AT($1, $2, /gs' $PATCH_FILES
        # One-arg form (rng only)
        perl -0777 -pi -e 's/([A-Za-z_][[:alnum:]_:.>\-]*?)\s*\.\s*insert_range\s*\(/INSERT_RANGE($1, /gs' $PATCH_FILES
        # append_range
        perl -0777 -pi -e 's/([A-Za-z_][[:alnum:]_:.>\-]*?)\s*\.\s*append_range\s*\(/APPEND_RANGE($1, /gs' $PATCH_FILES
    fi

    # Replace #embed with an autogenerated bytes include for toolchains lacking it
    EX_CONF="$(pwd)/example/hyprland.conf"
    EMBED_INC="$(pwd)/src/config/defaultConfig.bytes.inc"
    if [ -f "$EX_CONF" ]; then
        xxd -i -g 1 -c 16 "$EX_CONF" | sed -n '/^{/{flag=1;next} /};/{flag=0} flag p' >"$EMBED_INC" || true
        # Swap the directive in the header to include the generated bytes
        sed -ri 's|^\s*#embed\s+"\.{0,2}/\.{0,2}/example/hyprland\.conf"\s*$|#include "defaultConfig.bytes.inc"|g' src/config/defaultConfig.hpp || true
    fi

    # Compatibility: some toolchains/libstdc++ do not support std::string operator+ with std::string_view.
    # Hyprland hyprctl uses a std::string_view filename; ensure it is converted explicitly.
    HYPRCTL_MAIN="$(pwd)/hyprctl/src/main.cpp"
    if [ -f "$HYPRCTL_MAIN" ] && grep -q "std::string socketPath" "$HYPRCTL_MAIN"; then
        # Only patch if we see a "+ filename" concatenation.
        if grep -qE '\+\s*filename\s*;' "$HYPRCTL_MAIN"; then
            sed -ri 's/\+\s*filename\s*;/+ std::string(filename);/g' "$HYPRCTL_MAIN" || true
        fi
    fi

    # Compatibility: fix ParserUtils.cpp concatenation issue
    PARSER_UTILS="src/config/shared/parserUtils/ParserUtils.cpp"
    if [ -f "$PARSER_UTILS" ]; then
        sed -ri 's/std::string\{"0x"\}\s*\+\s*value/std::string{"0x"} + std::string(value)/g' "$PARSER_UTILS" || true
    fi

    # Compatibility: Hyprland v0.57.2 ships hyprctl/hw-protocols/hyprpaper_core.xml with
    # its "failed" argument pointing at the enum name hyprpaper_wallpaper_application_error,
    # which that file never declares (it defines applying_error). hyprwayland-scanner
    # aborts with 'references unknown enum', failing the hyprctl target and the whole
    # build. Upstream renamed the reference on main; apply the same rename to pinned tags.
    HYPRPAPER_PROTO_XML="hyprctl/hw-protocols/hyprpaper_core.xml"
    if [ -f "$HYPRPAPER_PROTO_XML" ] && grep -q 'hyprpaper_wallpaper_application_error' "$HYPRPAPER_PROTO_XML"; then
        echo "${NOTE} Applying hyprpaper protocol enum fix to $HYPRPAPER_PROTO_XML." | tee -a "$LOG"
        sed -i 's/hyprpaper_wallpaper_application_error/applying_error/g' "$HYPRPAPER_PROTO_XML" || true
    fi

    # Compatibility: Python < 3.12 does not support "type Alias = ..." syntax (PEP 695).
    # Some Hyprland tags ship this in meta/generateLuaStubs.py; rewrite to legacy alias form.
    LUA_STUB_GEN="meta/generateLuaStubs.py"
    if [ -f "$LUA_STUB_GEN" ] && grep -qE '^[[:space:]]*type[[:space:]]+[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=' "$LUA_STUB_GEN"; then
        echo "${NOTE} Applying Python compatibility shim to $LUA_STUB_GEN (PEP 695 -> legacy alias)." | tee -a "$LOG"
        perl -0777 -i -pe 's/^([[:space:]]*)type[[:space:]]+([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*=[[:space:]]*(.+)$/\1\2 = \3/gm' "$LUA_STUB_GEN" || true
    fi

    # Compatibility: Hyprutils pointers now require explicit bool conversion in several call sites.
    LAYER_SURFACE_HPP="src/desktop/view/LayerSurface.hpp"
    if [ -f "$LAYER_SURFACE_HPP" ]; then
        sed -ri 's/return[[:space:]]+l[[:space:]]*;/return static_cast<bool>(l);/g' "$LAYER_SURFACE_HPP" || true
    fi

    DRM_SYNCOBJ_HPP="src/protocols/DRMSyncobj.hpp"
    if [ -f "$DRM_SYNCOBJ_HPP" ]; then
        sed -ri 's/return[[:space:]]+m_timeline[[:space:]]*;/return static_cast<bool>(m_timeline);/g' "$DRM_SYNCOBJ_HPP" || true
    fi
    CONFIG_ACTIONS_CPP="src/config/shared/actions/ConfigActions.cpp"
    if [ -f "$CONFIG_ACTIONS_CPP" ]; then
        sed -ri 's/const[[:space:]]+bool[[:space:]]+ISWINDOWGROUP[[:space:]]*=[[:space:]]*window->m_group[[:space:]]*;/const bool ISWINDOWGROUP = static_cast<bool>(window->m_group);/g' "$CONFIG_ACTIONS_CPP" || true
    fi
    CONFIG_VALUES_CPP="src/config/values/ConfigValues.cpp"
    if [ -f "$CONFIG_VALUES_CPP" ]; then
        perl -0777 -i -pe 's@,\s*\.deprecationNotice\s*=\s*"[^"]*"@@g' "$CONFIG_VALUES_CPP" || true
    fi
    SESSION_LOCK_CPP="src/desktop/view/SessionLock.cpp"
    if [ -f "$SESSION_LOCK_CPP" ]; then
        perl -0777 -i -pe 's@return e == m_self;@return e == m_self.lock();@g' "$SESSION_LOCK_CPP" || true
    fi
    WL_SURFACE_CPP="src/desktop/view/WLSurface.cpp"
    if [ -f "$WL_SURFACE_CPP" ]; then
        perl -0777 -i -pe 's@bool CWLSurface::exists\(\) const \{\n    return m_resource;\n\}@bool CWLSurface::exists() const {\n    return static_cast<bool>(m_resource);\n}@g' "$WL_SURFACE_CPP" || true
    fi
    WINDOW_CPP="src/desktop/view/Window.cpp"
    if [ -f "$WINDOW_CPP" ]; then
        perl -0777 -i -pe 's@g_layoutManager->dragController\(\)->target\(\) == m_self@g_layoutManager->dragController()->target() == layoutTarget()@g' "$WINDOW_CPP" || true
        perl -0777 -i -pe 's@m_self\.lock\(\) == g_layoutManager->dragController\(\)->target\(\)@layoutTarget() == g_layoutManager->dragController()->target()@g' "$WINDOW_CPP" || true
        perl -0777 -i -pe 's@bool hasSizeHints = m_xwaylandSurface \? m_xwaylandSurface->m_sizeHints : false;@bool hasSizeHints = m_xwaylandSurface ? static_cast<bool>(m_xwaylandSurface->m_sizeHints) : false;@g' "$WINDOW_CPP" || true
        perl -0777 -i -pe 's@bool hasTopLevel  = m_xdgSurface \? m_xdgSurface->m_toplevel : false;@bool hasTopLevel  = m_xdgSurface ? static_cast<bool>(m_xdgSurface->m_toplevel) : false;@g' "$WINDOW_CPP" || true
        perl -0777 -i -pe 's@bool        isGroup               = m_group;@bool        isGroup               = static_cast<bool>(m_group);@g' "$WINDOW_CPP" || true
    fi
    ANR_MANAGER_CPP="src/managers/ANRManager.cpp"
    if [ -f "$ANR_MANAGER_CPP" ]; then
        perl -0777 -i -pe 's@std::erase_if\(m_data, \[&window\]\(auto& w\) \{ return w == window; \}\);@std::erase_if(m_data, [&window](auto& w) { return w->fitsWindow(window); });@g' "$ANR_MANAGER_CPP" || true
    fi
    SCROLLING_ALGO_CPP="src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.cpp"
    if [ -f "$SCROLLING_ALGO_CPP" ]; then
        perl -0777 -i -pe 's@TARGET->target->setPositionGlobal\(targetBoxWithGaps\(TARGET->layoutBox, i, j, FS\)\);@TARGET->target->setPositionGlobal(targetBoxWithGaps(TARGET->layoutBox, i, j, static_cast<bool>(FS)));@g' "$SCROLLING_ALGO_CPP" || true
    fi
    INPUT_MANAGER_CPP="src/managers/input/InputManager.cpp"
    if [ -f "$INPUT_MANAGER_CPP" ]; then
        perl -0777 -i -pe 's@if \(g_layoutManager->dragController\(\)->target\(\) && pFoundWindow != g_layoutManager->dragController\(\)->target\(\)\) \{@if (g_layoutManager->dragController()->target() && (!pFoundWindow || pFoundWindow->layoutTarget() != g_layoutManager->dragController()->target())) {@g' "$INPUT_MANAGER_CPP" || true
    fi
    VIEW_HPP="src/desktop/view/View.hpp"
    if [ -f "$VIEW_HPP" ] && ! grep -q '#include <optional>' "$VIEW_HPP"; then
        sed -ri '1s/^#pragma once$/#pragma once\n\n#include <optional>/' "$VIEW_HPP" || true
    fi
    WLSURFACE_HPP="src/desktop/view/WLSurface.hpp"
    if [ -f "$WLSURFACE_HPP" ] && ! grep -q '#include <optional>' "$WLSURFACE_HPP"; then
        sed -ri '1s/^#pragma once$/#pragma once\n\n#include <optional>/' "$WLSURFACE_HPP" || true
    fi
    MISC_FUNCTIONS_CPP="src/helpers/MiscFunctions.cpp"
    if [ -f "$MISC_FUNCTIONS_CPP" ] && grep -q 'std::ranges::starts_with' "$MISC_FUNCTIONS_CPP"; then
        python3 - <<'PY'
import pathlib
import re

path = pathlib.Path("src/helpers/MiscFunctions.cpp")
text = path.read_text()
pattern = re.compile(r"// clang-format off.*?// clang-format on", re.DOTALL)
replacement = """    std::string str_lower;
    str_lower.reserve(str.size());
    for (auto ch : str) {
        str_lower.push_back(sc<char>(std::tolower(ch)));
    }
    auto starts_with = [&](std::string_view prefix) { return str_lower.rfind(prefix, 0) == 0; };

    return starts_with("true"sv) || starts_with("yes"sv) || starts_with("on"sv);"""
new_text, count = pattern.subn(replacement, text, count=1)
if count:
    path.write_text(new_text)
PY
    fi
    COLOR_MANAGEMENT_CPP="src/protocols/ColorManagement.cpp"
    if [ -f "$COLOR_MANAGEMENT_CPP" ]; then
        perl -0777 -i -pe 's@\(uintptr_t\)m_surface(?!\s*\.lock\(\)\.get\(\))@\(uintptr_t\)m_surface.lock\(\)\.get\(\)@g' "$COLOR_MANAGEMENT_CPP" || true
        perl -0777 -i -pe 's@m_surface\.lock\(\)\.get\(\)\.get\(\)@m_surface.lock().get()@g' "$COLOR_MANAGEMENT_CPP" || true
        perl -0777 -i -pe 's@return m_resource && m_resource->resource\(\);@return static_cast<bool>(m_resource) && m_resource->resource();@g' "$COLOR_MANAGEMENT_CPP" || true
    fi
    EXT_WORKSPACE_CPP="src/protocols/ExtWorkspace.cpp"
    if [ -f "$EXT_WORKSPACE_CPP" ]; then
        perl -0777 -i -pe 's@return m_resource;@return static_cast<bool>(m_resource);@g' "$EXT_WORKSPACE_CPP" || true
    fi
    FIFO_CPP="src/protocols/Fifo.cpp"
    if [ -f "$FIFO_CPP" ]; then
        perl -0777 -i -pe 's@\(uintptr_t\)RESOURCE(?!\s*\.get\(\))@\(uintptr_t\)RESOURCE.get\(\)@g' "$FIFO_CPP" || true
        perl -0777 -i -pe 's@RESOURCE\.get\(\)\.get\(\)@RESOURCE.get()@g' "$FIFO_CPP" || true
    fi
    LAYER_SHELL_CPP="src/protocols/LayerShell.cpp"
    if [ -f "$LAYER_SHELL_CPP" ]; then
        perl -0777 -i -pe 's@bool attachedBuffer = m_surface->m_current.texture;@bool attachedBuffer = static_cast<bool>(m_surface->m_current.texture);@g' "$LAYER_SHELL_CPP" || true
        perl -0777 -i -pe 's@return m_resource->resource\(\);@return static_cast<bool>(m_resource->resource());@g' "$LAYER_SHELL_CPP" || true
    fi
    BUFFER_CPP="src/protocols/types/Buffer.cpp"
    if [ -f "$BUFFER_CPP" ]; then
        perl -0777 -i -pe 's@SP<IHLBuffer> CHLBufferReference::operator->\(\) const \{\n    return static_cast<bool>\(m_buffer\);\n\}@SP<IHLBuffer> CHLBufferReference::operator->() const {\n    return m_buffer;\n}@g' "$BUFFER_CPP" || true
        perl -0777 -i -pe 's@CHLBufferReference::operator bool\(\) const \{\n    return m_buffer;\n\}@CHLBufferReference::operator bool() const {\n    return static_cast<bool>(m_buffer);\n}@g' "$BUFFER_CPP" || true
    fi
    DATA_DEVICE_CPP="src/protocols/core/DataDevice.cpp"
    if [ -f "$DATA_DEVICE_CPP" ]; then
        perl -0777 -i -pe 's@\(uintptr_t\)dragSurface@\(uintptr_t\)dragSurface.get\(\)@g' "$DATA_DEVICE_CPP" || true
        perl -0777 -i -pe 's@\(uintptr_t\)origin@\(uintptr_t\)origin.get\(\)@g' "$DATA_DEVICE_CPP" || true
        perl -0777 -i -pe 's@dragSurface\.get\(\)\.get\(\)@dragSurface.get()@g' "$DATA_DEVICE_CPP" || true
        perl -0777 -i -pe 's@origin\.get\(\)\.get\(\)@origin.get()@g' "$DATA_DEVICE_CPP" || true
        perl -0777 -i -pe 's@if \(m_dnd.dndSurface->m_current.texture <= 0 && m_dnd.dndSurface->m_mapped\) \{@if (!static_cast<bool>(m_dnd.dndSurface->m_current.texture) && m_dnd.dndSurface->m_mapped) {@g' "$DATA_DEVICE_CPP" || true
        perl -0777 -i -pe 's@return m_dnd.currentSource;@return static_cast<bool>(m_dnd.currentSource);@g' "$DATA_DEVICE_CPP" || true
    fi
    GL_RENDERER_CPP="src/render/GLRenderer.cpp"
    if [ -f "$GL_RENDERER_CPP" ]; then
        perl -0777 -i -pe 's@return m_currentRenderbuffer;@return static_cast<bool>(m_currentRenderbuffer);@g' "$GL_RENDERER_CPP" || true
    fi
    OPENGL_CPP="src/render/OpenGL.cpp"
    if [ -f "$OPENGL_CPP" ]; then
        perl -0777 -i -pe 's@m_fakeFrame = fb;@m_fakeFrame = static_cast<bool>(fb);@g' "$OPENGL_CPP" || true
    fi
    X_SURFACE_CPP="src/xwayland/XSurface.cpp"
    if [ -f "$X_SURFACE_CPP" ]; then
        perl -0777 -i -pe 's@bool connected = m_listeners.destroySurface;@bool connected = static_cast<bool>(m_listeners.destroySurface);@g' "$X_SURFACE_CPP" || true
    fi
    UNIFIED_SWIPE_CPP="src/managers/input/UnifiedWorkspaceSwipeGesture.cpp"
    if [ -f "$UNIFIED_SWIPE_CPP" ]; then
        perl -0777 -i -pe 's@return m_workspaceBegin;@return static_cast<bool>(m_workspaceBegin);@g' "$UNIFIED_SWIPE_CPP" || true
    fi

    # Compatibility: libstdc++ on Debian 13 may reject two-arg std::views::filter adaptor invocation.
    COMPOSITOR_HPP="src/Compositor.hpp"
    if [ -f "$COMPOSITOR_HPP" ]; then
        perl -0777 -i -pe 's@return std::views::filter\(m_workspaces, \[\]\(const auto& e\) \{ return e; \}\);@return m_workspaces | std::views::filter([](const auto& e) { return static_cast<bool>(e); });@g' "$COMPOSITOR_HPP" || true
    fi

    # Apply patch only if it applies cleanly; otherwise skip
    if [ -f "$PARENT_DIR/assets/0001-fix-hyprland-compile-issue.patch" ]; then
        if patch -p1 --dry-run <"$PARENT_DIR/assets/0001-fix-hyprland-compile-issue.patch" >/dev/null 2>&1; then
            patch -p1 <"$PARENT_DIR/assets/0001-fix-hyprland-compile-issue.patch"
        else
            echo "${NOTE} Hyprland compile patch does not apply on $tag; skipping."
        fi
    fi

    # Hyprland v0.57.0 uses the C++26 std::string::subview() in src/ipc/s1/S1.cpp
    # (__cpp_lib_string_subview, implemented in libstdc++ 16). This is not an upstream
    # typo for substr(): subview() returns a string_view, which is what the LOG() call
    # wants. Older libstdc++ (14 and 15, e.g. Debian trixie's GCC 14 or clang with
    # libstdc++ 14) has no such member and fails with "no member named 'subview' in
    # 'std::basic_string<char>'". Rewriting it as substr() is a safe, equivalent fix for
    # a std::format() argument. Patched from the pristine clone before configure.
    if [ -f "$PARENT_DIR/assets/0003-fix-hyprland-s1-subview.patch" ]; then
        if patch -p1 --dry-run <"$PARENT_DIR/assets/0003-fix-hyprland-s1-subview.patch" >/dev/null 2>&1; then
            patch -p1 <"$PARENT_DIR/assets/0003-fix-hyprland-s1-subview.patch"
        else
            echo "${NOTE} Hyprland S1.cpp subview patch does not apply on $tag; skipping."
        fi
    fi

    # Hyprland v0.57.0 calls the C++26 member visit (P2637R3, __cpp_lib_variant >=
    # 202306L) on std::variant in src/keybinds/Key.cpp. libstdc++ 14 has no
    # std::variant::visit (libstdc++ 15+ provides it, in C++26 mode only), so rewrite it
    # to the equivalent std::visit(visitor, variant) form.
    if [ -f "$PARENT_DIR/assets/0004-fix-hyprland-key-visit.patch" ]; then
        if patch -p1 --dry-run <"$PARENT_DIR/assets/0004-fix-hyprland-key-visit.patch" >/dev/null 2>&1; then
            patch -p1 <"$PARENT_DIR/assets/0004-fix-hyprland-key-visit.patch"
        else
            echo "${NOTE} Hyprland Key.cpp visit patch does not apply on $tag; skipping."
        fi
    fi

    # Optionally strip nixGL/Nix helper logic from start-hyprland (Debian does not need it)
    NIXGL_PATCH_APPLIED=0
    if [ -f "$PARENT_DIR/assets/0002-start-hyprland-no-nixgl.patch" ]; then
        if patch -p1 --dry-run <"$PARENT_DIR/assets/0002-start-hyprland-no-nixgl.patch" >/dev/null 2>&1; then
            patch -p1 <"$PARENT_DIR/assets/0002-start-hyprland-no-nixgl.patch"
            NIXGL_PATCH_APPLIED=1
        else
            echo "${NOTE} Hyprland start-hyprland nixGL patch does not apply on $tag; skipping."
        fi
    fi
    # Remove Nix helper sources only if they are no longer referenced
    if [ "$NIXGL_PATCH_APPLIED" = "1" ] || ! grep -Rqs "Nix.hpp" start/src; then
        rm -f start/src/helpers/Nix.cpp start/src/helpers/Nix.hpp || true
    else
        # Fallback: provide a stub Nix helper to avoid glaze JSON dependency on Debian
        cat > start/src/helpers/Nix.hpp <<'EOF'
#pragma once

#include <expected>
#include <string>

namespace Nix {
    std::expected<void, std::string> nixEnvironmentOk();
    bool                             shouldUseNixGL();
};
EOF
        cat > start/src/helpers/Nix.cpp <<'EOF'
#include "Nix.hpp"

std::expected<void, std::string> Nix::nixEnvironmentOk() {
    return {};
}

bool Nix::shouldUseNixGL() {
    return false;
}
EOF
    fi

    # By default, build Hyprland with bundled hyprutils/hyprlang to avoid version mismatches
    # You can force system libs by exporting USE_SYSTEM_HYPRLIBS=1 before running this script.
    USE_SYSTEM=${USE_SYSTEM_HYPRLIBS:-0}
  if [ "$USE_SYSTEM" = "1" ]; then
    export PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:/usr/local/share/pkgconfig:${PKG_CONFIG_PATH:-}"
    export CMAKE_PREFIX_PATH="/usr/local:${CMAKE_PREFIX_PATH:-}"
    SYSTEM_FLAGS=(
      "-DUSE_SYSTEM_HYPRUTILS=ON"
      "-DUSE_SYSTEM_HYPRLANG=ON"
      "-DUSE_SYSTEM_HYPRWIRE=ON"
    )
    # Optional preflight: verify hyprwire is discoverable by CMake/pkg-config
    if [ ! -e "/usr/local/lib/cmake/Hyprwire/HyprwireConfig.cmake" ] && ! pkg-config --exists hyprwire 2>/dev/null; then
      echo "${NOTE} hyprwire not detected in /usr/local yet. Ensure install-scripts/hyprwire.sh ran successfully or set USE_SYSTEM_HYPRLIBS=0 to use subprojects."
    fi
  else
    # Ensure we do not accidentally pick up mismatched system headers.
    # NOTE: this does not stop pkg-config from reading its *default* search path,
    # which includes /usr/local/lib/pkgconfig. Stale metadata there is pruned by
    # install-scripts/pkgconfig-preflight.sh before the stack is built.
    unset PKG_CONFIG_PATH || true
    # NOTE: hyprctl and hyprpm are always built and installed. Upstream's CMakeLists
    # calls add_subdirectory(hyprctl) unconditionally and defines no
    # BUILD_HYPRCTL/INSTALL_HYPRCTL option, so passing those flags was dead code (and
    # would be wrong anyway: both tools are required by the KooL dots workflow).
    SYSTEM_FLAGS=(
      "-DUSE_SYSTEM_HYPRUTILS=OFF"
      "-DUSE_SYSTEM_HYPRLANG=OFF"
      "-DUSE_SYSTEM_HYPRWIRE=OFF"
    )
  fi

    # Make sure submodules are present when building bundled deps
    git submodule update --init --recursive || true


run_logged_command() {
    local desc="$1"
    shift
    local rc=0
    # Capture the real status: reading $? after an `if` returns the status of the
    # `if` statement itself (always 0), which previously hid configure/build
    # failures and reported a false PASS for the whole module.
    "$@" > >(tee -a "$LOG") 2> >(tee -a "$LOG" >&2) || rc=$?
    if [ "$rc" -eq 0 ]; then
        return 0
    fi
    echo -e "${ERROR} ${desc} failed (exit ${rc}). See $LOG for details." | tee -a "$LOG"
    return "$rc"
}
# Preflight: ensure required build tools are present; try to install missing ones
REQUIRED_TOOLS=(clang clang++ cmake ninja pkg-config)
declare -A TOOL_PKGS=([clang]=clang [clang++]=clang [cmake]=cmake [ninja]=ninja-build [pkg-config]=pkgconf)
MISSING=()
for t in "${REQUIRED_TOOLS[@]}"; do
    if ! command -v "$t" >/dev/null 2>&1; then
        MISSING+=("$t")
    fi
done
if [ ${#MISSING[@]} -ne 0 ]; then
    echo "${NOTE} Missing build tools: ${MISSING[*]}. Attempting to install..." | tee -a "$LOG"
    for t in "${MISSING[@]}"; do
        pkg="${TOOL_PKGS[$t]}"
        if [ -n "$pkg" ]; then
            install_package "$pkg" 2>&1 | tee -a "$LOG"
        fi
    done
fi
STILL_MISSING=()
for t in "${REQUIRED_TOOLS[@]}"; do
    command -v "$t" >/dev/null 2>&1 || STILL_MISSING+=("$t")
done
if [ ${#STILL_MISSING[@]} -ne 0 ]; then
    echo -e "${ERROR} Missing required build tools after attempted installation: ${STILL_MISSING[*]}" | tee -a "$LOG"
    exit 1
fi

# Preflight: ensure required pkg-config modules are present; try to install missing dev packages
REQUIRED_PKGCONFIG_MODULES=(libeis-1.0 libcanberra)
declare -A PKGCONFIG_APT_PACKAGES=([libeis-1.0]=libeis-dev [libcanberra]=libcanberra-dev)
MISSING_PKGCONFIG_MODULES=()
for mod in "${REQUIRED_PKGCONFIG_MODULES[@]}"; do
    if ! pkg-config --exists "$mod" 2>/dev/null; then
        MISSING_PKGCONFIG_MODULES+=("$mod")
    fi
done
if [ ${#MISSING_PKGCONFIG_MODULES[@]} -ne 0 ]; then
    echo "${NOTE} Missing pkg-config modules: ${MISSING_PKGCONFIG_MODULES[*]}. Attempting to install required development packages..." | tee -a "$LOG"
    for mod in "${MISSING_PKGCONFIG_MODULES[@]}"; do
        pkg="${PKGCONFIG_APT_PACKAGES[$mod]}"
        if [ -n "$pkg" ]; then
            install_package "$pkg" 2>&1 | tee -a "$LOG"
        fi
    done
fi
STILL_MISSING_PKGCONFIG_MODULES=()
for mod in "${REQUIRED_PKGCONFIG_MODULES[@]}"; do
    if ! pkg-config --exists "$mod" 2>/dev/null; then
        STILL_MISSING_PKGCONFIG_MODULES+=("$mod")
    fi
done
if [ ${#STILL_MISSING_PKGCONFIG_MODULES[@]} -ne 0 ]; then
    echo -e "${ERROR} Missing required pkg-config modules after attempted installation: ${STILL_MISSING_PKGCONFIG_MODULES[*]}" | tee -a "$LOG"
    echo -e "${NOTE} Run install-scripts/00-dependencies.sh to install/update full build dependencies." | tee -a "$LOG"
    exit 1
fi

# Prefer clang if available; otherwise fall back to GCC
if command -v clang >/dev/null 2>&1 && command -v clang++ >/dev/null 2>&1; then
    export CC="${CC:-clang}"
    export CXX="${CXX:-clang++}"
elif command -v gcc >/dev/null 2>&1 && command -v g++ >/dev/null 2>&1; then
    export CC="${CC:-gcc}"
    export CXX="${CXX:-g++}"
else
    echo "${ERROR} No suitable C/C++ compiler found (clang/clang++ or gcc/g++)." | tee -a "$LOG"
    exit 1
fi

CONFIG_FLAGS=(
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_C_COMPILER="${CC}"
    -DCMAKE_CXX_COMPILER="${CXX}"
    # No -DCMAKE_CXX_STANDARD here on purpose: Hyprland v0.57 sets CMAKE_CXX_STANDARD 26
    # in its own CMakeLists, which overrides the cache value, so passing it was dead
    # config that wrongly implied a C++23 build.
    -DCMAKE_CXX_STANDARD_REQUIRED=ON
    -DCMAKE_CXX_EXTENSIONS=ON
    -DCMAKE_CXX_FLAGS="-Wno-unknown-warning-option -include ${RANGE_HDR}"
    -DCMAKE_DISABLE_FIND_PACKAGE_glaze=ON
    "${SYSTEM_FLAGS[@]}"
)
if ! run_logged_command "Hyprland CMake configure" cmake -S . -B "$BUILD_DIR" "${CONFIG_FLAGS[@]}"; then
    exit 1
fi
JOBS="$(nproc 2>/dev/null || getconf _NPROCESSORS_CONF)"
BUILD_RC=0
run_logged_command "Hyprland CMake build" cmake --build "$BUILD_DIR" -j "$JOBS" || BUILD_RC=$?
if [ "$BUILD_RC" -ne 0 ] && grep -q 'built from a different branch' "$LOG"; then
    # A toolchain package upgrade while the build is running (e.g. clang 21.1.8-15
    # to -16 mid-build) makes clang reject the PCH built by the old compiler
    # revision. Reconfigure without precompiled headers and finish the build
    # instead of failing the module on a transient package update.
    echo "${WARN} Compiler changed during the build (stale PCH); retrying without precompiled headers." | tee -a "$LOG"
    if ! run_logged_command "Hyprland CMake reconfigure (no PCH)" cmake -S . -B "$BUILD_DIR" -DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON; then
        exit 1
    fi
    if ! run_logged_command "Hyprland CMake build (no PCH)" cmake --build "$BUILD_DIR" -j "$JOBS"; then
        exit 1
    fi
elif [ "$BUILD_RC" -ne 0 ]; then
    exit 1
fi

    INSTALL_FAILED=0
    if [ $DO_INSTALL -eq 1 ]; then
        # Do not pipe into tee here: the pipeline status would be tee's status, so a
        # failed install was reported as "installed successfully".
        install_rc=0
        sudo cmake --install "$BUILD_DIR" > >(tee -a "$MLOG") 2> >(tee -a "$MLOG" >&2) || install_rc=$?
        if [ "$install_rc" -eq 0 ]; then
            printf "${OK} ${MAGENTA}Hyprland tag${RESET}  installed successfully.\n" 2>&1 | tee -a "$MLOG"

            # Update version header file for tools like fastfetch that read it at runtime
            printf "${NOTE} Updating system version header for Hyprland...\n"
            # Best effort only: parsing `hyprland --version` must never abort the
            # module (a missing field used to kill the run via errexit), so errexit
            # is disabled for the extraction block below.
            set +e
            VER_OUTPUT=""
            if [ -x "$BUILD_DIR/Hyprland" ]; then
                VER_OUTPUT=$("$BUILD_DIR/Hyprland" --version)
            elif [ -x "$BUILD_DIR/hyprland" ]; then
                VER_OUTPUT=$("$BUILD_DIR/hyprland" --version)
            elif command -v Hyprland >/dev/null 2>&1; then
                VER_OUTPUT=$(Hyprland --version)
            elif command -v hyprctl >/dev/null 2>&1; then
                VER_OUTPUT=$(hyprctl version)
            fi

            if [ -n "$VER_OUTPUT" ]; then
                VERSION=$(printf '%s' "$VER_OUTPUT" | head -n1 | awk '{print $2}')
                COMMIT=$(printf '%s' "$VER_OUTPUT" | grep -oP 'commit \K[a-f0-9]+' | head -1)
                TAG=$(printf '%s' "$VER_OUTPUT" | grep -oP 'Tag: \K[^,]+' | head -1)
                COMMIT_DATE=$(printf '%s' "$VER_OUTPUT" | grep -oP '^Date:\s+\K.*' | head -1)
                COMMITS=$(printf '%s' "$VER_OUTPUT" | grep -oP 'commits:\s*\K[0-9]+' | head -1)
                DIRTY=$(printf '%s' "$VER_OUTPUT" | grep -qi 'dirty' && echo "dirty" || echo "clean")
                COMMIT_MSG=$(printf '%s' "$VER_OUTPUT" | head -n1 | sed -n 's/.*(version: \(.*\))\..*/\1/p')

                [ -z "$COMMIT" ] && COMMIT="unknown"
                [ -z "$TAG" ] && TAG="v$VERSION"
                [ -z "$COMMIT_DATE" ] && COMMIT_DATE="$(date)"
                [ -z "$COMMITS" ] && COMMITS="0"
                [ -z "$COMMIT_MSG" ] && COMMIT_MSG="version: bump"

                # Prefer versions from hyprland --version; fall back to hypr-tags.env values
                parse_ver() { printf '%s' "$VER_OUTPUT" | grep -m1 "$1:" | grep -oP '\d+\.\d+\.\d+' | head -1; }
                AQUA_VER=$(parse_ver "Aquamarine")
                HYPRLANG_VER=$(parse_ver "Hyprlang")
                HYPRUTILS_VER=$(parse_ver "Hyprutils")
                HYPRCURSOR_VER=$(parse_ver "Hyprcursor")
                HYPRGRAPHICS_VER=$(parse_ver "Hyprgraphics")

                [ -z "$AQUA_VER" ] && AQUA_VER="${AQUAMARINE_TAG#v}"
                [ -z "$HYPRLANG_VER" ] && HYPRLANG_VER="${HYPRLANG_TAG#v}"
                [ -z "$HYPRUTILS_VER" ] && HYPRUTILS_VER="${HYPRUTILS_TAG#v}"
                [ -z "$HYPRGRAPHICS_VER" ] && HYPRGRAPHICS_VER="${HYPRGRAPHICS_TAG#v}"
                [ -z "$HYPRCURSOR_VER" ] && HYPRCURSOR_VER="0.1.13"
                [ -z "$AQUA_VER" ] && AQUA_VER="0.0.0"
                [ -z "$HYPRLANG_VER" ] && HYPRLANG_VER="0.0.0"
                [ -z "$HYPRUTILS_VER" ] && HYPRUTILS_VER="0.0.0"
                [ -z "$HYPRGRAPHICS_VER" ] && HYPRGRAPHICS_VER="0.0.0"

                # AQUAMARINE_VERSION components
                AQUA_MAJOR=$(echo "$AQUA_VER" | cut -d. -f1)
                AQUA_MINOR=$(echo "$AQUA_VER" | cut -d. -f2)
                AQUA_PATCH=$(echo "$AQUA_VER" | cut -d. -f3)

                # Use printf to safely write the file
                printf '%s\n' "#pragma once" > /tmp/version_header.h.tmp
                printf '%s\n' "#define GIT_COMMIT_HASH    \"$COMMIT\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define GIT_BRANCH         \"\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define GIT_COMMIT_MESSAGE \"$COMMIT_MSG\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define GIT_COMMIT_DATE    \"$COMMIT_DATE\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define GIT_DIRTY          \"$DIRTY\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define GIT_TAG            \"$TAG\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define GIT_COMMITS        \"$COMMITS\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define AQUAMARINE_VERSION \"$AQUA_VER\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "// clang-format off" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define AQUAMARINE_VERSION_MAJOR $AQUA_MAJOR" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define AQUAMARINE_VERSION_MINOR $AQUA_MINOR" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define AQUAMARINE_VERSION_PATCH $AQUA_PATCH" >> /tmp/version_header.h.tmp
                printf '%s\n' "// clang-format on" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define HYPRLANG_VERSION     \"$HYPRLANG_VER\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define HYPRUTILS_VERSION    \"$HYPRUTILS_VER\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define HYPRCURSOR_VERSION   \"$HYPRCURSOR_VER\"" >> /tmp/version_header.h.tmp
                printf '%s\n' "#define HYPRGRAPHICS_VERSION \"$HYPRGRAPHICS_VER\"" >> /tmp/version_header.h.tmp

                TARGETS=()
                if [ -f /usr/local/include/hyprland/src/version.h ]; then
                    TARGETS+=(/usr/local/include/hyprland/src/version.h)
                fi
                if [ -f /usr/include/hyprland/src/version.h ]; then
                    # If both exist, keep /usr/include in sync to avoid fastfetch mismatch.
                    TARGETS+=(/usr/include/hyprland/src/version.h)
                fi
                if [ ${#TARGETS[@]} -eq 0 ]; then
                    # Default to /usr/local if neither header exists yet.
                    TARGETS+=(/usr/local/include/hyprland/src/version.h)
                fi

                UPDATED=0
                for tgt in "${TARGETS[@]}"; do
                    if sudo install -d "$(dirname "$tgt")" && sudo cp /tmp/version_header.h.tmp "$tgt" 2>&1 | tee -a "$MLOG"; then
                        UPDATED=1
                    fi
                done

                if [ $UPDATED -eq 1 ]; then
                    printf "${OK} System version header updated to $VERSION\n" 2>&1 | tee -a "$MLOG"
                else
                    printf "${NOTE} Could not update system version header (non-critical)\n" 2>&1 | tee -a "$MLOG"
                fi
                rm -f /tmp/version_header.h.tmp
            else
                printf "${NOTE} Could not determine Hyprland version output for header update (non-critical)\n" 2>&1 | tee -a "$MLOG"
            fi
            set -e
        else
            echo -e "${ERROR} Installation failed for ${YELLOW}Hyprland $tag${RESET} (exit ${install_rc})" 2>&1 | tee -a "$MLOG"
            INSTALL_FAILED=1
        fi
    else
        echo "${NOTE} DRY RUN: Skipping installation of Hyprland $tag."
    fi
    if [ -f "$MLOG" ] && [ "$(dirname "$MLOG")" != "$PARENT_DIR/Install-Logs" ]; then
        mv "$MLOG" "$PARENT_DIR/Install-Logs/"
    fi
    cd ..
else
    echo -e "${ERROR} Download failed for ${YELLOW}Hyprland $tag${RESET}" 2>&1 | tee -a "$LOG"
    exit 1
fi

# Surface a failed install step instead of reporting a false success.
if [ "${INSTALL_FAILED:-0}" -ne 0 ]; then
    echo -e "${ERROR} Hyprland install step failed; see ${MLOG##*/}" | tee -a "$LOG"
    exit 1
fi

printf "\n%.0s" {1..2}
