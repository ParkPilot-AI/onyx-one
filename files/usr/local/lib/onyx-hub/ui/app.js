/* ONYX ONE hub UI – controller-first navigation (Gamepad API), keyboard/remote fallback. */
"use strict";

const ICONS = {
  cloud: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M7 18h10.5a4.5 4.5 0 0 0 .6-8.96A6 6 0 0 0 6.4 9.6 4.2 4.2 0 0 0 7 18z"/><path d="M10 13.5l2-2 2 2M12 11.5V16"/></svg>',
  retro: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M6.5 8h11a4 4 0 0 1 3.9 4.8l-.9 4.4a2.3 2.3 0 0 1-4 1L15 16.5H9l-1.5 1.7a2.3 2.3 0 0 1-4-1l-.9-4.4A4 4 0 0 1 6.5 8z"/><path d="M8 11v3M6.5 12.5h3"/><circle cx="15.5" cy="11.5" r=".6" fill="currentColor"/><circle cx="17.3" cy="13.3" r=".6" fill="currentColor"/></svg>',
  home: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/><path d="M10 8.5l4 1.5-4 1.5z" fill="currentColor"/></svg>',
  pad: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M6.5 8h11a4 4 0 0 1 3.9 4.8l-.9 4.4a2.3 2.3 0 0 1-4 1L15 16.5H9l-1.5 1.7a2.3 2.3 0 0 1-4-1l-.9-4.4A4 4 0 0 1 6.5 8z"/><path d="M8 11v3M6.5 12.5h3"/></svg>',
  bt: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M7 7l10 10-5 4V3l5 4L7 17"/></svg>',
  audio: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9h4l5-4v14l-5-4H4z"/><path d="M16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12"/></svg>',
  wifi: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M2.5 9a14 14 0 0 1 19 0M5.5 12.5a9.5 9.5 0 0 1 13 0M8.6 16a5 5 0 0 1 6.8 0"/><circle cx="12" cy="19" r="1" fill="currentColor"/></svg>',
  eth: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="4" width="14" height="12" rx="1.5"/><path d="M9 16v4h6v-4M9 8v3M12 8v3M15 8v3"/></svg>',
  offline: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"><path d="M3 3l18 18M8.6 16a5 5 0 0 1 6.8 0M5.5 12.5a9.5 9.5 0 0 1 4-2.2M2.5 9a14 14 0 0 1 5.3-3.2"/></svg>',
  update: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v11M7.5 10.5L12 15l4.5-4.5M5 19h14"/></svg>',
  swap: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M4 8h13l-3.5-3.5M20 16H7l3.5 3.5"/></svg>',
  restart: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.3-5.7M20 4v4.5h-4.5"/></svg>',
  power: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"><path d="M12 3v8M6.3 6.6a8 8 0 1 0 11.4 0"/></svg>',
  usb: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v15M9 6l3-3 3 3M7 11v2.5l5 3 5-3V11"/><circle cx="12" cy="20" r="1.6"/></svg>',
};

const $ = (id) => document.getElementById(id);
const state = {
  view: "home", zone: "tiles",
  apps: [], tile: 0, pills: [], pill: 0,
  systems: [], sys: 0, rom: 0, romDir: "~/ROMs",
  modal: null, modalIdx: 0,
  status: {}, launching: null,
};

// ------------------------------------------------------------------ api
async function api(path, body) {
  const opt = body ? { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) } : {};
  const r = await fetch(path, opt);
  return r.json().catch(() => ({}));
}

function toast(msg, ms = 3500) {
  const t = $("toast"); t.textContent = msg; t.classList.remove("hidden");
  clearTimeout(toast._t); toast._t = setTimeout(() => t.classList.add("hidden"), ms);
}

// ------------------------------------------------------------------ home
function buildPills() {
  const p = [
    { id: "pair", label: "Pair controller", icon: "bt" },
    { id: "audio", label: "Audio output", icon: "audio" },
    { id: "network", label: "Network", icon: "wifi" },
    { id: "update", label: "Update", icon: "update" },
  ];
  if (state.status.other_os) p.push({ id: "switch", label: "Switch to " + state.status.other_os, icon: "swap" });
  p.push({ id: "restart", label: "Restart", icon: "restart" }, { id: "poweroff", label: "Power off", icon: "power" });
  state.pills = p;
  state.pill = Math.min(state.pill, p.length - 1);
}

function renderHome() {
  const tiles = $("tiles");
  tiles.innerHTML = state.apps.map((a, i) => `
    <div class="tile ${a.status !== "ready" ? "unavailable" : ""} ${state.zone === "tiles" && i === state.tile ? "focus" : ""}">
      <div class="ico">${ICONS[a.icon] || ICONS.cloud}</div>
      ${a.status === "installing" ? '<div class="badge">Installing</div>' : a.status === "missing" ? '<div class="badge">Not installed</div>' : ""}
      <div><div class="name">${esc(a.name)}</div><div class="prov">${esc(a.provider || "")}</div></div>
    </div>`).join("");
  scrollTiles();
  buildPills();
  $("pills").innerHTML = state.pills.map((p, i) =>
    `<div class="pill ${state.zone === "pills" && i === state.pill ? "focus" : ""}">${ICONS[p.icon]}<span>${esc(p.label)}</span></div>`).join("");

  const a = state.apps[state.tile];
  if (state.zone === "tiles" && a) {
    $("hero-provider").textContent = a.provider || "";
    $("hero-title").textContent = a.name;
    $("hero-tagline").textContent = a.tagline || "";
    const chip = $("hero-chip");
    chip.className = "chip" + (a.status === "ready" ? "" : " warn");
    chip.textContent = { ready: a.kind === "retro" ? "Open library" : "Ready to play", installing: "Installing…", missing: "Not installed" }[a.status] || "";
  } else if (state.zone === "pills") {
    const p = state.pills[state.pill];
    $("hero-provider").textContent = "System";
    $("hero-title").textContent = p.label;
    $("hero-tagline").textContent = {
      pair: "Hold the pair button on an Xbox controller until the logo flashes fast. With no controller connected, it pairs by itself.",
      audio: "Choose where sound plays: TV, AV receiver or headset.",
      network: "Connect to Wi-Fi or check your connection. Ethernet gives the best stream.",
      update: "Update ONYX ONE, drivers and apps. A keyboard is needed for your password.",
      switch: "Restart into " + (state.status.other_os || "the other system") + ".",
      restart: "Restart ONYX ONE.",
      poweroff: "Turn ONYX ONE off.",
    }[p.id] || "";
    $("hero-chip").textContent = "";
  }
  hints(state.zone === "tiles" ? [["a", "Select"]] : [["a", "Select"], ["b", "Back"]]);
}

// Keep the focused tile on screen: slide the strip once focus passes the middle.
function scrollTiles() {
  const strip = $("tiles"), el = strip.children[state.tile];
  if (!el) return;
  const view = strip.parentElement.clientWidth;
  const step = el.offsetWidth + parseFloat(getComputedStyle(strip).columnGap || 0);
  const maxShift = Math.max(0, strip.scrollWidth - view + step * 0.5);
  const shift = clamp(el.offsetLeft - view * 0.42 + el.offsetWidth / 2, 0, maxShift);
  strip.style.transform = `translateX(${-shift}px)`;
}

// ------------------------------------------------------------------ retro
async function openRetro() {
  const r = await api("/api/roms");
  state.romDir = r.rom_dir || state.romDir;
  const all = r.systems || [];
  state.systems = all.filter((s) => s.count > 0);
  state.sys = 0; state.rom = 0; state.zone = "systems";
  setView("retro");
}

function renderRetro() {
  const total = state.systems.reduce((n, s) => n + s.count, 0);
  $("retro-sub").textContent = total ? `${total} games across ${state.systems.length} systems` : "";
  if (!state.systems.length) {
    $("retro-title").textContent = "Add your games";
    $("systems").innerHTML = "";
    $("roms").innerHTML = `<div class="empty">
      Put ROMs in <code>${esc(state.romDir)}/&lt;system&gt;</code> – for example <code>snes</code>, <code>gba</code>, <code>psx</code>, <code>megadrive</code>, <code>arcade</code>.<br><br>
      Or copy them into a folder called <code>ROMs</code> on a USB drive (with the same system folders inside), plug it in and press <b>Y</b> to import.<br><br>
      BIOS files go in <code>${esc(state.romDir)}/bios</code>.</div>`;
    hints([["y", "Import from USB"], ["x", "RetroArch menu"], ["b", "Back"]]);
    return;
  }
  const s = state.systems[state.sys];
  $("retro-title").textContent = s.name;
  $("systems").innerHTML = windowed(state.systems, state.sys, 14).map(({ item, i }) =>
    `<div class="sys ${i === state.sys ? (state.zone === "systems" ? "focus" : "sel") : ""}"><span>${esc(item.name)}</span><span class="n">${item.count}</span></div>`).join("");
  $("roms").innerHTML = windowed(s.roms, state.rom, 14).map(({ item, i }) =>
    `<div class="rom ${state.zone === "roms" && i === state.rom ? "focus" : ""}"><span>${esc(item.title)}</span>${i === state.rom && state.zone === "roms" && s.core ? `<span class="core">${esc(s.core)}</span>` : ""}</div>`).join("")
    + (s.core ? "" : `<div class="empty">No emulator core installed for ${esc(s.name)}. Press <b>X</b> for RetroArch → Online Updater → Core Downloader.</div>`);
  hints(state.zone === "roms" ? [["a", "Play"], ["y", "Import from USB"], ["b", "Back"]]
                              : [["a", "Open"], ["y", "Import from USB"], ["x", "RetroArch menu"], ["b", "Back"]]);
}

function windowed(list, focus, size) {
  const start = Math.max(0, Math.min(focus - Math.floor(size / 2), list.length - size));
  return list.slice(start, start + size).map((item, k) => ({ item, i: start + k }));
}

// ------------------------------------------------------------------ modal
function openModal(title, text, items, onPick) {
  state.modal = { title, text, items, onPick, prevZone: state.zone };
  state.modalIdx = Math.max(0, items.findIndex((x) => x.current));
  state.zone = "modal";
  renderModal();
}
function renderModal() {
  const m = state.modal;
  $("modal").classList.toggle("hidden", !m);
  if (!m) return;
  $("modal-title").textContent = m.title;
  $("modal-text").textContent = m.text || "";
  $("modal-items").innerHTML = m.items.map((it, i) =>
    `<div class="rom ${i === state.modalIdx ? "focus" : ""} ${it.current ? "current" : ""}"><span>${esc(it.label)}</span></div>`).join("");
  hints([["a", "Select"], ["b", "Cancel"]]);
}
function closeModal() {
  if (!state.modal) return;
  state.zone = state.modal.prevZone; state.modal = null;
  $("modal").classList.add("hidden"); render();
}

// ------------------------------------------------------------------ actions
async function launch(app) {
  if (app.kind === "retro") return openRetro();
  if (app.status !== "ready") return toast(app.status === "installing" ? `${app.name} is still installing.` : `${app.name} isn't installed.`);
  showLaunching(app.name);
  const r = await api("/api/launch", { id: app.id });
  if (!r.ok) { hideLaunching(); toast(r.message || "Couldn't start " + app.name); }
}

async function launchRom(system, rom) {
  showLaunching(rom.title);
  const r = await api("/api/launch-rom", { system: system.id, file: rom.file });
  if (!r.ok) { hideLaunching(); toast(r.message || "Couldn't start the game"); }
}

async function pillAction(p) {
  if (p.id === "audio") {
    const r = await api("/api/audio");
    const items = (r.sinks || []).map((s) => ({ label: s.description, value: s.name, current: s.default }));
    if (!items.length) return toast("No audio outputs found.");
    return openModal("Audio output", "Where should sound play?", items, async (it) => {
      await api("/api/action", { name: "audio", arg: it.value }); toast("Sound now plays on " + it.label);
    });
  }
  if (["restart", "poweroff", "switch"].includes(p.id)) {
    return openModal(p.label + "?", "", [{ label: p.label, value: p.id }, { label: "Cancel", value: null }], async (it) => {
      if (it.value) await api("/api/action", { name: it.value });
    });
  }
  const r = await api("/api/action", { name: p.id });
  if (!r.ok) toast(r.message || "Something went wrong");
}

async function importUsb() {
  const r = await api("/api/action", { name: "import" });
  toast(r.ok ? "Importing ROMs from USB…" : r.message);
}

function showLaunching(name) {
  state.launching = { name, since: Date.now() };
  $("launching-text").textContent = "Starting " + name + "…";
  $("launching").classList.remove("hidden");
}
function hideLaunching() { state.launching = null; $("launching").classList.add("hidden"); }

// ------------------------------------------------------------------ navigation
function move(dx, dy) {
  if (state.zone === "modal") { state.modalIdx = clamp(state.modalIdx + dy + dx, 0, state.modal.items.length - 1); return renderModal(); }
  if (state.view === "home") {
    if (state.zone === "tiles") {
      if (dy > 0) state.zone = "pills";
      else state.tile = clamp(state.tile + dx, 0, state.apps.length - 1);
    } else {
      if (dy < 0) state.zone = "tiles";
      else state.pill = clamp(state.pill + dx, 0, state.pills.length - 1);
    }
  } else if (state.view === "retro" && state.systems.length) {
    if (state.zone === "systems") {
      if (dx > 0) { state.zone = "roms"; state.rom = 0; }
      else if (dy) { state.sys = clamp(state.sys + dy, 0, state.systems.length - 1); state.rom = 0; }
    } else {
      const n = state.systems[state.sys].roms.length;
      if (dx < 0) state.zone = "systems";
      else if (dy) state.rom = clamp(state.rom + dy, 0, n - 1);
      else if (dx > 0) state.rom = clamp(state.rom + 10, 0, n - 1);
    }
  }
  render();
}

function press(btn) {
  if (state.launching) return;
  if (state.zone === "modal") {
    if (btn === "a") { const it = state.modal.items[state.modalIdx]; const fn = state.modal.onPick; closeModal(); fn(it); }
    else if (btn === "b") closeModal();
    return;
  }
  if (state.view === "home") {
    if (btn === "a") {
      if (state.zone === "tiles") launch(state.apps[state.tile]);
      else pillAction(state.pills[state.pill]);
    } else if (btn === "b" && state.zone === "pills") { state.zone = "tiles"; render(); }
  } else if (state.view === "retro") {
    if (btn === "b") {
      if (state.zone === "roms") state.zone = "systems";
      else { state.zone = "tiles"; setView("home"); }
      render();
    } else if (btn === "y") importUsb();
    else if (btn === "x") launchRetroMenu();
    else if (btn === "a" && state.systems.length) {
      if (state.zone === "systems") { state.zone = "roms"; state.rom = 0; render(); }
      else { const s = state.systems[state.sys]; const rom = s.roms[state.rom]; if (rom) launchRom(s, rom); }
    }
  }
}

async function launchRetroMenu() {
  showLaunching("RetroArch");
  const r = await api("/api/launch", { id: "retro" });
  if (!r.ok) { hideLaunching(); toast(r.message || "Couldn't start RetroArch"); }
}

function setView(v) {
  state.view = v;
  for (const el of document.querySelectorAll(".view")) el.classList.toggle("active", el.id === v);
  render();
}
function render() { state.view === "home" ? renderHome() : renderRetro(); if (state.modal) renderModal(); }
function hints(list) {
  $("hints").innerHTML = list.map(([b, t]) => `<div class="hint"><span class="btn ${b}">${b.toUpperCase()}</span>${esc(t)}</div>`).join("");
}
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

// keyboard / TV remote
addEventListener("keydown", (e) => {
  const k = e.key;
  if (k === "ArrowLeft") move(-1, 0); else if (k === "ArrowRight") move(1, 0);
  else if (k === "ArrowUp") move(0, -1); else if (k === "ArrowDown") move(0, 1);
  else if (k === "Enter" || k === " ") press("a");
  else if (k === "Escape" || k === "Backspace" || k === "BrowserBack") press("b");
  else if (k === "y" || k === "Y") press("y"); else if (k === "x" || k === "X") press("x");
  else return;
  e.preventDefault();
});

// gamepads (standard mapping: 0 A, 1 B, 2 X, 3 Y, 12-15 d-pad)
const held = {};
function pollPads() {
  if (!document.hidden) {
    const now = performance.now();
    const pads = navigator.getGamepads ? [...navigator.getGamepads()].filter(Boolean) : [];
    const want = { a: false, b: false, x: false, y: false, up: false, down: false, left: false, right: false };
    for (const p of pads) {
      const b = (i) => p.buttons[i] && p.buttons[i].pressed;
      const ax = p.axes[0] || 0, ay = p.axes[1] || 0;
      want.a ||= b(0); want.b ||= b(1); want.x ||= b(2); want.y ||= b(3);
      want.up ||= b(12) || ay < -0.6; want.down ||= b(13) || ay > 0.6;
      want.left ||= b(14) || ax < -0.6; want.right ||= b(15) || ax > 0.6;
    }
    for (const [k, on] of Object.entries(want)) {
      const h = held[k];
      if (!on) { delete held[k]; continue; }
      const dir = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] }[k];
      if (!h) { held[k] = { next: now + 380 }; dir ? move(...dir) : press(k); }
      else if (dir && now >= h.next) { h.next = now + 110; move(...dir); }
    }
  }
  requestAnimationFrame(pollPads);
}

// ------------------------------------------------------------------ status bar
function renderStatus() {
  const s = state.status;
  $("pads").innerHTML = (s.controllers || []).slice(0, 4).map((p) => {
    const b = p.battery;
    const batt = b == null ? "" : `<span class="batt ${b <= 20 ? "low" : ""}"><i style="width:${Math.max(8, b)}%"></i></span>`;
    return `<div class="pad on" title="${esc(p.name)}">${ICONS.pad}${batt}</div>`;
  }).join("") || `<div class="pad">${ICONS.pad}<span>No controller</span></div>`;
  const n = s.network || {};
  $("net").innerHTML = n.type === "ethernet" ? ICONS.eth : n.type === "wifi" ? ICONS.wifi : ICONS.offline;
}
function tickClock() {
  const d = new Date();
  $("clock").textContent = d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
}

async function refresh() {
  try {
    state.status = await api("/api/status");
    renderStatus();
    if (state.launching && !state.status.running && Date.now() - state.launching.since > 8000) hideLaunching();
    const imp = state.status.importing;
    if (imp && imp.state !== "running" && imp.message !== refresh._lastImport) {
      refresh._lastImport = imp.message; toast(imp.message, 5000);
      if (state.view === "retro" && imp.state === "done") openRetro();
    }
    if (state.view === "home" && state.zone !== "modal") {
      const r = await api("/api/apps");
      state.apps = r.apps || state.apps;
      state.tile = clamp(state.tile, 0, Math.max(0, state.apps.length - 1));
      renderHome();
    }
  } catch (e) { /* backend restarting */ }
}

document.addEventListener("visibilitychange", () => { if (!document.hidden) { hideLaunching(); refresh(); } });

(async function init() {
  const r = await api("/api/apps").catch(() => ({ apps: [] }));
  state.apps = r.apps || [];
  await refresh();
  render(); tickClock();
  setInterval(tickClock, 5000);
  setInterval(refresh, 3000);
  requestAnimationFrame(pollPads);
})();
