# 2026-12-22: gizli səhifələr, ikonlar, səs səviyyəsi

Ramilin istəyi: Şikayət və Kupon kimi səhifələr çətin tapılır, ikonların çoxu (xüsusən "Əsas menyu") xoşuna gəlmir, səs yalnız açılıb-bağlanır.

## Gizli sayılan səhifələr və indi harada
- **Kupon kodu**: əvvəl yalnız Mağaza → Pulsuz siyahısının ortasında. İndi: əsas ekranın alt sırasında "Kupon" düyməsi (birbaşa kupon pəncərəsi açılır), Ayarlarda "Kupon kodu" kartı, Mağaza → Pulsuz-da ən yuxarıda.
- **Şikayətlər**: əvvəl yalnız əsas ekranın Ayarlarının ən altında (oyunda yox idi). İndi: əsas ekranın alt sırasında "Şikayət", oyundakı Ayarlarda da kart (oyun yadda qalır, sonra səhifə açılır).
- **Dostlar**: əvvəl yalnız Profil, Onlayn və Lobbidən. İndi əsas ekranın yuxarı sağında, məktubun yanında.
- **Nailiyyətlər, Oyun bələdçisi**: alt sırada adsız kiçik ikonlar idi. İndi alt sıranın hər düyməsinin altında adı yazılır.
- Oyundakı Ayarlarda "Əsas menyu" və "Təslim ol" artıq sürüşdürmənin altında deyil, "Davam et"in üstündə həmişə görünür.

## İkonlar
Yeni qızılı ikonlar (`godot/art/ui/i_*.webp`), `scripts/icons/make-gold-icons.py` ilə çəkilir (köhnə speaker/note üslubu: qızılı keçid, tünd kölgə):
i_yurt (Əsas menyu / Ana menyu, əvvəl "⌂" yazısı), i_voice (Səs cavabı), i_globe (Dil, əvvəl göy dairə), i_complaint (Şikayət, əvvəl kiçik boz zərf), i_mail (Məktublar), i_award (Nailiyyət), i_info (Bələdçi), i_coupon (Kupon), i_flag (Təslim ol, əvvəl "🏳" yazısı).
Alt sıra düymələri (əsas ekran və başqa ekranların zolağı) bir görünüşdədir: hm_round + qızılı ikon.

## Səs
`Sfx`-də hər hissənin səviyyəsi var: sfx_vol, music_vol, voice_vol (0..1, user://settings.cfg). Ayarlarda hər açarın altında qızılı sürgü və faiz. 0 = həmin hissə bağlanır; 0-da açar açılsa səviyyə 80%-ə qayıdır.

## Telefon yana çevriləndə
Əsas ekran 16:10-dan geniş hər ekranda (PC pəncərəsi, yana çevrilmiş telefon, 19.5:9 da) geniş düzülüşü işlədir; əvvəl 2:1-dən geniş telefon ortada kiçik dar sütun göstərirdi. Tam ekran və "Oyundan çıx" düymələri yalnız PC-dədir (Layout.is_pc), telefonda yoxdur. home_shots-a "phone_side" (1560×720) ölçüsü əlavə olundu.

## Fayllar
godot/scripts/sound.gd, ui/ui_kit.gd, home.gd, game.gd, store_screen.gd, ui/yurt.gd, tests/settings_shots.gd, shared/i18n/*.json.
Yalnız tətbiq dəyişir: server deploy lazım deyil, yeni AAB lazımdır.
