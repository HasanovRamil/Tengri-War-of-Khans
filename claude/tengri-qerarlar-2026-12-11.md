# Tengri — qərarlar, 2026-12-11

## Vikinq və Babur (Moğol) əsgər şəkilləri (PR #114, branch `claude/vikings-mughal-unit-art`)
- Ramilin Gemini-də çəkdirdiyi şəkillər oyuna əlavə olundu: Vikinqlər 33, Babur/Moğol 33 şəkil.
- Hər şəkil digər dövlətlərdəki kimi hazırlandı: ağ fon şəffaf edildi, altındakı "SƏVİYYƏ N — AD" yazısı silindi, fiqur 256×256 webp-yə sığışdırıldı (ortada, aşağıya söykənən).
- Yerləri: `godot/art/units/vikings/T1–T3/vikings_<növ>_L<səviyyə>.webp`, `godot/art/units/mughal/T1–T3/mughal_<növ>_L<səviyyə>.webp`.
- `godot/scripts/unit2d.gd`: `SOLDIER_ART_FOLDER`-ə `"vikings"` və `"mughal"` əlavə olundu, yoxsa oyun şəkilləri görməzdi.
- Xüsusi əsgərlər: Vikinq — berserker L1–L3, huskarl L2–L3, ulfhednar L3; Moğol — barqandaz L2–L3, elephant L1–L3, mansabdarCav L3. Olmayan səviyyədə oyun ən yaxın səviyyənin şəklini göstərir.
- 2048 px orijinallar (`design/units_original/`) yoxdur, çünki şəkillər çatda kiçik ölçüdə (≈500–1000 px) gəldi.
