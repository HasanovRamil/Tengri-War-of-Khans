# Tengri serverini VPS-də qurmaq (Ramil üçün)

Server: `217.76.62.247` · istifadəçi: `ramil` · SSH adı: `ocaq-vps` · port: **1313**

Bütün addımlar `ramil` hesabında edilir — **sudo/root lazım deyil**.
Əvvəlcə SSH açarı təlimatını bitir ki, `ssh ocaq-vps` işləsin.

---

## 1. Serverə qoşul

Windows PowerShell:

```powershell
ssh ocaq-vps
```

Bundan sonrakı əmrlər serverdə (`ramil@vmi3212468:~$`) yazılır.

## 2. Serverə GitHub-dan oxumaq icazəsi ver (bir dəfə)

Repo gizli olduğu üçün server üçün ayrıca, **ancaq oxumaq** icazəsi olan açar yaradırıq:

```bash
ssh-keygen -t ed25519 -f ~/.ssh/tengri_deploy -N "" -C "tengri-server"
cat ~/.ssh/tengri_deploy.pub
```

Çıxan sətri (`ssh-ed25519 AAAA... tengri-server`) kopyala, sonra GitHub-da:
**HRamil/tengri-rise-of-khans → Settings → Deploy keys → Add deploy key**
- Title: `ocaq-vps`
- Key: kopyaladığın sətir
- **Allow write access** işarələmə (ancaq oxumaq)

Serverdə GitHub üçün qısa ad əlavə et:

```bash
cat >> ~/.ssh/config <<'EOF'
Host github-tengri
    HostName github.com
    User git
    IdentityFile ~/.ssh/tengri_deploy
    IdentitiesOnly yes
EOF
chmod 600 ~/.ssh/config
ssh -T github-tengri      # "successfully authenticated" yazmalıdır (ilk dəfə "yes" de)
```

Bu açar ancaq bu repo üçündür və ancaq oxuya bilər; başqa yerdə istifadə etmə.

## 3. Kodu yüklə

```bash
cd ~
git clone github-tengri:HRamil/tengri-rise-of-khans.git
cd tengri-rise-of-khans
```

## 4. E-poçt ayarları

```bash
cp server/.env.example server/.env
nano server/.env
```

Doldur:

```
PORT=1313
SMTP_HOST=smtp.gmail.com
SMTP_PORT=465
SMTP_USER=ramilhasanov.web@gmail.com
SMTP_PASS=<YENİ Gmail tətbiq parolu>
MAIL_FROM=ramilhasanov.web@gmail.com
```

Yadda saxla: `Ctrl+O`, `Enter`, çıx: `Ctrl+X`.
Bu fayl ancaq serverdə qalır, GitHub-a getmir.

## 5. Serveri işə sal

```bash
bash server/deploy.sh
```

Skript özü baxır:
- **Docker** sənin hesabında işləyirsə → Docker ilə qurur;
- işləmirsə → Node.js-i ev qovluğuna qurur (sudo-suz) və **pm2** ilə arxa planda işlədir,
  server yenidən başlayanda da özü qalxsın deyə istifadəçi crontab-ına yazır.

Sonda `Hazırdır!` və `{"ok":true,...}` görməlisən.
SSH-ı bağlaya bilərsən — server işləməyə davam edir (tmux lazım deyil).

## 6. Kənardan yoxla

Windows PowerShell-də (serverdə yox):

```powershell
curl.exe http://217.76.62.247:1313/api/health
```

- `{"ok":true,...}` gəldisə — hər şey hazırdır.
- Cavab gəlmirsə, serverin firewall-u 1313 portunu bağlayır. Bunu açmaq üçün root lazımdır —
  **admin-dən xahiş et**: `sudo ufw allow 1313/tcp` (və ya Contabo panelində firewall varsa, orada 1313/TCP-ni aç).

## 7. İctimai ünvan: https://api.ocaq.net/ramilisaugur

Admin-in HTTPS proksisi `https://api.ocaq.net/ramilisaugur/...` sorğularını bu serverin 1313 portuna ötürür
(prefiksi silərək; silməsə də server özü silir). Tətbiq bu ünvana özü qoşulur — IP görünmür.

Yoxlama (brauzerdə və ya Windows-da):
`curl.exe https://api.ocaq.net/ramilisaugur/api/health` → `{"ok":true,...}`

WebSocket ünvanı: `wss://api.ocaq.net/ramilisaugur/ws`. Proksi WebSocket-i ötürmürsə oyun yenə işləyir
(hər bir neçə saniyədən bir yoxlayır), sadəcə xəbərlər bir az gec gəlir. Admin nginx-də bunu əlavə edə bilər:
`proxy_http_version 1.1; proxy_set_header Upgrade $http_upgrade; proxy_set_header Connection "upgrade";`

## 8. Tətbiqdə

Heç nə yazmaq lazım deyil. Qeydiyyat: istifadəçi adı + e-poçt + şifrə → e-poçta gələn kod.

## Yeniləmə (kodu dəyişəndən sonra)

Windows PowerShell-dən bir sətirlə:

```powershell
ssh ocaq-vps "cd ~/tengri-rise-of-khans && bash server/deploy.sh"
```

## Loglar və idarəetmə

Node/pm2 ilə işləyirsə (serverdə):

```bash
cd ~/tengri-rise-of-khans/server
node_modules/.bin/pm2 status
node_modules/.bin/pm2 logs tengri       # çıxmaq: Ctrl+C
node_modules/.bin/pm2 restart tengri
```

Docker ilə işləyirsə:

```bash
cd ~/tengri-rise-of-khans
docker compose -f server/docker-compose.yml logs -f
docker compose -f server/docker-compose.yml restart
```

Oyunlar və hesablar `server/data/` qovluğunda saxlanılır — onu silmə.

## Təhlükəsizlik

- Gmail tətbiq parolu, SSH private key və passphrase heç kimə göndərilmir (Claude-a da).
- Söhbətdə paylaşılan köhnə Gmail tətbiq parolunu Google hesabından sil, yenisini yarat və ancaq `server/.env`-ə yaz.
- Mağaza (App Store / Play Store) versiyası üçün HTTPS lazım olacaq: domen + Caddy (bax `README.md`). Bunu admin quracaq, çünki 80/443 portları root tələb edir.

## Admin paneli

Ünvan: **https://api.ocaq.net/ramilisaugur/admin**

1. Əvvəl oyunda adi qaydada qeydiyyatdan keç (istifadəçi adı + e-poçt + şifrə).
2. Serverdə `nano server/.env` → sətir əlavə et (bir neçə admin vergüllə):
   `ADMIN_EMAILS=senin@gmail.com`
3. `bash server/deploy.sh`
4. Paneli aç və oyundakı istifadəçi adın / e-poçtun və şifrənlə daxil ol.

Panel: istifadəçilər (onlayn, son giriş, oyunları, bloklama, bütün cihazlardan çıxartma),
oyunlar (oyunçular, xal, şəhər, qoşun, ehtiyat, kim gözlənilir, silmə), statistika və serverin vəziyyəti.
Şifrələr panel də daxil olmaqla heç yerdə görünmür.

### Oyun şikayətləri
Oyunçular oyunda **Ayarlar → Şikayətlər** və ya **Mesajlar → Şikayətlər** səhifəsindən oyun haqqında şikayət yazır
(xəta, ödəniş, oyun, başqa). Hamısı paneldə **«Oyun şikayətləri»** bölməsindədir: **Cavab / hədiyyə** ilə yazılan cavab
oyunçuya oyunda «Mesajlar»a və hesabının e-poçtuna gedir; hədiyyə Qut (0–5000) məktubda gəlir, oyunçu «Götür» ilə götürür.
Hər gün bir dəfə (`COMPLAINTS_REPORT_HOUR`, Bakı vaxtı, susmaya görə 9) son hesabatdan bəri gələn şikayətlərin sayı
`COMPLAINTS_REPORT_TO` ünvanlarına (boşdursa `ADMIN_EMAILS`) e-poçtla gəlir. E-poçt üçün yuxarıdakı SMTP ayarları lazımdır.

## Analitika paneli

Ünvan: **https://api.ocaq.net/ramilisaugur/admin/analytics** (köhnə paneldə "Analitika →" düyməsi).
Oyunçular, gəlir, reklam, hökmdarlar, sandıqlar, Qut iqtisadiyyatı, alışlar, maliyyə hesabatı (CSV), audit jurnalı.
Moderatorlar üçün `MODERATOR_EMAILS=...` (və ya paneldə "Ayarlar və işçilər"). Ətraflı: `server/ANALYTICS.md`.
Cihaz/sessiya məlumatı toplama paneldə "Ayarlar"dan açılır və əvvəlcə məxfilik siyasəti yenilənməlidir.

## Mağaza (Google Play alışları) və admin
- `GOOGLE_PLAY_PACKAGE=net.ocaq.tengri` və `GOOGLE_SERVICE_ACCOUNT_FILE=/data/play-service-account.json` — alış kodlarını Google ilə yoxlamaq üçün (ətraflı: `store/PLAY_STORE.md`). Olmasa alışlar "yoxlanmayıb" kimi qəbul olunur.
- Admin paneldə istifadəçiyə klikləyəndə: **Premium et** (bütün hökmdarlar pulsuz), **Hədiyyə et** (bir hökmdar və ya bütün krallıq), **Geri al**; həmçinin girişlər, tətbiqi açma sayı, tətbiqdə vaxt, onlayn və oflayn oyun sayı.


## itch.io satışları (Windows / veb versiya)
Oyun alış linkini serverdən alır, alıcı itch.io-da ödəyir, itch onu serverə qaytarır və hökmdar hesaba yazılır. Bunun işləməsi üçün üç şey lazımdır:

1. **itch dashboard → oyun → Edit game → "Sub-products & DLC"** (bu tab yoxdursa, itch bu funksiyanı hesabında hələ açmayıb — itch dəstəyinə yaz: support@itch.io).
2. Səhifənin altında **Redeem URL**: `https://api.ocaq.net/ramilisaugur/api/store/itch-redeem` → Save. itch bir **secret** göstərəcək.
3. Hər sətir üçün bir sub-product yarat: siyahı `store/itch-products.csv`-dədir (759 sətir, `npx tsx scripts/store-products.ts` yenidən yaradır).
   itch-də ölkəyə görə qiymət yoxdur, ona görə hər məhsul 3 dəfədir — telefondakı kimi:
   - `king_byzantium_1` — standart qiymət ($1.00), `king_byzantium_1_az` — Azərbaycan 50% ($0.50), `king_byzantium_1_high` — yüksək maaşlı ölkələr +50% ($1.50).
   - Paketlər (`pack_…_all`, `pack_…_23`) də 3 dəfə, 25% endirimlə.
   - **External ID** = `external_id` sütunu — dəqiq eyni yazılmalıdır, yoxsa server məhsulu tanımır. **Name** və **Price** = `name` və `price_usd`.
   Server alıcının ölkəsini IP-dən tapır (serverin öz GeoLite2 bazası, kənara heç nə göndərilmir) və o ölkənin sub-product linkini verir. Kimsə linki dəyişib ucuz versiyanı alsa, hökmdar verilmir, səhifədə "bizə yaz" çıxır — itch-də pulu geri qaytar (Dashboard → Payments → Refund).
   Ödənişdən sonra (itch alıcını redeem səhifəsinə qaytaranda) server ölkəni IP-dən **yenidən** yoxlayır: ucuz qiymət (məs. `_az`) başqa ölkədən təsdiqlənirsə, hökmdar açılmır və "VPN-i söndür, səhifəni yenilə" yazılır. VPN-i söndürüb yeniləyən real alıcıya hökmdar açılır. Ölkə tapılmasa, alış keçir. Loglarda `itch redeem: country changed`.
4. Serverdə `nano server/.env`:
   ```
   ITCH_SECRET=<itch-in göstərdiyi secret>
   ITCH_GAME_URL=https://ramilhasanov00.itch.io/tengri-war-of-khans
   ```
   `ITCH_GAME_URL` oyunun itch səhifəsinin tam ünvanıdır (sonunda `/` olmadan). Sonra `bash server/deploy.sh`.
5. Yoxla: `https://api.ocaq.net/ramilisaugur/api/health` cavabında `"itch":true` olmalıdır.
   `https://api.ocaq.net/ramilisaugur/api/store/market` brauzerdə öz ölkəni göstərməlidir (`"country":"AZ","market":"az"`). Başqa ölkə və ya boş göstərirsə, proksi alıcının IP-sini ötürmür (X-Forwarded-For) — onda hamı serverin/proksinin ölkəsinin qiymətini görər, ocaq.net proksisini yoxlamaq lazımdır. Sonra oyunda bir hökmdar al — ödənişdən sonra brauzerdə "Təşəkkürlər!" səhifəsi çıxmalı, oyunda hökmdar 10 saniyə ərzində açılmalıdır.
   Xəta olsa loglarda `itch redeem:` sətrinə bax.
