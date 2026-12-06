#!/usr/bin/env bash
# install-ii.sh - one-command installer wrapper for illogical-impulse (end-4/dots-hyprland)
#
# What it does:
#   1. Sanity checks (not root, Arch-based, git/curl/sudo present)
#   2. Backs up your existing configs to a timestamped tarball
#   3. Clones (or updates) end-4/dots-hyprland
#   4. Runs upstream's own ./setup install (it does the real work)
#
# Usage:
#   bash install-ii.sh [options] [-- extra args passed to ./setup install]
#
# Options:
#   -p, --path DIR      Clone location (default: ~/.cache/dots-hyprland)
#   -b, --branch NAME   Branch/tag to use (default: repo default branch)
#   -y, --yes           Don't ask for confirmation before starting
#       --no-backup     Skip the config backup
#   -h, --help          Show this help

set -euo pipefail

REPO_URL="https://github.com/end-4/dots-hyprland.git"
CLONE_DIR="${HOME}/.cache/dots-hyprland"
BRANCH=""
ASSUME_YES=0
DO_BACKUP=1
SETUP_ARGS=()

LOG_FILE="${HOME}/.cache/ii-installer.log"
mkdir -p "$(dirname "$LOG_FILE")"

if [[ -t 1 ]]; then
  C_B=$'\e[1m'; C_G=$'\e[32m'; C_Y=$'\e[33m'; C_R=$'\e[31m'; C_0=$'\e[0m'
else
  C_B=""; C_G=""; C_Y=""; C_R=""; C_0=""
fi
info() { printf '%s==>%s %s\n' "$C_G$C_B" "$C_0" "$*"; }
warn() { printf '%s!!%s  %s\n' "$C_Y$C_B" "$C_0" "$*"; }
die()  { printf '%sxx%s  %s\n' "$C_R$C_B" "$C_0" "$*" >&2; exit 1; }

usage() { sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--path)   CLONE_DIR="${2:?missing value for $1}"; shift 2 ;;
    -b|--branch) BRANCH="${2:?missing value for $1}"; shift 2 ;;
    -y|--yes)    ASSUME_YES=1; shift ;;
    --no-backup) DO_BACKUP=0; shift ;;
    -h|--help)   usage ;;
    --)          shift; SETUP_ARGS=("$@"); break ;;
    *)           die "Unknown option: $1 (try --help)" ;;
  esac
done

exec > >(tee -a "$LOG_FILE") 2>&1
info "Log: $LOG_FILE"

# ---------- checks ----------
[[ $EUID -ne 0 ]] || die "Don't run this as root. It will call sudo when needed."

is_arch=0
if [[ -f /etc/arch-release ]]; then
  is_arch=1
elif [[ -r /etc/os-release ]] && grep -qiE '^ID(_LIKE)?=.*arch' /etc/os-release; then
  is_arch=1
fi
if [[ $is_arch -ne 1 ]]; then
  warn "This doesn't look like an Arch-based distro."
  warn "Upstream's automated installer officially supports Arch-based systems only."
  warn "Other distros: see the dots-hyprland wiki (manual / experimental support)."
  if [[ $ASSUME_YES -ne 1 ]]; then
    read -r -p "Continue anyway? [y/N] " a; [[ "${a,,}" == y* ]] || exit 1
  fi
fi

command -v sudo >/dev/null || die "sudo is required."
missing=()
for c in git curl; do command -v "$c" >/dev/null || missing+=("$c"); done
if ((${#missing[@]})); then
  info "Installing missing prerequisites: ${missing[*]}"
  sudo pacman -S --needed --noconfirm "${missing[@]}"
fi

warn "Heads up: upstream currently targets Hyprland 0.55. If your distro hasn't"
warn "shipped it yet, upstream recommends its 'Pre-Hyprland Luaification' release."

if [[ $ASSUME_YES -ne 1 ]]; then
  echo
  echo "About to install illogical-impulse:"
  echo "  clone dir : $CLONE_DIR"
  echo "  branch    : ${BRANCH:-<default>}"
  echo "  backup    : $([[ $DO_BACKUP -eq 1 ]] && echo yes || echo no)"
  read -r -p "Proceed? [y/N] " a; [[ "${a,,}" == y* ]] || exit 0
fi

# ---------- backup ----------
if [[ $DO_BACKUP -eq 1 ]]; then
  stamp="$(date +%Y%m%d-%H%M%S)"
  bak="${HOME}/ii-backup-${stamp}.tar.gz"
  cands=(hypr quickshell illogical-impulse fish kitty foot fuzzel matugen mpv wlogout zshrc.d)
  existing=()
  for d in "${cands[@]}"; do [[ -e "${HOME}/.config/$d" ]] && existing+=("$d"); done
  if ((${#existing[@]})); then
    info "Backing up ~/.config/{${existing[*]}} -> $bak"
    tar -czf "$bak" -C "${HOME}/.config" "${existing[@]}"
  else
    info "No existing configs to back up."
  fi
fi

# ---------- clone / update ----------
if [[ -d "$CLONE_DIR/.git" ]]; then
  info "Updating existing clone in $CLONE_DIR"
  git -C "$CLONE_DIR" fetch --all --tags --prune
  [[ -n "$BRANCH" ]] && git -C "$CLONE_DIR" checkout "$BRANCH"
  git -C "$CLONE_DIR" pull --ff-only || warn "Could not fast-forward (detached tag or local changes); continuing with current checkout."
else
  info "Cloning $REPO_URL -> $CLONE_DIR"
  mkdir -p "$(dirname "$CLONE_DIR")"
  clone_args=(--filter=blob:none)
  [[ -n "$BRANCH" ]] && clone_args+=(--branch "$BRANCH")
  git clone "${clone_args[@]}" "$REPO_URL" "$CLONE_DIR"
fi

# ---------- run upstream setup ----------
cd "$CLONE_DIR"
[[ -x ./setup ]] || chmod +x ./setup 2>/dev/null || true
[[ -f ./setup ]] || die "./setup not found in $CLONE_DIR. Upstream layout may have changed; check the wiki."

info "Running upstream installer: ./setup install ${SETUP_ARGS[*]:-}"
./setup install "${SETUP_ARGS[@]}"

echo
info "Done."
cat <<'EOF'
Next steps:
  - Log out and start Hyprland (from your display manager, or run `Hyprland` on a TTY).
  - Super + /     keybind list
  - Super + Enter terminal
  - Update later: re-run this script (it will pull and re-run setup).
EOF
