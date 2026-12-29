All fonts here are under the SIL Open Font License 1.1 (https://openfontlicense.org):
- Commissioner, Alegreya — the app's interface and title fonts (Google Fonts)
- Piazzolla, Alegreya Sans — the titles and the words of the new look (scripts/ui/tg.gd; Google Fonts)
- Noto Emoji (monochrome), Noto Sans Symbols 2, Noto Sans Math — fallbacks, so 🍖 🪵 ★ → show
  on every platform (the web build has no system fonts)
- Noto Sans SC, JP and KR (variable weight, Google Fonts; © Adobe, see OFL-NotoSansCJK.txt) — fallbacks
  for Chinese, Japanese and Korean. Cut down by scripts/godot-cjk-fonts.py to the characters of the
  game's texts plus each language's common set (GB2312 level 1, JIS X 0208 level 1, KS X 1001 Hangul)
