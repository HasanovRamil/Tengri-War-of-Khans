# Mərhələ 1 faylları

Bu qovluq ədalətli tur sırasının riyazi əsasıdır, kod dəyişməzdən əvvəl yazılıb.

- `merhele-1-hesabat.md`: sübutlar, cədvəllər, köhnə fırlanmanın yoxlanması.
- `verify-schedules.ts`: yoxlama skripti.
- `run-output.txt`: skriptin həqiqi çıxışı.

Skript köhnə `src/game/order.ts`-ə qarşı yazılıb (commit `2866dc6`, fırlanma sırası). Yenidən işlətmək üçün həmin commit-in faylını verin:

```
git show 2866dc6:src/game/order.ts > /tmp/old-order.ts
npx tsx docs/fair-turn-order/stage1/verify-schedules.ts /tmp/old-order.ts
```

İndiki `order.ts`-ə qarşı köhnə fırlanma yoxlamaları uyğun gəlməyəcək, çünki sıra artıq güzgü cədvəlidir. Yeni kodun yoxlamaları `scripts/rules-test.ts`, `scripts/turn-order-check.ts` və `godot/tests/run_tests.gd`-dədir.
