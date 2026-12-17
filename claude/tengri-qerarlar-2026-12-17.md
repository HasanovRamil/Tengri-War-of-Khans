# Tengri qərarları, 2026-12-17

## Ayarlar düyməsi rahat basılır, ayarlar bir pəncərədədir (Ramilin istəyi)
- Səbəb: telefonda yuxarı zolağın sağındakı dişli 40 px idi (1080 px ekranda 60 piksel, təxminən 23 dp), barmaqla tez-tez boşa basılırdı. Dişlinin açdığı menyu (Səs, Ayarlar, Əsas menyu, Bağla) və onun arxasındakı ayarlar pəncərəsi Ramilə xoş gəlmirdi.
- Düymə: telefonda dişli 46 px çəkilir, düymə özü 64 px enində və sıra hündürlüyündədir. Toxunma sahəsi (`scripts/ui/hit_button.gd`, `touch_pad`) yuxarıda ekranın kənarına, sağda ekranın sağ kənarına, aşağıda run zolağının üstünə qədər uzanır: 79×95 px (1080 px ekranda 118×142 piksel, 48 dp-dən çox). Kompüter görünüşü (geniş ekran) dəyişmədi.
- Pəncərə: dişli indi birbaşa bir "Ayarlar" pəncərəsi açır (aralıq menyu yoxdur). Başlıqda qızılı halqada dişli, başlıq, dairəvi ✕, altında almazlı qızılı xətt. Kartlar: Səs (başlığında hamısı üçün bir açar, altında Effektlər / Musiqi / Səs cavabı), Yazı ölçüsü (beş "A" bir sırada), Dil (2×2). Altında oyunun öz düymələri: Əsas menyu, onlayn oyunda Təslim ol. Ən altda qızılı "Davam et" oyuna qaytarır. Ana səhifədə eyni pəncərə açılır, oyun düymələri olmadan, aşağıda "Bağla".
- Açarlar pəncərəni bağlamadan yerində dəyişir. Yazı ölçüsü və dil dəyişəndə əvvəlki kimi ekran yenidən qurulur.
- Fayllar: `godot/scripts/ui/ui_kit.gd` (`open_settings`, `_card`, `_switch`, `_switch_row`, `_close_button`, `_ornament_rule`, `picture_button`-un `icon` parametri), `godot/scripts/ui/hit_button.gd`, `godot/scripts/game.gd` (`_open_menu`), yeni test `godot/tests/settings_shots.tscn` (CI-yə əlavə olundu).
- Yalnız tətbiqdir: qaydalar, server, conformance dəyişmir, deploy lazım deyil. Real telefonda hələ yoxlanmayıb.
