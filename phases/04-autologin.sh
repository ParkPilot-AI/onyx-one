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
install_file usr/local/bin/onyx-firstboot 0755

systemctl daemon-reload
systemctl disable getty@tty1.service 2>/dev/null || true   # greetd owns VT1
systemctl enable greetd.service gfn-flatpak-update.timer onyx-firstboot.service
systemctl set-default graphical.target

log "Phase 4 complete. Optional quiet boot: add 'quiet loglevel=3 vt.global_cursor_default=0' to your kernel cmdline."
