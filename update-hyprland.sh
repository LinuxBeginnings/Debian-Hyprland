#!/usr/bin/env bash
# ==================================================
#  KoolDots (2026)
#  Project URL: https://github.com/LinuxBeginnings
#  License: GNU GPLv3
#  SPDX-License-Identifier: GPL-3.0-or-later
# ==================================================
# update-hyprland.sh
# Manage and build just the Hyprland stack (Hyprland + companion apps/libs)
# - Maintains a central tag file (hypr-tags.env) with versions
# - Can fetch latest release tags from GitHub and update hypr-tags.env
# - Can restore tags from a backup
# - Can run a dry-run build (compile only) or install build of the stack
#
# Usage examples:
#   chmod +x ./update-hyprland.sh
#   ./update-hyprland.sh --dry-run                 # compile-only using current tags
#   ./update-hyprland.sh --install                 # compile + install using current tags
#   ./update-hyprland.sh --fetch-latest --dry-run  # refresh tags to latest, then dry-run
#   ./update-hyprland.sh --set HYPRLAND=v0.51.1 --dry-run  # set one or more tags
#   ./update-hyprland.sh --restore --dry-run       # restore most recent backup of tags and dry-run
#   ./update-hyprland.sh --only hyprland,hyprutils --dry-run
#   ./update-hyprland.sh --skip aquamarine --install
#   ./update-hyprland.sh --with-deps --dry-run
#   ./update-hyprland.sh --fetch-latest --via-helper   # use dry-run-build.sh for a summary-only run
#   ./update-hyprland.sh --force-update --install      # refresh version pins (non-version pins are never overridden)
#   ./update-hyprland.sh --package-cleanup --install   # purge Debian Hyprland packages before building
#   ./update-hyprland.sh --mode source --install       # switch to source mode and install (default)
#   ./update-hyprland.sh --mode debian --install       # switch to Debian package mode and install
#   ./update-hyprland.sh --mode auto --install         # auto mode policy (default: source)
#   ./update-hyprland.sh --source --install            # force source mode (non-interactive)
#   ./update-hyprland.sh --deb-pkg --install           # force Debian package mode (non-interactive)
#   ./update-hyprland.sh --show-versions               # query Debian/local/upstream Hyprland versions
#   ./update-hyprland.sh --self-check                  # verify no pipeline can abort this script silently
#   ./update-hyprland.sh --debian-remove               # remove Debian Hyprland packages
#   ./update-hyprland.sh --help                        # show this help
#
# Notes:
# - Requires curl; for --fetch-latest, jq is recommended (installed by 00-dependencies.sh)
# - Works from repo root; do not cd into install-scripts/

# -E (errtrace) is required: without it the ERR trap below is not inherited by
# shell functions, and almost all of this script's work happens inside functions.
set -Eeuo pipefail
GREEN=$'\e[32m'
RED=$'\e[31m'
YELLOW=$'\e[33m'
BLUE=$'\e[34m'
BOLD=$'\e[1m'
RESET=$'\e[0m'

# `grep -q` exits as soon as it matches, which can kill a streaming producer with SIGPIPE
# (141) and, under `set -o pipefail`, abort the run. `grep -c` reads its input to EOF and
# reports the same 0/1 status, so package checks use it and discard the count.
has_match() { grep -c "$@" >/dev/null; }

REPO_ROOT=$(pwd)
TAGS_FILE="$REPO_ROOT/hypr-tags.env"
LOG_DIR="$REPO_ROOT/Install-Logs"
mkdir -p "$LOG_DIR"
TS=$(date +%F-%H%M%S)
SUMMARY_LOG="$LOG_DIR/update-hypr-$TS.log"
MODE="auto"

# `set -e` aborts on the first failing command; without a trap the run stops with no
# hint about which command died. That is how an early `awk exit` used to kill the
# script silently: apt-cache died of SIGPIPE (141) and pipefail made it fatal.
UNEXPECTED_FAILURE_REPORTED=0
report_unexpected_failure() {
    local rc="$1" line="$2" cmd="$3" fn="${4:-main}" where
    # With errtrace the trap also fires inside command substitutions and again for the
    # enclosing function call. The parent shell reports the full command that aborted,
    # so skip the subshell copy rather than printing the same failure twice.
    if [[ ${BASH_SUBSHELL:-0} -gt 0 || ${UNEXPECTED_FAILURE_REPORTED:-0} -eq 1 ]]; then
        return 0
    fi
    UNEXPECTED_FAILURE_REPORTED=1
    where="${BASH_SOURCE[0]:-$0}:$line"
    if [[ -n "$fn" && "$fn" != "main" ]]; then
        where="$where (in $fn)"
    fi
    {
        printf '\n[ERROR] Aborting: command exited with status %s\n' "$rc"
        printf '[ERROR]   command : %s\n' "$cmd"
        printf '[ERROR]   location: %s\n' "$where"
        printf '[INFO]    log file: %s\n' "$SUMMARY_LOG"
    } | tee -a "$SUMMARY_LOG" >&2 || true
}
trap 'report_unexpected_failure "$?" "$LINENO" "$BASH_COMMAND" "${FUNCNAME[0]:-main}"' ERR

# Guard the constructs that could abort a script silently.
# A pipeline like `producer | awk '/x/ {print; exit}'` closes the pipe as soon as awk
# has its match, so the producer dies of SIGPIPE (141) and `set -o pipefail` turns that
# into a fatal error. `head`, `grep -q` and `grep -m1` end a pipeline the same way. Cold caches lose that race and warm caches win it, which is why a
# failed run appeared to succeed when it was simply re-run.
# The same applies to terminal calls: `clear` exits 1 on an unknown TERM and `tput`
# fails when the capability is missing, which `set -e` turns into an abort.
run_self_checks() {
    local failures=0
    local tries=15
    local f i key
    local line=""
    local -a raw=()
    local -a files=()
    local -a probes=()
    local -A seen=()

    # Include the script that is actually running, so a modified copy is checked too.
    raw+=("${BASH_SOURCE[0]:-$0}" "$REPO_ROOT/update-hyprland.sh" "$REPO_ROOT/install.sh" "$REPO_ROOT/refresh-hypr-tags.sh")
    for f in "$REPO_ROOT"/install-scripts/*.sh; do
        [[ -f "$f" ]] && raw+=("$f")
    done
    for f in "${raw[@]}"; do
        [[ -f "$f" ]] || continue
        key="$(readlink -f "$f" 2>/dev/null || printf '%s' "$f")"
        [[ -n "${seen[$key]:-}" ]] && continue
        seen[$key]=1
        files+=("$f")
    done

    # Consumers that stop before their producer finishes: `head`, `grep -q`, `grep -m1`
    # and `awk ... exit`. Only pipelines fed by a command that can stream more than a
    # pipe buffer are reported, so bounded printf/sort one-liners stay quiet.
    local early_exit_re='\|[[:space:]]*awk[^)]*\{[^)]*exit' # self-check-scan
    early_exit_re+='|(apt-cache|dpkg -l|dpkg-query|git ls-remote|find |grep -R|journalctl|lspci|lsmod|mokutil|groups |nvidia-smi)[^|]*\|[[:space:]]*(head|grep[[:space:]]+-[A-Za-z]*[qv]|grep[[:space:]]+-[A-Za-z]*m[0-9])' # self-check-scan

    printf '\n[INFO] Self-check 1/3: scanning repo scripts for abort-prone pipelines and unguarded TTY calls\n'
    local found=0
    for f in "${files[@]}"; do
        [[ -f "$f" ]] || continue
        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            printf '[FAIL] %s line %s: %s\n' "$f" "${line%%:*}" "${line#*:}"
            found=$((found + 1))
        done < <(grep -nE "$early_exit_re" "$f" 2>/dev/null \
            | grep -vE '^[0-9]+:[[:space:]]*#' \
            | grep -v 'self-check-control' \
            | grep -v 'self-check-scan' \
            | grep -v '|| true' || true)
    done
    if [[ $found -eq 0 ]]; then
        printf '[OK]   no early-exit pipelines left in %s scripts\n' "${#files[@]}"
    else
        failures=$((failures + found))
    fi

    # `clear` and `tput` must tolerate a missing capability, otherwise `set -e` stops a
    # module on a fine machine: `clear` exits 1 on an unknown TERM (dotfiles.sh did).
    local tty_re='^[[:space:]]*(clear|tput)([[:space:]]|$)' # self-check-scan
    local tty_found=0
    for f in "${files[@]}"; do
        [[ -f "$f" ]] || continue
        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            printf '[FAIL] %s line %s: unguarded TTY call: %s\n' "$f" "${line%%:*}" "${line#*:}"
            tty_found=$((tty_found + 1))
        done < <(grep -nE "$tty_re" "$f" 2>/dev/null \
            | grep -vE '^[0-9]+:[[:space:]]*#' \
            | grep -v 'self-check-control' \
            | grep -v 'self-check-scan' \
            | grep -vF '|| true' || true)
    done
    if [[ $tty_found -eq 0 ]]; then
        printf '[OK]   no unguarded clear/tput calls in %s scripts\n' "${#files[@]}"
    else
        printf '       guard them with `2>/dev/null || true`\n'
        failures=$((failures + tty_found))
    fi

    printf '[INFO] Self-check 2/3: negative controls, the harness must detect an abort\n'
    if bash -c 'set -eo pipefail; seq 1 200000 | awk "NR==1 {print; exit}"' >/dev/null 2>&1; then # self-check-control
        printf '[FAIL] negative control did not abort; SIGPIPE detection is broken\n'
        failures=$((failures + 1))
    else
        printf '[OK]   harness detects the SIGPIPE/pipefail abort (awk exit)\n'
    fi
    if bash -c 'set -eo pipefail; seq 1 200000 | head -n1' >/dev/null 2>&1; then # self-check-control
        printf '[FAIL] negative control did not abort for a head consumer\n'
        failures=$((failures + 1))
    else
        printf '[OK]   harness detects the SIGPIPE/pipefail abort (head)\n'
    fi

    local tty_control
    tty_control="$(mktemp)"
    printf 'set -e\nclear\n' > "$tty_control" # self-check-control
    if grep -qE "$tty_re" "$tty_control" 2>/dev/null; then
        printf '[OK]   harness detects an unguarded TTY call (clear)\n'
    else
        printf '[FAIL] negative control did not flag an unguarded clear\n'
        failures=$((failures + 1))
    fi
    rm -f "$tty_control"

    printf '[INFO] Self-check 3/3: live apt-cache pipelines, %s runs each\n' "$tries"
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        probes+=("$line")
    done < <(grep -hE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=.*apt-cache[^|]*\|[[:space:]]*awk' "${files[@]}" 2>/dev/null | grep -E 'hyprland|libre2-11|libabsl-dev' | sed 's/^[[:space:]]*//' | sort -u || true)

    # The drain fix must hold for the biggest local producer too, not just apt-cache.
    probes+=("dpkg -l | grep -c '^ii' >/dev/null")

    if [[ ${#probes[@]} -eq 0 ]]; then
        printf '[SKIP] no apt-cache pipelines found to probe\n'
    else
        for line in "${probes[@]}"; do
            printf '       probing: %s\n' "$line"
            for ((i = 1; i <= tries; i++)); do
                if ! bash -c 'set -eo pipefail; eval "$1"' _ "$line" >/dev/null 2>&1; then
                    printf '[FAIL] pipeline aborted on run %s: %s\n' "$i" "$line"
                    failures=$((failures + 1))
                    break
                fi
            done
        done
    fi

    if [[ $failures -eq 0 ]]; then
        printf '\n[OK] Self-check passed (%s live pipelines x %s runs each).\n' "${#probes[@]}" "$tries"
        return 0
    fi
    printf '\n[ERROR] Self-check failed: %s problem(s) found.\n' "$failures" | tee -a "$SUMMARY_LOG" >&2
    return 1
}
HYPR_AUTO_MODE_POLICY="${HYPR_AUTO_MODE_POLICY:-source-default}"
DEBIAN_REMOVE=0
DEBIAN_INSTALL=0
SHOW_VERSIONS=0
SELF_CHECK=0
HYPR_REFRESH_ALL_TAGS=0
APT_VERSION_PREP_DONE=0
HYPR_VERSIONS_COLLECTED=0
HYPR_UPSTREAM_RELEASE_URL="https://api.github.com/repos/hyprwm/Hyprland/releases/latest"
HYPR_DEBIAN_VERSION="unknown"
HYPR_LOCAL_HYPRLAND_TAG="unknown"
HYPR_UPSTREAM_HYPRLAND_TAG="unknown"
HYPR_UPSTREAM_IS_NEWER=0
INTERACTIVE_MODE_SELECTED=0

detect_suite() {
    local c=""
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release 2>/dev/null || true
        c="${DEBIAN_CODENAME:-${VERSION_CODENAME:-}}"
    fi
    if [[ -z "$c" ]] && command -v lsb_release >/dev/null 2>&1; then
        c="$(lsb_release -cs 2>/dev/null || true)"
    fi
    [[ -z "$c" ]] && c="trixie"
    printf '%s' "$c"
}

ensure_re2_absl_consistent() {
    local dep abi installed candidate re2_script
    # apt-cache writes to the pipe in chunks: letting awk exit early closes the pipe,
    # apt-cache dies with SIGPIPE (141) and `set -o pipefail` aborts this whole script.
    # Read apt-cache's output through to EOF and tolerate its own exit status instead.
    dep="$(apt-cache depends libre2-11 2>/dev/null | awk '/Depends: libabsl[0-9]+/ && !found {print $2; found=1}' || true)"
    [[ -z "$dep" ]] && return 0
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
    if [[ -z "$candidate" ]]; then
        echo "[WARN] No libabsl-dev build matches $dep (installed: ${installed:-none}); falling back to RE2 source build." | tee -a "$SUMMARY_LOG"
    elif [[ "$installed" != "$candidate" ]]; then
        echo "[WARN] libabsl-dev (${installed:-not installed}) does not match $dep ($candidate). Fixing to prevent linker conflicts..." | tee -a "$SUMMARY_LOG"
        # Decide on the resulting package state, not the pipeline status: `tee` swallows
        # apt-get's exit code, and the module scripts do not run with `set -o pipefail`, so
        # the pipe used to report success for a failed install and hold libabsl-dev at a
        # version that had never been installed.
        sudo apt-get install -y "libabsl-dev=${candidate}" 2>&1 | tee -a "$SUMMARY_LOG" || true
        installed="$(dpkg-query -W -f='${Version}' libabsl-dev 2>/dev/null || true)"
        if [[ "$installed" == "$candidate" ]]; then
            sudo apt-mark hold libabsl-dev 2>&1 | tee -a "$SUMMARY_LOG" || true
            return 0
        fi
        echo "[WARN] libabsl-dev is still ${installed:-not installed}, not ${candidate}; falling back to RE2 source build." | tee -a "$SUMMARY_LOG"
    else
        return 0
    fi
    re2_script="$REPO_ROOT/install-scripts/re2.sh"
    if [[ -x "$re2_script" ]]; then
        "$re2_script" --force || true
    else
        echo "[WARN] RE2 helper script missing at $re2_script" | tee -a "$SUMMARY_LOG"
    fi
}

ensure_trixie_backports_repo() {
    local suite="$1"
    [[ "$suite" == "trixie" ]] || return 0
    local file="/etc/apt/sources.list.d/99-debian-trixie-backports.list"
    if sudo grep -RhsE '^[[:space:]]*deb[[:space:]]+http://deb\.debian\.org/debian/?[[:space:]]+trixie-backports([[:space:]]|$)' /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null | has_match .; then
        # If we previously created an overlay but backports exists elsewhere, remove overlay to avoid duplicate targets.
        if sudo test -f "$file"; then
            sudo rm -f "$file" 2>/dev/null || true
        fi
        return 0
    fi
    if sudo grep -RhsE '^[[:space:]]*Suites:[[:space:]].*\btrixie-backports\b' /etc/apt/sources.list.d/*.sources 2>/dev/null | has_match .; then
        if sudo test -f "$file"; then
            sudo rm -f "$file" 2>/dev/null || true
        fi
        return 0
    fi
    echo "[INFO] Enabling Debian trixie-backports repository." | tee -a "$SUMMARY_LOG"
    sudo bash -c "cat > '$file' <<EOF
# Added by update-hyprland.sh for Hyprland package mode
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
    if [[ "$suite" == "trixie" ]]; then
        apt-cache madison "$pkg" 2>/dev/null | has_match "trixie-backports" \
            || apt-cache policy "$pkg" 2>/dev/null | has_match "trixie-backports"
    else
        apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ {print $2}' | has_match -v "(none)"
    fi
}

verify_debian_hypr_packages() {
    local suite="$1"
    local missing=()
    local p
    for p in "${debian_hypr_required_packages[@]}"; do
        if ! package_available_for_suite "$p" "$suite"; then
            missing+=("$p")
        fi
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo "[ERROR] Missing required Debian Hyprland packages for suite '$suite': ${missing[*]}" | tee -a "$SUMMARY_LOG"
        return 1
    fi
    return 0
}

prepare_debian_version_metadata() {
    local suite="$1"
    if [[ "${APT_VERSION_PREP_DONE:-0}" -eq 1 ]]; then
        return 0
    fi
    if [[ "$suite" == "trixie" ]]; then
        ensure_trixie_backports_repo "$suite"
    fi
    echo "[INFO] Refreshing APT metadata for Hyprland version discovery." | tee -a "$SUMMARY_LOG"
    sudo apt-get update | tee -a "$SUMMARY_LOG"
    APT_VERSION_PREP_DONE=1
}

get_debian_hyprland_candidate_version() {
    local version
    # Same SIGPIPE/PIPEFAIL trap as above: drain apt-cache's output instead of exiting early.
    version=$(apt-cache policy hyprland 2>/dev/null | awk '/Candidate:/ && !found {print $2; found=1}' || true)
    if [[ -z "$version" || "$version" == "(none)" ]]; then
        version=$(apt-cache madison hyprland 2>/dev/null | awk 'NR==1 {print $3}' || true)
    fi
    if [[ -z "$version" || "$version" == "(none)" ]]; then
        version="unavailable"
    fi
    printf '%s' "$version"
}

get_local_hyprland_tag() {
    local tag
    if [[ ! -f "$TAGS_FILE" ]]; then
        printf '%s' "missing"
        return 0
    fi
    tag=$(awk -F'=' '/^HYPRLAND_TAG=/{print $2; exit}' "$TAGS_FILE")
    if [[ -z "$tag" ]]; then
        tag="unset"
    fi
    printf '%s' "$tag"
}

fetch_latest_hyprland_repo_tag() {
    local release_url="$1"
    local body tag
    body=$(curl -fsSL --retry 3 --retry-delay 1 \
        -H "User-Agent: Debian-Hyprland/update-hyprland.sh" \
        -H "Accept: application/vnd.github+json" \
        "$release_url" 2>/dev/null || true)
    if [[ -n "$body" ]]; then
        if command -v jq >/dev/null 2>&1; then
            tag=$(printf '%s' "$body" | jq -r '.tag_name // empty')
        else
            tag=$(printf '%s' "$body" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
        fi
    fi
    if [[ -z "${tag:-}" ]]; then
        tag=$(git ls-remote --tags --refs "https://github.com/hyprwm/Hyprland.git" 2>/dev/null | awk -F/ '{print $NF}' | sort -V | tail -n1)
    fi
    if [[ -z "$tag" ]]; then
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
    if [[ "$normalized_repo" == "$normalized_local" ]]; then
        return 1
    fi
    highest=$(printf '%s\n%s\n' "$normalized_repo" "$normalized_local" | sort -V | tail -n1)
    [[ "$highest" == "$normalized_repo" ]]
}

collect_hyprland_version_info() {
    local suite="$1"
    if [[ "${HYPR_VERSIONS_COLLECTED:-0}" -eq 1 ]]; then
        return 0
    fi
    prepare_debian_version_metadata "$suite"
    HYPR_DEBIAN_VERSION="$(get_debian_hyprland_candidate_version)"
    HYPR_LOCAL_HYPRLAND_TAG="$(get_local_hyprland_tag)"
    HYPR_UPSTREAM_HYPRLAND_TAG="$(fetch_latest_hyprland_repo_tag "$HYPR_UPSTREAM_RELEASE_URL")"
    if repo_tag_is_newer_than_local "$HYPR_UPSTREAM_HYPRLAND_TAG" "$HYPR_LOCAL_HYPRLAND_TAG"; then
        HYPR_UPSTREAM_IS_NEWER=1
    else
        HYPR_UPSTREAM_IS_NEWER=0
    fi
    HYPR_VERSIONS_COLLECTED=1
}

show_hyprland_version_summary() {
    printf "\n[INFO] Hyprland versions detected:\n" | tee -a "$SUMMARY_LOG"
    printf "  Debian package (hyprland): %s\n" "$HYPR_DEBIAN_VERSION" | tee -a "$SUMMARY_LOG"
    printf "  Local hypr-tags.env (HYPRLAND_TAG): %s\n" "$HYPR_LOCAL_HYPRLAND_TAG" | tee -a "$SUMMARY_LOG"
    printf "  Upstream Hyprland (%s): %s\n\n" "$HYPR_UPSTREAM_RELEASE_URL" "$HYPR_UPSTREAM_HYPRLAND_TAG" | tee -a "$SUMMARY_LOG"
}

prompt_mode_selection_with_versions() {
    local mode_prompt
    collect_hyprland_version_info "$1"
    show_hyprland_version_summary
    echo "Select Hyprland update mode:"
    echo "  1) Debian package mode (hyprland: $HYPR_DEBIAN_VERSION)"
    echo "  2) Source mode from local hypr-tags.env (HYPRLAND_TAG: $HYPR_LOCAL_HYPRLAND_TAG)"
    if [[ "$HYPR_UPSTREAM_IS_NEWER" -eq 1 ]]; then
        echo "  3) Source mode using latest upstream (HYPRLAND_TAG: $HYPR_UPSTREAM_HYPRLAND_TAG) and refresh all tags"
        mode_prompt="[1/2/3]"
    else
        mode_prompt="[1/2]"
    fi
    read -r -p "Choose ${mode_prompt} (default 2): " _mode
    case "${_mode,,}" in
    1 | d | debian)
        MODE="debian"
        ;;
    3 | l | latest)
        MODE="source"
        if [[ "$HYPR_UPSTREAM_IS_NEWER" -eq 1 ]]; then
            HYPR_REFRESH_ALL_TAGS=1
        fi
        ;;
    2 | s | source | "" | *)
        MODE="source"
        ;;
    esac
    INTERACTIVE_MODE_SELECTED=1
    echo "[INFO] Selected mode: $MODE" | tee -a "$SUMMARY_LOG"
}

remove_source_hypr_artifacts() {
    local source_paths=(
        /usr/local/bin/Hyprland
        /usr/local/bin/hyprland
        /usr/local/bin/start-hyprland
        /usr/local/bin/hyprctl
        /usr/local/bin/hyprpm
        /usr/local/share/wayland-sessions/hyprland.desktop
        /usr/local/share/wayland-sessions/hyprland-uwsm.desktop
        /usr/local/include/hyprland
        /usr/local/include/hyprtoolkit
        /usr/local/include/hyprtoolkit/*
        /usr/local/include/hyprtoolkit-lua
        /usr/local/include/hyprtoolkit-lua/*
        /usr/local/bin/hyprtoolkit-lua
        /usr/local/lib/cmake/hyprtoolkit
    )
    # pkg-config metadata must be removed together with the libraries: /usr/local/lib/pkgconfig
    # is on pkg-config's default search path, so stale metadata makes CMake configure
    # succeed while the final link fails with "cannot find -lhyprutils".
    local source_pc_files=(
        /usr/local/lib/pkgconfig/hyprutils.pc
        /usr/local/lib/pkgconfig/hyprlang.pc
        /usr/local/lib/pkgconfig/hyprcursor.pc
        /usr/local/lib/pkgconfig/aquamarine.pc
        /usr/local/lib/pkgconfig/hyprgraphics.pc
        /usr/local/lib/pkgconfig/hyprtoolkit.pc
        /usr/local/lib/pkgconfig/hyprtoolkit-lua.pc
        /usr/local/lib/pkgconfig/hyprwire.pc
        /usr/local/lib/pkgconfig/hyprwire-scanner.pc
        /usr/local/lib/pkgconfig/hyprwire-protocols.pc
        /usr/local/share/pkgconfig/hyprland.pc
        /usr/local/share/pkgconfig/hyprland-protocols.pc
    )
    local removed=0
    for p in "${source_paths[@]}" "${source_pc_files[@]}"; do
        if [[ -e "$p" ]]; then
            echo "[INFO] Removing source-installed artifact: $p" | tee -a "$SUMMARY_LOG"
            sudo rm -rf "$p" || true
            removed=1
        fi
    done
    if compgen -G "/usr/local/lib/libhypr*" >/dev/null || compgen -G "/usr/local/lib/libaquamarine*" >/dev/null; then
        echo "[INFO] Removing source-installed Hypr* libraries from /usr/local/lib." | tee -a "$SUMMARY_LOG"
        sudo rm -f /usr/local/lib/libhypr* /usr/local/lib/libaquamarine* 2>/dev/null || true
        removed=1
    fi
    sudo rmdir /usr/local/share/wayland-sessions 2>/dev/null || true
    [[ $removed -eq 1 ]] && sudo ldconfig || true
}

install_debian_hypr_packages() {
    local suite="$1"
    local install_list=()
    local p
    for p in "${debian_hypr_required_packages[@]}"; do
        install_list+=("$p")
    done
    for p in "${debian_hypr_optional_packages[@]}"; do
        if package_available_for_suite "$p" "$suite"; then
            install_list+=("$p")
        fi
    done
    echo "[INFO] Installing Debian Hyprland packages: ${install_list[*]}" | tee -a "$SUMMARY_LOG"
    if [[ "$suite" == "trixie" ]]; then
        sudo apt-get install -y -t trixie-backports "${install_list[@]}"
    else
        sudo apt-get install -y "${install_list[@]}"
    fi
}

has_debian_hyprland_installed() {
    dpkg -s hyprland >/dev/null 2>&1
}

has_source_hyprland_artifacts() {
    [[ -x /usr/local/bin/Hyprland ]] || [[ -x /usr/local/bin/hyprland ]] || [[ -f /usr/local/share/wayland-sessions/hyprland.desktop ]]
}

offer_debian_packages_if_source_detected() {
    local suite="$1"
    local answer
    if [[ "$MODE" == "source" || "$HYPR_AUTO_MODE_POLICY" == "source-default" ]]; then
        return 0
    fi
    if [[ "${PACKAGE_CLEANUP:-0}" -eq 1 ]]; then
        return 0
    fi
    if has_debian_hyprland_installed; then
        return 0
    fi
    if ! has_source_hyprland_artifacts; then
        return 0
    fi

    echo "[WARN] Source-built Hyprland detected and Debian hyprland package is not installed." | tee -a "$SUMMARY_LOG"
    if [[ -t 0 ]]; then
        printf "Install Debian Hyprland packages instead? [Y/n]: "
        read -r answer || true
        case "${answer,,}" in
            ""|y|yes)
                MODE="debian"
                DEBIAN_INSTALL=1
                DO_INSTALL=1
                DO_DRY_RUN=0
                echo "[INFO] Switching to Debian package mode install for suite '$suite'." | tee -a "$SUMMARY_LOG"
                ;;
            *)
                echo "[INFO] Keeping requested mode: $MODE" | tee -a "$SUMMARY_LOG"
                ;;
        esac
    else
        echo "[WARN] Non-interactive shell: cannot prompt. Continuing with current mode '$MODE'." | tee -a "$SUMMARY_LOG"
    fi
}
# Remove Debian-provided Hyprland stack packages before source builds (install only).
# qml6-module-org-hyprland-style is part of that stack even though its name matches none of
# the globs: it is built from hyprland-qt-support and depends on the Debian
# libhyprlang2/libhyprutils13, so purging those libraries already removes it as an apt reverse
# dependency. It is named explicitly so the removal is deliberate and shows up in the
# "Purging Debian Hyprland packages" line instead of looking like an unexplained cascade.
# Source mode replaces the module through its own hyprland-qt-support build.
remove_deb_hypr_packages() {
    local found=()
    mapfile -t found < <(dpkg-query -W -f='${Package}\n' 'hypr*' 'libhypr*' 'aquamarine*' 'libaquamarine*' 'qml6-module-org-hyprland-style' 2>/dev/null | grep -v 'hyprland-backgrounds' || true)
    if [[ ${#found[@]} -eq 0 ]]; then
        echo "[INFO] No Debian Hyprland packages detected." | tee -a "$SUMMARY_LOG"
        return 0
    fi
    echo "[INFO] Purging Debian Hyprland packages: ${found[*]}" | tee -a "$SUMMARY_LOG"
    sudo apt-get purge -y "${found[@]}" | tee -a "$SUMMARY_LOG" || true
    sudo apt-get autoremove -y >/dev/null 2>&1 || true
}

# Default module order (core first, then Hyprland)
DEFAULT_MODULES=(
    xkbcommon
    hyprutils
    hyprlang
    hyprcursor
    aquamarine
    hyprgraphics
    hyprtoolkit
    hyprtoolkit-lua
    hyprwayland-scanner
    wayland-protocols-src
    hyprland-protocols
    hyprland-qt-support
    hyprland-guiutils
    hyprwire
    hyprwire-protocols
    hyprland
    # Apps/utilities built after core Hyprland stack
    hypridle
    hyprlock
    hyprpaper
    hyprpicker
    hyprpolkitagent
    hyprshutdown
    hyprpwcenter
    hyprtavern
    hyprsunset
    hyprlauncher
    hyprsysteminfo
    hypriv
)

WITH_DEPS=0
DO_INSTALL=0
DO_DRY_RUN=0
FETCH_LATEST=0
RESTORE=0
VIA_HELPER=0
NO_FETCH=0
USE_SYSTEM_LIBS=1
AUTO_FALLBACK=0
MINIMAL=0
FORCE_UPDATE=0
PACKAGE_CLEANUP=0
ONLY_LIST=""
SKIP_LIST=""
SET_ARGS=()

# Trixie compatibility mode
# - auto: enable on Debian trixie (useful for toolchain/library shims)
# - on: force enable via --build-trixie
# - off: force disable via --no-trixie
TRIXIE_MODE="auto"

usage() {
    # Print the header comments (quick reference) followed by explicit flags overview
    awk '
        NR == 1 { next }
        /^#/ { sub(/^# ?/, "", $0); print; next }
        { exit }
    ' "$0"
    cat <<EOF

Options:
  -h, --help            Show this help and exit
      --with-deps       Install build dependencies before running
      --dry-run         Compile only; do not install
      --install         Compile and install
      --fetch-latest    Fetch latest releases from GitHub
      --force-update    Accepted for compatibility; non-version pins are never overridden
      --restore         Restore most recent hypr-tags.env backup
      --only LIST       Comma-separated subset to build (e.g., hyprland,hyprutils)
      --skip LIST       Comma-separated modules to skip
      --bundled         Build Hyprland with bundled hypr* subprojects
      --system          Prefer system-installed hypr* libraries (default)
      --via-helper      Use dry-run-build.sh to summarize a dry-run
      --minimal         Build minimal stack before hyprland
      --package-cleanup Purge Debian Hyprland packages before building
      --mode MODE       Select mode: source (default), debian, or auto
      --source          Alias for --mode source (skip interactive mode selection)
      --deb-pkg         Alias for --mode debian (skip interactive mode selection)
      --packages        Alias for --mode debian (skip interactive mode selection)
      --show-versions   Query Debian/local/upstream Hyprland versions and print them
      --versions        Alias for --show-versions
      --self-check      Verify no pipeline can abort this script silently, then exit
      --debian-install  Install Hyprland stack from Debian repos and skip source build
      --debian-remove   Remove Debian Hyprland stack packages and exit
      --no-fetch        Do not auto-fetch tags on install
      --build-trixie    Force Debian 13 (trixie) compatibility mode (enables needed shims)
      --no-trixie       Disable trixie compatibility mode
      --set K=V [...]   Set one or more tags (e.g., HYPRLAND=v0.53.0)
EOF
}

ensure_tags_file() {
    if [[ ! -f "$TAGS_FILE" ]]; then
        echo "[INFO] Creating default tags file: $TAGS_FILE" | tee -a "$SUMMARY_LOG"
        cat >"$TAGS_FILE" <<'EOF'
# Default Hyprland stack versions
# (You can override any of these via --set or by editing hypr-tags.env.)
HYPRLAND_TAG=v0.53.3
AQUAMARINE_TAG=v0.10.0
HYPRUTILS_TAG=v0.11.0
HYPRLANG_TAG=v0.6.8
HYPRGRAPHICS_TAG=v0.5.0
HYPRCURSOR_TAG=v0.1.13
HYPRWAYLAND_SCANNER_TAG=v0.4.5
HYPRLAND_PROTOCOLS_TAG=v0.7.0
HYPRLAND_QT_SUPPORT_TAG=v0.1.0
HYPRPAPER_TAG=v0.8.4
HYPRPOLKITAGENT_TAG=v0.2.0
HYPRTOOLKIT_TAG=v0.7.0
HYPRWIRE_TAG=main
XDPH_TAG=v1.3.12
EOF
    fi
}

backup_tags() {
    ensure_tags_file
    cp "$TAGS_FILE" "$TAGS_FILE.bak-$TS"
    echo "[INFO] Backed up $TAGS_FILE to $TAGS_FILE.bak-$TS" | tee -a "$SUMMARY_LOG"
}

restore_tags() {
    latest_bak=$(ls -1t "$TAGS_FILE".bak-* 2>/dev/null | head -n1 || true)
    if [[ -z "$latest_bak" ]]; then
        echo "[ERROR] No backup tags file found." | tee -a "$SUMMARY_LOG"
        exit 1
    fi
    cp "$latest_bak" "$TAGS_FILE"
    echo "[INFO] Restored tags from $latest_bak" | tee -a "$SUMMARY_LOG"
}

set_tags_from_args() {
    ensure_tags_file
    backup_tags
    # load existing into assoc map
    declare -A map
    while IFS='=' read -r k v; do
        [[ -z "$k" || "$k" =~ ^# ]] && continue
        map[$k]="$v"
    done <"$TAGS_FILE"
    for kv in "${SET_ARGS[@]}"; do
        key="${kv%%=*}"
        val="${kv#*=}"
        case "$key" in
        HYPRLAND | hyprland) key=HYPRLAND_TAG ;;
        AQUAMARINE | aquamarine) key=AQUAMARINE_TAG ;;
        HYPRUTILS | hyprutils) key=HYPRUTILS_TAG ;;
        HYPRLANG | hyprlang) key=HYPRLANG_TAG ;;
        HYPRGRAPHICS | hyprgraphics) key=HYPRGRAPHICS_TAG ;;
        HYPRCURSOR | hyprcursor) key=HYPRCURSOR_TAG ;;
        HYPRWAYLAND_SCANNER | hyprwayland-scanner | hyprwayland_scanner) key=HYPRWAYLAND_SCANNER_TAG ;;
        HYPRLAND_PROTOCOLS | hyprland-protocols | hyprland_protocols) key=HYPRLAND_PROTOCOLS_TAG ;;
        HYPRLAND_QT_SUPPORT | hyprland-qt-support | hyprland_qt_support) key=HYPRLAND_QT_SUPPORT_TAG ;;
        HYPRTOOLKIT | hyprtoolkit) key=HYPRTOOLKIT_TAG ;;
        HYPRTOOLKIT_LUA | hyprtoolkit-lua | hyprtoolkit_lua) key=HYPRTOOLKIT_LUA_TAG ;;
        HYPRWIRE | hyprwire) key=HYPRWIRE_TAG ;;
        HYPRWIRE_PROTOCOLS | hyprwire-protocols | hyprwire_protocols) key=HYPRWIRE_PROTOCOLS_TAG ;;
        HYPRIDLE | hypridle) key=HYPRIDLE_TAG ;;
        HYPRLOCK | hyprlock) key=HYPRLOCK_TAG ;;
        HYPRPAPER | hyprpaper) key=HYPRPAPER_TAG ;;
        HYPRPICKER | hyprpicker) key=HYPRPICKER_TAG ;;
        HYPRPOLKITAGENT | hyprpolkitagent) key=HYPRPOLKITAGENT_TAG ;;
        HYPRSHUTDOWN | hyprshutdown) key=HYPRSHUTDOWN_TAG ;;
        HYPRPWCENTER | hyprpwcenter) key=HYPRPWCENTER_TAG ;;
        HYPRTAVERN | hyprtavern) key=HYPRTAVERN_TAG ;;
        HYPRSUNSET | hyprsunset) key=HYPRSUNSET_TAG ;;
        HYPRLAUNCHER | hyprlauncher) key=HYPRLAUNCHER_TAG ;;
        HYPRSYSTEMINFO | hyprsysteminfo) key=HYPRSYSTEMINFO_TAG ;;
        HYPRIV | hypriv) key=HYPRIV_TAG ;;
        esac
        map[$key]="$val"
    done
    {
        for k in "${!map[@]}"; do
            echo "$k=${map[$k]}"
        done | sort
    } >"$TAGS_FILE"
    echo "[INFO] Updated $TAGS_FILE with provided tags" | tee -a "$SUMMARY_LOG"
}

compare_versions() {
    local a="$1" b="$2"
    if [[ "$a" == "$b" ]]; then
        printf '0'
        return
    fi
    local first
    first=$(printf '%s\n%s\n' "$a" "$b" | sort -V | head -n1)
    if [[ "$first" == "$a" ]]; then
        printf '%s' '-1'
    else
        printf '%s' '1'
    fi
}

format_change_line() {
    local key="$1" old="$2" new="$3" color="$YELLOW"
    if [[ -n "$old" && ! "$old" =~ ^(auto|latest)$ ]]; then
        local cmp
        cmp=$(compare_versions "$new" "$old")
        if [[ "$cmp" == "-1" ]]; then
            color="$RED"
        else
            color="$GREEN"
        fi
    fi
    if [[ -t 1 ]]; then
        printf "%s%s%s: %s -> %s%s" "$BOLD" "$color" "$key" "${old:-<unset>}" "$new" "$RESET"
    else
        printf "%s: %s -> %s" "$key" "${old:-<unset>}" "$new"
    fi
}

format_tag_line() {
    local key="$1" val="$2" old="$3"
    local name_color="$GREEN" ver_color="$BLUE" emphasis=""
    local downgraded=0
    if [[ -n "$old" && ! "$old" =~ ^(auto|latest)$ ]]; then
        local cmp
        cmp=$(compare_versions "$val" "$old")
        if [[ "$cmp" == "-1" ]]; then
            downgraded=1
        else
            emphasis="$BOLD"
        fi
    fi
    if [[ -t 1 ]]; then
        if [[ $downgraded -eq 1 ]]; then
            printf "%s%s%s Version: %s%s%s" "$BOLD" "$RED" "$key" "$val" "$RESET" "$RESET"
        else
            printf "%s%s%s Version: %s%s%s%s" "$emphasis" "$name_color" "$key" "$RESET" "$emphasis" "$ver_color" "$val"
            printf "%s" "$RESET"
        fi
    else
        printf "%s Version: %s" "$key" "$val"
    fi
}
# Fetch latest release tags from GitHub for the stack
fetch_latest_tags() {
    ensure_tags_file
    backup_tags
    CHANGES_FILE="$LOG_DIR/update-delta-$TS.log"
    : >"$CHANGES_FILE"

    # Require curl; jq is preferred. Fallback to grep/sed if jq is missing.
    if ! command -v curl >/dev/null 2>&1; then
        echo "[ERROR] curl is required." | tee -a "$SUMMARY_LOG"
        exit 1
    fi

    # Read existing to respect pinned values (only update keys set to 'auto' or 'latest')
    declare -A existing
    while IFS='=' read -r k v; do
        [[ -z "$k" || "$k" =~ ^# ]] && continue
        existing[$k]="$v"
    done <"$TAGS_FILE"

declare -A repos=(
        [HYPRLAND_TAG]="hyprwm/Hyprland"
        [AQUAMARINE_TAG]="hyprwm/aquamarine"
        [HYPRUTILS_TAG]="hyprwm/hyprutils"
        [HYPRLANG_TAG]="hyprwm/hyprlang"
        [HYPRGRAPHICS_TAG]="hyprwm/hyprgraphics"
        [HYPRCURSOR_TAG]="hyprwm/hyprcursor"
        [HYPRWAYLAND_SCANNER_TAG]="hyprwm/hyprwayland-scanner"
        [HYPRLAND_PROTOCOLS_TAG]="hyprwm/hyprland-protocols"
        [HYPRLAND_QT_SUPPORT_TAG]="hyprwm/hyprland-qt-support"
        [HYPRTOOLKIT_TAG]="hyprwm/hyprtoolkit"
        [HYPRTOOLKIT_LUA_TAG]="hyprwm/hyprtoolkit-lua"
        [HYPRWIRE_PROTOCOLS_TAG]="hyprwm/hyprwire-protocols"
        [HYPRWIRE_TAG]="hyprwm/hyprwire"
        # Additional apps/utilities
        [HYPRIDLE_TAG]="hyprwm/hypridle"
        [HYPRLOCK_TAG]="hyprwm/hyprlock"
        [HYPRPAPER_TAG]="hyprwm/hyprpaper"
        [HYPRPICKER_TAG]="hyprwm/hyprpicker"
        [HYPRPOLKITAGENT_TAG]="hyprwm/hyprpolkitagent"
        [HYPRSHUTDOWN_TAG]="hyprwm/hyprshutdown"
        [HYPRPWCENTER_TAG]="hyprwm/hyprpwcenter"
        [HYPRTAVERN_TAG]="hyprwm/hyprtavern"
        [HYPRSUNSET_TAG]="hyprwm/hyprsunset"
        [HYPRLAUNCHER_TAG]="hyprwm/hyprlauncher"
        [HYPRSYSTEMINFO_TAG]="hyprwm/hyprsysteminfo"
        [HYPRIV_TAG]="hyprwm/hypriv"
        [XDPH_TAG]="hyprwm/xdg-desktop-portal-hyprland"
    )

    declare -A tags

    for key in "${!repos[@]}"; do
        repo="${repos[$key]}"
        url="https://api.github.com/repos/$repo/releases/latest"
        echo "[INFO] Fetching latest tag for $repo" | tee -a "$SUMMARY_LOG"
        body=$(curl -fsSL "$url" || true)
        if [[ -z "$body" ]]; then
            echo "[WARN] Empty response for $repo; leaving $key unchanged" | tee -a "$SUMMARY_LOG"
            continue
        fi
        if command -v jq >/dev/null 2>&1; then
            tag=$(printf '%s' "$body" | jq -r '.tag_name // empty' 2>/dev/null || true)
        else
            tag=$(printf '%s' "$body" | grep -m1 '"tag_name"' | sed -E 's/.*"tag_name"\s*:\s*"([^"]+)".*/\1/')
        fi
        if [[ -n "$tag" ]]; then
            tags[$key]="$tag"
        else
            echo "[WARN] Could not parse tag for $repo; leaving $key unchanged" | tee -a "$SUMMARY_LOG"
        fi
    done

    # Merge into existing file
    declare -A map
    while IFS='=' read -r k v; do
        [[ -z "$k" || "$k" =~ ^# ]] && continue
        map[$k]="$v"
    done <"$TAGS_FILE"

    # hyprwire and hyprtoolkit publish release tags now, so they follow the same
    # pinned/auto rules as the rest of the stack instead of being forced to main.
    # Forcing them here silently discarded the pins in hypr-tags.env.

    # Build a list of changes (old -> new) according to override rules.
    # A value is refreshable when it is unset, set to auto/latest, or a release version
    # (vX.Y.Z, or a bare X.Y). Anything else - a branch name such as `main`, or a codename
    # such as `hyprtavern` - is a deliberate pin to a moving target and is never replaced
    # by a release tag, not even with --force-update. Those pins are reported separately so
    # the choice stays visible (matches refresh-hypr-tags.sh).
    local version_like_re='^v?[0-9]+(\.[0-9]+)+'
    local -a pinned_notices=()
    changes=()
    for k in "${!tags[@]}"; do
        old="${existing[$k]:-}"
        new="${tags[$k]}"
        if [[ -n "$old" && ! "$old" =~ ^(auto|latest)$ && ! "$old" =~ $version_like_re ]]; then
            # Non-version pin (branch name or codename): never overwrite, even with FORCE.
            if [[ "$old" != "$new" ]]; then
                pinned_notices+=("$k|$old|$new")
                echo "[NOTICE] $k pinned to '$old'; upstream release $new available" | tee -a "$SUMMARY_LOG"
            else
                echo "[SKIP] $k pinned ($old), not overriding" | tee -a "$SUMMARY_LOG"
            fi
            continue
        fi
        map[$k]="$new"
        [[ "$old" != "$new" ]] && changes+=("$k|$old|$new")
    done

    # Interactive confirmation before writing, if we have a TTY
    if [[ -t 0 && ${#changes[@]} -gt 0 ]]; then
        printf "\nPlanned tag updates (update-hyprland.sh):\n" | tee -a "$SUMMARY_LOG"
        printf "%s\n" "${changes[@]}" | sort >>"$CHANGES_FILE"
        printf "%s\n" "${changes[@]}" | sort >>"$SUMMARY_LOG"
        printf "%s\n" "${changes[@]}" | sort | while IFS='|' read -r k o n; do
            format_change_line "$k" "$o" "$n"
            printf "\n"
        done
        printf "\nProceed with writing updated tags to %s? [Y/n]: " "$TAGS_FILE"
        read -r ans || true
        ans=${ans:-Y}
        case "$ans" in
            [nN]|[nN][oO])
                echo "[INFO] User aborted tag update; leaving $TAGS_FILE unchanged." | tee -a "$SUMMARY_LOG"
                # restore original copy
                latest_bak=$(ls -1t "$TAGS_FILE".bak-* 2>/dev/null | head -n1 || true)
                [[ -n "$latest_bak" ]] && cp "$latest_bak" "$TAGS_FILE"
                return 0
                ;;
        esac
    else
        # non-interactive: still record changes
        printf "%s\n" "${changes[@]}" | sort >>"$CHANGES_FILE" || true
    fi

    {
        for k in "${!map[@]}"; do
            echo "$k=${map[$k]}"
        done | sort
    } >"$TAGS_FILE"

    echo "[INFO] Refreshed tags written to $TAGS_FILE" | tee -a "$SUMMARY_LOG"

    printf "\n%sNotice: Update available in pinned releases%s\n" "$BOLD" "$RESET"
    if [[ ${#pinned_notices[@]} -gt 0 ]]; then
        printf "%s\n" "${pinned_notices[@]}" | sort | while IFS='|' read -r _k _o _n; do
            printf "%s: %s -> %s\n" "$_k" "$_o" "$_n"
        done
    else
        printf "(none)\n"
    fi
}

export_tags() {
    # shellcheck disable=SC1090
    source "$TAGS_FILE"
    # Export all tag keys found in the tags file so child scripts inherit them
    while IFS='=' read -r _k _v; do
        [[ -z "${_k:-}" || "$_k" =~ ^# ]] && continue
        # Only export keys that look like TAG variables or protocol version
        if [[ "$_k" == *"_TAG" || "$_k" == "WAYLAND_PROTOCOLS_TAG" ]]; then
            export "${_k?}"
        fi
    done < "$TAGS_FILE"
}

# Build runner using module scripts. Uses env vars from TAGS_FILE.
run_stack() {
    export_tags

    # Ensure toolchain paths prefer /usr/local for pkg-config and cmake finds
    export PATH="/usr/local/bin:${PATH}"
    local local_pkgconfig_paths="/usr/local/lib/pkgconfig:/usr/local/share/pkgconfig"
    if command -v dpkg-architecture >/dev/null 2>&1; then
        local _multiarch
        _multiarch="$(dpkg-architecture -qDEB_HOST_MULTIARCH 2>/dev/null || true)"
        if [[ -n "$_multiarch" ]]; then
            local_pkgconfig_paths="/usr/local/lib/${_multiarch}/pkgconfig:${local_pkgconfig_paths}"
        fi
    fi
    export PKG_CONFIG_PATH="${local_pkgconfig_paths}:${PKG_CONFIG_PATH:-}"
    export CMAKE_PREFIX_PATH="/usr/local:${CMAKE_PREFIX_PATH:-}"

    # Auto-detect Debian trixie unless explicitly overridden.
    if [[ "$TRIXIE_MODE" == "auto" ]] && [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091
        . /etc/os-release || true
        if [[ "${ID:-}" == "debian" ]] && [[ "${VERSION_CODENAME:-}" == "trixie" ]]; then
            TRIXIE_MODE="on"
        fi
    fi
    if [[ "$TRIXIE_MODE" == "on" ]]; then
        export HYPR_BUILD_TRIXIE=1
    else
        export HYPR_BUILD_TRIXIE=0
    fi

    # Propagate system/bundled selection to hyprland.sh
    if [[ $USE_SYSTEM_LIBS -eq 1 ]]; then
        export USE_SYSTEM_HYPRLIBS=1
    else
        export USE_SYSTEM_HYPRLIBS=0
    fi

    # Optionally install dependencies (not dry-run)
    if [[ $WITH_DEPS -eq 1 ]]; then
        SUITE="$(detect_suite)"
        export DEBIAN_SUITE="$SUITE"
        if [[ "$SUITE" == "trixie" ]]; then
            ensure_trixie_backports_repo "$SUITE"
            echo "[INFO] Refreshing APT metadata after backports check." | tee -a "$SUMMARY_LOG"
            sudo apt-get update | tee -a "$SUMMARY_LOG"
        fi
        echo "[INFO] Installing dependencies via 00-dependencies.sh" | tee -a "$SUMMARY_LOG"
        if ! "$REPO_ROOT/install-scripts/00-dependencies.sh"; then
            echo "[ERROR] Dependencies installation failed." | tee -a "$SUMMARY_LOG"
            exit 1
        fi
    fi

    # Build module list based on --only/--skip
    local modules
    if [[ -n "$ONLY_LIST" ]]; then
        IFS=',' read -r -a modules <<<"$ONLY_LIST"
    else
        if [[ $MINIMAL -eq 1 ]]; then
            modules=(
                hyprwayland-scanner
                wayland-protocols-src
                hyprland-protocols
                hyprutils
                hyprlang
                aquamarine
                hyprgraphics
                hyprwire
                hyprland
            )
        else
            modules=("${DEFAULT_MODULES[@]}")
        fi
    fi
    if [[ -n "$SKIP_LIST" ]]; then
        IFS=',' read -r -a _skips <<<"$SKIP_LIST"
        local filtered=()
        for m in "${modules[@]}"; do
            local skip_it=0
            for s in "${_skips[@]}"; do
                [[ "$m" == "$s" ]] && {
                    skip_it=1
                    break
                }
            done
            [[ $skip_it -eq 0 ]] && filtered+=("$m")
        done
        modules=("${filtered[@]}")
    fi

    # Ensure core prerequisites are installed before hyprland on install runs
    # Order: wayland-protocols-src, hyprland-protocols, hyprutils, hyprlang, aquamarine, hyprland
    if [[ $DO_INSTALL -eq 1 ]]; then
        # Auto-fetch latest tags for Hyprland stack unless disabled
        if [[ $NO_FETCH -eq 0 ]]; then
            # Detect whether hyprland is part of the run
            need_fetch=0
            for m in "${modules[@]}"; do
                [[ "$m" == "hyprland" ]] && need_fetch=1
            done
            if [[ $need_fetch -eq 1 ]]; then
                echo "[INFO] Auto-fetching latest tags for Hyprland stack" | tee -a "$SUMMARY_LOG"
                fetch_latest_tags
                # Re-source tags after fetch so installs use updated versions
                export_tags
            fi
        fi
        local wp_tag="${WAYLAND_PROTOCOLS_TAG:-}"
        wp_tag="${wp_tag#v}"
        local require_hws_before_wp=0
        if [[ -n "$wp_tag" ]] && [[ "$(printf '%s\n' "1.49" "$wp_tag" | sort -V | head -n1)" == "1.49" ]]; then
            require_hws_before_wp=1
        fi

        local has_hl=0 has_aqua=0 has_wp=0 has_utils=0 has_lang=0 has_cursor=0 has_hlprot=0 has_hws=0
        for m in "${modules[@]}"; do
            [[ "$m" == "hyprland" ]] && has_hl=1
            [[ "$m" == "aquamarine" ]] && has_aqua=1
            [[ "$m" == "wayland-protocols-src" ]] && has_wp=1
            [[ "$m" == "hyprland-protocols" ]] && has_hlprot=1
            [[ "$m" == "hyprutils" ]] && has_utils=1
            [[ "$m" == "hyprlang" ]] && has_lang=1
            [[ "$m" == "hyprcursor" ]] && has_cursor=1
            [[ "$m" == "hyprwayland-scanner" ]] && has_hws=1
        done
        if [[ $has_hl -eq 1 ]]; then
            # When using system libs, ensure required libs will be built if missing/outdated
            if [[ $USE_SYSTEM_LIBS -eq 1 ]]; then
                if ! pkg-config --exists hyprwire 2>/dev/null; then
                    modules=("hyprwire" "${modules[@]}")
                fi
                req_utils_ver="0.11.0"
                have_utils_ver=$(pkg-config --modversion hyprutils 2>/dev/null || echo "")
                if [[ -z "$have_utils_ver" ]] || [[ "$(printf '%s\n' "$req_utils_ver" "$have_utils_ver" | sort -V | head -n1)" != "$req_utils_ver" ]]; then
                    modules=("hyprutils" "${modules[@]}")
                fi
                if ! pkg-config --exists hyprlang 2>/dev/null; then
                    modules=("hyprlang" "${modules[@]}")
                fi
                req_cursor_ver="0.1.7"
                have_cursor_ver=$(pkg-config --modversion hyprcursor 2>/dev/null || echo "")
                if [[ -z "$have_cursor_ver" ]] || [[ "$(printf '%s\n' "$req_cursor_ver" "$have_cursor_ver" | sort -V | head -n1)" != "$req_cursor_ver" ]]; then
                    modules=("hyprcursor" "${modules[@]}")
                fi
            fi
            # ensure each prerequisite is present
            [[ $has_wp -eq 0 ]] && modules=("wayland-protocols-src" "${modules[@]}")
            [[ $has_hlprot -eq 0 ]] && modules=("hyprland-protocols" "${modules[@]}")
            [[ $has_utils -eq 0 ]] && modules=("hyprutils" "${modules[@]}")
            [[ $has_lang -eq 0 ]] && modules=("hyprlang" "${modules[@]}")
            [[ $has_cursor -eq 0 ]] && modules=("hyprcursor" "${modules[@]}")
            [[ $has_aqua -eq 0 ]] && modules=("aquamarine" "${modules[@]}")
            [[ $require_hws_before_wp -eq 1 && $has_wp -eq 1 && $has_hws -eq 0 ]] && modules=("hyprwayland-scanner" "${modules[@]}")

            # Reorder to exact sequence before hyprland
            # Remove existing occurrences and rebuild in correct order
            local tmp=()
            local inserted_wp=0 inserted_hlprot=0 inserted_utils=0 inserted_lang=0 inserted_cursor=0 inserted_aqua=0
            for m in "${modules[@]}"; do
                if [[ "$m" == "wayland-protocols-src" ]]; then
                    if [[ $inserted_wp -eq 0 ]]; then
                        tmp+=("wayland-protocols-src")
                        inserted_wp=1
                    fi
                elif [[ "$m" == "hyprland-protocols" ]]; then
                    if [[ $inserted_hlprot -eq 0 ]]; then
                        # ensure wayland-protocols-src before hyprland-protocols
                        if [[ $inserted_wp -eq 0 ]]; then
                            tmp+=("wayland-protocols-src")
                            inserted_wp=1
                        fi
                        tmp+=("hyprland-protocols")
                        inserted_hlprot=1
                    fi
                elif [[ "$m" == "hyprutils" ]]; then
                    if [[ $inserted_utils -eq 0 ]]; then
                        # ensure protocols before utils
                        if [[ $inserted_wp -eq 0 ]]; then
                            tmp+=("wayland-protocols-src")
                            inserted_wp=1
                        fi
                        if [[ $inserted_hlprot -eq 0 ]]; then
                            tmp+=("hyprland-protocols")
                            inserted_hlprot=1
                        fi
                        tmp+=("hyprutils")
                        inserted_utils=1
                    fi
                elif [[ "$m" == "hyprlang" ]]; then
                    if [[ $inserted_lang -eq 0 ]]; then
                        # ensure utils before lang
                        if [[ $inserted_utils -eq 0 ]]; then
                            if [[ $inserted_wp -eq 0 ]]; then
                                tmp+=("wayland-protocols-src")
                                inserted_wp=1
                            fi
                            if [[ $inserted_hlprot -eq 0 ]]; then
                                tmp+=("hyprland-protocols")
                                inserted_hlprot=1
                            fi
                            tmp+=("hyprutils")
                            inserted_utils=1
                        fi
                        tmp+=("hyprlang")
                        inserted_lang=1
                    fi
                elif [[ "$m" == "hyprcursor" ]]; then
                    if [[ $inserted_cursor -eq 0 ]]; then
                        # ensure lang before cursor
                        if [[ $inserted_lang -eq 0 ]]; then
                            if [[ $inserted_utils -eq 0 ]]; then
                                if [[ $inserted_wp -eq 0 ]]; then
                                    tmp+=("wayland-protocols-src")
                                    inserted_wp=1
                                fi
                                if [[ $inserted_hlprot -eq 0 ]]; then
                                    tmp+=("hyprland-protocols")
                                    inserted_hlprot=1
                                fi
                                tmp+=("hyprutils")
                                inserted_utils=1
                            fi
                            tmp+=("hyprlang")
                            inserted_lang=1
                        fi
                        tmp+=("hyprcursor")
                        inserted_cursor=1
                    fi
                elif [[ "$m" == "aquamarine" ]]; then
                    if [[ $inserted_aqua -eq 0 ]]; then
                        # ensure lang/cursor before aquamarine
                        if [[ $inserted_lang -eq 0 ]]; then
                            if [[ $inserted_utils -eq 0 ]]; then
                                if [[ $inserted_wp -eq 0 ]]; then
                                    tmp+=("wayland-protocols-src")
                                    inserted_wp=1
                                fi
                                if [[ $inserted_hlprot -eq 0 ]]; then
                                    tmp+=("hyprland-protocols")
                                    inserted_hlprot=1
                                fi
                                tmp+=("hyprutils")
                                inserted_utils=1
                            fi
                            tmp+=("hyprlang")
                            inserted_lang=1
                        fi
                        if [[ $inserted_cursor -eq 0 ]]; then
                            tmp+=("hyprcursor")
                            inserted_cursor=1
                        fi
                        tmp+=("aquamarine")
                        inserted_aqua=1
                    fi
                elif [[ "$m" == "hyprland" ]]; then
                    # ensure all prerequisites already present
                    if [[ $inserted_wp -eq 0 ]]; then
                        tmp+=("wayland-protocols-src")
                        inserted_wp=1
                    fi
                    if [[ $inserted_hlprot -eq 0 ]]; then
                        tmp+=("hyprland-protocols")
                        inserted_hlprot=1
                    fi
                    if [[ $inserted_utils -eq 0 ]]; then
                        tmp+=("hyprutils")
                        inserted_utils=1
                    fi
                    if [[ $inserted_lang -eq 0 ]]; then
                        tmp+=("hyprlang")
                        inserted_lang=1
                    fi
                    if [[ $inserted_cursor -eq 0 ]]; then
                        tmp+=("hyprcursor")
                        inserted_cursor=1
                    fi
                    if [[ $inserted_aqua -eq 0 ]]; then
                        tmp+=("aquamarine")
                        inserted_aqua=1
                    fi
                    tmp+=("hyprland")
                else
                    tmp+=("$m")
                fi
            done
            modules=("${tmp[@]}")

            if [[ $require_hws_before_wp -eq 1 ]]; then
                local has_wp_module=0
                for m in "${modules[@]}"; do
                    if [[ "$m" == "wayland-protocols-src" ]]; then
                        has_wp_module=1
                        break
                    fi
                done
                if [[ $has_wp_module -eq 1 ]]; then
                    echo "[INFO] Ensuring hyprwayland-scanner runs before wayland-protocols-src for wayland-protocols ${WAYLAND_PROTOCOLS_TAG}." | tee -a "$SUMMARY_LOG"
                    local without_hws=()
                    for m in "${modules[@]}"; do
                        [[ "$m" == "hyprwayland-scanner" ]] && continue
                        without_hws+=("$m")
                    done
                    local ordered=()
                    local inserted_hws=0
                    for m in "${without_hws[@]}"; do
                        if [[ "$m" == "wayland-protocols-src" && $inserted_hws -eq 0 ]]; then
                            ordered+=("hyprwayland-scanner")
                            inserted_hws=1
                        fi
                        ordered+=("$m")
                    done
                    modules=("${ordered[@]}")
                fi
            fi
        fi
    fi

    declare -A results

    for mod in "${modules[@]}"; do
        local script="$REPO_ROOT/install-scripts/$mod.sh"
        printf '\n=== %s ===\n' "$mod" | tee -a "$SUMMARY_LOG"
        [[ -f "$script" ]] || {
            echo "[WARN] Missing $script" | tee -a "$SUMMARY_LOG"
            results[$mod]="MISSING"
            continue
        }
        chmod +x "$script" || true

        # Extra args for module scripts
        # Most scripts ignore unknown flags, so this is safe and lets us add future
        # trixie-specific shims without changing update-hyprland.sh again.
        extra_args=()
        if [[ "${HYPR_BUILD_TRIXIE:-0}" == "1" ]]; then
            extra_args+=("--build-trixie")
        fi

        if [[ $DO_DRY_RUN -eq 1 ]]; then
            if DRY_RUN=1 "$script" "${extra_args[@]}"; then results[$mod]="PASS"; else results[$mod]="FAIL"; fi
        else
            if "$script" "${extra_args[@]}"; then results[$mod]="INSTALLED"; else results[$mod]="FAIL"; fi
        fi
    done

    # Ensure /usr/local/lib is in the dynamic linker search path after installs.
    # Many Hypr* components install shared libraries into /usr/local/lib; without this,
    # tools like hyprctl can fail to load (e.g. missing libhyprwire.so.*).
    if [[ $DO_INSTALL -eq 1 ]]; then
        echo "[INFO] Ensuring /usr/local/lib is in dynamic linker path" | tee -a "$SUMMARY_LOG"
        if ! sudo grep -qxF "/usr/local/lib" /etc/ld.so.conf.d/usr-local.conf 2>/dev/null; then
            echo "/usr/local/lib" | sudo tee -a /etc/ld.so.conf.d/usr-local.conf >/dev/null
        fi
        sudo ldconfig || true
    fi

    local failed=0
    for mod in "${modules[@]}"; do
        [[ "${results[$mod]:-}" == FAIL ]] && failed=1
    done
    {
        printf "\n%sSummary:%s\n" "$BOLD" "$RESET"
        for mod in "${modules[@]}"; do
            printf "%-24s %s\n" "$mod" "${results[$mod]:-SKIPPED}"
        done
        # Show updated versions (final tag values)
        if [[ -f "$TAGS_FILE" ]]; then
            printf "\n%sUpdated versions%s (from %s):\n" "$BOLD" "$RESET" "$TAGS_FILE"
            declare -A changed_old
            if [[ -f "$LOG_DIR/update-delta-$TS.log" ]]; then
                while IFS='|' read -r k o n; do
                    [[ -z "$k" ]] && continue
                    changed_old["$k"]="$o"
                done < "$LOG_DIR/update-delta-$TS.log"
            fi
            while IFS='=' read -r key val; do
                [[ -z "$key" || "$key" =~ ^# ]] && continue
                format_tag_line "$key" "$val" "${changed_old[$key]:-}"
                printf "\n"
            done < <(grep -E '^[A-Z0-9_]+=' "$TAGS_FILE" | sort)
        fi
        # Include change list if present
        printf "\n%sChanges applied this run:%s\n" "$BOLD" "$RESET"
        if [[ -s "$LOG_DIR/update-delta-$TS.log" ]]; then
            while IFS='|' read -r k o n; do
                [[ -z "$k" ]] && continue
                format_change_line "$k" "$o" "$n"
                printf "\n"
            done < "$LOG_DIR/update-delta-$TS.log"
        else
            printf "(none)\n"
        fi
        if [[ $failed -eq 0 ]]; then
            printf "Build Run: %sSUCCESS%s\n" "$GREEN" "$RESET"
        else
            printf "Build Run: %sFAIL%s\n" "$RED" "$RESET"
        fi
        printf "\nLogs under: %s. This run: %s\n" "$LOG_DIR" "$SUMMARY_LOG"
    } | tee -a "$SUMMARY_LOG"
    return $failed
}

# Parse args
while [[ $# -gt 0 ]]; do
    case "$1" in
    -h | --help)
        usage
        exit 0
        ;;
    --with-deps)
        WITH_DEPS=1
        shift
        ;;
    --dry-run)
        DO_DRY_RUN=1
        shift
        ;;
    --install)
        DO_INSTALL=1
        shift
        ;;
    --fetch-latest)
        FETCH_LATEST=1
        shift
        ;;
    --force-update)
        FORCE_UPDATE=1
        shift
        ;;
    --restore)
        RESTORE=1
        shift
        ;;
    --via-helper)
        VIA_HELPER=1
        shift
        ;;
    --package-cleanup)
        PACKAGE_CLEANUP=1
        shift
        ;;
    --mode)
        MODE=${2:-}
        shift 2
        ;;
    --source)
        MODE="source"
        shift
        ;;
    --deb-pkg)
        MODE="debian"
        shift
        ;;
    --packages)
        MODE="debian"
        shift
        ;;
    --show-versions | --versions)
        SHOW_VERSIONS=1
        shift
        ;;
    --self-check)
        SELF_CHECK=1
        shift
        ;;
    --debian-install)
        MODE="debian"
        DEBIAN_INSTALL=1
        shift
        ;;
    --debian-remove)
        MODE="debian"
        DEBIAN_REMOVE=1
        shift
        ;;
    --no-fetch)
        NO_FETCH=1
        shift
        ;;
    --build-trixie)
        TRIXIE_MODE="on"
        shift
        ;;
    --no-trixie)
        TRIXIE_MODE="off"
        shift
        ;;
    --only)
        ONLY_LIST=${2:-}
        shift 2
        ;;
    --bundled)
        USE_SYSTEM_LIBS=0
        shift
        ;;
    --system)
        USE_SYSTEM_LIBS=1
        shift
        ;;
    --auto)
        AUTO_FALLBACK=1
        shift
        ;;
    --minimal)
        MINIMAL=1
        shift
        ;;
    --skip)
        SKIP_LIST=${2:-}
        shift 2
        ;;
    --set)
        shift
        while [[ $# -gt 0 && "$1" != --* ]]; do
            SET_ARGS+=("$1")
            shift
        done
        ;;
    *)
        echo "Unknown argument: $1"
        exit 2
        ;;
    esac
done

# Validate options
if [[ $DO_INSTALL -eq 1 && $DO_DRY_RUN -eq 1 ]]; then
    echo "[ERROR] Use either --dry-run or --install, not both." | tee -a "$SUMMARY_LOG"
    exit 2
fi
if [[ "$MODE" != "source" && "$MODE" != "debian" && "$MODE" != "auto" ]]; then
    echo "[ERROR] Invalid mode '$MODE'. Use --mode auto|source|debian." | tee -a "$SUMMARY_LOG"
    exit 2
fi

if [[ $SELF_CHECK -eq 1 ]]; then
    if run_self_checks; then
        exit 0
    else
        exit 1
    fi
fi

ensure_tags_file

# Env compatibility: honor FORCE=1 as alias for --force-update
if [[ ${FORCE:-0} -eq 1 ]]; then
    FORCE_UPDATE=1
fi

# Apply tag operations
if [[ $RESTORE -eq 1 ]]; then
    restore_tags
fi
if [[ ${#SET_ARGS[@]} -gt 0 ]]; then
    set_tags_from_args
fi
if [[ $FETCH_LATEST -eq 1 ]]; then
    fetch_latest_tags
fi
SUITE="$(detect_suite)"

offer_debian_packages_if_source_detected "$SUITE"

if [[ $SHOW_VERSIONS -eq 1 ]]; then
    collect_hyprland_version_info "$SUITE"
    show_hyprland_version_summary
    if [[ $DO_INSTALL -eq 0 && $DO_DRY_RUN -eq 0 && $DEBIAN_INSTALL -eq 0 && $DEBIAN_REMOVE -eq 0 && $PACKAGE_CLEANUP -eq 0 && $VIA_HELPER -eq 0 ]]; then
        echo "[INFO] Version query completed." | tee -a "$SUMMARY_LOG"
        exit 0
    fi
fi

if [[ "$MODE" == "auto" ]]; then
    case "$HYPR_AUTO_MODE_POLICY" in
    source-default)
        MODE="source"
        echo "[INFO] Auto mode policy '$HYPR_AUTO_MODE_POLICY': defaulting to source build." | tee -a "$SUMMARY_LOG"
        ;;
    debian-default)
        MODE="debian"
        echo "[INFO] Auto mode policy '$HYPR_AUTO_MODE_POLICY': defaulting to Debian package mode." | tee -a "$SUMMARY_LOG"
        ;;
    menu)
        if [[ -t 0 ]]; then
            prompt_mode_selection_with_versions "$SUITE"
        else
            MODE="source"
            echo "[INFO] Auto mode policy '$HYPR_AUTO_MODE_POLICY' in non-interactive context: defaulting to source build." | tee -a "$SUMMARY_LOG"
        fi
        ;;
    *)
        MODE="source"
        echo "[WARN] Unknown HYPR_AUTO_MODE_POLICY='$HYPR_AUTO_MODE_POLICY'; defaulting to source build." | tee -a "$SUMMARY_LOG"
        ;;
    esac
fi

if [[ "$MODE" == "source" && "${HYPR_REFRESH_ALL_TAGS:-0}" -eq 1 ]]; then
    echo "[INFO] Refreshing hypr-tags.env to latest upstream tags before source build/update." | tee -a "$SUMMARY_LOG"
    FORCE_UPDATE=1
    fetch_latest_tags
    NO_FETCH=1
fi

if [[ "${INTERACTIVE_MODE_SELECTED:-0}" -eq 1 && $DO_INSTALL -eq 0 && $DO_DRY_RUN -eq 0 && $DEBIAN_INSTALL -eq 0 && $DEBIAN_REMOVE -eq 0 ]]; then
    DO_INSTALL=1
    echo "[INFO] No --install/--dry-run flag provided; defaulting to install for the selected interactive mode." | tee -a "$SUMMARY_LOG"
fi

# Run the stack
# If only cleanup was requested, perform it and exit (no build).
if [[ $PACKAGE_CLEANUP -eq 1 && $DO_INSTALL -eq 0 && $DO_DRY_RUN -eq 0 ]]; then
    remove_deb_hypr_packages
    exit 0
fi


ensure_libinput_min_version_from_local_debs() {
    local required="1.29"
    local installed
    local deb_dir="$REPO_ROOT/debs/libinput-testing"
    local libinput10_deb=""
    local libinput_dev_deb=""
    local libinput_bin_deb=""
    local libwacom9_deb=""
    local libwacom_common_deb=""
    local libwacom_dev_deb=""
    local -a install_debs=()

    installed="$(dpkg-query -W -f='${Version}' libinput10 2>/dev/null || true)"
    if [[ -n "$installed" ]] && dpkg --compare-versions "$installed" ge "$required"; then
        echo "[INFO] libinput10 version $installed satisfies required >= $required." | tee -a "$SUMMARY_LOG"
        return 0
    fi

    echo "[WARN] libinput10 version '${installed:-not installed}' is below required >= $required." | tee -a "$SUMMARY_LOG"
    echo "[INFO] Attempting local libinput upgrade from $deb_dir" | tee -a "$SUMMARY_LOG"

    if [[ ! -d "$deb_dir" ]]; then
        echo "[ERROR] Local libinput package directory not found: $deb_dir" | tee -a "$SUMMARY_LOG"
        return 1
    fi

    libinput10_deb="$(ls -1 "$deb_dir"/libinput10_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libinput_dev_deb="$(ls -1 "$deb_dir"/libinput-dev_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libinput_bin_deb="$(ls -1 "$deb_dir"/libinput-bin_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libwacom9_deb="$(ls -1 "$deb_dir"/libwacom9_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libwacom_common_deb="$(ls -1 "$deb_dir"/libwacom-common_*_all.deb 2>/dev/null | sort -V | tail -n1 || true)"
    libwacom_dev_deb="$(ls -1 "$deb_dir"/libwacom-dev_*_amd64.deb 2>/dev/null | sort -V | tail -n1 || true)"

    if [[ -z "$libinput10_deb" || -z "$libinput_dev_deb" || -z "$libinput_bin_deb" || -z "$libwacom_dev_deb" ]]; then
        echo "[ERROR] Missing required local .deb files (need libinput10, libinput-bin, libinput-dev, libwacom-dev) in $deb_dir" | tee -a "$SUMMARY_LOG"
        return 1
    fi
    [[ -n "$libwacom_common_deb" ]] && install_debs+=("$libwacom_common_deb")
    [[ -n "$libwacom9_deb" ]] && install_debs+=("$libwacom9_deb")
    install_debs+=("$libwacom_dev_deb")
    install_debs+=("$libinput10_deb" "$libinput_bin_deb" "$libinput_dev_deb")
    sudo apt-get install -y "${install_debs[@]}" | tee -a "$SUMMARY_LOG"

    installed="$(dpkg-query -W -f='${Version}' libinput10 2>/dev/null || true)"
    if [[ -n "$installed" ]] && dpkg --compare-versions "$installed" ge "$required"; then
        echo "[OK] libinput10 upgraded to $installed (>= $required)." | tee -a "$SUMMARY_LOG"
        return 0
    fi

    echo "[ERROR] libinput10 is still '${installed:-not installed}' after local .deb install; required >= $required." | tee -a "$SUMMARY_LOG"
    return 1
}
if [[ "$MODE" == "debian" ]]; then
    if [[ "${APT_VERSION_PREP_DONE:-0}" -eq 1 ]]; then
        echo "[INFO] APT metadata already refreshed during Hyprland version discovery." | tee -a "$SUMMARY_LOG"
    else
        if [[ "$SUITE" == "trixie" ]]; then
            ensure_trixie_backports_repo "$SUITE"
        fi
        echo "[INFO] Refreshing APT metadata for Debian package mode." | tee -a "$SUMMARY_LOG"
        sudo apt-get update | tee -a "$SUMMARY_LOG"
    fi

    if [[ $DEBIAN_REMOVE -eq 1 ]]; then
        remove_deb_hypr_packages
        exit 0
    fi

    if [[ $DO_INSTALL -eq 1 ]]; then
        DEBIAN_INSTALL=1
    fi

    if [[ $DEBIAN_INSTALL -eq 1 ]]; then
        verify_debian_hypr_packages "$SUITE"
        remove_source_hypr_artifacts
        remove_deb_hypr_packages
        install_debian_hypr_packages "$SUITE"
        echo "[INFO] Debian package mode install completed for suite '$SUITE'." | tee -a "$SUMMARY_LOG"
        exit 0
    fi

    verify_debian_hypr_packages "$SUITE"
    echo "[INFO] Debian package mode dry-run check complete for suite '$SUITE'." | tee -a "$SUMMARY_LOG"
    exit 0
fi
ensure_libinput_min_version_from_local_debs
ensure_re2_absl_consistent
if [[ $DO_DRY_RUN -eq 0 && $DO_INSTALL -eq 0 ]]; then
    echo "[INFO] No build option specified. Defaulting to --dry-run." | tee -a "$SUMMARY_LOG"
    DO_DRY_RUN=1
fi
# Switching to source mode should avoid mixed package/source installs by default.
if [[ $DO_INSTALL -eq 1 && $PACKAGE_CLEANUP -eq 0 ]]; then
    PACKAGE_CLEANUP=1
    echo "[INFO] Source install mode: enabling Debian package cleanup to avoid mixed stack versions." | tee -a "$SUMMARY_LOG"
fi
# Before install builds, optionally remove Debian-provided Hyprland stack to avoid mixed versions
if [[ $DO_INSTALL -eq 1 && $PACKAGE_CLEANUP -eq 1 ]]; then
    remove_deb_hypr_packages
fi

# Guard against dangling pkg-config metadata left behind by a previous Debian
# package mode run: /usr/local/lib/pkgconfig is on pkg-config's default search
# path, so stale .pc files make configure pass while the link fails. A source
# install rewrites each module's metadata, so pruning is safe in that case.
PREFLIGHT_SCRIPT="$REPO_ROOT/install-scripts/pkgconfig-preflight.sh"
if [[ -f "$PREFLIGHT_SCRIPT" ]]; then
    if [[ $DO_INSTALL -eq 1 ]]; then
        "$PREFLIGHT_SCRIPT" --prune || true
    else
        "$PREFLIGHT_SCRIPT" --strict || true
    fi
fi

# If using helper, delegate to dry-run-build.sh for summary-only output
if [[ $VIA_HELPER -eq 1 ]]; then
    if [[ $DO_INSTALL -eq 1 ]]; then
        echo "[ERROR] --via-helper cannot be combined with --install (helper is dry-run only)." | tee -a "$SUMMARY_LOG"
        exit 2
    fi
    # shellcheck disable=SC1090
    source "$TAGS_FILE"
    # Export all tag variables dynamically
    while IFS='=' read -r _k _v; do
        [[ -z "${_k:-}" || "$_k" =~ ^# ]] && continue
        if [[ "$_k" == *"_TAG" || "$_k" == "WAYLAND_PROTOCOLS_TAG" ]]; then
            export "${_k?}"
        fi
    done < "$TAGS_FILE"
    helper="$REPO_ROOT/dry-run-build.sh"
    if [[ ! -x "$helper" ]]; then
        echo "[ERROR] dry-run-build.sh not found or not executable at $helper" | tee -a "$SUMMARY_LOG"
        exit 1
    fi
    args=()
    [[ $WITH_DEPS -eq 1 ]] && args+=("--with-deps")
    [[ -n "$ONLY_LIST" ]] && args+=("--only" "$ONLY_LIST")
    [[ -n "$SKIP_LIST" ]] && args+=("--skip" "$SKIP_LIST")
    echo "[INFO] Delegating to dry-run-build.sh ${args[*]}" | tee -a "$SUMMARY_LOG"
    "$helper" "${args[@]}"
    exit $?
fi

if run_stack; then
    exit 0
else
    rc=$?
    if [[ $AUTO_FALLBACK -eq 1 && $USE_SYSTEM_LIBS -eq 1 ]]; then
        echo "[WARN] Build failed with system libs. Retrying with bundled subprojects..." | tee -a "$SUMMARY_LOG"
        USE_SYSTEM_LIBS=0
        if run_stack; then
            exit 0
        else
            exit $?
        fi
    else
        exit $rc
    fi
fi
