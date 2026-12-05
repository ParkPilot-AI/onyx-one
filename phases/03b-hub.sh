#!/usr/bin/env bash
# Phase 3b – the ONYX ONE gaming hub: Chromium (UI + browser cloud services),
# RetroArch + emulator cores, ROM library, Moonlight / Steam Link.
source "$(dirname "$0")/lib.sh"
require_root
HOME_DIR=$(user_home)

log "Installing hub packages"
pacman -S --needed --noconfirm chromium python curl rsync udisks2 libva-utils retroarch

# Nice-to-haves and emulator cores from the official repos. Package names change over
# time, so install whichever of these exist rather than failing.
cores=(
  inter-font retroarch-assets-ozone libretro-core-info
  libretro-mesen libretro-nestopia libretro-snes9x libretro-bsnes
  libretro-mupen64plus-next libretro-parallel-n64 libretro-dolphin
  libretro-sameboy libretro-gambatte libretro-mgba libretro-melonds libretro-desmume
  libretro-genesis-plus-gx libretro-picodrive libretro-kronos libretro-yabause
  libretro-flycast libretro-beetle-psx-hw libretro-swanstation libretro-pcsx-rearmed
  libretro-ppsspp libretro-beetle-pce libretro-beetle-pce-fast libretro-stella
  libretro-fbneo libretro-mame
)
avail=()
for c in "${cores[@]}"; do pacman -Si "$c" &>/dev/null && avail+=("$c"); done
log "Installing ${#avail[@]} optional packages / emulator cores: ${avail[*]}"
(( ${#avail[@]} )) && pacman -S --needed --noconfirm "${avail[@]}"
log "Missing cores can be added later in RetroArch → Online Updater → Core Downloader."

# Hub files
install -d /usr/local/lib/onyx-hub/ui /etc/onyx-hub
install -m0755 "$FILES/usr/local/lib/onyx-hub/server.py" /usr/local/lib/onyx-hub/server.py
install -m0644 "$FILES"/usr/local/lib/onyx-hub/ui/* /usr/local/lib/onyx-hub/ui/
install -m0644 "$FILES"/etc/onyx-hub/*.json "$FILES/etc/onyx-hub/retroarch-onyx.cfg" /etc/onyx-hub/
for s in onyx-start onyx-hub-session onyx-web; do install_file "usr/local/bin/$s" 0755; done

# ROM library on this machine's drive, one folder per system
rom_dir="$HOME_DIR/ROMs"
as_user mkdir -p "$rom_dir"/{bios,saves,states,screenshots}
for id in $(jq -r '.systems[].id' /etc/onyx-hub/systems.json); do as_user mkdir -p "$rom_dir/$id"; done
as_user tee "$rom_dir/README.txt" >/dev/null <<'EOF'
ONYX ONE ROM library
====================
Put game files in the folder for their system, e.g.
  snes/  gba/  megadrive/  psx/  n64/  arcade/  …
BIOS files (PlayStation, Mega-CD, Saturn, Dreamcast…) go in bios/.
Saves and save states are kept in saves/ and states/.

From a USB drive: create a folder called ROMs with the same system folders inside,
plug it in, open Retro on the hub and press Y.
EOF

# Home-streaming apps (non-fatal: onyx-firstboot retries)
flatpak install -y --noninteractive flathub com.moonlight_stream.Moonlight com.valvesoftware.SteamLink \
  || warn "Moonlight / Steam Link install failed – will retry on first boot"
flatpak override --device=all com.moonlight_stream.Moonlight 2>/dev/null || true
flatpak override --device=all com.valvesoftware.SteamLink 2>/dev/null || true

log "Phase 3b complete. ROMs go in $rom_dir/<system>."
