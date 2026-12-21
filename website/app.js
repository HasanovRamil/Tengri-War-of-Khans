// TENGRI: WAR OF KHANS — official website
(() => {
  const $ = (id) => document.getElementById(id);
  const config = window.TENGRI_SITE_CONFIG || {};
  $("year").textContent = new Date().getFullYear();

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
  menu.addEventListener("click", () => { const open = links.classList.toggle("open"); menu.setAttribute("aria-expanded", String(open)); });
  links.querySelectorAll("a").forEach((a) => a.addEventListener("click", () => { links.classList.remove("open"); menu.setAttribute("aria-expanded", "false"); }));

  // reveal on scroll
  const io = "IntersectionObserver" in window ? new IntersectionObserver((entries) => entries.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } }), { rootMargin: "0px 0px -8% 0px" }) : null;
  const reveal = (root) => root.querySelectorAll(".reveal:not(.in)").forEach((el) => (io ? io.observe(el) : el.classList.add("in")));
  reveal(document);

  const esc = (v) => String(v).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

  // kingdoms: the site's own watermarked cards (scripts/build-website.py); pictures are backgrounds, not <img>
  const grid = $("kingdomGrid");
  const search = $("kingdomSearch");
  let kingdoms = [];
  const render = () => {
    const q = search.value.trim().toLocaleLowerCase();
    const list = kingdoms.filter((k) => [k.name, k.short, k.king, k.title].join(" ").toLocaleLowerCase().includes(q));
    grid.innerHTML = list.map((k) => `<article class="k-card reveal"><div class="k-art" style="background-image:url('/img/kings/${encodeURIComponent(k.id)}.webp')"></div><div class="k-info"><small>${esc(k.title || "Ruler")}</small><h3>${esc(k.short)}</h3><p>${esc(k.king)}</p></div></article>`).join("")
      || '<div class="empty">No kingdom matches your search</div>';
    reveal(grid);
  };
  search.addEventListener("input", render);
  fetch("/data/kingdoms.json").then((r) => (r.ok ? r.json() : Promise.reject())).then((d) => { kingdoms = d; render(); })
    .catch(() => { grid.innerHTML = '<div class="empty">The kingdoms could not be loaded. Please refresh the page.</div>'; });

  // screenshots with a viewer
  const shots = $("shotGrid");
  const lb = $("lightbox");
  const lbImg = $("lbImg");
  const SHOTS = 6;
  shots.innerHTML = Array.from({ length: SHOTS }, (_, i) => `<div class="shot reveal" role="button" tabindex="0" aria-label="Screenshot ${i + 1}" data-src="/img/shots/${i + 1}.webp" style="background-image:url('/img/shots/${i + 1}.webp')"></div>`).join("");
  reveal(shots);
  const open = (src) => { lbImg.style.backgroundImage = `url('${src}')`; lb.hidden = false; };
  const close = () => { lb.hidden = true; };
  shots.addEventListener("click", (e) => { const s = e.target.closest(".shot"); if (s) open(s.dataset.src); });
  shots.addEventListener("keydown", (e) => { const s = e.target.closest(".shot"); if (s && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); open(s.dataset.src); } });
  $("lbClose").addEventListener("click", close);
  lb.addEventListener("click", (e) => { if (e.target === lb) close(); });

  // Making copies harder: no right-click menu, no dragging, no save / view-source / developer-tools shortcuts.
  // Nothing in a browser can be fully protected; the artwork is also served small and watermarked.
  document.addEventListener("contextmenu", (e) => e.preventDefault());
  document.addEventListener("dragstart", (e) => e.preventDefault());
  document.addEventListener("keydown", (e) => {
    const k = (e.key || "").toLowerCase();
    if (k === "escape" && !lb.hidden) close();
    const ctrl = e.ctrlKey || e.metaKey;
    if (k === "f12" || (ctrl && e.shiftKey && ["i", "j", "c", "k"].includes(k)) || (ctrl && e.altKey && ["i", "j", "c", "u"].includes(k)) || (ctrl && ["u", "s", "p"].includes(k))) {
      e.preventDefault();
      e.stopPropagation();
    }
  }, true);
  document.addEventListener("copy", (e) => { if (!(e.target && e.target.closest && e.target.closest("input"))) e.preventDefault(); });
})();
