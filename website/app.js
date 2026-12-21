(() => {
  const BASE = "https://raw.githubusercontent.com/HasanovRamil/Tengri-War-of-Khans/main/";
  const grid = document.getElementById("kingdomGrid");
  const search = document.getElementById("kingdomSearch");
  const count = document.getElementById("kingdomCount");
  const config = window.TENGRI_SITE_CONFIG || {};
  document.getElementById("year").textContent = new Date().getFullYear();
  const play = document.querySelector('.platform-card[href*="play.google.com"]');
  if (config.playStoreUrl && play) play.href = config.playStoreUrl;
  const itch = document.getElementById("itchLink");
  if (config.itchUrl) { itch.href = config.itchUrl; itch.classList.remove("platform-disabled"); }
  else { itch.addEventListener("click", e => { e.preventDefault(); document.getElementById("platformNote").textContent = "The official itch.io project URL has not been added to website/config.js yet."; }); }

  // Counting (only totals per day on the game server: no cookie, no account, no address is kept).
  // A visit when the page opens, and a click on each platform card; a beacon does not slow the link down.
  const countHit = key => {
    const url = "/api/site/hit?k=" + encodeURIComponent(key);
    try { if (navigator.sendBeacon && navigator.sendBeacon(url)) return; } catch (e) { /* fall back to fetch */ }
    try { fetch(url, { method: "POST", keepalive: true }).catch(() => {}); } catch (e) { /* not counted */ }
  };
  countHit("visit");
  document.querySelectorAll("[data-track]").forEach(a => a.addEventListener("click", () => {
    if (!a.classList.contains("platform-disabled")) countHit(a.dataset.track);
  }));

  const menu = document.getElementById("menuToggle");
  menu.addEventListener("click", () => document.getElementById("nav").classList.toggle("open"));
  document.querySelectorAll("#nav a").forEach(a => a.addEventListener("click", () => document.getElementById("nav").classList.remove("open")));

  const displayName = c => c.short || c.name || c.id;
  let civilizations = [];
  function render(query = "") {
    const q = query.trim().toLocaleLowerCase();
    const filtered = civilizations.filter(c => [c.name,c.short,c.king,c.id].join(" ").toLocaleLowerCase().includes(q));
    count.textContent = q ? filtered.length + " CIVILIZATIONS FOUND" : "THE GREAT POWERS · " + civilizations.length + " CIVILIZATIONS";
    grid.innerHTML = filtered.map((c, i) => {
      const king = c.king || "Legendary ruler";
      const key = c.id;
      const portrait = BASE + "godot/art/kings/" + encodeURIComponent(key) + ".webp";
      const flag = BASE + "godot/art/flags/" + encodeURIComponent(key) + ".webp";
      return '<article class="kingdom-card"><img src="' + portrait + '" alt="' + escapeHtml(king) + '" loading="lazy" onerror="this.style.display=\'none\'"><img class="card-flag" src="' + flag + '" alt="" loading="lazy" onerror="this.style.display=\'none\'"><span class="card-index">' + String(i+1).padStart(2,"0") + '</span><div class="kingdom-info"><small>' + escapeHtml((c.title || "RULER").toUpperCase()) + '</small><h3>' + escapeHtml(displayName(c)) + '</h3><p>' + escapeHtml(king) + '</p></div></article>';
    }).join("") || '<div class="loading-state">NO CIVILIZATIONS MATCH YOUR SEARCH.</div>';
  }
  function escapeHtml(value) {
    return String(value).replace(/[&<>"']/g, ch => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[ch]));
  }
  search.addEventListener("input", () => render(search.value));
  fetch(BASE + "shared/civs.json").then(r => { if (!r.ok) throw new Error("Civilization data unavailable"); return r.json(); })
    .then(data => { civilizations = Object.values(data).filter(c => c && c.id); render(); })
    .catch(() => { grid.innerHTML = '<div class="loading-state">KINGDOM DATA COULD NOT BE LOADED. PLEASE REFRESH THE PAGE.</div>'; });
})();