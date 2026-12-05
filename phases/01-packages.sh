#!/usr/bin/env bash
# Phase 1 – user, official packages, GPU stack, AUR helper, GeForce NOW Flatpak.
source "$(dirname "$0")/lib.sh"
require_root

# --- Appliance user --------------------------------------------------------
if ! id "$GFN_USER" &>/dev/null; then
  log "Creating user $GFN_USER"
  useradd -m -G wheel,video,input,audio -s /bin/bash "$GFN_USER"
  if [[ -t 0 ]]; then
    log "Set a password for $GFN_USER (needed for sudo/maintenance, not for boot):"
    passwd "$GFN_USER"
  else
    warn "No terminal – $GFN_USER has no password yet; set one with: passwd $GFN_USER"
  fi
else
  usermod -aG wheel,video,input,audio "$GFN_USER"
fi
echo '%wheel ALL=(ALL:ALL) ALL' >/etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel

# --- Official repo packages -------------------------------------------------
log "Full system upgrade"
pacman -Syu --needed --noconfirm pciutils

GPU=$(detect_gpu)
log "Detected GPU stack: $GPU"

pkgs=(
  base-devel git sudo jq dkms desktop-file-utils
  # dual boot
  efibootmgr refind
  # networking / bluetooth
  networkmanager bluez bluez-utils
  # Wayland kiosk
  sway xorg-xwayland foot fuzzel polkit
  greetd greetd-tuigreet
  # portals + browser for OAuth
  xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk xdg-utils
  firefox noto-fonts ttf-dejavu
  # audio
  pipewire pipewire-pulse pipewire-alsa wireplumber libpulse
  # flatpak
  flatpak
  # controller helper + diagnostics
  python-evdev evtest vulkan-tools mesa-utils
)

mapfile -t kernels < <(installed_kernels)
(( ${#kernels[@]} )) || die "No supported kernel package found (linux, linux-lts, linux-zen, linux-hardened)."
for k in "${kernels[@]}"; do pkgs+=("$k-headers"); done   # needed by every *-dkms module

case $GPU in
  amd)   pkgs+=(mesa vulkan-radeon) ;;
  intel) pkgs+=(mesa vulkan-intel intel-media-driver) ;;
  nvidia)
    # Prebuilt module only exists for the stock 'linux' kernel.
    if [[ ${#kernels[@]} -eq 1 && ${kernels[0]} == linux ]]; then pkgs+=(nvidia-open); else pkgs+=(nvidia-open-dkms); fi
    pkgs+=(nvidia-utils egl-wayland) ;;
  nvidia-legacy) : ;;  # handled from the AUR below
  *) warn "Unknown GPU – installing Mesa only"; pkgs+=(mesa vulkan-radeon vulkan-intel) ;;
esac

log "Installing ${#pkgs[@]} packages"
pacman -S --needed --noconfirm "${pkgs[@]}"

# --- NVIDIA kernel settings -------------------------------------------------
if [[ $GPU == nvidia* ]]; then
  # modeset/fbdev are default on current drivers; kept explicit for older ones.
  printf 'options nvidia_drm modeset=1 fbdev=1\n' >/etc/modprobe.d/nvidia-gfn.conf
  # Keep nouveau out of the initramfs (ArchWiki: drop the kms hook for NVIDIA).
  if grep -qE '^HOOKS=.*\bkms\b' /etc/mkinitcpio.conf; then
    sed -i -E '/^HOOKS=/ s/ kms//' /etc/mkinitcpio.conf
  fi
fi

# --- AUR helper -------------------------------------------------------------
grant_build_sudo
if ! command -v "$AUR_HELPER" &>/dev/null; then
  log "Bootstrapping $AUR_HELPER from the AUR"
  tmp=$(as_user mktemp -d)
  as_user git clone --depth 1 "https://aur.archlinux.org/${AUR_HELPER}-bin.git" "$tmp/helper"
  (cd "$tmp/helper" && as_user makepkg -si --noconfirm)
  rm -rf "$tmp"
fi

if [[ $GPU == nvidia-legacy ]]; then
  log "Installing legacy NVIDIA 580xx driver from the AUR (Maxwell/Pascal)"
  aur_install nvidia-580xx-dkms nvidia-580xx-utils
  printf 'options nvidia_drm modeset=1 fbdev=1\n' >/etc/modprobe.d/nvidia-gfn.conf
fi

mkinitcpio -P

# --- Flatpak + GeForce NOW ---------------------------------------------------
log "Adding Flathub + NVIDIA GeForce NOW Flatpak repositories (system-wide)"
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak remote-add --if-not-exists GeForceNOW "$GFN_REPO_URL"
# Non-fatal: onyx-firstboot retries after the first boot if this fails.
flatpak install -y --noninteractive GeForceNOW "$APP_ID" || warn "GeForce NOW install failed – will retry on first boot"
# Pulls runtimes/GL extensions. NOTE: the org.freedesktop.Platform.GL.nvidia-*
# extension is only selected once the nvidia module is LOADED, i.e. after the
# first reboot – the gfn-flatpak-update.timer (phase 4) handles that.
flatpak update -y --noninteractive || true

# --- Base services / power behaviour ----------------------------------------
install_file etc/systemd/logind.conf.d/gfn.conf
install_file etc/pipewire/pipewire.conf.d/10-gfn-lowlatency.conf
install_file etc/sysctl.d/90-onyx-streaming.conf
install_file etc/NetworkManager/conf.d/onyx-wifi.conf
systemctl enable NetworkManager.service bluetooth.service
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target

log "Phase 1 complete."
