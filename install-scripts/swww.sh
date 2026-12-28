#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# AWWW - Wallpaper Utility (swww successor) #

awww_deps=(
    build-essential
    git
    liblz4-dev
    libwayland-bin
    libwayland-dev
    pkgconf
    wayland-protocols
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
# Source paths now that Global_functions defines SRC_ROOT
awww_repo="https://codeberg.org/LGFae/awww"
awww_fallback_repo="https://github.com/LinuxBeginnings/awww.git"
awww_src_dir="$SRC_ROOT/awww"

# Set the name of the log file to include the current date and time
LOG="$PARENT_DIR/Install-Logs/install-$(date +%d-%H%M%S)_awww.log"
MLOG="$PARENT_DIR/Install-Logs/install-$(date +%d-%H%M%S)_awww2.log"

# Installation of awww compilation needed
printf "\n%s - Installing ${SKY_BLUE}awww and dependencies${RESET} .... \n" "${NOTE}"

for PKG1 in "${awww_deps[@]}"; do
    install_package "$PKG1" "$LOG"
done

# Install up-to-date Rust toolchain if not present
if ! command -v cargo >/dev/null 2>&1; then
    echo "${INFO} Installing ${YELLOW}Rust toolchain${RESET} ..."
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y 2>&1 | tee -a "$LOG"
    source "$HOME/.cargo/env"
else
    # Ensure cargo bin path is available
    source "$HOME/.cargo/env" 2>/dev/null || true
fi

printf "\n%.0s" {1..2}

# Clone with retries and a shallow history. Codeberg can time out or return
# 5xx errors on full clones; a shallow clone needs less work on the server.
# Remove a partial directory before each attempt so a failed clone does not
# block the next one. Falls back to GitHub mirror if Codeberg is unreachable.
clone_awww() {
    local attempt
    rm -rf "$awww_src_dir"
    for attempt in 1 2 3; do
        if git -c http.version=HTTP/1.1 clone --depth 1 --recursive "$awww_repo" "$awww_src_dir" 2>&1 | tee -a "$MLOG"; then
            return 0
        fi
        echo -e "${WARN} Clone attempt ${attempt}/3 failed for ${YELLOW}awww${RESET}; retrying..." | tee -a "$LOG"
        rm -rf "$awww_src_dir"
        if [ "$attempt" -lt 3 ]; then sleep 5; fi
    done

    echo -e "${WARN} Codeberg clone failed after 3 attempts; falling back to GitHub mirror (${awww_fallback_repo})..." | tee -a "$LOG"
    if git -c http.version=HTTP/1.1 clone --depth 1 --recursive "$awww_fallback_repo" "$awww_src_dir" 2>&1 | tee -a "$MLOG"; then
        echo -e "${OK} Successfully cloned ${YELLOW}awww${RESET} from GitHub mirror." | tee -a "$LOG"
        return 0
    fi
    return 1
}

# Check if awww directory exists (under build/src)
if [ -d "$awww_src_dir" ]; then
    cd "$awww_src_dir" || exit 1
    if ! git pull 2>&1 | tee -a "$MLOG"; then
        echo -e "${WARN} Could not update awww source; building the existing checkout." | tee -a "$LOG"
    fi
else
    if clone_awww; then
        cd "$awww_src_dir" || exit 1
    else
        echo -e "${ERROR} Download failed for ${YELLOW}awww${RESET} (both Codeberg and GitHub mirror failed)" 2>&1 | tee -a "$LOG"
        exit 1
    fi
fi

# Proceed with the rest of the installation steps
cargo build --release 2>&1 | tee -a "$MLOG"

# Remove old swww/awww binaries before copying
remove_bins=(
    /usr/bin/swww
    /usr/bin/swww-daemon
    /usr/local/bin/swww
    /usr/local/bin/swww-daemon
    /usr/bin/awww
    /usr/bin/awww-daemon
    /usr/local/bin/awww
    /usr/local/bin/awww-daemon
)
for bin in "${remove_bins[@]}"; do
    if [ -e "$bin" ]; then
        sudo rm -f "$bin"
    fi
done

# Copy binaries to /usr/bin/
sudo cp -r target/release/awww /usr/bin/ 2>&1 | tee -a "$MLOG"
sudo cp -r target/release/awww-daemon /usr/bin/ 2>&1 | tee -a "$MLOG"

cd "$PARENT_DIR" || exit 1

printf "\n%.0s" {1..2}
