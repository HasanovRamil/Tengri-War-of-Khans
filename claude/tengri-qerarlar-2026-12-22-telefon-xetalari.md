# Telefon testində tapılan xətalar – 2026-12-22

20×20 oyun telefonda (SM-S931B) oynanıb, tapılan xətalar düzəldilib. Branch: `fix/telefon-oyun-xetalari`.

| Xəta | Düzəliş | Fayl |
|---|---|---|
| Hökmdar və yerimiş əsgər "Ready for orders!" deyirdi | Səs yalnız hərəkət edə bilən adi əsgərdə | `godot/scripts/game.gd` (`select_tile`) |
| Hücumun planı nəticə kimi yazılırdı ("hücum – N zərər · həlak oldu"), tur sonunda düşmən əvvəl yeriyəndə zərbə boşa gedirdi | Mesaj "Plan: təxminən N zərər … düşmən əvvəl yeriyib uzaqlaşsa, zərbə boşa gedə bilər" | `game.gd` (`order`) |
| Hücumdan sonra alt panel boş qalmış köhnə xananı göstərirdi | Panel hücum edən əsgəri izləyir | `game.gd` (`tap_tile`) |
| Kənd: "bir tur dayan, tut" yazırdı, amma "Kəndi tut" düyməsi lazımdır | Mətn düyməni deyir | `tile_panel.gd`, `shared/i18n/*` |
| Araşdırma ağacı hər seçimdə 66–126 px tullanırdı | Ölçü dəyişəndə üst kənar yerində qalır, seçilmiş düyün görünəndə saxlanır | `tech_tree.gd` |
| Dəmirçilik/Oxçuluq açandan sonra nizəçi və s. siyahıda yox idi, səbəb deyilmirdi | Şəhər panelində "Nizəçi: Qışla 2 lazımdır" / "qışla boş olmalıdır" | `tile_panel.gd` (`_barracks_locked`) |
| Şəhər xanası dolu ikən Milis düyməsi adi görünürdü | "⚠" işarəsi + altında izah (telefonda tooltip yoxdur) | `tile_panel.gd` |
| Elçilik yoxkən "Sülh təklif et / Təklif hazırla / Tələb et" görünürdü | Elçilik olmadan bu düymələr gizlənir | `screens.gd` (`_dip_people_card`) |
| Dövlətin öz araşdırmasında (★) ağac başqa qiymət göstərirdi (8 yazılır, 6 çıxılırdı) | Ağac turun aldığı qiyməti göstərir (`Data.all_techs` girişi) | `screens.gd` |
| "Boş kəndli" sətri telefonda heç nə etmirdi (boş kəndli/bina yoxdursa susurdu) | Səbəbi yazır | `game.gd` (`next_free_workplace`) |
| İngiliscə əsgər panelində "HƏR · MƏS" | Tərcümə (MOV · RNG və s.) | `tile_panel.gd`, `shared/i18n/*` |
| Məmlük bayrağının kəsiyində ağ fon (xəritədə ağ ləkə) | Kəsik bayrağın rəngi ilə dolduruldu | `godot/art/flags/mamluk.webp` |

Düzəldilməyənlər: hökmdar əsgərlərinin (~600 `royal_*`) adlarının tərcüməsi (məs. "Bəhri Məmlükü") – ayrıca tərcümə işi lazımdır; şəhər adının əsgəri örtməsi; əsgər panelində portret; ★ araşdırmanın qiymətinin qayda baxımından hansı olmalı olduğu (indi mühərrik `all_techs` tier-i ilə alır).
