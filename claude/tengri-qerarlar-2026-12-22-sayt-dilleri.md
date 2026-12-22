# Tengri qərarları — 2026-12-22: saytda dillər

## Nə dəyişdi
- Rəsmi sayt (tengriwarofkhans.com, `website/`) indi oyunun dörd dilindədir: azərbaycanca, türkcə, ingiliscə, rusca.
- Dil seçimi: ünvandakı `?lang=` → bu brauzerdə əvvəl seçilən (localStorage) → brauzerin dili → ingiliscə.
  Yuxarı zolaqda dil düyməsi (qlobus + kod), menyuda dillər öz adları ilə. Seçim ünvana yazılır ki, paylaşılan link həmin dildə açılsın.
- Mətnlər `website/i18n.js`-dədir; `index.html` ingiliscə qalır (JS-siz və axtarış sistemləri üçün).
- Dövlət adları, hökmdarlar və titullar oyunun öz tərcümələrindən (`shared/i18n/*.json` data.civs) gəlir:
  `python3 scripts/build-website.py --data` → `website/data/kingdoms.json` ("t" sahəsi).
- Başlıq şrifti Cinzel-də kiril və ə yoxdur: o hərflər Alegreya SC-dən (oyunun başlıq şriftinin ailəsi) gəlir.
- `hreflang` linkləri səhifədə və `sitemap.xml`-də. Kiçik telefonda (≤420px) zolaqdakı «Oyna» düyməsi yalnız ikondur,
  planşetdə (≤1000px) zolaqda loqonun yanındakı yazı gizlənir ki, dil düyməsinə yer qalsın.

## PR
#100

## Fayllar
`website/i18n.js` (yeni), `website/index.html`, `website/app.js`, `website/styles.css`, `website/data/kingdoms.json`,
`website/sitemap.xml`, `website/README.md`, `scripts/build-website.py`, `server/admin-path-test.ts`.

## Deploy
Server deploy lazım deyil, yalnız `git pull` (bax `website/README.md`): `server/deploy.sh` bunu edir.
