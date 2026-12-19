# Tengri qərarları, 2026-12-19: Qut qeydi SQLite-da (yeni iqtisadiyyatın 1-ci mərhələsi)

## Hüseynin istəyi
Yeni iqtisadiyyat brief-i (QUT, sandıq, kolleksiya, 292 hökmdar). Rəqəmlər hələ təsdiqlənməyib («Əvvəl danışaq»), ona görə bu
mərhələ heç bir qiymət və mükafatı dəyişmir, yalnız saxlama və təhlükəsizliyi.

## Nə dəyişdi
- `server/economy.ts`: Node 22-nin `node:sqlite`-ı ilə `DATA_DIR/economy.sqlite`. Cədvəllər: `wallets`, `inventory`,
  `ledger` (silinmir, hər sətirdə sonrakı balans), `idempotency`, `once_keys`.
- Bütün Qut və hökmdar dəyişiklikləri (sandıq, rotasiya, günlük, səviyyə, tapşırıq, video, Play/itch alışları, geri
  qaytarma, admin hədiyyəsi, oyun XP-si) bir `BEGIN IMMEDIATE … COMMIT`-dədir. Xəta olsa heç nə yazılmır.
- `Idempotency-Key` başlığı: eyni açarla təkrar sorğu ilk cavabı alır, ikinci dəfə ödənmir.
- Play/itch token-i, geri qaytarma və oyun XP-si `once_keys`-də bir dəfəlikdir.
- `GET /api/wallet/ledger`: hesabın Qut tarixçəsi.
- Düzəliş: həftəlik rotasiyadan alınan hökmdar hesabın `owned` siyahısına düşmürdü (`{ ...u }` surətinə yazılırdı).

## Testlər
`server/economy-test.ts` (20 yoxlama) `npm test`-ə əlavə olundu. Bütün server testləri keçir.

## Deploy
Server deploy lazımdır. İlk açılışda köhnə hesablar köçürülür. Yedəkdə `economy.sqlite*` faylları da olmalıdır.
