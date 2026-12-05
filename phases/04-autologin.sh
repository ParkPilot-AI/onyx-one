#!/usr/bin/env bash
# Phase 4 – greetd auto-login straight into the kiosk, polkit, update timer.
source "$(dirname "$0")/lib.sh"
require_root

install_file etc/greetd/config.toml
subst_user /etc/greetd/config.toml

install_file etc/polkit-1/rules.d/50-gfn.rules
subst_user /etc/polkit-1/rules.d/50-gfn.rules

install_file etc/systemd/system/gfn-flatpak-update.service
install_file etc/systemd/system/gfn-flatpak-update.timer
install_file etc/systemd/system/onyx-firstboot.service
install_file etc/systemd/system/onyx-bootmenu.service
install_file usr/local/bin/onyx-bootmenu 0755
install -d /usr/share/onyx-bootmenu/theme
install -m0644 "$FILES"/usr/share/onyx-bootmenu/theme/*.png /usr/share/onyx-bootmenu/theme/
install -Dm0440 "$FILES/etc/sudoers.d/50-onyx-switch" /etc/sudoers.d/50-onyx-switch
subst_user /etc/sudoers.d/50-onyx-switch
{
  echo "# Generated from gfn.conf by phase 04"
  echo "SELF_NAME=\"${ONYX_SELF_NAME:-ONYX ONE}\""
  echo "OTHER_NAME=\"${ONYX_OTHER_NAME:-ONYX}\""
  echo "BOOT_MENU=\"${ONYX_BOOT_MENU:-1}\""
  echo "MENU_TIMEOUT=\"${ONYX_MENU_TIMEOUT:-5}\""
} >/etc/onyx-bootmenu.conf
install_file usr/local/bin/onyx-firstboot 0755

systemctl daemon-reload
systemctl disable getty@tty1.service 2>/dev/null || true   # greetd owns VT1
systemctl enable greetd.service gfn-flatpak-update.timer onyx-firstboot.service onyx-bootmenu.service
systemctl set-default graphical.target

log "Phase 4 complete. Optional quiet boot: add 'quiet loglevel=3 vt.global_cursor_default=0' to your kernel cmdline."
