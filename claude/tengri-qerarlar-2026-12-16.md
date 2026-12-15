# Tengri qərarları, 2026-12-16

## Xana əsgərlərə nisbətən böyüdü (Ramilin qərarı)
- Məqsəd: kiçik xanada fil çox böyük görünürdü. Xana əsgərlərə nisbətən 1⅓ dəfə böyük olmalıdır (əsgərlər üçün 96×48 xana), fil piyadanın 1.6, atlı 1.2 qatı.
- Necə edildi: xəritənin öz ölçüsü (`MapArt.TW/TH` = 72×36) dəyişmədi. Əvəzinə bütün əsgər (şəkil, işıq, bayraq, can zolağı) 3/4 ölçüdə çəkilir: `UnitView2D.TILE_GROWTH = 4/3`, `scale = 1 / TILE_GROWTH`. Belə yollar, sərhədlər, şəhər adları və kamera əvvəlki kimi qalır.
- Ölçü pillələri (`unit2d.gd`): piyada 0.85, atlı 0.85×1.2 = 1.02 (əvvəl 1.15), fil 0.85×1.6 = 1.36 (əvvəl 1.35), top/mancanaq 1.1 dəyişmədi. Sadə fiqurlarda limit (`SIMPLE_SCALE_MAX`) filə bərabər oldu, fil orada da piyadanın 1.6 qatıdır.
- Kamera: `MAX_ZOOM` 2.2 → 2.9, əsgərlərə əvvəlki qədər yaxından baxmaq olsun.
- Fayllar: `godot/scripts/unit2d.gd`, `godot/scripts/map_camera.gd`. Yalnız görünüşdür: qaydalar, server, conformance dəyişmir, deploy lazım deyil.
