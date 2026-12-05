# Onyx One

**An Arch Linux based cloud and retro gaming console: GeForce NOW, Xbox Cloud Gaming, Amazon Luna, Boosteroid, RetroArch, Moonlight and Steam Link behind one controller-friendly hub.**

> Unofficial community project, not affiliated with or endorsed by NVIDIA or Microsoft. GeForce NOW, Xbox and their logos are trademarks of their owners. The GeForce NOW app and the Xbox Wireless Adapter firmware are **not** redistributed here: they are downloaded from their vendors on your own machine during install or first boot.

## Install from the ISO (recommended)

1. Download the newest `onyx-one-*.iso` and its `.sha256` from [Releases](https://github.com/ParkPilot-AI/onyx-one/releases), then check the download: `sha256sum -c onyx-one-*.iso.sha256`.
2. Write the ISO to a USB stick with balenaEtcher, Rufus (DD mode) or `dd`.
3. Boot the target PC from the stick (UEFI or legacy BIOS). The installer starts by itself and asks for:
   - **Network:** Ethernet is picked up automatically, and there's a Wi-Fi picker. The Wi-Fi network is copied to the installed system.
   - **Disk:** the whole disk is **erased**.
   - **Graphics:** auto-detected and changeable. With several GPUs, pick the one your display is plugged into. Intel graphics need a 6th-gen Core or newer.
   - **Controllers:** USB cable only (`xpad`), or the Xbox Wireless Adapter dongle (`xone`). Bluetooth always works.
   - **Device name, user, password, time zone, keyboard layout.**
4. Installation takes 15–40 min, because the controller drivers are compiled on the machine. Alt+F2 → `tail -f /tmp/onyx-install.log` shows live progress.
5. Reboot. On first boot, `onyx-firstboot` installs GeForce NOW and the GPU runtime that matches your driver, with a progress screen. After that the box starts straight into GeForce NOW.

The appliance's scripts are kept on the installed system in `/opt/onyx-one`.

## The ONYX ONE gaming hub

ONYX ONE boots into a console-style home screen: black background, the ONYX ONE green, and big tiles you can drive entirely with an Xbox controller. A keyboard or a TV remote that acts as one also works.

![Hub](docs/hub-home.png)

| Tile | How it runs | Notes |
|---|---|---|
| **GeForce NOW** | NVIDIA's native Flatpak | Sign-in opens a fullscreen browser and returns automatically |
| **Xbox Cloud Gaming** | Chromium app window (`xbox.com/play`) | Game Pass Ultimate. Chromium is used because cloud services run best in Chromium-based browsers |
| **Amazon Luna** | Chromium app window | Luna Standard comes with Prime; Luna+ optional |
| **Boosteroid** | Chromium app window | Its Linux app is an Ubuntu `.deb`, so the hub uses the browser version |
| **Retro** | RetroArch + your ROMs | Built-in library browser: pick a system, pick a game |
| **Moonlight** | Flathub | Stream from your own gaming PC (Sunshine / GeForce Experience) |
| **Steam Link** | Flathub | Stream your Steam library from a PC on your network |

Each browser service keeps its own profile, so sign-ins stick. Video is hardware-decoded (VA-API from Mesa), and controllers reach the games through the browser's Gamepad API.

**Getting around**
- **A** select, **B** back. The **System** row holds Pair controller, Audio output, Network, Update, Switch to ONYX, Restart and Power off.
- When an app or game exits, you're returned to the hub.
- **Hold View + Menu** for 1.5 s from anywhere to open the system menu, which has *Back to hub (close game)*. Browser services have no close button of their own, so this is how you leave them.
- In RetroArch, holding **View** and pressing: **Menu** quits to the hub, **X** opens the RetroArch menu, **RB/LB** save/load state. Games resume where you left off.

### Retro: ROMs on the machine's own drive

![Retro library](docs/hub-retro.png)

ROMs live in `~/ROMs/<system>/` on ONYX ONE's SSD. The folders are created for you: `nes snes n64 gc gb gbc gba nds megadrive mastersystem gamegear segacd saturn dreamcast psx psp pcengine atari2600 arcade`. BIOS files go in `~/ROMs/bios`, and saves and states sit next to them.

- **From a USB drive:** put a `ROMs` folder (with the same system folders inside) on the stick, plug it into ONYX ONE, open **Retro** and press **Y**. Existing files are never overwritten.
- **Over the network:** `scp`/`rsync` into `~/ROMs/<system>/`.
- Multi-disc games: put the `.cue`/`.chd` files plus an `.m3u` in one folder; the library shows a single entry.
- Emulator cores come from Arch's official `libretro-*` packages. For anything missing, use **X → RetroArch → Online Updater → Core Downloader**.
- Systems, file types and preferred cores are in `/etc/onyx-hub/systems.json`. Hub tiles are in `/etc/onyx-hub/apps.json`; copy either to `~/.config/onyx-hub/` to customise.

Only use ROMs and BIOS files you're legally entitled to; none are included.

To boot straight into GeForce NOW instead of the hub, set `ONYX_START="geforcenow"` in `gfn.conf`.

## Recommended hardware: AMD Ryzen mini PCs

ONYX ONE is tuned for AMD Ryzen mini PCs with Radeon graphics. Two reference machines:

| | **Beelink SER9** (Ryzen AI 7 H 350) | **GMKtec K12** (Ryzen 7 H 255) |
|---|---|---|
| Graphics | Radeon 860M (RDNA 3.5) | Radeon 780M (RDNA 3) |
| Wi-Fi / Bluetooth | Intel AX200 (Wi-Fi 6, BT 5.2) | MediaTek MT7922 (Wi-Fi 6E, BT 5.2) |
| Video out | HDMI 2.1, DP, USB4 | HDMI 2.1, DP 1.4, USB4 |
| SSD slots | 2× M.2 2280 (one per OS for dual boot) | 3× M.2 2280 |

Nothing needs to be picked by hand: the installer detects AMD graphics and applies the settings below. Fixes specific to one chip, such as the MT7922 Bluetooth workaround, are harmless on the other.

| Area | What ONYX ONE does |
|---|---|
| Graphics / decode | Detects AMD and installs Mesa RADV. The GeForce NOW sandbox is told to expose Vulkan Video decode (`RADV_PERFTEST=video_decode`, harmless if already on) |
| Display | `gfn-display` picks the best 16:9 mode and the highest refresh up to 120 Hz. TVs often report 60 Hz as "preferred" even when 120 works. It turns VRR on and re-applies when the TV is switched on or its input changes. Override with `ONYX_DISPLAY_MODE` |
| HDMI 2.1 / 4K120 | AMD's Linux HDMI 2.1 support is on by default from **Linux 7.4** (due late Dec 2026). Until Arch ships it, HDMI gives 4K60. Use **Update system** in the menu once it's out, or use the DisplayPort output with a DP→HDMI 2.1 adapter now |
| Bluetooth (MT7922) | USB autosuspend off. Otherwise the radio can lock up while controllers are switched off and need a power cycle. Low-latency BLE connection interval (7.5–11.25 ms) for current Xbox pad firmware |
| Network | Wi-Fi power saving off, larger UDP receive buffers for high-bitrate streams. Ethernet recommended: either 2.5GbE port works |
| Power | Never sleeps; the power button shuts down cleanly. In the BIOS: **Secure Boot off**, **power on after AC loss** on |

## Xbox controllers out of the box

| Connection | Works how | Setup |
|---|---|---|
| **Bluetooth** (Xbox One S/X, Series X\|S, Elite 2, Adaptive) | `xpadneo`: rumble, battery level, correct layout | **None.** Turn the pad on, hold its pair button until the logo flashes fast, and it connects within ~30 s. After that it reconnects whenever you press the Xbox button |
| **USB cable** (Xbox, Xbox 360, third-party) | in-kernel `xpad` | Plug in |
| **Xbox Wireless Adapter** (dongle) | `xone` + firmware | Chosen automatically if the dongle is plugged in during install. Then press the dongle's button and the pad's pair button |

Auto-pairing (`onyx-btautopair`) only scans while **no** controller is connected, so it never affects latency or Wi-Fi during play. To add a second Bluetooth pad while one is on, use **menu → Pair Xbox controller**. If a pad pairs but keeps dropping, update its firmware once with the Xbox Accessories app on Windows or an Xbox.

## Install on an existing Arch system (manual)

The installer just runs this repo's `install.sh` inside the new system. You can do the same on any minimal Arch install; see *Quick start* below.

---

## How it works

Turn a minimal Arch install into a console-like box: power on → GeForce NOW fullscreen, Xbox controllers work (USB, Bluetooth, Wireless Adapter), sign-in pages open and close by themselves, and a controller-driven menu covers everything else.

```
 power on ─► greetd (auto-login, no password) ─► gfn-session ─► sway (kiosk config)
                                                                 ├─ gfn-launcher ── watchdog ─► flatpak run com.nvidia.geforcenow  (ws 1, fullscreen)
                                                                 ├─ gfn-padmenu  ── View+Menu hold ─► gfn-powermenu (fuzzel)
                                                                 └─ portals: GFN ─OpenURI─► xdg-desktop-portal ─► gfn-browser (Firefox kiosk, ws "auth")
                                                                                         ◄─ geforcenow:// callback ─ gfn-callback ◄─┘ (closes browser, refocuses GFN)
```

**Why sway rather than cage:** cage only shows the newest window and can't move it to another workspace or bring a particular one back. Sign-in needs exactly that: put the browser *above* a fullscreen app, then put GeForce NOW back in front. Sway does it with three window rules and no visible desktop. The status bar, borders and wallpaper are all turned off.

---

## Repository layout

```
onyx-one/
├── .github/workflows/build-iso.yml   # lint → build ISO → release on v* tags
├── archiso/
│   ├── build.sh                # builds the ISO on top of archiso's "releng" profile
│   ├── packages.extra          # extra live-ISO packages (dialog, …)
│   ├── zlogin.append           # autostarts the installer on tty1
│   └── airootfs/usr/local/bin/onyx-install   # the TUI installer
├── gfn.conf                    # all knobs (user, GPU, controller profile, watchdog, X11 toggle)
├── install.sh                  # runs phases 01–04 as root
├── phases/
│   ├── lib.sh
│   ├── 01-packages.sh          # Phase 1
│   ├── 02-controllers.sh       # Phase 2
│   ├── 03-kiosk.sh             # Phase 3
│   ├── 04-autologin.sh         # Phase 4
│   └── 05-verify.sh            # Phase 5 (run as the kiosk user after reboot)
└── files/                      # installed verbatim to /
    ├── etc/gfn-appliance/{sway.conf,fuzzel.ini}
    ├── etc/greetd/config.toml
    ├── etc/udev/rules.d/70-gfn-controllers.rules
    ├── etc/modprobe.d/gfn-xone-blacklist.conf
    ├── etc/modules-load.d/gfn.conf
    ├── etc/xdg-desktop-portal/sway-portals.conf
    ├── etc/pipewire/pipewire.conf.d/10-gfn-lowlatency.conf
    ├── etc/systemd/logind.conf.d/gfn.conf
    ├── etc/systemd/system/gfn-flatpak-update.{service,timer}
    ├── etc/polkit-1/rules.d/50-gfn.rules
    ├── usr/local/share/applications/gfn-auth-browser.desktop
    ├── etc/systemd/system/onyx-firstboot.service
    └── usr/local/bin/{onyx-firstboot,gfn-session,gfn-launcher,gfn-browser,gfn-callback,gfn-powermenu,gfn-btpair,gfn-padmenu}
```

## Quick start

Starting point: a fresh `pacstrap /mnt base linux linux-firmware` install with working networking and a bootloader. You also need a keyboard for this setup and for the first sign-in.

```bash
pacman -S --needed git
git clone https://github.com/ParkPilot-AI/onyx-one /opt/onyx-one
cd /opt/onyx-one
nano gfn.conf            # set GFN_USER, GPU_VENDOR, CONTROLLER_PROFILE
sudo ./install.sh        # phases 1–4
reboot
# in the kiosk: Super+Enter → terminal
/opt/onyx-one/phases/05-verify.sh --oauth
```

Each phase can be re-run on its own and is safe to repeat: `sudo ./install.sh 03`.

---

## Phase 1 – Package installation

`phases/01-packages.sh` handles:

1. **Kiosk user** `gamer`, added to `wheel,video,input,audio`. Booting needs no password. The password only covers maintenance through sudo or tuigreet.
2. **Official packages.** Headers are installed for every kernel present, because each `*-dkms` module needs them.

   | Purpose | Packages |
   |---|---|
   | Build/AUR | `base-devel git jq dkms linux*-headers` |
   | Kiosk | `sway xorg-xwayland foot fuzzel polkit greetd greetd-tuigreet` |
   | OAuth | `xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk xdg-utils firefox noto-fonts ttf-dejavu` |
   | Audio | `pipewire pipewire-pulse pipewire-alsa wireplumber libpulse` |
   | Net/BT | `networkmanager bluez bluez-utils` |
   | Tools | `flatpak python-evdev evtest vulkan-tools mesa-utils` |

3. **GPU stack.** `GPU_VENDOR=auto` picks the stack by reading `lspci`. A discrete card is chosen over integrated graphics (NVIDIA, then AMD, then Intel), and Maxwell/Pascal NVIDIA cards are routed to the legacy driver. Set `GPU_VENDOR` yourself to override this.

   | GPU | Packages | Notes |
   |---|---|---|
   | AMD | `mesa vulkan-radeon` | RADV Vulkan Video decode |
   | Intel | `mesa vulkan-intel intel-media-driver` | ANV Vulkan Video decode (Gen9+/Xe) |
   | NVIDIA Turing+ | `nvidia-open` (or `nvidia-open-dkms` on non-stock kernels) `nvidia-utils egl-wayland` | Sets `nvidia_drm modeset=1 fbdev=1` and drops the `kms` mkinitcpio hook |
   | NVIDIA Maxwell/Pascal | AUR `nvidia-580xx-dkms nvidia-580xx-utils` (`GPU_VENDOR=nvidia-legacy`) | The 580 branch is the last one that supports GTX 9xx/10xx. |

   > **Important – Vulkan Video inside the Flatpak does not use host Mesa.** The sandbox uses its runtime's GL extension. AMD and Intel get `org.freedesktop.Platform.GL.default`, which is the runtime's own Mesa build. NVIDIA gets `org.freedesktop.Platform.GL.nvidia-<version>`, which **must match the host driver exactly**. Flatpak only picks the NVIDIA extension once the `nvidia` module is loaded. A fresh install hasn't loaded it yet, so `gfn-flatpak-update.timer` runs 90 s after every boot to install the right one. Pacman upgrades the host driver, and the next boot fixes the sandbox to match.

4. **AUR helper.** The script builds `paru-bin` as the kiosk user. During the install, `/etc/sudoers.d/99-gfn-build` grants passwordless `pacman`, and `install.sh` deletes that file when it exits.

5. **GeForce NOW Flatpak** from NVIDIA's official repository, installed system-wide:
   ```bash
   flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
   flatpak remote-add --if-not-exists GeForceNOW https://international.download.nvidia.com/GFNLinux/flatpak/geforcenow.flatpakrepo
   flatpak install -y GeForceNOW com.nvidia.geforcenow
   ```
   NVIDIA also offers a `.bin` installer, which installs this same Flatpak. The repository is better here because the timer can keep it updated.

6. **Appliance behaviour.** Power button means clean shutdown, and sleep targets are masked. PipeWire uses a 256–512 sample quantum.

---

## Phase 2 – Controllers & Bluetooth

`phases/02-controllers.sh`

### How sandbox access works
Flatpak only lets GeForce NOW see a pad when two things are true: the sandbox has `/dev/input` and `/dev/hidraw` (Phase 3 grants `--device=all`), and the logged-in user can open the device nodes. The second part uses **`uaccess`** rather than world-writable modes. `70-gfn-controllers.rules` tags Microsoft (`045e`) evdev/hidraw nodes, which works over USB and Bluetooth. Then systemd's `73-seat-late.rules` gives an ACL to whoever holds the active seat, which is the auto-login user. Because udev applies this as each node appears, it works at boot and on hotplug without any restarts. The user also belongs to `input` as a backup.

### USB wired – two profiles (`CONTROLLER_PROFILE` in `gfn.conf`)
| Profile | Driver | Use when |
|---|---|---|
| `xpad` (default) | In-kernel `xpad` | Wired pads only. Needs nothing extra. |
| `xone` | AUR `xone-dkms` + `xone-dongle-firmware` | You own the **Xbox Wireless Adapter** (2.4 GHz dongle). xone also drives wired pads. |

With `xone`, the script installs `/etc/modprobe.d/gfn-xone-blacklist.conf`:
```
blacklist xpad      # xone handles wired pads itself
blacklist mt76x2u   # the dongle is an MT76 radio; keep the Wi-Fi driver off it
```
(If you use an `mt76x2u` USB Wi-Fi stick for networking, delete the second line.)

Dongle pairing: plug it in, press the button on the dongle, then hold the pad's pair button. The dongle remembers the pad from then on.

### Bluetooth – xpadneo
Bluetooth pads always get AUR `xpadneo-dkms`, whatever the USB profile. It gives working rumble (including trigger rumble), battery level in `upower`, and the correct button layout. BlueZ changes in `/etc/bluetooth/main.conf` (the original is backed up to `main.conf.gfn.bak`):

```ini
[General]
ControllerMode = dual          # BR/EDR + LE (newer pad firmware pairs over LE)
FastConnectable = true
JustWorksRepairing = always    # Xbox pads use Just Works pairing; no PIN prompts
[Policy]
AutoEnable = true
ReconnectAttempts = 7
ReconnectIntervals = 1,2,4,8,16,32,64
```

**Pairing from the couch.** It's automatic: with no controller connected, hold the pad's pair button and `onyx-btautopair` pairs it. To add another pad while one is connected, hold **View + Menu** for 1.5 s and choose *Pair Xbox controller*. Or do it by hand:
```bash
bluetoothctl
[bluetooth]# power on
[bluetooth]# agent NoInputNoOutput
[bluetooth]# default-agent
[bluetooth]# scan on                 # hold the pad's pair button until the logo flashes fast
[bluetooth]# pair  XX:XX:XX:XX:XX:XX
[bluetooth]# trust XX:XX:XX:XX:XX:XX # trusted => auto-reconnects when the pad turns on
[bluetooth]# connect XX:XX:XX:XX:XX:XX
[bluetooth]# scan off
```
If a pad pairs and then disconnects in a loop, update its firmware with the Xbox Accessories app on Windows or an Xbox console. That fixes most problems with older firmware.

### Controller escape hatch (`gfn-padmenu`)
This small python-evdev daemon reads every pad without grabbing it, so GeForce NOW still gets all input. Holding **View + Menu for 1.5 s** opens the system menu. While the menu is open, the D-pad or left stick, **A** and **B** turn into arrow keys, Enter and Esc through `/dev/uinput`. The udev rule plus `modules-load.d/gfn.conf` give the kiosk user access to `uinput`.

---

## Phase 3 – Wayland kiosk & OAuth browser integration

`phases/03-kiosk.sh`

### Compositor (`/etc/gfn-appliance/sway.conf`)
- No bar, borders or wallpaper. The cursor hides after 3 s. XWayland is on.
- At startup it **exports `WAYLAND_DISPLAY`/`SWAYSOCK`/`XDG_*` to `systemd --user` and D-Bus**, restarts the portal services, and only then starts `gfn-launcher`. Without that order, the portal can start the browser before it knows which display to use, and sign-in silently fails.
- Window rules:
  ```
  for_window [app_id="(?i)geforce"] move container to workspace number 1, fullscreen enable, inhibit_idle fullscreen
  for_window [class="(?i)geforce"]  … same, for XWayland mode
  for_window [app_id="^gfn-auth$"]  move container to workspace auth, workspace auth, fullscreen enable
  for_window [app_id="^gfn-term$"]  move container to workspace tools, workspace tools, fullscreen enable
  ```
- Keyboard shortcuts: `Super+Esc` or `Ctrl+Alt+Del` opens the menu, `Super+Enter` opens a terminal, `Super+1/2/3` switch between game, auth and tools, and `Ctrl+Alt+Backspace` exits to tuigreet.
- `output HDMI-A-1 mode 3840x2160@120Hz adaptive_sync on` is included commented out, for TVs that pick the wrong mode.

### Sign-in flow, step by step
1. You press *Sign in* (NVIDIA, Steam, Xbox, Epic). The sandboxed app calls the portal's **OpenURI** method.
2. **xdg-desktop-portal** (with the gtk backend, set in `sway-portals.conf`) looks up the default `https` handler. That is `gfn-auth-browser.desktop`, set in `/etc/xdg/mimeapps.list` and `~/.config/mimeapps.list`. Two safeguards stop a "choose an application" dialog from appearing:
   - `gfn-launcher` runs `flatpak permission-set desktop-used-apps x-scheme-handler/https com.nvidia.geforcenow gfn-auth-browser 3 3`, which marks the choice as already made.
   - The stock `firefox.desktop` is hidden for the kiosk user, so the portal only has one candidate.
3. **`gfn-browser`** starts `firefox --kiosk --name gfn-auth --profile ~/.local/share/gfn-auth/firefox-profile`. Sway moves it to workspace `auth` in fullscreen, on top of the game. The profile is separate and kept between sessions, so "remember me" cookies make later re-links quicker.
4. When the login finishes, the provider redirects back to the app:
   - **Custom URL scheme:** Phase 3 reads the scheme from the app's exported `.desktop` file and points it at **`gfn-callback`**. Firefox policy (`/etc/firefox/policies/policies.json` → `Handlers.schemes.<scheme> = useSystemDefault, ask:false`) skips the "open this link?" prompt. `gfn-callback` sets a flag for `gfn-browser`, then hands the URL to the Flatpak using the app's own `Exec=` line.
   - **Localhost redirect:** the app receives it directly. `gfn-browser` closes when the page title matches `GFN_AUTH_SUCCESS_RE`.
   - **As a last resort:** a 15-minute timeout, or *Close sign-in browser* in the menu, or `Ctrl+W`.
5. `gfn-browser` switches back to workspace 1 and **focuses the GeForce NOW window**.

> Typing a password with a controller is painful. Plug a USB/BT keyboard in for the first sign-in. After that the cookies and GFN's own token keep you logged in.

### Flatpak overrides (applied system-wide)
```bash
flatpak override com.nvidia.geforcenow \
  --device=all \                 # /dev/dri (Vulkan Video), /dev/input + /dev/hidraw (pads, hotplug)
  --share=network \
  --socket=pulseaudio \          # served by pipewire-pulse
  --socket=wayland --socket=fallback-x11 \
  --filesystem=xdg-run/pipewire-0:ro \
  --talk-name=org.freedesktop.portal.Desktop
```
- `GFN_FORCE_X11=1` switches to `--nosocket=wayland --socket=x11`, which runs the app under XWayland. NVIDIA's own requirements recommend X11 on NVIDIA GPUs, so use this if NVIDIA shows stutter or a black stream.
- `GFN_EXTRA_ENV` passes environment variables through to the app, for example `RADV_PERFTEST=video_decode` if an older runtime's Mesa ships with video decode turned off.
- `flatpak override --show com.nvidia.geforcenow` lists what is currently applied.

---

## Phase 4 – Auto-login & boot service

`phases/04-autologin.sh`

**`/etc/greetd/config.toml`**
```toml
[terminal]
vt = 1
[initial_session]                 # once per greetd start: no password
command = "/usr/local/bin/gfn-session"
user = "gamer"
[default_session]                 # only reached if the session is deliberately exited
command = "tuigreet --time --remember --asterisks --cmd /usr/local/bin/gfn-session"
user = "greeter"
```
- `getty@tty1` is disabled because greetd owns VT1. The default target is set to `graphical.target`.
- **`gfn-session`** sets `XDG_CURRENT_DESKTOP=sway` and puts the Flatpak export directories on `XDG_DATA_DIRS`, which `xdg-open` needs to find the app's URL handler. It adds `--unsupported-gpu` when `nvidia_drm` is loaded, then `exec`s sway. The log goes to `~/.local/state/gfn/sway.log`.
- **`gfn-launcher` (watchdog)** loops on `flatpak run com.nvidia.geforcenow`. After the process exits it also waits for `flatpak ps` to show nothing, because the app may have handed off to another instance. Then it relaunches after `GFN_RELAUNCH_DELAY`. If the app exits `GFN_MAX_QUICK_CRASHES` times, each within `GFN_CRASH_WINDOW` s, the launcher opens the **fallback menu** instead. The log is `~/.local/state/gfn/launcher.log`.
- **`gfn-powermenu`** has these entries: Return, Restart GeForce NOW, Close sign-in browser, Pair Xbox controller, Audio output (choose HDMI or USB headset), Network settings (`nmtui`), Terminal, Restart session, Reboot, Power off. *Restart session* runs `systemctl restart greetd`, which a narrow polkit rule (`50-gfn.rules`) allows for the kiosk user, so you land back in auto-login. Reboot and power off use logind's default rules for the active seat.
- **`gfn-flatpak-update.timer`** runs 90 s after boot and then every 12 h. It updates the app and runtimes, keeps the NVIDIA GL extension matched to the host driver, and removes unused runtimes.
- For a quieter boot, add `quiet loglevel=3 vt.global_cursor_default=0` to the kernel command line.

**Host updates:** do them through the menu's terminal with `sudo pacman -Syu`, then *Reboot*. DKMS rebuilds xpadneo and xone, plus the NVIDIA driver if it's a dkms package, for each new kernel.

---

## Phase 5 – Verification & troubleshooting

Open the kiosk terminal (`Super+Enter`) and run `phases/05-verify.sh` (add `--oauth` for a live test). It reports PASS/FAIL for the driver, Vulkan Video (on the host and inside the sandbox), the GL extension match, overrides, portal environment, default handlers, controller ACLs, what the sandbox can see, Bluetooth, PipeWire and boot services.

### Manual checks

**Hardware video decode**
```bash
vulkaninfo | grep -E 'VK_KHR_video_decode_(h264|h265)'                       # host
flatpak run --command=vulkaninfo com.nvidia.geforcenow | grep video_decode   # sandbox (if runtime ships vulkaninfo)
flatpak list --runtime | grep -E 'GL\.(default|nvidia)'                       # which GL extension the sandbox uses
cat /sys/module/nvidia/version                                                # must match GL.nvidia-<ver>
```
While streaming, press **Ctrl+Alt+F6** for GeForce NOW's statistics overlay, which shows the codec, decode time and dropped frames.

**Controllers**
```bash
lsmod | grep -E 'xpad|xone|xpadneo'
ls -l /dev/input/by-id/ | grep joystick
getfacl /dev/input/eventN | grep user:gamer          # uaccess ACL present?
evtest                                               # pick the pad, press buttons
flatpak run --command=sh com.nvidia.geforcenow -c 'ls /dev/input /dev/hidraw*'
bluetoothctl devices Connected; upower -d | grep -A5 -i xbox   # BT battery via xpadneo
```

**OAuth hand-off**
```bash
systemctl --user show-environment | grep -E 'WAYLAND_DISPLAY|SWAYSOCK'
xdg-mime query default x-scheme-handler/https          # gfn-auth-browser.desktop
flatpak permission-show com.nvidia.geforcenow          # desktop-used-apps entries
flatpak run --command=xdg-open com.nvidia.geforcenow https://example.com   # full sandbox→portal→browser path
journalctl --user -u xdg-desktop-portal -b
```

### Symptom → fix
| Symptom | Likely cause / fix |
|---|---|
| Black screen or no sway on NVIDIA | `cat /sys/module/nvidia_drm/parameters/modeset` should be `Y`. Check `~/.local/state/gfn/sway.log`. Make sure the `kms` hook was removed and `mkinitcpio -P` was run. |
| Stream stutters or is black on NVIDIA | Run `sudo flatpak update` so the GL extension matches the driver. Then try `GFN_FORCE_X11=1` and re-run phase 03. NVIDIA recommends R580 or newer. |
| GFN says hardware decode is unsupported (AMD/Intel) | The sandbox's Mesa is too old or has decode turned off. Run `sudo flatpak update`, then set `GFN_EXTRA_ENV="RADV_PERFTEST=video_decode"` (AMD) and re-run phase 03. |
| "Sign in" does nothing | The portal has no Wayland environment. Restart the session from the menu and check `systemctl --user show-environment`. Then run `journalctl --user -u xdg-desktop-portal`. |
| An app-chooser dialog appears | Check `xdg-mime query default x-scheme-handler/https`. Make sure `~/.local/share/applications/firefox.desktop` contains `Hidden=true`. Re-run the `flatpak permission-set` lines. |
| Browser stays open after login | Choose *Close sign-in browser* in the menu or press `Ctrl+W`. Add the page title you see to `GFN_AUTH_SUCCESS_RE`. |
| Firefox asks "open geforcenow link?" | Phase 3 didn't find a scheme, because the app wasn't installed yet. Re-run `sudo ./install.sh 03`. |
| Pad works in `evtest` but not in GFN | Check the sandbox can see devices (`--device=all`) and that the ACL is present. Unplug and replug, or run `sudo udevadm trigger`. |
| BT pad connects then drops | Update the pad's firmware. Check that `ControllerMode = dual`. Run `bluetoothctl remove <MAC>` and pair again. |
| Dongle LED blinks forever | `lsmod | grep mt76x2u` must show nothing. Run `dmesg | grep -i xone`. Reinstall `xone-dongle-firmware`. |
| No sound over HDMI | Pick the output from *Audio output* in the menu, or run `wpctl status` then `wpctl set-default <id>`. |
| App crash-loops | Read `~/.local/state/gfn/launcher.log`. Running `flatpak run com.nvidia.geforcenow` from the terminal shows the live error. |

### Security notes
- With auto-login, anyone holding a controller gets the kiosk user's session. Keep `gamer`'s password strong, because `wheel` gives sudo, or remove the user from `wheel` and do maintenance as another account.
- `--device=all` gives the app every device node the user can open. That is needed for hotplugged pads, and the `uaccess` ACLs keep it limited to the active seat.

---

## Dual boot: ONYX ONE + ONYX

**ONYX ONE** (this repo, GeForce NOW) and **ONYX** ([oled-iptv-stb](https://github.com/ParkPilot-AI/oled-iptv-stb), the IPTV player) can share one PC. This needs UEFI and **one system per internal disk**: the installers never share a disk, so neither can overwrite the other. A good machine for this is the GMKtec K12, which has three M.2 slots.

![Boot menu](docs/boot-menu-preview.png)

1. Install each system onto its own SSD. The ONYX ONE installer marks disks that already hold an OS with **⚠ has an OS installed**. When it asks *Dual boot?*, answer **Yes**; the other system's name defaults to `ONYX`.
2. At every boot, `onyx-bootmenu.service` looks for an EFI partition on another internal disk. When it finds one, it:
   - installs and refreshes the branded **rEFInd** boot picker (above) on ONYX ONE's EFI partition, then puts it first in the firmware boot order. It uses a 5 s timeout and **remembers your last choice**. You select with the arrow keys and Enter, on a keyboard or a remote that acts as one.
   - adds **Switch to ONYX** to the console menu (hold View+Menu). This sets UEFI `BootNext` to the other system and reboots, so you don't need a keyboard.
3. ONYX can get its own **Switch to ONYX ONE** button by shipping `files/usr/local/bin/onyx-bootmenu` with `/etc/onyx-bootmenu.conf` set to:
   ```
   SELF_NAME="ONYX"
   OTHER_NAME="ONYX ONE"
   BOOT_MENU=0        # only ONYX ONE owns the picker
   ```
   and allowing `sudo -n /usr/local/bin/onyx-bootmenu next-other` for its user.

Useful commands (as root): `onyx-bootmenu status`, `onyx-bootmenu setup`. Names and timeout live in `/etc/onyx-bootmenu.conf`.
If ONYX's installer later moves itself to the front of the boot order, boot ONYX ONE once, from its *Switch* button or the BIOS boot menu. That restores the picker.

### Custom logos and fonts

The picker is fully themeable. The tiles, background, selection glow and on-screen font all come from `files/usr/share/onyx-bootmenu/theme/`, which `tools/make-boot-theme.py` generates. With no options it uses the brand assets in `brand/`:

| | Wordmark | Emblem colour |
|---|---|---|
| ONYX ONE | `brand/onyx-one-wordmark.png` | `#B6F04F` |
| ONYX TV | `brand/onyx-wordmark.png` | `#E0E0E0` |

```bash
pip install pillow
tools/make-boot-theme.py                      # rebuild from brand/
tools/make-boot-theme.py \
  --self-wordmark brand/onyx-one-wordmark.png --self-accent '#B6F04F' \
  --other-wordmark brand/onyx-wordmark.png    --other-accent '#E0E0E0' \
  --self-logo brand/onyx-one-emblem.png       # optional: replace the gem emblem
```

- **Wordmarks:** PNGs with transparency are used as the names, trimmed and centred. Pass `--self-wordmark ''` to draw the name in `--display-font` instead.
- **Emblems:** by default each tile gets a faceted gem in its system's colour. `--self-logo` / `--other-logo` replace it with your own image.
- **Fonts:** rEFInd can only draw *monospaced bitmap* fonts itself, so branding lives in the tile images. The `--mono-font` is turned into rEFInd's `font.png` for its own text, such as the countdown.
- **Highlight:** `--selection` sets the glow around the selected tile (soft white by default, so it suits both colours).
- Commit the regenerated PNGs; new ISOs include them. On a box that's already installed, run `sudo /opt/onyx-one/install.sh 04 && sudo onyx-bootmenu setup` from `/opt/onyx-one` after pulling the changes.

## Building and releasing the ISO

- **CI:** every push to `main` lints the scripts and builds a test ISO, which you can download from that Actions run (kept for 5 days). Pushing a tag such as `v0.1.0` builds the ISO and publishes it, with its SHA-256 file, as a GitHub Release:
  ```bash
  git tag v0.1.0 && git push origin v0.1.0
  ```
  Each release file must be under 2 GiB, and the workflow fails if the ISO is larger. It is normally about 1–1.3 GB.
- **Locally**, on Arch:
  ```bash
  sudo pacman -S --needed archiso
  sudo ./archiso/build.sh v0.1.0      # → out/onyx-one-v0.1.0-x86_64.iso
  ```
- The ISO is the stock Arch `releng` live image, plus the installer and this repo copied to `/opt/onyx-one`. Packages are downloaded fresh during install, so an older ISO still installs an up-to-date system.
