# Qərarlar — 2026-12-24: dostunu dəvət et

## PR #PR2 — Dəvət kodu və 500 Qut hədiyyə

**Rəqəmlər** `shared/store.json` → `qut.invite`: `qut` 500, `days` 7, `maxRewards` 10. Dəyişmək üçün yalnız bura.

**Server** (`server/invites.ts`, `server/index.ts`, `src/game/wallet.ts`)
- Hər hesabın 6 simvollu kodu var (0/O, 1/I/L yoxdur), ilk dəfə istəniləndə yaranır. Link: `https://tengriwarofkhans.com/invite/KOD` — kod, qayda, Google Play və brauzer düymələri olan səhifə (brauzerin dilində, 12 dil).
- `GET /api/invite`: kod, link, rəqəmlər, neçə nəfər dəvət edib, kod yaza bilərmi.
- `POST /api/invite/redeem`: sonradan kod yazmaq. Qeydiyyatda kod `POST /api/auth/register`-də (`inviteCode`) yoxlanır, hesab yarananda tətbiq olunur. Kod yazılanda ikisi dərhal dost olur.
- Mükafat: yeni oyunçunun **sayılan** ilk onlayn oyunu bitəndə (`gameBlocker`: tək deyil, erkən təslim deyil, qısa deyil, özü oynayıb — onlayn mükafatın indiki qaydaları; gündəlik limitlər bura aid deyil). Sayılmayan oyun heç nə həll etmir, növbəti sayılan oyun gözlənilir. Qərar bir dəfə verilir.
- Ödəniş `econTx` ilə, `once` açarları `invite/<id>:invitee` və `:inviter` — iki dəfə verilmir. Tarixçədə `invite:invitee` / `invite:inviter`. İkisinə də məktub gedir.
- Sui-istifadə: kod yalnız hesab açılandan 7 gün ərzində; bir hesab bir kod; öz kodu olmaz; eyni cihaz → heç kimə mükafat yoxdur; dəvət edən ən çox 10 dəvətə görə alır (11-cidən sonra yeni oyunçu yenə alır).
- Eyni cihaz: tətbiq yalnız dəvət sorğularında (kodunu açanda, kod yazanda, qeydiyyatın sonunda) `X-Invite-Device` başlığında öz təsadüfi quraşdırma ID-sini göndərir (`user://install.cfg`, analitikanın ID-si; yenidən quraşdırma yeni ID yaradır). Server yalnız onun hash-ini saxlayır (hesab başına ən çox 5). Köhnə tətbiq və veb ID göndərməsə, bu yoxlama işləmir.
- Admin paneli: oyunçu səhifəsində "Kim dəvət edib", "Neçə nəfər dəvət edib" (siyahı və nəticə), "Dəvət kodu". Məlumat ixracına (`/api/me/export`) da əlavə olundu. Hesab silinəndə kod da silinir.

**Tətbiq**
- Dostlar → "Dostunu dəvət et": kod, link, Kopyala / WhatsApp / Telegram (veb linklər, plaqinsiz), statistika; hesab yenidirsə dostun kodunu yazmaq üçün sahə (`godot/scripts/ui/invite_sheet.gd`).
- Qeydiyyat formasında "Dəvət kodu (könüllü)".
- Qut tarixçəsində "Dəvət hədiyyəsi".

**Açıq məsələ**: məxfilik siyasəti (shared/privacy.json, PR #124-də v4) quraşdırma ID-sinin hash-inin dəvət üçün saxlandığını bir cümlə ilə yazmalıdır.

**Testlər**: `server/invite-test.ts`, `server/invite-api.ts` (npm test-ə əlavə), `godot/tests/invite_shots.tscn` (godot-build.yml-də onlayn addımına əlavə).

**Deploy lazımdır**: PR birləşəndən sonra `ssh ocaq-vps "cd ~/tengri-rise-of-khans && bash server/deploy.sh"`. Tətbiqin yeni düymələri yeni versiya ilə gəlir.
