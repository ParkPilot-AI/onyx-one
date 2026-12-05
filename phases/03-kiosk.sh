#!/usr/bin/env bash
# Phase 3 – sway kiosk, xdg-desktop-portal, OAuth browser hand-off, Flatpak overrides.
source "$(dirname "$0")/lib.sh"
require_root
HOME_DIR=$(user_home)

# --- Runtime config + kiosk scripts -----------------------------------------
install -Dm0644 "$ROOT_DIR/gfn.conf" /etc/gfn-appliance/gfn.conf
install_file etc/gfn-appliance/sway.conf
install_file etc/gfn-appliance/fuzzel.ini
install_file etc/xdg-desktop-portal/sway-portals.conf
for s in gfn-session gfn-launcher gfn-browser gfn-callback gfn-powermenu gfn-btpair gfn-padmenu gfn-display onyx-update; do
  install_file "usr/local/bin/$s" 0755
done
install_file usr/local/share/applications/gfn-auth-browser.desktop

# --- Discover the URL scheme(s) GeForce NOW registers for its OAuth callback --
exported=/var/lib/flatpak/exports/share/applications/$APP_ID.desktop
schemes=()
if [[ -f $exported ]]; then
  mapfile -t schemes < <(grep -m1 '^MimeType=' "$exported" | grep -oP 'x-scheme-handler/\K[^;]+' || true)
fi
if (( ${#schemes[@]} )); then
  log "GeForce NOW callback scheme(s): ${schemes[*]}"
else
  warn "No x-scheme-handler in $exported – the app probably uses a localhost redirect; callback wrapper not needed."
fi

# Callback wrapper: same scheme(s), but signals gfn-browser to close first.
cb=/usr/local/share/applications/gfn-callback.desktop
{
  echo '[Desktop Entry]'
  echo 'Type=Application'
  echo 'Name=GeForce NOW sign-in callback'
  echo 'Exec=/usr/local/bin/gfn-callback %u'
  echo 'NoDisplay=true'
  printf 'MimeType='; for s in "${schemes[@]}"; do printf 'x-scheme-handler/%s;' "$s"; done; echo
} >"$cb"
update-desktop-database -q /usr/local/share/applications || true

# --- Default handlers (system + user) ---------------------------------------
mimeapps() {
  echo '[Default Applications]'
  for m in x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml; do
    echo "$m=gfn-auth-browser.desktop"
  done
  for s in "${schemes[@]}"; do echo "x-scheme-handler/$s=gfn-callback.desktop"; done
}
mimeapps >/etc/xdg/mimeapps.list
as_user mkdir -p "$HOME_DIR/.config" "$HOME_DIR/.local/share/applications"
mimeapps | as_user tee "$HOME_DIR/.config/mimeapps.list" >/dev/null

# Hide the stock Firefox launcher for this user so the portal sees exactly one
# http(s) handler and never shows an app-chooser dialog.
printf '[Desktop Entry]\nType=Application\nName=Firefox\nHidden=true\n' \
  | as_user tee "$HOME_DIR/.local/share/applications/firefox.desktop" >/dev/null

# --- Firefox enterprise policies (quiet kiosk + auto-allow the callback) ------
handlers='{}'
for s in "${schemes[@]}"; do
  handlers=$(jq --arg s "$s" '. + {($s): {"action":"useSystemDefault","ask":false}}' <<<"$handlers")
done
jq -n --argjson schemes "$handlers" '{
  policies: {
    DisableTelemetry: true,
    DisableFirefoxStudies: true,
    DisablePocket: true,
    DisableProfileImport: true,
    DontCheckDefaultBrowser: true,
    NoDefaultBookmarks: true,
    OverrideFirstRunPage: "",
    OverridePostUpdatePage: "",
    DisplayBookmarksToolbar: "never",
    UserMessaging: { WhatsNew: false, ExtensionRecommendations: false,
                     FeatureRecommendations: false, SkipOnboarding: true,
                     MoreFromMozilla: false, UrlbarInterventions: false },
    Handlers: { schemes: $schemes }
  }
}' >/etc/firefox/policies/policies.json

# --- Flatpak overrides for GeForce NOW (system scope) -------------------------
log "Applying Flatpak overrides to $APP_ID"
flatpak override --reset "$APP_ID" || true
ov=(
  --device=all            # /dev/dri (GPU + Vulkan Video), /dev/input + /dev/hidraw (pads)
  --share=network
  --socket=pulseaudio     # served by pipewire-pulse
  --socket=fallback-x11
  --socket=wayland
  --filesystem=xdg-run/pipewire-0:ro
  --talk-name=org.freedesktop.portal.Desktop
)
if [[ $GFN_FORCE_X11 == 1 ]]; then
  ov+=(--nosocket=wayland --socket=x11)
  log "GFN_FORCE_X11=1 – GeForce NOW will run under XWayland"
fi
# AMD (e.g. Radeon 780M in the GMKtec K12): make sure RADV exposes Vulkan Video
# decode even if the Flatpak runtime's Mesa still hides it behind a flag.
# Harmless where it's already on by default.
if [[ $(detect_gpu) == amd && $GFN_EXTRA_ENV != *RADV_PERFTEST* ]]; then
  ov+=("--env=RADV_PERFTEST=video_decode")
fi
for kv in $GFN_EXTRA_ENV; do ov+=("--env=$kv"); done
flatpak override "${ov[@]}" "$APP_ID"
flatpak override --show "$APP_ID"

log "Phase 3 complete."
