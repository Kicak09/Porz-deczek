"use strict";
/* Porządek — interfejs. Czysty JS, bez zależności. */
const TOKEN = document.querySelector('meta[name="porzadek-token"]').content;
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const PAGE = 150;

const st = {
  cfg: null, roots: [], plan: null, komp: null, unlocked: new Set(), page: 0, filtered: [],
  jobTimer: null, onJobDone: null,
};

const STATUS_LABEL = {
  OK: "do wykonania", ZOSTAW: "zostaje", ROZPAKUJ: "rozpakowywany", ZABLOKOWANE: "zablokowane",
  NIEAKTUALNE: "nieaktualne", WYMAGA_POBRANIA: "wymaga pobrania", BLAD: "błąd",
};

// ------------------------------------------------------------------ API
async function api(path, body) {
  const opt = { headers: { "X-Token": TOKEN } };
  if (body !== undefined) {
    opt.method = "POST";
    opt.headers["Content-Type"] = "application/json";
    opt.body = JSON.stringify(body);
  }
  const r = await fetch(path, opt);
  let data = null;
  try { data = await r.json(); } catch (_) { /* brak treści */ }
  if (!r.ok) {
    const e = new Error((data && data.blad) || `Błąd HTTP ${r.status}`);
    e.status = r.status; e.data = data;
    throw e;
  }
  return data;
}

function toast(msg, ms = 3500) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.remove("hidden");
  clearTimeout(t._h);
  t._h = setTimeout(() => t.classList.add("hidden"), ms);
}
function fail(e) { toast("⚠ " + (e.message || e), 6000); console.error(e); }

function modal(title, html, actions = []) {
  $("#modal-title").textContent = title;
  $("#modal-body").innerHTML = html;
  const box = $("#modal-actions");
  box.innerHTML = "";
  for (const a of actions) {
    const b = document.createElement("button");
    b.className = "btn " + (a.cls || "");
    b.textContent = a.label;
    b.addEventListener("click", () => a.fn());
    box.appendChild(b);
  }
  $("#modal").classList.remove("hidden");
}
function closeModal() { $("#modal").classList.add("hidden"); }
$("#modal-x").addEventListener("click", closeModal);
document.addEventListener("keydown", (e) => { if (e.key === "Escape") closeModal(); });

function fmtBytes(b) {
  if (!b) return "0 B";
  const u = ["B", "KB", "MB", "GB", "TB"]; let i = 0;
  while (b >= 1024 && i < u.length - 1) { b /= 1024; i++; }
  return b.toFixed(i ? 1 : 0) + " " + u[i];
}

// ------------------------------------------------------------------ zakładki
function showTab(name) {
  $$(".tab").forEach((t) => t.classList.toggle("active", t.dataset.tab === name));
  $$(".panel").forEach((p) => p.classList.toggle("hidden", p.id !== "tab-" + name));
  if (name === "historia") loadHistory();
}
$$(".tab").forEach((t) => t.addEventListener("click", () => showTab(t.dataset.tab)));

// ------------------------------------------------------------------ zadania w tle
function watchJob(view, title, onDone) {
  st.onJobDone = onDone;
  $("#job-title").textContent = title;
  $("#job").classList.remove("hidden");
  clearInterval(st.jobTimer);
  const tick = async () => {
    let j;
    try { j = await api("/api/zadanie"); } catch (e) { return; }
    if (!j) return;
    const p = j.postep || {};
    $("#job-text").textContent = p.tekst || "";
    const bar = $("#job-bar").parentElement;
    if (p.n) { bar.classList.remove("indet"); $("#job-bar").style.width = Math.round((100 * p.i) / p.n) + "%"; $("#job-text").textContent = `${p.i}/${p.n} · ${p.tekst || ""}`; }
    else { bar.classList.add("indet"); if (p.folderow) $("#job-text").textContent = `${p.folderow} folderów, ${p.plikow} plików · ${p.tekst || ""}`; }
    if (j.gotowe) {
      clearInterval(st.jobTimer);
      $("#job").classList.add("hidden");
      if (j.blad) fail(j.blad);
      else if (st.onJobDone) st.onJobDone(j.wynik);
    }
  };
  st.jobTimer = setInterval(tick, 400);
  tick();
}
$("#job-cancel").addEventListener("click", () => api("/api/zadanie/anuluj", {}).then(() => toast("Przerywanie… (bieżący krok zostanie dokończony)")));

// ------------------------------------------------------------------ start
async function init() {
  const s = await api("/api/stan");
  st.cfg = s.konfiguracja;
  st.roots = (st.cfg.ostatnie_korzenie || []).map((r) => ({ ...r }));
  $("#cel").value = st.cfg.cel_bazowy || "";
  renderRoots();
  renderScans(s.skany);
  fillSettings(s);
  const n = $("#notices");
  n.innerHTML = (s.komunikaty || []).map((m) => `<div class="notice warn">${esc(m)}</div>`).join("");
  if (s.zadanie && !s.zadanie.gotowe) watchJob(s.zadanie, "Trwa zadanie", () => init());
  if (s.ma_plan) {
    const k = await api("/api/sesja/kompilacja", {});
    if (k) { st.unlocked = new Set(k.odblokowania || []); applyKomp(k); }
  }
}

// ------------------------------------------------------------------ SKAN
function renderRoots() {
  const box = $("#roots");
  if (!st.roots.length) { box.innerHTML = `<p class="muted">Nie dodano jeszcze folderów.</p>`; return; }
  box.innerHTML = st.roots.map((r, i) => `
    <div class="root">
      <span class="path mono">${esc(r.sciezka)}</span>
      <select data-i="${i}" class="r-rola">
        <option value="zwykly" ${r.rola !== "balagan" ? "selected" : ""}>folder zwykły</option>
        <option value="balagan" ${r.rola === "balagan" ? "selected" : ""}>strefa bałaganu</option>
      </select>
      <label class="chk"><input type="checkbox" class="r-priv" data-i="${i}" ${r.prywatny ? "checked" : ""}> prywatny</label>
      <button class="btn small danger-ghost r-del" data-i="${i}">Usuń</button>
    </div>`).join("");
  $$(".r-rola", box).forEach((el) => el.addEventListener("change", () => { st.roots[el.dataset.i].rola = el.value; }));
  $$(".r-priv", box).forEach((el) => el.addEventListener("change", () => { st.roots[el.dataset.i].prywatny = el.checked; }));
  $$(".r-del", box).forEach((el) => el.addEventListener("click", () => { st.roots.splice(+el.dataset.i, 1); renderRoots(); }));
}
function addRoot(p) {
  p = (p || "").trim().replace(/^"|"$/g, "");
  if (!p) return;
  if (st.roots.some((r) => r.sciezka.toLowerCase() === p.toLowerCase())) return toast("Ten folder już jest na liście");
  const low = p.toLowerCase();
  const messy = /(downloads|pobrane|desktop|pulpit)\/?$/.test(low.replace(/\\/g, "/"));
  st.roots.push({ sciezka: p, rola: messy ? "balagan" : "zwykly", prywatny: false });
  renderRoots();
  if (/^[a-z]:[\\/]?$/i.test(p) || p === "/") {
    toast("Skanujesz cały dysk: foldery systemowe i programów (Windows, Program Files, AppData, Games…) zostaną pominięte. Lepiej wskazać konkretne foldery z danymi.", 9000);
  }
}
$("#root-add").addEventListener("click", () => { addRoot($("#root-input").value); $("#root-input").value = ""; });
$("#root-input").addEventListener("keydown", (e) => { if (e.key === "Enter") $("#root-add").click(); });
$("#root-browse").addEventListener("click", () => browse((p) => addRoot(p)));
$("#cel-browse").addEventListener("click", () => browse((p) => { $("#cel").value = p; }));

async function browse(onPick, start) {
  let data;
  try { data = await api("/api/katalogi", { sciezka: start || "" }); } catch (e) { return fail(e); }
  const html = `
    <div class="chips">${data.skroty.map((s) => `<button class="btn small ghost b-go" data-p="${esc(s.sciezka)}">${esc(s.etykieta)}</button>`).join("")}</div>
    <div class="row gap"><input id="b-path" class="grow mono" value="${esc(data.sciezka)}"><button id="b-open" class="btn small">Otwórz</button></div>
    <div class="browser-list">
      ${data.nadrzedny ? `<div class="b-go" data-p="${esc(data.nadrzedny)}">⬑ ..</div>` : ""}
      ${data.foldery.map((f) => `<div class="b-go" data-p="${esc(data.sciezka.replace(/\/$/, "") + "/" + f)}">▸ ${esc(f)}</div>`).join("") || `<p class="muted" style="padding:8px">Brak podfolderów</p>`}
    </div>`;
  modal("Wybierz folder", html, [
    { label: "Anuluj", cls: "ghost", fn: closeModal },
    { label: "Wybierz ten folder", cls: "primary", fn: () => { closeModal(); onPick($("#b-path").value); } },
  ]);
  $$(".b-go", $("#modal-body")).forEach((el) => el.addEventListener("click", () => browse(onPick, el.dataset.p)));
  $("#b-open").addEventListener("click", () => browse(onPick, $("#b-path").value));
}

$("#btn-scan").addEventListener("click", async () => {
  if (!st.roots.length) return toast("Dodaj co najmniej jeden folder.");
  try {
    const v = await api("/api/skanuj", { korzenie: st.roots, cel_bazowy: $("#cel").value });
    watchJob(v, "Skanowanie (tylko odczyt)", async (w) => {
      $("#scan-result").innerHTML = `
        <div class="notice ok">Skan gotowy: <b>${w.statystyki.folderow}</b> folderów, <b>${w.statystyki.plikow}</b> plików,
          ${w.statystyki.kart_folderow} wizytówek, ${w.statystyki.luznych} luźnych plików (${w.statystyki.czas_s} s).
          ${w.pominiete ? `Pominięto ${w.pominiete} niedostępnych elementów.` : ""}
          <div class="row gap" style="margin-top:8px">
            <a class="btn primary" href="/api/skan/pobierz?id=${encodeURIComponent(w.skan_id)}&t=${encodeURIComponent(TOKEN)}">Pobierz skan.json</a>
            <button class="btn ghost" id="copy-prompt-2">Kopiuj prompt dla AI</button>
          </div>
          <p class="muted" style="margin:8px 0 0">Następny krok: wyślij skan.json do czatu z AI razem z promptem, a otrzymany plan.json wczytaj w zakładce 2.</p>
        </div>`;
      $("#copy-prompt-2").addEventListener("click", copyPrompt);
      const s = await api("/api/stan");
      renderScans(s.skany);
    });
  } catch (e) { fail(e); }
});

function renderScans(list) {
  $("#scans").innerHTML = (list || []).length ? list.map((s) => `
    <div class="op"><div class="row space">
      <div><h3>${esc(s.skan_id)}</h3><div class="meta muted">${esc((s.korzenie || []).join(" · "))}</div>
        <div class="muted">${s.statystyki ? `${s.statystyki.folderow} folderów, ${s.statystyki.plikow} plików` : ""}</div></div>
      <a class="btn small ghost" href="/api/skan/pobierz?id=${encodeURIComponent(s.skan_id)}&t=${encodeURIComponent(TOKEN)}">Pobierz skan.json</a>
    </div></div>`).join("") : `<p class="muted">Brak skanów.</p>`;
}

// ------------------------------------------------------------------ prompt / piaskownica
async function copyPrompt() {
  try {
    const { tekst } = await api("/api/prompt");
    try { await navigator.clipboard.writeText(tekst); toast("Skopiowano prompt. Wklej go do czatu razem z plikiem skan.json."); }
    catch (_) {
      modal("Prompt dla AI", `<p class="muted">Schowek niedostępny — zaznacz i skopiuj ręcznie:</p><textarea class="mono" rows="18" readonly>${esc(tekst)}</textarea>`,
        [{ label: "Zamknij", fn: closeModal }]);
    }
  } catch (e) { fail(e); }
}
$("#btn-prompt").addEventListener("click", copyPrompt);

$("#btn-sandbox").addEventListener("click", () => {
  modal("Tryb Piaskownicy", `
    <p>Aplikacja utworzy w swoim katalogu danych folder z <b>pustymi atrapami plików</b>: bałagan w „Pobrane” i „Pulpit”,
    sesję zdjęciową RAW/JPG, folder z <span class="mono">_NIE_RUSZAJ.txt</span>, projekt kodu i folder do rozpakowania.
    Następnie przeskanuje go i wczyta przykładowy plan.json.</p>
    <p class="muted">Twoje prawdziwe pliki nie są w żaden sposób dotykane. Możesz przetestować pełną pętlę: podgląd → wykonanie → cofnięcie.</p>`,
    [{ label: "Anuluj", cls: "ghost", fn: closeModal },
     { label: "Utwórz piaskownicę", cls: "primary", fn: async () => {
        closeModal();
        try {
          const v = await api("/api/piaskownica", {});
          watchJob(v, "Piaskownica", async (w) => {
            toast("Piaskownica gotowa: " + w.katalog, 6000);
            const k = await api("/api/sesja/kompilacja", {});
            st.unlocked = new Set();
            applyKomp(k);
            showTab("plan");
          });
        } catch (e) { fail(e); }
     } }]);
});

// ------------------------------------------------------------------ PLAN
$("#plan-file").addEventListener("change", (e) => {
  const f = e.target.files[0];
  if (!f) return;
  const r = new FileReader();
  r.onload = () => { $("#plan-text").value = r.result; loadPlan(); };
  r.readAsText(f, "utf-8");
  e.target.value = "";
});
$("#plan-load").addEventListener("click", loadPlan);

async function loadPlan() {
  const tekst = $("#plan-text").value;
  if (!tekst.trim()) return toast("Wklej treść plan.json lub wybierz plik.");
  try {
    const k = await api("/api/plan/wczytaj", { tekst });
    st.unlocked = new Set();
    applyKomp(k);
    if (k.ok) toast("Plan wczytany i sprawdzony.");
  } catch (e) { fail(e); }
}

function renderIssues(k) {
  const parts = [];
  if (k.bledy && k.bledy.length) {
    parts.push(`<div class="notice bad"><b>Plan zawiera błędy (${k.bledy.length}) — nic nie zostanie wykonane, dopóki ich nie poprawisz:</b>
      <ul>${k.bledy.map((b) => `<li><code>${esc(b.gdzie)}</code>: ${esc(b.komunikat)}</li>`).join("")}</ul></div>`);
  }
  if (k.ostrzezenia && k.ostrzezenia.length) {
    parts.push(`<div class="notice warn"><b>Ostrzeżenia:</b><ul>${k.ostrzezenia.map((b) => `<li><code>${esc(b.gdzie)}</code>: ${esc(b.komunikat)}</li>`).join("")}</ul></div>`);
  }
  $("#plan-errors").innerHTML = parts.join("");
}

function applyKomp(k) {
  if (!k) return;
  renderIssues(k);
  if (k.plan) st.plan = k.plan;
  st.komp = k;
  if (!k.ok) { $("#plan-view").classList.add("hidden"); return; }
  $("#plan-view").classList.remove("hidden");
  const s = k.statystyki;
  $("#plan-stats").innerHTML =
    Object.entries(s.statusy).map(([a, n]) => `<span class="chip st-${a}">${esc(STATUS_LABEL[a] || a)}: ${n}</span>`).join("") +
    `<span class="chip">kolizje nazw: ${s.kolizje}</span>` +
    (s.miedzy_dyskami ? `<span class="chip st-WYMAGA_POBRANIA">między dyskami: ${s.miedzy_dyskami} (${fmtBytes(s.bajty_kopiowane)})</span>` : "");
  $("#plan-exec").disabled = !s.do_wykonania;
  $("#plan-exec").textContent = `Wykonaj (${s.do_wykonania})…`;
  $("#plan-download").href = "/api/plan/pobierz?t=" + encodeURIComponent(TOKEN);
  const statuses = [...new Set(k.wiersze.map((r) => r.status))];
  const decs = [...new Set(k.wiersze.map((r) => r.decyzja))];
  fillSelect("#f-status", statuses.map((x) => [x, STATUS_LABEL[x] || x]), "Każdy status");
  fillSelect("#f-dec", decs.map((x) => [x, x]), "Każda decyzja");
  filterRows();
}
function fillSelect(sel, opts, first) {
  const el = $(sel), cur = el.value;
  el.innerHTML = `<option value="">${first}</option>` + opts.map(([v, l]) => `<option value="${esc(v)}">${esc(l)}</option>`).join("");
  if (opts.some(([v]) => v === cur)) el.value = cur;
}

["#f-search", "#f-status", "#f-dec", "#f-typ", "#f-kol"].forEach((s) =>
  $(s).addEventListener(s === "#f-search" ? "input" : "change", () => { st.page = 0; filterRows(); }));
$("#pg-prev").addEventListener("click", () => { if (st.page > 0) { st.page--; renderRows(); } });
$("#pg-next").addEventListener("click", () => { if ((st.page + 1) * PAGE < st.filtered.length) { st.page++; renderRows(); } });

function filterRows() {
  const q = $("#f-search").value.trim().toLowerCase();
  const fs = $("#f-status").value, fd = $("#f-dec").value, ft = $("#f-typ").value, fk = $("#f-kol").checked;
  st.filtered = st.komp.wiersze.filter((r) =>
    (!fs || r.status === fs) && (!fd || r.decyzja === fd) &&
    (!ft || (ft === "folder" ? r.typ === "folder" : r.typ !== "folder")) && (!fk || r.kolizja) &&
    (!q || (r.z || "").toLowerCase().includes(q) || (r.do || r.do_planowane || "").toLowerCase().includes(q) || (r.rid || "").toLowerCase().includes(q)));
  renderRows();
}

function shortPath(p, root) {
  if (!p) return "";
  if (root && p.startsWith(root)) return "…" + p.slice(root.length);
  return p;
}

function renderRows() {
  const rows = st.filtered.slice(st.page * PAGE, (st.page + 1) * PAGE);
  const base = st.komp.cel_bazowy || "";
  $("#rows").innerHTML = rows.map((r, i) => {
    const idx = st.page * PAGE + i;
    const isFolder = r.typ === "folder";
    const opts = isFolder ? ["ZOSTAW", "PRZENIES_W_CALOSCI", "ROZPAKUJ"] : ["PRZENIES", "ZOSTAW"];
    const celEnabled = r.decyzja === "PRZENIES" || r.decyzja === "PRZENIES_W_CALOSCI";
    const name = (r.z || "").split("/").pop();
    const to = r.do || r.do_planowane;
    const prot = r.ochrona && r.ochrona !== "BRAK" ? `<span class="chip prot-${r.ochrona}" title="${esc((r.sygnaly || []).join(", "))}">${r.ochrona === "KLODKA" ? "🔒 kłódka" : "ochrona: " + r.ochrona.toLowerCase()}</span>` : "";
    const unlock = r.odblokowalny ? `<label class="chk meta"><input type="checkbox" class="unl" data-i="${idx}" ${r.odblokowany ? "checked" : ""}> odblokuj ręcznie</label>` : "";
    return `<tr class="${r.kolizja ? "kol" : ""}">
      <td><span class="chip st-${r.status}">${esc(STATUS_LABEL[r.status] || r.status)}</span>${r.odblokowany ? `<div class="meta">odblokowano</div>` : ""}</td>
      <td><div class="el">${isFolder ? "📁" : r.typ === "pakiet" ? "📦" : "📄"} ${esc(name)}</div>
        <div class="meta mono">${esc(r.rid)}</div>${prot}${r.info ? `<div class="meta">${esc(r.info)}</div>` : ""}</td>
      <td><select class="dec" data-i="${idx}">${opts.map((o) => `<option ${o === r.decyzja ? "selected" : ""}>${o}</option>`).join("")}</select>
        <div class="meta">${esc(r.zrodlo_decyzji || "")}</div></td>
      <td><input class="cel" data-i="${idx}" value="${esc(r.cel || "")}" ${celEnabled ? "" : "disabled"} placeholder="${isFolder ? "np. 50_FOTOGRAFIA/2024/Nazwa" : "np. 00_INBOX"}"></td>
      <td class="path"><div>${esc(r.z)}</div>${to ? `<div><span class="arrow">→</span> <span class="to ${r.kolizja ? "kolizja" : ""}">${esc(shortPath(to, base))}</span></div>` : ""}
        ${r.kolizja ? `<div class="meta" style="color:var(--warn)">kolizja nazwy — dodano sufiks</div>` : ""}${r.miedzy_dyskami ? `<div class="meta">kopia między dyskami + oryginał do kwarantanny</div>` : ""}</td>
      <td>${(r.powody || []).length ? `<ul class="reasons">${r.powody.map((p) => `<li>${esc(p)}</li>`).join("")}</ul>` : ""}${r.uzasadnienie ? `<div class="meta">AI: ${esc(r.uzasadnienie)}</div>` : ""}${unlock}</td>
    </tr>`;
  }).join("") || `<tr><td colspan="6" class="muted">Brak pozycji dla wybranych filtrów.</td></tr>`;
  const n = st.filtered.length;
  $("#pg-info").textContent = n ? `Pozycje ${st.page * PAGE + 1}–${Math.min(n, (st.page + 1) * PAGE)} z ${n}` : "";
  $$(".dec").forEach((el) => el.addEventListener("change", () => editRow(st.filtered[+el.dataset.i], { decyzja: el.value })));
  $$(".cel").forEach((el) => el.addEventListener("change", () => editRow(st.filtered[+el.dataset.i], { cel: el.value.trim() })));
  $$(".unl").forEach((el) => el.addEventListener("change", () => toggleUnlock(st.filtered[+el.dataset.i], el)));
}

function editRow(r, ch) {
  const p = st.plan;
  const name = (r.z || "").split("/").pop();
  if (r.typ === "folder") {
    p.foldery = p.foldery || [];
    let e = p.foldery.find((f) => f.id === r.rid);
    if (!e) { e = { id: r.rid }; p.foldery.push(e); }
    if (ch.decyzja) e.decyzja = ch.decyzja;
    if (ch.cel !== undefined) e.cel = ch.cel;
    if (e.decyzja === "PRZENIES_W_CALOSCI" && !e.cel) e.cel = (r.cel || "00_INBOX/" + name);
    if (e.decyzja !== "PRZENIES_W_CALOSCI") delete e.cel;
    e.zrodlo = "UI";
  } else {
    p.wyjatki_plikow = p.wyjatki_plikow || [];
    let e = p.wyjatki_plikow.find((w) => w.id === r.rid);
    if (!e) { e = { id: r.rid, decyzja: r.decyzja }; if (r.cel) e.cel = r.cel; p.wyjatki_plikow.push(e); }
    if (ch.decyzja) e.decyzja = ch.decyzja;
    if (ch.cel !== undefined) e.cel = ch.cel;
    if (e.decyzja === "PRZENIES" && !e.cel) e.cel = r.cel || "00_INBOX";
    if (e.decyzja !== "PRZENIES") delete e.cel;
    e.zrodlo = "UI";
  }
  recompile();
}

function toggleUnlock(r, el) {
  if (el.checked) {
    const lock = r.ochrona === "KLODKA" || (r.powody || []).some((x) => x.includes("NIE_RUSZAJ"));
    if (lock) {
      const ans = window.prompt("Ten folder jest oznaczony plikiem _NIE_RUSZAJ.txt.\nAby mimo to go przenieść/rozpakować, wpisz: ODBLOKUJ");
      if (ans !== "ODBLOKUJ") { el.checked = false; return; }
    } else if (!window.confirm("Odblokować tę pozycję mimo zastrzeżeń?\n\n" + (r.powody || []).join("\n"))) { el.checked = false; return; }
    st.unlocked.add(r.rid);
  } else st.unlocked.delete(r.rid);
  recompile();
}

async function recompile() {
  try {
    const k = await api("/api/plan/kompiluj", { plan: st.plan, odblokowania: [...st.unlocked] });
    const keepPage = st.page;
    applyKomp(k);
    st.page = Math.min(keepPage, Math.max(0, Math.ceil(st.filtered.length / PAGE) - 1));
    renderRows();
  } catch (e) { fail(e); }
}

$("#plan-save").addEventListener("click", async () => {
  try { const r = await api("/api/plan/zapisz", {}); toast("Zapisano: " + r.plik, 6000); } catch (e) { fail(e); }
});

$("#plan-exec").addEventListener("click", () => {
  const k = st.komp, s = k.statystyki;
  const blocked = Object.entries(s.statusy).filter(([a]) => !["OK", "ZOSTAW", "ROZPAKUJ"].includes(a));
  modal("Zatwierdź wykonanie", `
    <div class="kv">
      <b>Operacji do wykonania</b><span>${s.do_wykonania}</span>
      <b>Kolizje nazw (sufiks „(1)”)</b><span>${s.kolizje}</span>
      <b>Kopie między dyskami</b><span>${s.miedzy_dyskami} (${fmtBytes(s.bajty_kopiowane)})</span>
      <b>Pominięte (zablokowane/błędy)</b><span>${blocked.map(([a, n]) => `${STATUS_LABEL[a] || a}: ${n}`).join(", ") || "brak"}</span>
      <b>Katalog bazowy</b><span class="mono">${esc(k.cel_bazowy)}</span>
    </div>
    <div class="notice ok" style="margin:12px 0 0">Gwarancje: nic nie zostanie usunięte ani nadpisane. Każdy krok jest od razu zapisywany w dzienniku cofania.
      Pliki przeniesione na inny dysk są kopiowane i weryfikowane, a oryginał trafia do <span class="mono">_DO_PRZEJRZENIA/_ORYGINALY_PO_KOPII</span>.</div>
    <label class="chk" style="margin-top:12px"><input type="checkbox" id="exec-ok"> Sprawdziłem podgląd i chcę wykonać te operacje</label>`,
    [{ label: "Anuluj", cls: "ghost", fn: closeModal },
     { label: "Wykonaj teraz", cls: "primary", fn: runExec }]);
});

async function runExec() {
  if (!$("#exec-ok").checked) return toast("Zaznacz potwierdzenie.");
  closeModal();
  try {
    const v = await api("/api/wykonaj", { hash: st.komp.hash });
    watchJob(v, "Wykonywanie", (w) => {
      const s = w.statystyki;
      modal("Zakończono", `
        <div class="kv"><b>Operacja</b><span class="mono">${esc(w.operacja_id)}</span><b>Status</b><span>${esc(w.status)}</span>
        <b>Przeniesiono</b><span>${s.OK || 0}</span><b>Błędy</b><span>${s.BLAD || 0}</span><b>Nieaktualne (pominięte)</b><span>${s.NIEAKTUALNE || 0}</span>
        <b>Kolizje nazw</b><span>${s.kolizje || 0}</span></div>
        <p class="muted">Szczegóły i cofanie: zakładka „Historia i cofanie”.</p>`,
        [{ label: "Zamknij", cls: "ghost", fn: closeModal },
         { label: "Przejdź do historii", cls: "primary", fn: () => { closeModal(); showTab("historia"); } }]);
      recompile();
    });
  } catch (e) {
    if (e.status === 409 && e.data && e.data.kompilacja) { applyKomp(e.data.kompilacja); }
    fail(e);
  }
}

// ------------------------------------------------------------------ HISTORIA
const OP_STATUS = { ZAKONCZONA: "zakończona", PRZERWANA: "przerwana", COFNIETA: "cofnięta", CZESCIOWO_COFNIETA: "częściowo cofnięta", W_TOKU: "w toku" };
async function loadHistory() {
  let list;
  try { list = await api("/api/historia"); } catch (e) { return fail(e); }
  $("#history").innerHTML = list.length ? list.map((o) => `
    <div class="op"><div class="row space">
      <div><h3>${esc(o.operacja_id)}</h3>
        <div class="muted">${esc(OP_STATUS[o.status] || o.status)} · przeniesień: ${o.przeniesien} · aktywnych do cofnięcia: ${o.aktywnych}${o.bledow ? ` · błędów: ${o.bledow}` : ""}${o.opis ? " · " + esc(o.opis) : ""}</div></div>
      <div class="row gap">
        <button class="btn small ghost h-log" data-id="${esc(o.operacja_id)}">Dziennik</button>
        <button class="btn small h-undo" data-id="${esc(o.operacja_id)}" ${o.aktywnych ? "" : "disabled"}>Cofnij tę operację…</button>
        <button class="btn small h-restore" data-id="${esc(o.operacja_id)}" ${o.aktywnych ? "" : "disabled"}>Przywróć stan sprzed tej operacji…</button>
      </div></div></div>`).join("") : `<p class="muted">Brak wykonanych operacji.</p>`;
  $$(".h-undo").forEach((b) => b.addEventListener("click", () => undoPreview(b.dataset.id, "jedna")));
  $$(".h-restore").forEach((b) => b.addEventListener("click", () => undoPreview(b.dataset.id, "do_stanu")));
  $$(".h-log").forEach((b) => b.addEventListener("click", () => showLog(b.dataset.id)));
}

async function showLog(id) {
  try {
    const d = await api("/api/dziennik?id=" + encodeURIComponent(id));
    const ks = d.kroki.filter((k) => k.typ !== "MKDIR");
    modal("Dziennik " + id, `<div class="table-wrap"><table class="grid"><thead><tr><th>#</th><th>Status</th><th>Z</th><th>Do</th><th>Uwagi</th></tr></thead><tbody>
      ${ks.map((k) => `<tr><td>${k.k}</td><td><span class="chip">${esc(k.status)}</span></td><td class="path">${esc(k.z)}</td><td class="path">${esc(k.do || "")}</td>
        <td class="meta">${esc([k.metoda === "KOPIA_MIEDZYDYSKOWA" ? "kopia między dyskami" : "", k.kolizja ? "kolizja nazwy" : "", k.blad || "", k.uwaga || "", k.przywrocono_do ? "przywrócono do " + k.przywrocono_do : ""].filter(Boolean).join(" · "))}</td></tr>`).join("")}
      </tbody></table></div>`, [{ label: "Zamknij", fn: closeModal }]);
  } catch (e) { fail(e); }
}

async function undoPreview(id, tryb) {
  let p;
  try { p = await api("/api/cofnij/podglad", { operacja_id: id, tryb }); } catch (e) { return fail(e); }
  const all = p.operacje.flatMap((o) => o.kroki.map((k) => ({ ...k, op: o.operacja_id })));
  const moves = all.filter((k) => k.typ !== "MKDIR");
  const problems = all.filter((k) => k.akcja === "pomiń" || k.uwaga);
  const title = tryb === "do_stanu" ? `Przywróć stan sprzed ${id}` : `Cofnij operację ${id}`;
  modal(title, `
    ${tryb === "do_stanu" ? `<p>Zostaną cofnięte operacje (od najnowszej): <span class="mono">${p.operacje.map((o) => esc(o.operacja_id)).join(", ")}</span></p>` : ""}
    <div class="kv"><b>Przeniesień do odwrócenia</b><span>${moves.length}</span><b>Uwagi / przeszkody</b><span>${problems.length}</span></div>
    ${problems.length ? `<div class="table-wrap"><table class="grid"><thead><tr><th>Element</th><th>Co się stanie</th><th>Uwaga</th></tr></thead><tbody>
      ${problems.slice(0, 300).map((k) => `<tr><td class="path">${esc(k.z || "")}</td><td>${esc(k.akcja)}${k.do ? `<div class="meta mono">→ ${esc(k.do)}</div>` : ""}</td><td class="meta">${esc(k.uwaga || "")}</td></tr>`).join("")}
      </tbody></table></div>` : `<div class="notice ok">Nic nie stoi na przeszkodzie — wszystkie elementy wrócą na swoje miejsca.</div>`}
    <p class="muted">Cofanie nie nadpisuje plików. Usuwa wyłącznie PUSTE foldery, które aplikacja sama utworzyła.</p>`,
    [{ label: "Anuluj", cls: "ghost", fn: closeModal },
     { label: tryb === "do_stanu" ? "Przywróć stan" : "Cofnij", cls: "primary", fn: async () => {
        closeModal();
        try {
          const v = await api("/api/cofnij", { operacja_id: id, tryb });
          watchJob(v, "Cofanie", () => { toast("Cofanie zakończone."); loadHistory(); if (st.plan) recompile(); });
        } catch (e) { fail(e); }
     } }]);
}

// ------------------------------------------------------------------ USTAWIENIA
function fillSettings(s) {
  const c = s.konfiguracja;
  $("#s-struktura").value = c.struktura.join("\n");
  $("#s-prywatne").value = (c.prywatne || []).join("\n");
  $("#s-cloud").checked = !!c.pozwol_pobieranie_z_chmury;
  $("#s-depth").value = c.limity.max_glebokosc;
  $("#s-cards").value = c.limity.max_folderow;
  $("#s-loose").value = c.limity.max_luznych;
  $("#s-data").textContent = s.dane;
}
$("#s-save").addEventListener("click", async () => {
  const lines = (id) => $(id).value.split(/\r?\n/).map((x) => x.trim()).filter(Boolean);
  try {
    st.cfg = await api("/api/konfiguracja", {
      struktura: lines("#s-struktura"), prywatne: lines("#s-prywatne"),
      pozwol_pobieranie_z_chmury: $("#s-cloud").checked,
      limity: { max_glebokosc: +$("#s-depth").value, max_folderow: +$("#s-cards").value, max_luznych: +$("#s-loose").value },
    });
    toast("Zapisano ustawienia.");
  } catch (e) { fail(e); }
});

init().catch(fail);
