#!/usr/bin/env bash
# GeForce NOW appliance installer – runs phases 1–4 on a minimal Arch install.
# Usage: sudo ./install.sh            (all phases)
#        sudo ./install.sh 02 03b     (selected phases)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
source phases/lib.sh
require_root

phases=("$@")
(( ${#phases[@]} )) || phases=(01 02 03 03b 04)

trap revoke_build_sudo EXIT

for p in "${phases[@]}"; do
  script=$(ls phases/"$p"-*.sh 2>/dev/null | head -1) || true
  [[ -n ${script:-} ]] || die "No phase $p"
  log "Running $script"
  bash "$script"
done

log "Done. Reboot now; the box should boot straight into GeForce NOW."
log "After the first boot, run: ./phases/05-verify.sh   (as $GFN_USER, from the kiosk terminal: Super+Enter)"
