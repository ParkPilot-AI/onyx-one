# shellcheck shell=bash
# Shared helpers for the install phases. Sourced, not executed.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILES="$ROOT_DIR/files"
# shellcheck source=../gfn.conf
source "$ROOT_DIR/gfn.conf"

# shellcheck disable=SC2034  # used by the phase scripts that source this file
APP_ID="com.nvidia.geforcenow"
# shellcheck disable=SC2034
GFN_REPO_URL="https://international.download.nvidia.com/GFNLinux/flatpak/geforcenow.flatpakrepo"

log()  { printf '\e[1;36m==>\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m !!\e[0m %s\n' "$*" >&2; }
die()  { printf '\e[1;31m xx\e[0m %s\n' "$*" >&2; exit 1; }

require_root() { [[ $EUID -eq 0 ]] || die "Run this as root (sudo $0)."; }
as_user()      { sudo -u "$GFN_USER" -H "$@"; }
user_home()    { getent passwd "$GFN_USER" | cut -d: -f6; }

# install_file <path-relative-to-files/> [mode]
install_file() {
  local rel=$1 mode=${2:-0644}
  install -Dm"$mode" "$FILES/$rel" "/$rel"
}

# Replace @GFN_USER@ placeholders in an installed file.
subst_user() { sed -i "s/@GFN_USER@/$GFN_USER/g" "$1"; }

# Prints amd | intel | nvidia | nvidia-legacy | unknown.
# With several GPUs a discrete card wins (NVIDIA > AMD > Intel); set
# GPU_VENDOR in gfn.conf (or pick it in the ISO installer) to override.
detect_gpu() {
  if [[ $GPU_VENDOR != auto ]]; then echo "$GPU_VENDOR"; return; fi
  local v; v=$(lspci -nn | grep -Ei 'vga|3d controller|display' || true)
  if grep -qi nvidia <<<"$v"; then
    # Maxwell/Pascal (GTX 9xx/10xx, GT 10xx, Quadro M/P, Titan X/Xp) need the 580xx branch.
    if grep -i nvidia <<<"$v" | grep -qiE 'GTX (9[0-9]{2}|10[0-9]{2})|GT 10[0-9]{2}|Quadro [MP][0-9]|TITAN X|GM[0-9]{3}|GP[0-9]{3}'; then
      echo nvidia-legacy
    else
      echo nvidia
    fi
  elif grep -qiE 'amd|ati|radeon' <<<"$v"; then echo amd
  elif grep -qi intel <<<"$v";             then echo intel
  else echo unknown; fi
}

in_chroot() { systemd-detect-virt --chroot &>/dev/null; }

# Xbox Wireless Adapter USB ids (original 2015 adapter, slim adapter for Windows).
XBOX_DONGLE_IDS='045e:02e6|045e:02fe|045e:02f9|045e:091e'

resolve_controller_profile() {
  if [[ $CONTROLLER_PROFILE != auto ]]; then echo "$CONTROLLER_PROFILE"; return; fi
  if grep -qiE "$XBOX_DONGLE_IDS" < <(for d in /sys/bus/usb/devices/*; do
        [[ -f $d/idVendor ]] && echo "$(cat "$d/idVendor"):$(cat "$d/idProduct")"; done); then
    echo xone
  else
    echo xpad
  fi
}

installed_kernels() {
  local k
  for k in linux linux-lts linux-zen linux-hardened; do
    pacman -Q "$k" &>/dev/null && echo "$k"
  done
}

aur_install() { as_user "$AUR_HELPER" -S --needed --noconfirm --skipreview "$@"; }

# Temporary passwordless sudo for unattended AUR builds; removed by install.sh on exit.
SUDOERS_TMP=/etc/sudoers.d/99-gfn-build
grant_build_sudo()  { echo "$GFN_USER ALL=(ALL) NOPASSWD: ALL" >"$SUDOERS_TMP"; chmod 0440 "$SUDOERS_TMP"; }
revoke_build_sudo() { rm -f "$SUDOERS_TMP"; }
