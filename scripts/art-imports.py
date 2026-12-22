#!/usr/bin/env python3
"""Painted pictures ship as lossy WebP (Godot "Lossy", quality 85-90), not lossless: the lossless copy Godot makes of an
already lossy .webp is 2-4 times bigger than the file itself (the game pack was 106 MB, with this 44 MB).
New pictures often come with a lossless .import: run this after adding them (the build runs it too).
  python3 scripts/art-imports.py            fix the .import files
Small interface parts (art/ui), the drawn map pieces (art/map/baked: their colour shader needs exact pixels), the icons
and the logo keep the setting they have."""
import re
from pathlib import Path

ART = Path(__file__).resolve().parent.parent / 'godot/art'
n = 0
for folder in ('kings', 'units', 'portraits', 'flags', 'techs', 'buildings', 'map/city_3d', 'map/tiles'):
    quality = '0.9' if folder == 'flags' else '0.85'
    for f in (ART / folder).rglob('*.import'):
        s = f.read_text(encoding='utf-8')
        t = re.sub(r'compress/lossy_quality=[\d.]+', f'compress/lossy_quality={quality}', s.replace('compress/mode=0', 'compress/mode=1'))
        if 'compress/mode=0' in s and t != s:
            f.write_text(t, encoding='utf-8', newline='')
            n += 1
print(f'{n} pictures set to lossy')
