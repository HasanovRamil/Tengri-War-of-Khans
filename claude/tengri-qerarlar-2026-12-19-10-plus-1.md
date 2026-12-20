# 10 + 1 ordu: hər hökmdarın 10 adi və 1 öz əsgəri (2026-12-19)

Hüseyn: "Hər kralın 10 + 1 xüsusi əsgəri olacaq. Şahi topu xüsusi deyil, çünki hamısında top var, sadəcə adıdır."

- **10 adi əsgər:** 9 ümumi əsgər (piyada, nizəçi, oxçu, atlı, atlı oxçu, top, 3 gəmi) və şəhər mühafizəçisi. "Oyunu qur"dakı ordu siyahısı indi mühafizəçini də göstərir: "11 fərqli əsgər" = 10 adi + 1 xüsusi.
- **1 xüsusi əsgər:** kataloqdakı 11-ci əsgər top / mühasirə maşını, gəmi və ya dövlətin adi əsgərinin başqa adı idisə (Şahi Mühasirə Topu, Varna Azabı, Firon Döyüş Arabası), hökmdar dövlətin öz əsgəri ilə (civs.json "army") çıxır: köhnə səviyyəsinin əsgəri, yoxdursa dövlətin başqa belə hökmdarlarının az işlətdiyi. 30 hökmdar; siyahını `python3 scripts/build-roster.py` çap edir. Kataloqdakı əsgər `pdf`-də qalır.
- Sözlərinə görə gəmi/top kimi oxunan, amma quruda vuruşan adamlar (Qara dəniz Akınçısı, Eldəniz Atlı Oxçusu, Mühasirə Oxçusu, dənizçilər, qayıqçılar, Dəniz Piyadası) öz adları ilə quru əsgəri oldu.
- **İki ekran eyni:** "Hamısına bax" (Hökmdar məlumatı) indi qısa siyahıdakı hökmdarın öz 11-cisini göstərir (əvvəl dövlətin köhnə ordusundan götürürdü, ona görə Fatih bir yerdə Dəli, o biri yerdə Şahi Mühasirə Topu idi).
- Dövlət əsgərindən qurulan 11-ci əsgər (units.json "baseOf") həmin əsgərin şəklini, adını (tərcüməsi ilə), görünüşünü və özəlliyini daşıyır; gücü başqa 11-ci əsgərlər kimi eyni zolağa salınır.
