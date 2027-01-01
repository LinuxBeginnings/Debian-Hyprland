#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# Fix-Flatpak-Path #
# Component: Fix-Flatpak-Path
# Function: Ensures Flatpak export paths are in XDG_DATA_DIRS across shells (bash, zsh, fish) and desktop configs
# GitHub: https://github.com/LinuxBeginnings/Debian-Hyprland
# Depends on: bash
# Dependency of: Desktop session environment setup

set -u

# Setup terminal colors
if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != "dumb" ]]; then
    OK=$'\e[32m[OK]\e[0m'
    ERROR=$'\e[31m[ERROR]\e[0m'
    NOTE=$'\e[33m[NOTE]\e[0m'
    INFO=$'\e[34m[INFO]\e[0m'
    WARN=$'\e[31m[WARN]\e[0m'
    YELLOW=$'\e[33m'
    GREEN=$'\e[32m'
    BLUE=$'\e[34m'
    MAGENTA=$'\e[35m'
    RESET=$'\e[0m'
else
    OK="[OK]"; ERROR="[ERROR]"; NOTE="[NOTE]"; INFO="[INFO]"; WARN="[WARN]"
    YELLOW=""; GREEN=""; BLUE=""; MAGENTA=""; RESET=""
fi

DRY_RUN=0
CHECK_ONLY=0

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Ensures Flatpak export paths (/var/lib/flatpak/exports/share and ~/.local/share/flatpak/exports/share)
are configured in XDG_DATA_DIRS across user shell startup files (~/.zshrc, ~/.bashrc, fish)
and Hyprland configuration, handling both non-NixOS and NixOS systems properly.

Options:
  -d, --dry-run     Preview changes without modifying any files
  -c, --check       Check current configuration status only
  -h, --help        Show this help and exit
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -d|--dry-run)
            DRY_RUN=1
            shift
            ;;
        -c|--check)
            CHECK_ONLY=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "${ERROR} Unknown option: $1" >&2
            usage
            exit 1
            ;;
    esac
done

# Detect operating system
detect_is_nixos() {
    if [ -f /etc/NIXOS ] || [ -d /nix/store ]; then
        return 0
    fi
    if [ -f /etc/os-release ] && grep -qE '^ID(_LIKE)?=.*nixos' /etc/os-release; then
        return 0
    fi
    return 1
}

IS_NIXOS=0
if detect_is_nixos; then
    IS_NIXOS=1
fi

MARKER_START="# >>> Flatpak XDG_DATA_DIRS >>>"
MARKER_END="# <<< Flatpak XDG_DATA_DIRS <<<"

# Shell snippets for POSIX / Bash / Zsh
generate_sh_snippet() {
    if [ "$IS_NIXOS" -eq 1 ]; then
        cat <<'EOF'
# >>> Flatpak XDG_DATA_DIRS >>>
# Ensure Flatpak export directories are in XDG_DATA_DIRS (NixOS)
if [ -d "/var/lib/flatpak/exports/share" ] || [ -d "$HOME/.local/share/flatpak/exports/share" ] || command -v flatpak >/dev/null 2>&1; then
    _flatpak_dirs="/var/lib/flatpak/exports/share:${HOME}/.local/share/flatpak/exports/share"
    if [ -z "${XDG_DATA_DIRS:-}" ]; then
        export XDG_DATA_DIRS="/run/current-system/sw/share:${HOME}/.nix-profile/share:${_flatpak_dirs}"
    elif [[ ":${XDG_DATA_DIRS}:" != *":/var/lib/flatpak/exports/share:"* ]]; then
        export XDG_DATA_DIRS="${XDG_DATA_DIRS}:${_flatpak_dirs}"
    fi
    unset _flatpak_dirs
fi
# <<< Flatpak XDG_DATA_DIRS <<<
EOF
    else
        cat <<'EOF'
# >>> Flatpak XDG_DATA_DIRS >>>
# Ensure Flatpak export directories are in XDG_DATA_DIRS (non-NixOS)
if [ -d "/var/lib/flatpak/exports/share" ] || [ -d "$HOME/.local/share/flatpak/exports/share" ] || command -v flatpak >/dev/null 2>&1; then
    _flatpak_dirs="/var/lib/flatpak/exports/share:${HOME}/.local/share/flatpak/exports/share"
    if [ -z "${XDG_DATA_DIRS:-}" ]; then
        export XDG_DATA_DIRS="/usr/local/share:/usr/share:${_flatpak_dirs}"
    elif [[ ":${XDG_DATA_DIRS}:" != *":/var/lib/flatpak/exports/share:"* ]]; then
        export XDG_DATA_DIRS="${XDG_DATA_DIRS}:${_flatpak_dirs}"
    fi
    unset _flatpak_dirs
fi
# <<< Flatpak XDG_DATA_DIRS <<<
EOF
    fi
}

# Fish shell snippet
generate_fish_snippet() {
    if [ "$IS_NIXOS" -eq 1 ]; then
        cat <<'EOF'
# >>> Flatpak XDG_DATA_DIRS >>>
# Ensure Flatpak export directories are in XDG_DATA_DIRS (NixOS)
if test -d /var/lib/flatpak/exports/share -o -d $HOME/.local/share/flatpak/exports/share; or type -q flatpak
    set -l flatpak_sys "/var/lib/flatpak/exports/share"
    set -l flatpak_user "$HOME/.local/share/flatpak/exports/share"
    if not string match -q "*$flatpak_sys*" "$XDG_DATA_DIRS"
        if test -z "$XDG_DATA_DIRS"
            set -gx XDG_DATA_DIRS "/run/current-system/sw/share:$HOME/.nix-profile/share:$flatpak_sys:$flatpak_user"
        else
            set -gx XDG_DATA_DIRS "$XDG_DATA_DIRS:$flatpak_sys:$flatpak_user"
        end
    end
end
# <<< Flatpak XDG_DATA_DIRS <<<
EOF
    else
        cat <<'EOF'
# >>> Flatpak XDG_DATA_DIRS >>>
# Ensure Flatpak export directories are in XDG_DATA_DIRS (non-NixOS)
if test -d /var/lib/flatpak/exports/share -o -d $HOME/.local/share/flatpak/exports/share; or type -q flatpak
    set -l flatpak_sys "/var/lib/flatpak/exports/share"
    set -l flatpak_user "$HOME/.local/share/flatpak/exports/share"
    if not string match -q "*$flatpak_sys*" "$XDG_DATA_DIRS"
        if test -z "$XDG_DATA_DIRS"
            set -gx XDG_DATA_DIRS "/usr/local/share:/usr/share:$flatpak_sys:$flatpak_user"
        else
            set -gx XDG_DATA_DIRS "$XDG_DATA_DIRS:$flatpak_sys:$flatpak_user"
        end
    end
end
# <<< Flatpak XDG_DATA_DIRS <<<
EOF
    fi
}

echo "${INFO} Checking Flatpak XDG_DATA_DIRS configuration..."
if [ "$IS_NIXOS" -eq 1 ]; then
    echo "${NOTE} System detected: ${MAGENTA}NixOS${RESET} (using NixOS data paths; skipping /usr/share defaults)"
else
    echo "${NOTE} System detected: ${GREEN}non-NixOS / standard Linux${RESET} (using standard /usr/local/share:/usr/share defaults)"
fi

# Target files to inspect
declare -a TARGET_FILES=()
declare -a FILE_TYPES=()

# 1. Check ~/.zshrc
if [ -f "$HOME/.zshrc" ] || command -v zsh >/dev/null 2>&1; then
    TARGET_FILES+=("$HOME/.zshrc")
    FILE_TYPES+=("sh")
fi

# 2. Check ~/.bashrc
if [ -f "$HOME/.bashrc" ] || command -v bash >/dev/null 2>&1; then
    TARGET_FILES+=("$HOME/.bashrc")
    FILE_TYPES+=("sh")
fi

# 3. Check Fish shell
FISH_CONF_DIR="$HOME/.config/fish/conf.d"
FISH_CONF_FILE="$HOME/.config/fish/config.fish"
if [ -d "$FISH_CONF_DIR" ] || [ -f "$FISH_CONF_FILE" ] || command -v fish >/dev/null 2>&1 || [ -d "$HOME/.config/fish" ]; then
    if [ -d "$FISH_CONF_DIR" ] || [ -d "$HOME/.config/fish" ]; then
        TARGET_FILES+=("$FISH_CONF_DIR/flatpak.fish")
        FILE_TYPES+=("fish")
    elif [ -f "$FISH_CONF_FILE" ]; then
        TARGET_FILES+=("$FISH_CONF_FILE")
        FILE_TYPES+=("fish")
    fi
fi

# Process shell files
total_updated=0
total_checked=0

for idx in "${!TARGET_FILES[@]}"; do
    file="${TARGET_FILES[$idx]}"
    ftype="${FILE_TYPES[$idx]}"
    total_checked=$((total_checked + 1))

    # Check if file exists and has the path
    has_flatpak=0
    if [ -f "$file" ]; then
        if grep -qF "/var/lib/flatpak/exports/share" "$file"; then
            has_flatpak=1
        fi
    fi

    if [ "$has_flatpak" -eq 1 ]; then
        echo "${OK} ${file} already contains Flatpak XDG_DATA_DIRS path."
        continue
    fi

    echo "${WARN} ${file} is missing Flatpak XDG_DATA_DIRS path."

    if [ "$CHECK_ONLY" -eq 1 ]; then
        continue
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "${NOTE} DRY RUN: would update ${file}"
        continue
    fi

    # Ensure parent directory exists
    mkdir -p "$(dirname "$file")"

    # Backup existing file if present
    if [ -f "$file" ]; then
        cp "$file" "${file}.bak-flatpak"
    fi

    # Append snippet
    if [ "$ftype" = "fish" ]; then
        if [ "$file" = "$FISH_CONF_DIR/flatpak.fish" ] && [ ! -f "$file" ]; then
            generate_fish_snippet > "$file"
        else
            printf "\n" >> "$file"
            generate_fish_snippet >> "$file"
        fi
    else
        printf "\n" >> "$file"
        generate_sh_snippet >> "$file"
    fi

    echo "${OK} Successfully added Flatpak XDG_DATA_DIRS configuration to ${file}"
    total_updated=$((total_updated + 1))
done

# 4. Check Hyprland Lua environment (~/.config/hypr/lua/env.lua)
HYPR_ENV_LUA="$HOME/.config/hypr/lua/env.lua"
if [ -f "$HYPR_ENV_LUA" ]; then
    total_checked=$((total_checked + 1))
    if grep -qF "/var/lib/flatpak/exports/share" "$HYPR_ENV_LUA"; then
        echo "${OK} ${HYPR_ENV_LUA} already contains Flatpak export paths."
    else
        echo "${WARN} ${HYPR_ENV_LUA} does not configure Flatpak export paths."
        if [ "$CHECK_ONLY" -eq 0 ] && [ "$DRY_RUN" -eq 0 ]; then
            cp "$HYPR_ENV_LUA" "${HYPR_ENV_LUA}.bak-flatpak"
            # Append NixOS-safe and non-NixOS aware Flatpak block to env.lua
            cat >> "$HYPR_ENV_LUA" <<'EOF'

-- >>> Flatpak XDG_DATA_DIRS >>>
-- Ensure Flatpak export directories are in XDG_DATA_DIRS (NixOS and non-NixOS aware)
local is_nixos = (os.execute("[ -f /etc/NIXOS ] || [ -d /nix/store ] 2>/dev/null") == 0)
local current_dirs = os.getenv("XDG_DATA_DIRS") or ""
local home = os.getenv("HOME") or ""
local flatpak_dirs = "/var/lib/flatpak/exports/share:" .. home .. "/.local/share/flatpak/exports/share"

if is_nixos then
  -- NixOS: use /run/current-system/sw/share and ~/.nix-profile/share; never assume /usr/share
  if current_dirs == "" then
    hl.env("XDG_DATA_DIRS", "/run/current-system/sw/share:" .. home .. "/.nix-profile/share:" .. flatpak_dirs)
  elseif not current_dirs:find("/var/lib/flatpak/exports/share") then
    hl.env("XDG_DATA_DIRS", current_dirs .. ":" .. flatpak_dirs)
  end
else
  -- Non-NixOS: standard Linux hierarchy + Flatpak
  if current_dirs == "" then
    hl.env("XDG_DATA_DIRS", "/usr/local/share:/usr/share:" .. flatpak_dirs)
  else
    local updated = current_dirs
    if not updated:find("/usr/share") then
      updated = "/usr/local/share:/usr/share:" .. updated
    end
    if not updated:find("/var/lib/flatpak/exports/share") then
      updated = updated .. ":" .. flatpak_dirs
    end
    if updated ~= current_dirs then
      hl.env("XDG_DATA_DIRS", updated)
    end
  end
end
-- <<< Flatpak XDG_DATA_DIRS <<<
EOF
            echo "${OK} Successfully updated ${HYPR_ENV_LUA} with NixOS-safe Flatpak paths."
            total_updated=$((total_updated + 1))
        elif [ "$DRY_RUN" -eq 1 ]; then
            echo "${NOTE} DRY RUN: would update ${HYPR_ENV_LUA} with NixOS-safe Flatpak paths."
        fi
    fi
fi

echo
printf "%s Summary: %d file(s) checked, %d file(s) updated.\n" "${INFO}" "$total_checked" "$total_updated"
if [ "$total_updated" -gt 0 ]; then
    echo "${NOTE} Please restart your terminal session or run: source ~/.zshrc (or source ~/.bashrc)"
fi
