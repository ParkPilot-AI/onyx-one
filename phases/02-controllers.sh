#!/usr/bin/env bash
# Phase 2 – Xbox controllers (wired / Bluetooth / Wireless Adapter) + BlueZ.
source "$(dirname "$0")/lib.sh"
require_root
grant_build_sudo

# --- udev: seat (uaccess) permissions so the Flatpak sees pads on hotplug ----
install_file etc/udev/rules.d/70-gfn-controllers.rules
install_file etc/modules-load.d/gfn.conf          # uinput for the menu helper

# --- Bluetooth pads: xpadneo -------------------------------------------------
log "Installing xpadneo-dkms (Bluetooth: rumble, battery, correct mapping)"
aur_install xpadneo-dkms

# --- USB: xpad (in-kernel) or xone (wired + 2.4 GHz dongle) -------------------
PROFILE=$(resolve_controller_profile)
log "Controller profile: $PROFILE (configured: $CONTROLLER_PROFILE)"
case $PROFILE in
  xone)
    log "Installing xone-dkms + dongle firmware"
    aur_install xone-dkms xone-dongle-firmware
    # xone replaces xpad for wired pads; the dongle's MT76 chip must not be
    # grabbed by the Wi-Fi driver mt76x2u.
    install_file etc/modprobe.d/gfn-xone-blacklist.conf
    ;;
  xpad)
    rm -f /etc/modprobe.d/gfn-xone-blacklist.conf
    log "Using in-kernel xpad for wired controllers (no dongle support)"
    ;;
  *) die "CONTROLLER_PROFILE must be auto, xpad or xone" ;;
esac

# --- BlueZ tuning ------------------------------------------------------------
conf=/etc/bluetooth/main.conf
[[ -f $conf.gfn.bak ]] || cp "$conf" "$conf.gfn.bak"

# set_bt <section> <key> <value>: uncomment/replace first match, else append to section
set_bt() {
  local sec=$1 key=$2 val=$3
  if grep -qE "^#?[[:space:]]*${key}[[:space:]]*=" "$conf"; then
    sed -i -E "0,/^#?[[:space:]]*${key}[[:space:]]*=.*/s//$key = $val/" "$conf"
  elif grep -q "^\[$sec\]" "$conf"; then
    sed -i "/^\[$sec\]/a $key = $val" "$conf"
  else
    printf '\n[%s]\n%s = %s\n' "$sec" "$key" "$val" >>"$conf"
  fi
}
set_bt General ControllerMode dual          # classic BR/EDR + BLE (newer pad firmware uses BLE)
set_bt General FastConnectable true         # quicker reconnect when a pad wakes up
set_bt General JustWorksRepairing always    # re-pair without a PIN prompt (Xbox pads use Just Works)
set_bt Policy  AutoEnable true              # adapter powered on at boot
set_bt Policy  ReconnectAttempts 7
set_bt Policy  ReconnectIntervals 1,2,4,8,16,32,64
# Newer Xbox pad firmware talks Bluetooth LE. Ask for a 7.5–11.25 ms connection
# interval with no slave latency: lower input lag than BlueZ's 30–50 ms default.
set_bt LE MinConnectionInterval 6
set_bt LE MaxConnectionInterval 9
set_bt LE ConnectionLatency 0

# MediaTek MT7922 (GMKtec K12) Bluetooth: never autosuspend (see file for why).
install_file etc/modprobe.d/onyx-bluetooth.conf

# Console-style auto pairing.
install_file usr/local/bin/onyx-btautopair 0755
install_file etc/systemd/system/onyx-btautopair.service
if [[ ${ONYX_BT_AUTOPAIR:-1} == 1 ]]; then
  systemctl enable onyx-btautopair.service
else
  systemctl disable onyx-btautopair.service 2>/dev/null || true
fi

systemctl enable bluetooth.service
if ! in_chroot; then
  udevadm control --reload || true
  udevadm trigger --subsystem-match=input --subsystem-match=hidraw --subsystem-match=misc || true
fi

log "Phase 2 complete. Pair Bluetooth pads after reboot via the menu (Super+Esc or View+Menu held) or: gfn-btpair"
