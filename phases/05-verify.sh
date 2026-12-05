#!/usr/bin/env bash
# Phase 5 – verification. Run as the kiosk user INSIDE the running session
# (Super+Enter opens a terminal), after the first reboot.
#   ./05-verify.sh            checks only
#   ./05-verify.sh --oauth    also fires a test OpenURI from inside the sandbox
set -u
APP=com.nvidia.geforcenow
pass=0 fail=0 warnc=0
ok()   { printf '\e[32m[PASS]\e[0m %s\n' "$*"; pass=$((pass+1)); }
bad()  { printf '\e[31m[FAIL]\e[0m %s\n' "$*"; fail=$((fail+1)); }
note() { printf '\e[33m[WARN]\e[0m %s\n' "$*"; warnc=$((warnc+1)); }
hdr()  { printf '\n\e[1m== %s ==\e[0m\n' "$*"; }
check() { local d=$1; shift; if "$@" &>/dev/null; then ok "$d"; else bad "$d"; fi; }

hdr "GPU driver"
if [[ -d /sys/module/nvidia ]]; then
  host=$(cat /sys/module/nvidia/version)
  ok "nvidia kernel module loaded ($host)"
  ext=$(flatpak list --runtime --columns=application 2>/dev/null | grep -m1 'GL.nvidia' || true)
  want="nvidia-${host//./-}"
  if [[ $ext == *"$want"* ]]; then ok "Flatpak GL extension matches host driver ($ext)"
  else bad "Flatpak GL extension '$ext' != host $want – run: sudo flatpak update"; fi
  check "nvidia_drm modeset=1" grep -qx Y /sys/module/nvidia_drm/parameters/modeset
elif lsmod | grep -qE '^(amdgpu|i915|xe) '; then
  ok "Mesa kernel driver loaded: $(lsmod | grep -oE '^(amdgpu|i915|xe)' | head -1)"
  note "Inside Flatpak, Vulkan comes from org.freedesktop.Platform.GL.default (runtime Mesa), not host Mesa"
else
  bad "No supported GPU kernel driver loaded"
fi

hdr "Vulkan Video decode (H.264 / H.265)"
vk_host=$(vulkaninfo 2>/dev/null | grep -oE 'VK_KHR_video_decode_(h264|h265)' | sort -u | tr '\n' ' ')
[[ $vk_host == *h264* ]] && ok "Host: $vk_host" || bad "Host Vulkan lacks VK_KHR_video_decode_h264"
vk_fp=$(flatpak run --command=vulkaninfo "$APP" 2>/dev/null | grep -oE 'VK_KHR_video_decode_(h264|h265)' | sort -u | tr '\n' ' ')
if [[ -n $vk_fp ]]; then ok "Sandbox: $vk_fp"
else note "Could not run vulkaninfo in the sandbox (runtime may not ship it). Check in-app: Ctrl+Alt+F6 stats overlay shows the decoder."; fi

hdr "Flatpak"
check "GeForce NOW installed" flatpak info "$APP"
ov=$(flatpak override --show "$APP" 2>/dev/null; flatpak override --user --show "$APP" 2>/dev/null)
[[ $ov == *"devices=all"* || $ov == *"devices="*all* ]] && ok "Override: --device=all" || bad "Missing --device=all override"
check "gfn-flatpak-update.timer enabled" systemctl is-enabled gfn-flatpak-update.timer

hdr "Portals / OAuth hand-off"
check "xdg-desktop-portal running" systemctl --user is-active xdg-desktop-portal.service
envs=$(systemctl --user show-environment)
[[ $envs == *WAYLAND_DISPLAY=* ]] && ok "WAYLAND_DISPLAY exported to systemd --user" || bad "WAYLAND_DISPLAY not in systemd --user env (portal can't open the browser)"
d=$(xdg-mime query default x-scheme-handler/https)
[[ $d == gfn-auth-browser.desktop ]] && ok "Default https handler: $d" || bad "Default https handler is '$d'"
perm=$(flatpak permission-show "$APP" 2>/dev/null | grep -c desktop-used-apps || true)
(( perm > 0 )) && ok "Portal app-chooser pre-approved ($perm entries)" || note "No desktop-used-apps entries yet (gfn-launcher sets them at session start)"
if [[ ${1:-} == --oauth ]]; then
  echo "Opening https://example.com from INSIDE the sandbox – the fullscreen browser should appear;"
  echo "close it with Ctrl+W (or the menu's 'Close sign-in browser') and focus should return here."
  flatpak run --command=xdg-open "$APP" https://example.com && ok "OpenURI request sent" || bad "xdg-open inside sandbox failed"
fi

hdr "Controllers"
for m in xpad xone_gip hid_xpadneo; do lsmod | grep -q "^$m " && ok "module $m loaded"; done
shopt -s nullglob
pads=(/dev/input/by-id/*event-joystick /dev/input/by-path/*-event-joystick)
if (( ${#pads[@]} )); then
  for p in "${pads[@]}"; do
    real=$(readlink -f "$p")
    if [[ -r $real ]]; then ok "readable by $USER: $p"; else bad "NOT readable: $p (uaccess ACL missing?)"; fi
  done
else
  note "No joystick event nodes (connect a controller and re-run). BT pads: check 'bluetoothctl devices Connected'"
fi
n_fp=$(flatpak run --command=sh "$APP" -c 'ls /dev/input/event* 2>/dev/null | wc -l' 2>/dev/null || echo 0)
(( n_fp > 0 )) && ok "Sandbox sees $n_fp /dev/input event nodes" || bad "Sandbox sees no /dev/input nodes"
[[ -w /dev/uinput ]] && ok "/dev/uinput writable (controller menu navigation)" || note "/dev/uinput not writable – View+Menu chord works, D-pad menu nav won't"

hdr "Bluetooth"
check "bluetooth.service active" systemctl is-active bluetooth.service
check "auto-pairing service running" systemctl is-active onyx-btautopair.service
if [[ -e /sys/module/btusb/parameters/enable_autosuspend ]]; then
  [[ $(cat /sys/module/btusb/parameters/enable_autosuspend) == N ]] \
    && ok "Bluetooth USB autosuspend off (MT7922 lock-up fix)" \
    || bad "btusb autosuspend still on – reboot after install"
fi
grep -q '^MinConnectionInterval *= *6' /etc/bluetooth/main.conf && ok "Low-latency BLE connection interval set" || note "BLE connection interval not tuned"
bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && ok "Adapter powered" || bad "Adapter not powered"
bluetoothctl devices Paired 2>/dev/null | sed 's/^/      /'

hdr "Display & network"
if command -v swaymsg >/dev/null && [[ -n ${SWAYSOCK:-} ]]; then
  swaymsg -t get_outputs -r | jq -r '.[] | select(.active) | "      \(.name): \(.current_mode.width)x\(.current_mode.height) @ \(.current_mode.refresh/1000) Hz, VRR \(.adaptive_sync_status)"'
fi
kv=$(uname -r | cut -d. -f1-2)
if [[ -d /sys/module/amdgpu ]]; then
  if [[ $(printf '%s\n7.4\n' "$kv" | sort -V | head -n1) != 7.4 ]]; then   # kernel < 7.4
    note "Kernel $kv: AMD HDMI 2.1 (4K120 over HDMI) arrives with Linux 7.4 – use 'Update system' when Arch ships it, or the DisplayPort output now"
  else
    ok "Kernel $kv: AMD HDMI 2.1 enabled by default"
  fi
fi
[[ $(sysctl -n net.core.rmem_max) -ge 33554432 ]] && ok "Streaming UDP buffers raised" || note "UDP buffers at default"

hdr "Gaming hub"
if curl -fs -o /dev/null --max-time 2 http://127.0.0.1:7700/api/status; then
  ok "Hub backend responding"
  curl -fs http://127.0.0.1:7700/api/apps | jq -r '.apps[] | "      \(.name): \(.status)"'
  roms=$(curl -fs http://127.0.0.1:7700/api/roms | jq '[.systems[].count] | add')
  echo "      ROMs found: ${roms:-0} (in ~/ROMs/<system>)"
else
  note "Hub not running (ONYX_START=geforcenow, or not inside the session)"
fi
cores=$(ls /usr/lib/libretro/*_libretro.so 2>/dev/null | wc -l)
(( cores > 0 )) && ok "$cores RetroArch emulator cores installed" || bad "No RetroArch cores installed"
if command -v vainfo >/dev/null; then
  vainfo 2>/dev/null | grep -qE 'VAProfileHEVCMain|VAProfileH264' \
    && ok "VA-API hardware decode for browser services (Xbox Cloud, Luna, Boosteroid)" \
    || note "VA-API decode not detected – browser streams will use the CPU"
fi

hdr "Audio"
pactl info 2>/dev/null | grep -q 'PipeWire' && ok "pipewire-pulse serving PulseAudio clients" || bad "PulseAudio server is not PipeWire"
echo "      default sink: $(pactl get-default-sink 2>/dev/null)"

hdr "Boot"
check "greetd enabled" systemctl is-enabled greetd.service
if [[ -d /sys/firmware/efi/efivars ]]; then
  if [[ -f /run/onyx/other-os ]]; then
    ok "Dual boot: other system found ($(cat /run/onyx/other-os))"
    check "'Switch to …' allowed without password" sudo -n -l /usr/local/bin/onyx-bootmenu next-other
  else
    note "Dual boot: no other OS on another internal disk (fine for single-boot)"
  fi
fi
check "default target graphical" sh -c '[ "$(systemctl get-default)" = graphical.target ]'

printf '\n\e[1mResult: %d pass, %d fail, %d warn\e[0m\n' "$pass" "$fail" "$warnc"
(( fail == 0 ))
