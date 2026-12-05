#!/usr/bin/env python3
"""ONYX ONE hub backend.

Serves the hub UI on http://127.0.0.1:7700 and does the things a web page can't:
launch cloud apps / RetroArch, keep their windows fullscreen on the "play" workspace,
bring the hub back when they exit, list the ROM library, import ROMs from USB, and run
settings actions (pairing, network, audio output, updates, power).

Runs as the console user inside the sway session (started by onyx-hub-session).
Python standard library only.
"""
import glob
import http.server
import json
import os
import re
import shutil
import signal
import socketserver
import subprocess
import threading
import time

HOME = os.path.expanduser("~")
PORT = int(os.environ.get("ONYX_HUB_PORT", "7700"))
LIB = os.path.dirname(os.path.abspath(__file__))
UI_DIR = os.path.join(LIB, "ui")
ROM_DIR = os.environ.get("ONYX_ROM_DIR", os.path.join(HOME, "ROMs"))
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
HUB_PID_FILE = os.path.join(RUN, "onyx-hub-ui.pid")
STATE_DIR = os.path.join(HOME, ".local", "state", "onyx-hub")
RA_CFG = os.path.join(HOME, ".config", "onyx-hub", "retroarch-onyx.cfg")
CORE_DIRS = [os.path.join(HOME, ".config", "retroarch", "cores"), "/usr/lib/libretro", "/usr/lib64/libretro"]
PLAY_WS = "play"
EXCLUDED_APP_IDS = {"gfn-auth", "gfn-term"}
VERSION = open("/etc/onyx-release").read().strip() if os.path.exists("/etc/onyx-release") else "dev"

os.makedirs(STATE_DIR, exist_ok=True)
LOG = open(os.path.join(STATE_DIR, "hub.log"), "a", buffering=1)


def log(*a):
    LOG.write(time.strftime("%F %T ") + " ".join(str(x) for x in a) + "\n")


def load_conf(name):
    for p in (os.path.join(HOME, ".config", "onyx-hub", name), os.path.join("/etc/onyx-hub", name)):
        if os.path.exists(p):
            with open(p) as f:
                return json.load(f)
    return {}


def sh(cmd, timeout=10):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.returncode, r.stdout
    except Exception as e:  # noqa: BLE001
        return 1, str(e)


def sway(command):
    sh(["swaymsg", "-q", command])


def hub_pid():
    try:
        return int(open(HUB_PID_FILE).read().strip())
    except Exception:  # noqa: BLE001
        return None


# ------------------------------------------------------------------ cached probes
_cache = {}


def cached(key, ttl, fn):
    now = time.time()
    hit = _cache.get(key)
    if hit and now - hit[0] < ttl:
        return hit[1]
    val = fn()
    _cache[key] = (now, val)
    return val


def flatpak_installed(app_id):
    return cached("fp:" + app_id, 15, lambda: sh(["flatpak", "info", app_id])[0] == 0)


def find_core(cores):
    for c in cores:
        for d in CORE_DIRS:
            p = os.path.join(d, c + "_libretro.so")
            if os.path.exists(p):
                return p
    return None


# ------------------------------------------------------------------ app state
class Hub:
    lock = threading.Lock()
    running = None          # {"id", "name", "proc", "started"}
    last_launch = 0.0
    importing = None        # {"state", "message"}


def app_status(app):
    kind = app.get("kind")
    if kind == "flatpak":
        if flatpak_installed(app["flatpak"]):
            return "ready"
        if not os.path.exists("/var/lib/onyx/firstboot.done"):
            return "installing"
        return "missing"
    if kind == "web":
        return "ready" if shutil.which("chromium") else "missing"
    if kind == "retro":
        return "ready" if shutil.which("retroarch") else "missing"
    if kind == "command":
        return "ready" if shutil.which(app["command"][0]) else "missing"
    return "missing"


def apps():
    out = []
    for a in load_conf("apps.json").get("apps", []):
        if a.get("enabled", True) is False:
            continue
        b = {k: v for k, v in a.items() if k in ("id", "name", "provider", "tagline", "icon", "kind")}
        b["status"] = app_status(a)
        out.append(b)
    return out


def app_by_id(app_id):
    for a in load_conf("apps.json").get("apps", []):
        if a.get("id") == app_id:
            return a
    return None


def spawn(app_id, name, cmd):
    with Hub.lock:
        if Hub.running and Hub.running["proc"].poll() is None:
            return False, "%s is already running" % Hub.running["name"]
        log("launch", app_id, cmd)
        proc = subprocess.Popen(cmd, stdout=LOG, stderr=LOG, start_new_session=True)
        Hub.running = {"id": app_id, "name": name, "proc": proc, "started": time.time()}
        Hub.last_launch = time.time()
    threading.Thread(target=_wait, args=(proc, app_id), daemon=True).start()
    return True, "started"


def _wait(proc, app_id):
    proc.wait()
    # Flatpak apps may hand off to a running instance; wait until it's really gone.
    a = app_by_id(app_id) or {}
    if a.get("kind") == "flatpak":
        for _ in range(600):
            rc, out = sh(["flatpak", "ps", "--columns=application"])
            if a["flatpak"] not in out.split():
                break
            time.sleep(1)
    log("exited", app_id, proc.returncode)
    with Hub.lock:
        if Hub.running and Hub.running["proc"] is proc:
            Hub.running = None
    return_to_hub()


def return_to_hub():
    sway("workspace number 1")
    pid = hub_pid()
    if pid:
        sway("[pid=%d] focus" % pid)


def launch_app(app_id):
    a = app_by_id(app_id)
    if not a:
        return False, "unknown app"
    st = app_status(a)
    if st != "ready":
        return False, {"installing": "Still installing – try again in a minute.",
                       "missing": "Not installed."}.get(st, st)
    kind = a["kind"]
    if kind == "flatpak":
        cmd = ["flatpak", "run", a["flatpak"]]
    elif kind == "web":
        cmd = ["/usr/local/bin/onyx-web", a["id"], a["url"]]
    elif kind == "command":
        cmd = a["command"]
    elif kind == "retro":
        cmd = ["retroarch", "--fullscreen", "--appendconfig", write_ra_cfg()]
    else:
        return False, "unsupported"
    return spawn(a["id"], a["name"], cmd)


def close_running():
    with Hub.lock:
        r = Hub.running
    if r:
        a = app_by_id(r["id"]) or {}
        if a.get("kind") == "flatpak":
            sh(["flatpak", "kill", a["flatpak"]])
        try:
            os.killpg(r["proc"].pid, signal.SIGTERM)
        except Exception:  # noqa: BLE001
            pass
    # Anything else still on the play workspace (e.g. opened via a sign-in callback)
    sway("[workspace=%s] kill" % PLAY_WS)
    return_to_hub()
    return True, "closed"


# ------------------------------------------------------------------ window manager glue
def window_watcher():
    """Move every new app window to the play workspace, fullscreen, focused."""
    while True:
        try:
            p = subprocess.Popen(["swaymsg", "-m", "-t", "subscribe", '["window"]'],
                                 stdout=subprocess.PIPE, text=True)
            for line in p.stdout:
                try:
                    ev = json.loads(line)
                except ValueError:
                    continue
                if ev.get("change") != "new":
                    continue
                c = ev.get("container", {})
                app_id = c.get("app_id") or (c.get("window_properties") or {}).get("class") or ""
                if app_id in EXCLUDED_APP_IDS:
                    continue
                if c.get("pid") == hub_pid() or "ONYX ONE Hub" in (c.get("name") or ""):
                    continue
                con = c.get("id")
                play_has_fullscreen = _play_has_fullscreen(exclude=con)
                cmds = ["[con_id=%d] move container to workspace %s" % (con, PLAY_WS),
                        "workspace %s" % PLAY_WS]
                if not play_has_fullscreen:
                    cmds.append("[con_id=%d] fullscreen enable" % con)
                cmds.append("[con_id=%d] focus" % con)
                sway("; ".join(cmds))
                log("window", con, app_id, "->", PLAY_WS)
        except Exception as e:  # noqa: BLE001
            log("watcher error", e)
        time.sleep(2)


def _play_has_fullscreen(exclude=None):
    rc, out = sh(["swaymsg", "-t", "get_tree", "-r"])
    try:
        tree = json.loads(out)
    except ValueError:
        return False

    def walk(n, in_play=False):
        if n.get("type") == "workspace":
            in_play = n.get("name") == PLAY_WS
        if in_play and n.get("id") != exclude and n.get("fullscreen_mode") and n.get("pid"):
            return True
        return any(walk(k, in_play) for k in n.get("nodes", []) + n.get("floating_nodes", []))
    return walk(tree)


# ------------------------------------------------------------------ retro
def write_ra_cfg():
    """Per-user RetroArch overrides with absolute paths (appended on every launch)."""
    os.makedirs(os.path.dirname(RA_CFG), exist_ok=True)
    for sub in ("bios", "saves", "states", "screenshots"):
        os.makedirs(os.path.join(ROM_DIR, sub), exist_ok=True)
    with open("/etc/onyx-hub/retroarch-onyx.cfg") as f:
        base = f.read()
    user_cores = CORE_DIRS[0]
    os.makedirs(user_cores, exist_ok=True)
    for so in glob.glob("/usr/lib/libretro/*_libretro.so"):
        link = os.path.join(user_cores, os.path.basename(so))
        if not os.path.lexists(link):
            try:
                os.symlink(so, link)
            except OSError:
                pass
    paths = {
        "libretro_directory": user_cores,
        "libretro_info_path": "/usr/share/libretro/info" if os.path.isdir("/usr/share/libretro/info") else os.path.join(HOME, ".config", "retroarch", "info"),
        "system_directory": os.path.join(ROM_DIR, "bios"),
        "savefile_directory": os.path.join(ROM_DIR, "saves"),
        "savestate_directory": os.path.join(ROM_DIR, "states"),
        "screenshot_directory": os.path.join(ROM_DIR, "screenshots"),
        "rgui_browser_directory": ROM_DIR,
    }
    with open(RA_CFG, "w") as f:
        f.write(base)
        for k, v in paths.items():
            f.write('%s = "%s"\n' % (k, v))
    return RA_CFG


def systems():
    return load_conf("systems.json").get("systems", [])


SKIP_DIRS = {"bios", "saves", "states", "screenshots"}


def scan_roms():
    out = []
    for s in systems():
        base = os.path.join(ROM_DIR, s["id"])
        exts = {e.lower() for e in s["exts"]}
        roms = []
        if os.path.isdir(base):
            files = []
            for root, dirs, fs in os.walk(base):
                dirs[:] = [d for d in dirs if not d.startswith(".")]
                if root.count(os.sep) - base.count(os.sep) > 2:
                    continue
                for fn in fs:
                    ext = fn.rsplit(".", 1)[-1].lower() if "." in fn else ""
                    if ext in exts:
                        files.append(os.path.relpath(os.path.join(root, fn), base))
            # Multi-disc / cue sheets: hide entries referenced by a .m3u or .cue sibling
            stems_m3u = {os.path.splitext(f)[0] for f in files if f.lower().endswith(".m3u")}
            for f in sorted(files, key=str.lower):
                stem, ext = os.path.splitext(f)
                if ext.lower() != ".m3u" and re.sub(r"\s*\((Disc|Disk|CD)\s*\d+\)", "", stem, flags=re.I) in stems_m3u:
                    continue
                title = re.sub(r"\s*\[[^\]]*\]", "", os.path.basename(stem)).strip()
                roms.append({"file": f, "title": title})
        core = find_core(s["cores"])
        out.append({"id": s["id"], "name": s["name"], "count": len(roms), "roms": roms,
                    "core": os.path.basename(core).replace("_libretro.so", "") if core else None})
    return out


def launch_rom(system_id, rel):
    s = next((x for x in systems() if x["id"] == system_id), None)
    if not s:
        return False, "unknown system"
    base = os.path.realpath(os.path.join(ROM_DIR, system_id))
    path = os.path.realpath(os.path.join(base, rel))
    if not path.startswith(base + os.sep) or not os.path.isfile(path):
        return False, "ROM not found"
    core = find_core(s["cores"])
    if not core:
        return False, "No emulator installed for %s. Open RetroArch → Online Updater → Core Downloader." % s["name"]
    title = os.path.splitext(os.path.basename(rel))[0]
    return spawn("retro", title, ["retroarch", "--fullscreen", "-L", core, path, "--appendconfig", write_ra_cfg()])


def import_usb():
    if Hub.importing and Hub.importing["state"] == "running":
        return False, "already importing"
    Hub.importing = {"state": "running", "message": "Looking for a USB drive…"}
    threading.Thread(target=_import_usb, daemon=True).start()
    return True, "started"


def _import_usb():
    try:
        rc, out = sh(["lsblk", "-J", "-p", "-o", "NAME,RM,TRAN,FSTYPE,MOUNTPOINT,TYPE"])
        devs = []

        def walk(n, usb=False):
            usb = usb or n.get("tran") == "usb" or n.get("rm") in (True, "1")
            if usb and n.get("fstype") and n.get("type") in ("part", "disk"):
                devs.append(n)
            for k in n.get("children", []) or []:
                walk(k, usb)
        for n in json.loads(out).get("blockdevices", []):
            walk(n)
        if not devs:
            Hub.importing = {"state": "error", "message": "No USB drive found. Plug one in with a ROMs folder."}
            return
        copied = 0
        for d in devs:
            mnt, mounted_here = d.get("mountpoint"), False
            if not mnt:
                rc, o = sh(["udisksctl", "mount", "-b", d["name"], "--no-user-interaction"], timeout=30)
                m = re.search(r" at (/\S+)", o)
                if rc != 0 or not m:
                    continue
                mnt, mounted_here = m.group(1).rstrip("."), True
            src = next((os.path.join(mnt, c) for c in ("ROMs", "roms", "Roms") if os.path.isdir(os.path.join(mnt, c))), None)
            if src:
                Hub.importing = {"state": "running", "message": "Copying ROMs from %s…" % os.path.basename(d["name"])}
                os.makedirs(ROM_DIR, exist_ok=True)
                rc, _ = sh(["rsync", "-r", "--ignore-existing", "--no-perms", src + "/", ROM_DIR + "/"], timeout=7200)
                copied += 1 if rc == 0 else 0
            if mounted_here:
                sh(["udisksctl", "unmount", "-b", d["name"], "--no-user-interaction"], timeout=30)
        Hub.importing = ({"state": "done", "message": "ROMs imported. You can remove the USB drive."} if copied else
                         {"state": "error", "message": "No 'ROMs' folder found on the USB drive."})
    except Exception as e:  # noqa: BLE001
        Hub.importing = {"state": "error", "message": "Import failed: %s" % e}


# ------------------------------------------------------------------ system status & actions
def controllers():
    pads = []
    for ps in glob.glob("/sys/class/power_supply/*"):
        try:
            if open(os.path.join(ps, "scope")).read().strip() != "Device":
                continue
            name = ""
            for f in ("model_name", "manufacturer"):
                fp = os.path.join(ps, f)
                if os.path.exists(fp):
                    name = open(fp).read().strip()
                    break
            cap = os.path.join(ps, "capacity")
            level = int(open(cap).read().strip()) if os.path.exists(cap) else None
            pads.append({"name": name or "Controller", "battery": level})
        except Exception:  # noqa: BLE001
            continue
    wired = glob.glob("/dev/input/by-id/*-event-joystick")
    for w in wired:
        pads.append({"name": "Wired controller", "battery": None})
    if not pads:
        rc, out = sh(["bluetoothctl", "devices", "Connected"], timeout=3)
        for line in out.splitlines():
            if re.search(r"xbox|controller|gamepad", line, re.I):
                pads.append({"name": line.split(" ", 2)[-1], "battery": None})
    return pads


def network():
    rc, out = sh(["nmcli", "-t", "-f", "TYPE,STATE", "device"], timeout=3)
    kinds = [l.split(":")[0] for l in out.splitlines() if l.endswith(":connected")]
    if "ethernet" in kinds:
        return {"type": "ethernet"}
    if "wifi" in kinds:
        rc, o = sh(["nmcli", "-t", "-f", "ACTIVE,SIGNAL", "dev", "wifi"], timeout=3)
        sig = next((int(l.split(":")[1]) for l in o.splitlines() if l.startswith("yes:")), None)
        return {"type": "wifi", "signal": sig}
    return {"type": "offline"}


def status():
    with Hub.lock:
        r = Hub.running
        running = {"id": r["id"], "name": r["name"]} if r and r["proc"].poll() is None else None
    other = open("/run/onyx/other-os").read().strip() if os.path.exists("/run/onyx/other-os") else None
    return {
        "running": running,
        "controllers": cached("pads", 3, controllers),
        "network": cached("net", 5, network),
        "other_os": other,
        "importing": Hub.importing,
        "version": VERSION,
        "rom_dir": ROM_DIR,
    }


def term(cmd):
    """Run a maintenance tool in a fullscreen terminal on the tools workspace."""
    def run():
        subprocess.run(["foot", "--app-id", "gfn-term"] + cmd)
        return_to_hub()
    sway("workspace tools")
    threading.Thread(target=run, daemon=True).start()


def audio_sinks():
    rc, out = sh(["pactl", "-f", "json", "list", "sinks"])
    rc2, default = sh(["pactl", "get-default-sink"])
    try:
        sinks = json.loads(out)
    except ValueError:
        sinks = []
    return [{"name": s["name"], "description": s.get("description", s["name"]),
             "default": s["name"] == default.strip()} for s in sinks]


def action(name, arg=None):
    if name == "pair":
        term(["/usr/local/bin/gfn-btpair"])
    elif name == "network":
        term(["nmtui"])
    elif name == "update":
        term(["/usr/local/bin/onyx-update"])
    elif name == "terminal":
        term([])
    elif name == "audio" and arg:
        sh(["pactl", "set-default-sink", arg])
    elif name == "switch":
        rc, _ = sh(["sudo", "-n", "/usr/local/bin/onyx-bootmenu", "next-other"])
        if rc != 0:
            return False, "Couldn't switch systems"
        sh(["systemctl", "reboot"])
    elif name == "restart":
        sh(["systemctl", "reboot"])
    elif name == "poweroff":
        sh(["systemctl", "poweroff"])
    elif name == "close":
        return close_running()
    elif name == "import":
        return import_usb()
    else:
        return False, "unknown action"
    return True, "ok"


# ------------------------------------------------------------------ HTTP
class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=UI_DIR, **kw)

    def log_message(self, fmt, *args):  # quiet
        pass

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def _json(self, obj, code=200):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        try:
            return json.loads(self.rfile.read(n) or b"{}")
        except ValueError:
            return {}

    def do_GET(self):
        if self.path == "/api/apps":
            return self._json({"apps": apps()})
        if self.path == "/api/status":
            return self._json(status())
        if self.path == "/api/roms":
            return self._json({"systems": scan_roms(), "rom_dir": ROM_DIR})
        if self.path == "/api/audio":
            return self._json({"sinks": audio_sinks()})
        return super().do_GET()

    def do_POST(self):
        # Only the local UI may call the API.
        if self.client_address[0] not in ("127.0.0.1", "::1"):
            return self._json({"ok": False, "message": "forbidden"}, 403)
        b = self._body()
        if self.path == "/api/launch":
            ok, msg = launch_app(b.get("id", ""))
        elif self.path == "/api/launch-rom":
            ok, msg = launch_rom(b.get("system", ""), b.get("file", ""))
        elif self.path == "/api/action":
            ok, msg = action(b.get("name", ""), b.get("arg"))
        else:
            return self._json({"ok": False, "message": "not found"}, 404)
        return self._json({"ok": ok, "message": msg}, 200 if ok else 409)


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def main():
    threading.Thread(target=window_watcher, daemon=True).start()
    os.makedirs(ROM_DIR, exist_ok=True)
    for s in systems():
        os.makedirs(os.path.join(ROM_DIR, s["id"]), exist_ok=True)
    for sub in SKIP_DIRS:
        os.makedirs(os.path.join(ROM_DIR, sub), exist_ok=True)
    log("hub server on 127.0.0.1:%d, ROMs in %s" % (PORT, ROM_DIR))
    Server(("127.0.0.1", PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()
