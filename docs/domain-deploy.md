# TENGRI — rəsmi domenə keçid: DNS, SSL və VPS addımları

Rəsmi ünvan: **https://tengriwarofkhans.com** (sayt, API, WebSocket, hüquqi səhifələr, yükləmələr, gizli admin paneli).
`www.tengriwarofkhans.com` əsas domenə 301 ilə yönləndirilir.

Kodda hər şey hazırdır (bu sənədlə birlikdə gələn PR). Aşağıdakı addımlar **canlı serverdə** və xarici panellərdə
əl ilə edilir. Sıra vacibdir: **yeni tətbiq versiyası yalnız 5-ci addımdakı yoxlamalar keçəndən sonra yayımlanır.**

| Ünvan | Nə verir |
|---|---|
| `/` , `/styles.css`, `/robots.txt`, `/sitemap.xml` … | sayt (`website/` qovluğu: Caddy verir; Caddy yoxdursa, oyun serveri özü verir) |
| `/api/*`, `/ws` | oyun serveri (Node.js, port 1313) |
| `/privacy`, `/terms`, `/contact`, `/my-data`, `/delete-account` | serverin hüquqi səhifələri (oyundakı eyni mətn) |
| `/windows`, `/mac`, `/desktop/*` | Windows quraşdırıcısı, macOS (GitHub release `mac-latest`), yeniləmə paketləri |
| `/<ADMIN_PATH>/`, `/<ADMIN_PATH>/analytics` | admin paneli və analitika (yol yalnız `server/.env`-dədir) |
| `/admin`, `/admin/analytics`, qalan hər şey | 404 |

---

## 1. DNS (domen qeydiyyatçısının panelində)

| Növ | Ad | Dəyər | TTL |
|---|---|---|---|
| `A` | `@` | VPS-in IPv4 ünvanı (indiki server: `217.76.62.247`) | 300 |
| `CNAME` | `www` | `tengriwarofkhans.com` | 300 |

- Domendə köhnə `A`/`AAAA`/`CNAME` qeydləri (məsələn, parking səhifəsi və ya Cloudflare Pages) varsa, silin.
- VPS-də IPv6 qurulmayıbsa `AAAA` qeydi **əlavə etməyin** (yoxsa bəzi istifadəçilər çata bilməz və sertifikat alınmaz).
- Cloudflare istifadə olunursa: əvvəlcə hər iki qeyd **DNS only** (boz bulud) olsun. Narıncı bulud (proxy) yandırılarsa,
  SSL rejimi **Full (strict)** olmalıdır və server oyunçunun IP-sini Cloudflare-in IP-si kimi görər — bunu ayrıca
  yoxlamaq lazımdır (`/api/store/market` öz ölkəni göstərməlidir).
- Yoxlama (istənilən kompüterdə): `nslookup tengriwarofkhans.com` və `nslookup www.tengriwarofkhans.com` VPS IP-sini
  göstərməlidir. Yayılması bir neçə dəqiqədən bir neçə saata qədər çəkə bilər.

## 2. VPS: portlar və Caddy (root/sudo lazımdır — VPS administratoru edir)

```bash
# 80 və 443 açıq olmalıdır (Let's Encrypt sertifikatı və HTTPS üçün)
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
# provayderin (Contabo) panelində firewall varsa, orada da 80/TCP və 443/TCP açın

sudo apt update && sudo apt install -y caddy
```

Repo-dakı `deploy/Caddyfile`-ı yerinə qoyun:

```bash
sudo cp /home/ramil/tengri-rise-of-khans/deploy/Caddyfile /etc/caddy/Caddyfile
```

Repo başqa qovluqdadırsa, Caddy-yə yolu deyin (yoxsa `/home/ramil/tengri-rise-of-khans` götürülür):

```bash
sudo systemctl edit caddy
#   [Service]
#   Environment=TENGRI_ROOT=/home/ramil/tengri-rise-of-khans
```

Caddy öz istifadəçisi ilə işləyir və saytın fayllarını oxuya bilməlidir (sayt onsuz da açıqdır, gizli fayl yoxdur):

```bash
chmod o+x /home/ramil /home/ramil/tengri-rise-of-khans
chmod -R o+rX /home/ramil/tengri-rise-of-khans/website
```

Yoxlayın və işə salın:

```bash
caddy validate --adapter caddyfile --config /etc/caddy/Caddyfile
sudo systemctl reload caddy || sudo systemctl restart caddy
sudo journalctl -u caddy -n 50 --no-pager   # "certificate obtained successfully" görünməlidir
```

## 3. SSL

Caddy sertifikatı Let's Encrypt-dən **özü** alır və yeniləyir — əl ilə heç nə lazım deyil. Şərtlər:
DNS VPS-ə baxır (1-ci addım), 80 və 443 portları açıqdır (2-ci addım), başqa proqram (nginx, apache) bu portları tutmur
(`sudo ss -ltnp | grep -E ':80|:443'`). Sertifikat alınmırsa, səbəb `journalctl -u caddy` logundadır.

## 4. Oyun serveri: gizli admin yolu və deploy

Serverdə (`ramil` istifadəçisi, sudo lazım deyil):

```bash
cd ~/tengri-rise-of-khans
openssl rand -hex 24          # 48 simvolluq təsadüfi yol çıxır — onu kopyalayın
nano server/.env
```

`server/.env`-də (fayl git-də deyil və heç vaxt GitHub-a getmir):

```
ADMIN_EMAILS=admin@gmail.com            # artıq varsa, olduğu kimi qalır
ADMIN_PATH=<openssl əmrinin nəticəsi>   # və ya öz seçdiyin yol, məs. ad/admin (aşağıya bax)
```

Sonra:

```bash
bash server/deploy.sh
```

Bu addımı 1–3-cü addımlar bitəndən sonra edin: `deploy.sh` serverlə birlikdə quraşdırılmış Windows/macOS oyunları
üçün yeni paketi də qoyur və həmin paket artıq yeni domenə qoşulur (domen hazır olmasa, 7-ci addımdakı ehtiyat yol işə düşür).

Skript sonda `https://tengriwarofkhans.com/api/health` ünvanını yoxlayır və "yoxlandı ✓" yazmalıdır.
Serverin başlanğıc sətrində `admin panel: on (private ADMIN_PATH)` görünməlidir; gizli yolun özü loga yazılmır.
`ADMIN_PATH` boş və ya səhvdirsə panel heç yerdə açılmır (`Admin panel closed: …` sətri səbəbi deyir), oyun isə işləyir.

Gizli yol haqqında:
- Format: 1–4 hissə, hissələr arasında `/` (məs. `ad/admin`), hər hissədə yalnız `A-Z a-z 0-9 - _`, cəmi ən azı 12 simvol,
  `api`, `admin`, `privacy` kimi açıq ünvanla başlamır. Panel `https://tengriwarofkhans.com/<ADMIN_PATH>/` ünvanında,
  analitika `…/<ADMIN_PATH>/analytics` ünvanında açılır. Uzun təsadüfi yol (`openssl rand -hex 24`) ən çətin tapılanıdır.
- Yolu GitHub-a, sayta, söhbətə, skrinşota yazmayın. Brauzerdə əlfəcin kimi saxlayın.
- Yol tək başına giriş vermir: panelə yenə `ADMIN_EMAILS`-dəki hesabla (şifrə ilə) daxil olmaq lazımdır;
  bütün `/api/admin/*` sorğuları əvvəlki kimi giriş və admin e-poçtu yoxlaması tələb edir.
- Yol sızıbsa: yeni dəyər yaradın, `server/.env`-də dəyişin, `bash server/deploy.sh`.

## 5. Yoxlama (tətbiq yayımından əvvəl)

```bash
curl -sI https://tengriwarofkhans.com/                 # 200, sayt
curl -sI https://www.tengriwarofkhans.com/privacy      # 301 → https://tengriwarofkhans.com/privacy
curl -s  https://tengriwarofkhans.com/api/health       # {"ok":true,...}
curl -sI https://tengriwarofkhans.com/privacy          # 200
curl -sI https://tengriwarofkhans.com/terms            # 200
curl -sI https://tengriwarofkhans.com/contact          # 200
curl -sI https://tengriwarofkhans.com/windows          # 302 → GitHub release windows-latest/Tengri-Setup.exe
curl -sI https://tengriwarofkhans.com/mac              # 302 → GitHub mac-latest
curl -sI https://tengriwarofkhans.com/admin            # 404
curl -sI https://tengriwarofkhans.com/admin/analytics  # 404
curl -sI https://tengriwarofkhans.com/README.md        # 404
curl -s  https://tengriwarofkhans.com/api/store/market # öz ölkən ("country":"AZ")
```

Brauzerdə: sayt telefonda və kompüterdə açılır, bütün düymələr işləyir; `https://tengriwarofkhans.com/<ADMIN_PATH>/`
panelini açır, daxil olmaq və «Analitika →» işləyir. Köhnə tətbiqlə giriş, oyun və WebSocket (xəbərlərin dərhal
gəlməsi) əvvəlki kimi işləyir.

## 6. Xarici panellərdə ünvanları dəyişmək

| Harada | Nə | Yeni dəyər |
|---|---|---|
| itch.io → oyun → Sub-products & DLC | Redeem URL | `https://tengriwarofkhans.com/api/store/itch-redeem` (secret dəyişmir) |
| AdMob → Rewarded ad unit → Server-side verification | Callback URL | `https://tengriwarofkhans.com/api/ads/ssv` |
| Play Console → Store presence / App content | Privacy policy | `https://tengriwarofkhans.com/privacy` |
| Play Console → Data safety → Data deletion | Hesab silmə linki | `https://tengriwarofkhans.com/delete-account` |
| Play Console → Store settings → Contact details | Website | `https://tengriwarofkhans.com` (AdMob `app-ads.txt`-i buradan oxuyur; sayt onu kökdə verir) |
| itch.io oyun səhifəsi | sayt linki (istəyə görə) | `https://tengriwarofkhans.com` |

Dəyişiklikdən sonra itch və AdMob test sorğusu ilə yoxlayın (`/api/health`-də `"itch":true`; AdMob-da "Verify URL").

## 7. Tətbiqin yeni versiyası

Yalnız 5-ci addım keçəndən sonra:

- **Android (Google Play):** yeni AAB (versionCode artırılır) Play-ə yüklənir. Paket adı **`net.ocaq.tengri` dəyişmir**.
- **Windows / macOS:** 4-cü addımdakı `bash server/deploy.sh` yeni paketi artıq serverə qoyur, quraşdırılmış oyunlar özü
  yenilənir. Yeni Windows quraşdırıcısı və macOS faylı GitHub Actions-da `main` build-i ilə hazırlanır.
- Yeni versiya ilk açılışda yadda saxlanmış köhnə ünvanı (`https://api.ocaq.net/ramilisaugur`) avtomatik
  `https://tengriwarofkhans.com`-a dəyişir; giriş (token), ad, ayarlar və hesab məlumatları olduğu kimi qalır — server və
  hesablar eynidir, yalnız ünvan dəyişir. Başqa (test/lokal) server ünvanları toxunulmur.
- Yeni domenə heç çatmaq mümkün deyilsə (DNS hələ yayılmayıb, sertifikat hələ yoxdur), tətbiq həmin sorğunu bir dəfə
  köhnə ünvan üzərindən göndərir — buna görə keçid dövründə oyunçu kəsilmir.

## 8. Keçid dövrü və köhnə ünvan

- Köhnə ünvan `https://api.ocaq.net/ramilisaugur` (ocaq.net admininin proksisi → VPS:1313) **hələ bağlanmamalıdır**:
  yenilənməmiş tətbiqlər ona qoşulur. Oyunçuların əksəriyyəti yeni versiyaya keçəndən sonra (Play Console statistikası)
  bağlana bilər.
- Köhnə proksi bağlanandan sonra:
  - `server/docker-compose.yml`-da port sətrini `"127.0.0.1:1313:1313"` edin və firewall-da 1313-ü bağlayın
    (`sudo ufw delete allow 1313/tcp`) — server yalnız Caddy üzərindən əlçatan olsun. Node/pm2 ilə işləyirsə
    1313-ü firewall-da bağlamaq kifayətdir.
  - `godot/scripts/net.gd`-dəki `LEGACY_SERVER` ehtiyat yolunu kodu silmək olar.

## 9. Geri qaytarma

Problem olarsa: `/etc/caddy/Caddyfile`-ı əvvəlki halına qaytarın və ya `sudo systemctl stop caddy` — oyun serveri və
köhnə ünvan işləməyə davam edir (server dəyişmir, yalnız önündəki proksi). Yeni tətbiq versiyası köhnə ünvana öz-özünə
keçir (7-ci addımdakı ehtiyat yol).
