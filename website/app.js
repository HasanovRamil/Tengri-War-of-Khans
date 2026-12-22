// TENGRI: WAR OF KHANS — official website
(() => {
  const $ = (id) => document.getElementById(id);
  const config = window.TENGRI_SITE_CONFIG || {};
  $("year").textContent = new Date().getFullYear();

  // ---------- languages (website/i18n.js: the game's languages) ----------
  // The language is the one in the address (/az/, or the older ?lang=az), else the one picked here before, else the browser's first
  // language the game has, else English. A pick is kept in this browser (localStorage, nothing is sent anywhere).
  const I18N = window.TENGRI_I18N || { LANGS: [["en", "English"]], FALLBACK: "en", T: {} };
  const CODES = I18N.LANGS.map((l) => l[0]);
  const known = (code) => { const c = String(code || "").toLowerCase().split(/[-_]/)[0]; return CODES.includes(c) ? c : ""; };
  const stored = () => { try { return localStorage.getItem("tengri-lang"); } catch (e) { return null; } };
  const fromBrowser = () => (navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language]).map(known).find(Boolean);
  const pathLang = () => { const m = location.pathname.match(/^\/([a-z]{2})\/?$/); return m ? known(m[1]) : ""; };
  let lang = pathLang() || known(new URLSearchParams(location.search).get("lang")) || known(stored()) || fromBrowser() || I18N.FALLBACK;
  const t = (key, params) => {
    const e = I18N.T[key];
    let out = e ? (e[lang] ?? e[I18N.FALLBACK] ?? "") : key;
    if (params) Object.keys(params).forEach((k) => { out = out.split("{" + k + "}").join(String(params[k])); });
    return out;
  };
  const SITE = "https://tengriwarofkhans.com/";
  const langChanged = []; // what the rest of the page redraws after a new pick
  const applyLang = () => {
    document.documentElement.lang = lang === "zh" ? "zh-Hans" : lang;
    document.querySelectorAll("[data-i18n]").forEach((el) => { el.textContent = t(el.dataset.i18n); });
    document.querySelectorAll("[data-i18n-html]").forEach((el) => { el.innerHTML = t(el.dataset.i18nHtml); });
    document.querySelectorAll("[data-i18n-attr]").forEach((el) => el.dataset.i18nAttr.split(";").forEach((pair) => {
      const [attr, key] = pair.split(":").map((x) => x.trim());
      if (attr && key) el.setAttribute(attr, t(key));
    }));
    const canon = $("canonical");
    if (canon) canon.href = lang === I18N.FALLBACK ? SITE : SITE + lang + "/";
    const rl = $("rulersLink");
    if (rl) rl.href = (lang === I18N.FALLBACK ? "/" : "/" + lang + "/") + "rulers/";
    $("langCode").textContent = lang.toUpperCase();
    document.querySelectorAll("#langMenu [data-lang]").forEach((a) => {
      const on = a.dataset.lang === lang;
      a.classList.toggle("on", on);
      if (on) a.setAttribute("aria-current", "true"); else a.removeAttribute("aria-current");
    });
  };
  applyLang();

  // the language picker in the bar
  const langBtn = $("langBtn");
  const langMenu = $("langMenu");
  const setMenu = (open) => { langMenu.hidden = !open; langBtn.setAttribute("aria-expanded", String(open)); };
  langBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    // one menu at a time on a phone
    $("nav").classList.remove("open");
    $("menuToggle").setAttribute("aria-expanded", "false");
    setMenu(langMenu.hidden);
  });
  document.addEventListener("click", (e) => { if (!langMenu.hidden && !e.target.closest("#lang")) setMenu(false); });
  langMenu.querySelectorAll("[data-lang]").forEach((a) => a.addEventListener("click", (e) => {
    e.preventDefault();
    lang = a.dataset.lang;
    try { localStorage.setItem("tengri-lang", lang); } catch (err) { /* only this visit */ }
    // the address names the language, so a shared link opens in it (English: the plain address)
    const q = new URLSearchParams(location.search);
    q.delete("lang");
    const qs = q.toString();
    try { history.replaceState(null, "", (lang === I18N.FALLBACK ? "/" : "/" + lang + "/") + (qs ? "?" + qs : "") + location.hash); } catch (err) { /* the address stays */ }
    setMenu(false);
    applyLang();
    langChanged.forEach((f) => f());
  }));

  // store links from config.js
  if (config.playStoreUrl) document.querySelectorAll('#playStoreLink, .js-play').forEach((a) => { a.href = config.playStoreUrl; });
  if (config.itchUrl) document.querySelectorAll('#itchLink, .js-itch').forEach((a) => { a.href = config.itchUrl; });

  // Counting (only totals per day on the game server: no cookie, no account, no address is kept).
  // A visit when the page opens, and a click on each platform link; a beacon does not slow the link down.
  const countHit = (key) => {
    const url = "/api/site/hit?k=" + encodeURIComponent(key);
    try { if (navigator.sendBeacon && navigator.sendBeacon(url)) return; } catch (e) { /* fall back to fetch */ }
    try { fetch(url, { method: "POST", keepalive: true }).catch(() => {}); } catch (e) { /* not counted */ }
  };
  countHit("visit");
  document.querySelectorAll("[data-track]").forEach((a) => a.addEventListener("click", () => countHit(a.dataset.track)));

  // navigation: solid bar after the hero, phone menu
  const nav = $("top");
  const onScroll = () => nav.classList.toggle("solid", window.scrollY > 40);
  onScroll();
  window.addEventListener("scroll", onScroll, { passive: true });
  const menu = $("menuToggle");
  const links = $("nav");
  menu.addEventListener("click", () => { setMenu(false); const open = links.classList.toggle("open"); menu.setAttribute("aria-expanded", String(open)); });
  links.querySelectorAll("a").forEach((a) => a.addEventListener("click", () => { links.classList.remove("open"); menu.setAttribute("aria-expanded", "false"); }));

  // reveal on scroll
  const io = "IntersectionObserver" in window ? new IntersectionObserver((entries) => entries.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } }), { rootMargin: "0px 0px -8% 0px" }) : null;
  const reveal = (root) => root.querySelectorAll(".reveal:not(.in)").forEach((el) => (io ? io.observe(el) : el.classList.add("in")));
  reveal(document);

  const esc = (v) => String(v).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

  // kingdoms: the site's own marked cards (scripts/build-website.py); pictures are backgrounds, not <img>
  const grid = $("kingdomGrid");
  const search = $("kingdomSearch");
  let kingdoms = [];
  const render = () => {
    const q = search.value.trim().toLocaleLowerCase(lang);
    // the kingdom in the chosen language (the game's own translations); Azerbaijani is the data itself
    const inLang = (k) => (lang !== "az" && k.t && k.t[lang]) || k;
    // a search finds a kingdom by its name in the chosen language and in Azerbaijani
    const list = kingdoms.filter((k) => { const n = inLang(k); return [n.name, n.short, n.king, n.title, k.name, k.short, k.king].join(" ").toLocaleLowerCase(lang).includes(q); });
    grid.innerHTML = list.map((k) => { const n = inLang(k); return `<a class="k-card reveal" href="${lang === I18N.FALLBACK ? "" : "/" + lang}/kingdoms/${k.id.replace(/[A-Z]/g, (c) => "-" + c.toLowerCase())}/"><div class="k-art" style="background-image:url('/img/kings/${encodeURIComponent(k.id)}.webp')"></div><div class="k-info"><small>${esc(n.title || t("kingdoms.ruler"))}</small><h3>${esc(n.short)}</h3><p>${esc(n.king)}</p></div></a>`; }).join("")
      || `<div class="empty">${esc(t("kingdoms.none"))}</div>`;
    reveal(grid);
  };
  let failed = false;
  const showFailed = () => { grid.innerHTML = `<div class="empty">${esc(t("kingdoms.failed"))}</div>`; };
  search.addEventListener("input", render);
  langChanged.push(() => { if (failed) showFailed(); else if (kingdoms.length) render(); });
  fetch("/data/kingdoms.json").then((r) => (r.ok ? r.json() : Promise.reject())).then((d) => { kingdoms = d; render(); })
    .catch(() => { failed = true; showFailed(); });

  // screenshots with a viewer
  const shots = $("shotGrid");
  const lb = $("lightbox");
  const lbImg = $("lbImg");
  const SHOTS = 6;
  shots.innerHTML = Array.from({ length: SHOTS }, (_, i) => `<div class="shot reveal" role="button" tabindex="0" aria-label="${esc(t("screens.shot", { n: i + 1 }))}" data-src="/img/shots/${i + 1}.webp" style="background-image:url('/img/shots/${i + 1}.webp')"></div>`).join("");
  reveal(shots);
  langChanged.push(() => shots.querySelectorAll(".shot").forEach((el, i) => el.setAttribute("aria-label", t("screens.shot", { n: i + 1 }))));
  const open = (src) => { lbImg.style.backgroundImage = `url('${src}')`; lb.hidden = false; };
  const close = () => { lb.hidden = true; };
  shots.addEventListener("click", (e) => { const s = e.target.closest(".shot"); if (s) open(s.dataset.src); });
  shots.addEventListener("keydown", (e) => { const s = e.target.closest(".shot"); if (s && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); open(s.dataset.src); } });
  $("lbClose").addEventListener("click", close);
  lb.addEventListener("click", (e) => { if (e.target === lb) close(); });

  // Making copies harder: no right-click menu, no dragging, no save / view-source / developer-tools shortcuts.
  // Nothing in a browser can be fully protected; the artwork is served small, and a page cannot stop a screenshot.
  document.addEventListener("contextmenu", (e) => e.preventDefault());
  document.addEventListener("dragstart", (e) => e.preventDefault());
  document.addEventListener("keydown", (e) => {
    const k = (e.key || "").toLowerCase();
    if (k === "escape" && !lb.hidden) close();
    if (k === "escape" && !langMenu.hidden) { setMenu(false); langBtn.focus(); }
    const ctrl = e.ctrlKey || e.metaKey;
    if (k === "f12" || (ctrl && e.shiftKey && ["i", "j", "c", "k"].includes(k)) || (ctrl && e.altKey && ["i", "j", "c", "u"].includes(k)) || (ctrl && ["u", "s", "p"].includes(k))) {
      e.preventDefault();
      e.stopPropagation();
    }
  }, true);
  document.addEventListener("copy", (e) => { if (!(e.target && e.target.closest && e.target.closest("input"))) e.preventDefault(); });
})();
