#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# 💫 https://github.com/LinuxBeginnings 💫 #
# ButterRepo - Community APT Repository Manager #

BUTTERREPO_KEY_URL="https://apt.justaguy.dev/key.asc"
BUTTERREPO_KEYRING="/usr/share/keyrings/butterrepo.gpg"
BUTTERREPO_LIST="/etc/apt/sources.list.d/butterrepo.list"
CANONICAL_REPO_URL="https://apt.justaguy.dev"
OLD_CODEBERG_URL="https://justaguylinux.codeberg.page/butterrepo"

OLD_LIST_FILES=(
    "/etc/apt/sources.list.d/helium-deb-repo.list"
    "/etc/apt/sources.list.d/zen-deb-repo.list"
)
OLD_KEYRING_FILES=(
    "/usr/share/keyrings/helium-deb-repo.gpg"
    "/usr/share/keyrings/zen-deb-repo.gpg"
)

## WARNING: DO NOT EDIT BEYOND THIS LINE IF YOU DON'T KNOW WHAT YOU ARE DOING! ##
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Change the working directory to the parent directory of the script
PARENT_DIR="$SCRIPT_DIR/.."
cd "$PARENT_DIR" || {
    echo "${ERROR:-[ERROR]} Failed to change directory to $PARENT_DIR"
    exit 1
}

# Source the global functions script
# shellcheck source=install-scripts/Global_functions.sh
if ! source "$(dirname "$(readlink -f "$0")")/Global_functions.sh"; then
    echo "Failed to source Global_functions.sh"
    exit 1
fi

LOG="$PARENT_DIR/Install-Logs/install-$(date +%d-%H%M%S)_butterrepo.log"
mkdir -p "$(dirname "$LOG")"

usage() {
    cat <<'EOF'
Usage: install-scripts/butterrepo.sh [options]

Options:
  -h, --help       Show this help message and exit
  -i, --install    Install and configure ButterRepo (including key, repo source, and migration)
  -s, --status     Show status (configured yes/no, repository URL, keyring, migration state)
  -u, --uninstall  Remove ButterRepo repository configuration, keyring, and legacy repo files
  -m, --migrate    Check for and migrate old repository configs to canonical ButterRepo
  -d, --dry-run    Simulate actions without making changes
EOF
}

ACTION="install"
DRY_RUN=0

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -i|--install)
            ACTION="install"
            shift
            ;;
        -s|--status)
            ACTION="status"
            shift
            ;;
        -u|--uninstall|--remove)
            ACTION="uninstall"
            shift
            ;;
        -m|--migrate)
            ACTION="migrate"
            shift
            ;;
        -d|--dry-run)
            DRY_RUN=1
            shift
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

is_codeberg_repo_present() {
    [ -f "$BUTTERREPO_LIST" ] && grep -qF "$OLD_CODEBERG_URL" "$BUTTERREPO_LIST" 2>/dev/null
}

is_canonical_repo_present() {
    [ -f "$BUTTERREPO_LIST" ] && grep -qF "$CANONICAL_REPO_URL" "$BUTTERREPO_LIST" 2>/dev/null
}

are_legacy_repos_present() {
    local f
    for f in "${OLD_LIST_FILES[@]}" "${OLD_KEYRING_FILES[@]}"; do
        if [ -e "$f" ]; then
            return 0
        fi
    done
    return 1
}

needs_migration() {
    if is_codeberg_repo_present || are_legacy_repos_present; then
        return 0
    fi
    return 1
}

migrate_old_repos() {
    local migrated=0

    # 1. Check for old Codeberg address in butterrepo.list (mirroring migrate.sh)
    if is_codeberg_repo_present; then
        echo "${INFO} Old Codeberg address detected in ${YELLOW}$BUTTERREPO_LIST${RESET}." | tee -a "$LOG"
        if [ "$DRY_RUN" -eq 1 ]; then
            echo "[DRY-RUN] Would update $BUTTERREPO_LIST from $OLD_CODEBERG_URL to $CANONICAL_REPO_URL (saving backup to $BUTTERREPO_LIST.bak)" | tee -a "$LOG"
            migrated=1
        else
            echo "${NOTE} Migrating $BUTTERREPO_LIST to $CANONICAL_REPO_URL..." | tee -a "$LOG"
            sudo sed -i.bak "s|$OLD_CODEBERG_URL|$CANONICAL_REPO_URL|" "$BUTTERREPO_LIST" 2>&1 | tee -a "$LOG"
            echo "${OK} Updated $BUTTERREPO_LIST (backup saved at $BUTTERREPO_LIST.bak)." | tee -a "$LOG"
            migrated=1
        fi
    fi

    # 2. Check for legacy helium-deb-repo and zen-deb-repo sources and keyrings
    local f
    for f in "${OLD_LIST_FILES[@]}" "${OLD_KEYRING_FILES[@]}"; do
        if [ -e "$f" ]; then
            echo "${INFO} Legacy repository file detected: ${YELLOW}$f${RESET}" | tee -a "$LOG"
            if [ "$DRY_RUN" -eq 1 ]; then
                echo "[DRY-RUN] Would remove legacy repository file: $f" | tee -a "$LOG"
                migrated=1
            else
                echo "${NOTE} Removing legacy repository file: $f..." | tee -a "$LOG"
                sudo rm -f "$f" 2>&1 | tee -a "$LOG"
                migrated=1
            fi
        fi
    done

    if [ "$migrated" -eq 1 ]; then
        echo "${OK} Repository migration check completed." | tee -a "$LOG"
    else
        echo "${INFO} No legacy repositories found requiring migration." | tee -a "$LOG"
    fi

    return 0
}

ensure_keyring() {
    if [ -f "$BUTTERREPO_KEYRING" ]; then
        echo "${OK} ButterRepo signing keyring is present at ${YELLOW}$BUTTERREPO_KEYRING${RESET}." | tee -a "$LOG"
        return 0
    fi

    echo "${NOTE} Installing ButterRepo signing key from ${YELLOW}$BUTTERREPO_KEY_URL${RESET}..." | tee -a "$LOG"

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[DRY-RUN] Would download $BUTTERREPO_KEY_URL, dearmor, and install to $BUTTERREPO_KEYRING" | tee -a "$LOG"
        return 0
    fi

    if ! command -v curl >/dev/null 2>&1; then
        echo "${ERROR} curl is required to download repository key." | tee -a "$LOG"
        return 1
    fi

    if ! command -v gpg >/dev/null 2>&1; then
        echo "${ERROR} gpg is required to dearmor repository key." | tee -a "$LOG"
        return 1
    fi

    local tmp_dir
    tmp_dir="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp_dir'" EXIT

    if ! curl -fsSL "$BUTTERREPO_KEY_URL" -o "$tmp_dir/key.asc" 2>&1 | tee -a "$LOG"; then
        echo "${ERROR} Failed to download ButterRepo GPG key from $BUTTERREPO_KEY_URL" | tee -a "$LOG"
        rm -rf "$tmp_dir"
        trap - EXIT
        return 1
    fi

    if ! gpg --dearmor --yes -o "$tmp_dir/butterrepo.gpg" "$tmp_dir/key.asc" 2>&1 | tee -a "$LOG"; then
        echo "${ERROR} Failed to dearmor ButterRepo GPG key." | tee -a "$LOG"
        rm -rf "$tmp_dir"
        trap - EXIT
        return 1
    fi

    sudo install -d -m 0755 /usr/share/keyrings
    sudo install -m 0644 "$tmp_dir/butterrepo.gpg" "$BUTTERREPO_KEYRING" 2>&1 | tee -a "$LOG"

    rm -rf "$tmp_dir"
    trap - EXIT

    if [ -f "$BUTTERREPO_KEYRING" ]; then
        echo "${OK} Installed ButterRepo keyring to ${GREEN}$BUTTERREPO_KEYRING${RESET}." | tee -a "$LOG"
        return 0
    else
        echo "${ERROR} Failed to install ButterRepo keyring to $BUTTERREPO_KEYRING." | tee -a "$LOG"
        return 1
    fi
}

detect_arch_target() {
    local raw_arch=""
    raw_arch="$(dpkg --print-architecture 2>/dev/null || uname -m 2>/dev/null || echo "amd64")"

    case "$raw_arch" in
        amd64|x86_64)
            printf "amd64"
            ;;
        arm64|aarch64)
            printf "arm64"
            ;;
        *)
            printf "%s" "$raw_arch"
            ;;
    esac
}

install_butterrepo() {
    printf "\n%s - Installing ButterRepo repository...\n" "${NOTE}"

    # Perform migration check for old repositories first
    migrate_old_repos

    # Ensure signing key is in place
    if ! ensure_keyring; then
        return 1
    fi

    local arch_target
    arch_target="$(detect_arch_target)"
    if [ "$arch_target" != "amd64" ]; then
        echo "${WARN} ButterRepo packages are built for amd64. Current architecture is ${YELLOW}${arch_target}${RESET}." | tee -a "$LOG"
    fi

    local repo_line="deb [arch=amd64 signed-by=${BUTTERREPO_KEYRING}] ${CANONICAL_REPO_URL} stable main"

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[DRY-RUN] Target sources file: $BUTTERREPO_LIST" | tee -a "$LOG"
        echo "[DRY-RUN] Repository entry: $repo_line" | tee -a "$LOG"
        echo "[DRY-RUN] Would run sudo apt update" | tee -a "$LOG"
        return 0
    fi

    echo "${INFO} Writing ButterRepo sources configuration to ${YELLOW}$BUTTERREPO_LIST${RESET}..." | tee -a "$LOG"
    sudo install -d -m 0755 /etc/apt/sources.list.d
    echo "$repo_line" | sudo tee "$BUTTERREPO_LIST" >/dev/null

    echo "${INFO} Refreshing APT package lists (sudo apt update)..." | tee -a "$LOG"
    sudo apt update 2>&1 | tee -a "$LOG"

    echo "${OK} ${YELLOW}ButterRepo${RESET} is successfully configured: ${GREEN}${CANONICAL_REPO_URL}${RESET}" | tee -a "$LOG"
}

uninstall_butterrepo() {
    printf "\n%s - Removing ButterRepo repository...\n" "${NOTE}"

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[DRY-RUN] Would remove $BUTTERREPO_LIST, $BUTTERREPO_KEYRING, and any legacy repo files" | tee -a "$LOG"
        echo "[DRY-RUN] Would run sudo apt update" | tee -a "$LOG"
        return 0
    fi

    local removed=0

    if [ -f "$BUTTERREPO_LIST" ] || [ -f "$BUTTERREPO_LIST.bak" ]; then
        echo "${NOTE} Removing ButterRepo sources list ($BUTTERREPO_LIST)..." | tee -a "$LOG"
        sudo rm -f "$BUTTERREPO_LIST" "$BUTTERREPO_LIST.bak" 2>&1 | tee -a "$LOG"
        removed=1
    fi

    if [ -f "$BUTTERREPO_KEYRING" ]; then
        echo "${NOTE} Removing ButterRepo keyring ($BUTTERREPO_KEYRING)..." | tee -a "$LOG"
        sudo rm -f "$BUTTERREPO_KEYRING" 2>&1 | tee -a "$LOG"
        removed=1
    fi

    local f
    for f in "${OLD_LIST_FILES[@]}" "${OLD_KEYRING_FILES[@]}"; do
        if [ -e "$f" ]; then
            echo "${NOTE} Removing legacy file $f..." | tee -a "$LOG"
            sudo rm -f "$f" 2>&1 | tee -a "$LOG"
            removed=1
        fi
    done

    if [ "$removed" -eq 1 ]; then
        echo "${INFO} Updating package lists after repository removal..." | tee -a "$LOG"
        sudo apt update 2>&1 | tee -a "$LOG"
        echo "${OK} ButterRepo has been removed from the system." | tee -a "$LOG"
    else
        echo "${INFO} ButterRepo was not installed or already removed." | tee -a "$LOG"
    fi
}

show_status() {
    local configured="no"
    local list_status="missing"
    local keyring_status="missing"
    local current_url="none"
    local migration_status="no"

    if [ -f "$BUTTERREPO_LIST" ]; then
        list_status="present ($BUTTERREPO_LIST)"
        if grep -qF "$CANONICAL_REPO_URL" "$BUTTERREPO_LIST" 2>/dev/null; then
            current_url="$CANONICAL_REPO_URL (canonical)"
            configured="yes"
        elif grep -qF "$OLD_CODEBERG_URL" "$BUTTERREPO_LIST" 2>/dev/null; then
            current_url="$OLD_CODEBERG_URL (legacy frozen Codeberg address)"
            configured="yes (outdated)"
            migration_status="yes (points to frozen Codeberg address)"
        else
            current_url="$(awk '{print $3}' "$BUTTERREPO_LIST" 2>/dev/null | head -n1)"
            [ -n "$current_url" ] && configured="yes (custom: $current_url)"
        fi
    fi

    if [ -f "$BUTTERREPO_KEYRING" ]; then
        keyring_status="present ($BUTTERREPO_KEYRING)"
    fi

    if are_legacy_repos_present; then
        if [ "$migration_status" = "no" ]; then
            migration_status="yes (legacy helium-deb-repo / zen-deb-repo files detected)"
        else
            migration_status="${migration_status} + legacy repo files detected"
        fi
    fi

    echo "ButterRepo status:"
    echo "  Configured:       $configured"
    echo "  Sources list:     $list_status"
    echo "  Repository URL:   $current_url"
    echo "  Keyring:          $keyring_status"
    echo "  Needs migration:  $migration_status"

    if [ "$migration_status" != "no" ]; then
        echo ""
        echo "${WARN} Run '$(basename "$0") --migrate' or '$(basename "$0") --install' to migrate to the canonical repository."
    fi
}

run_migrate_action() {
    printf "\n%s - Checking and migrating ButterRepo repositories...\n" "${NOTE}"
    if ! needs_migration; then
        echo "${OK} ButterRepo is already using canonical address and no legacy repositories exist." | tee -a "$LOG"
        return 0
    fi

    migrate_old_repos

    # Ensure keyring is present if butterrepo.list exists
    if [ -f "$BUTTERREPO_LIST" ]; then
        ensure_keyring
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[DRY-RUN] Would run sudo apt update" | tee -a "$LOG"
        return 0
    fi

    echo "${INFO} Refreshing APT package lists (sudo apt update)..." | tee -a "$LOG"
    sudo apt update 2>&1 | tee -a "$LOG"
    echo "${OK} Migration completed successfully." | tee -a "$LOG"
}

case "$ACTION" in
    status)
        show_status
        ;;
    uninstall)
        uninstall_butterrepo
        ;;
    migrate)
        run_migrate_action
        ;;
    install)
        install_butterrepo
        ;;
esac

printf "\n%.0s" {1..1}
