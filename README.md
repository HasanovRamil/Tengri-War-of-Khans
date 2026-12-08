# 🐺 Tengri: War of Khans
**Xaqanların Savaşı** — türk xaqanlıqları haqqında telefon üçün strategiya oyunu (React Native + Expo).

Polytopia kimi növbəli xanalı xəritə, Age of Empires kimi iqtisadiyyat və tarixi hökmdarlar.

## İşə salmaq

```bash
npm install
npx expo start        # telefonda Expo Go ilə QR kodu oxut
npm run simulate      # kompüter vs kompüter oyunlar: xəta yoxlaması və xalq balansı
npx tsx scripts/rules-test.ts   # diplomatiya, gəmilər, şəhər böyüməsi, qələbə qaydalarının yoxlaması
npx tsx scripts/bench.ts 32 9   # sürət ölçüsü: böyük xəritədə bir turun neçə ms çəkdiyi
npx tsx scripts/i18n-check.ts   # bütün mətnlər en/ru/tr lüğətlərində varmı
npx tsx scripts/difficulty.ts   # hər çətinlikdə "insan"ın qələbə faizi
npm run typecheck
```

## Oyun rejimləri

- **Diplomatiya modu** (oyun quranda): **Sadə** — ağac olduğu kimi; **İttifaq** — Elçilik, Andlaşma və İttifaq ticarəti əvvəldən açıq; **İttifaqsız** — təklif yoxdur, yalnız müharibə, Elçilik və ittifaq ağacdan çıxır, Casuslar Törədən açılır
- **Kompüterə qarşı**
- **Bir telefonda (hotseat):** 2-8 oyunçu bir telefonda; hər oyunçu öz növbəsində telefonu götürür, ancaq öz dumanını və öz tur nəticəsini görür
- **Online:** öz serverində (bax [`server/`](server/README.md)) — oyun yarat, 6 rəqəmli kodu dostlarına göndər, tur vaxtı (1 dəq … 24 saat, limitsiz), turu server həll edir, hər kəs ancaq gördüyünü alır

## Versiya 0.1-də olanlar

- **8 xalq:** Avropa Hunları (Atilla), Böyük Hun (Mete Xan), Osmanlı (Fatih), Səfəvi (Şah İsmayıl), Göytürk (Bilgə Xaqan), Səlcuqlu (Alp Arslan), Teymurilər (Əmir Teymur), Qızıl Orda (Batu Xan) — hər birinin öz vahid göstəriciləri, başlanğıc və xüsusi araşdırmaları, xüsusi vahidi (Yeniçəri, Qızılbaş, Börü atlısı, Qulam, Döyüş fili, Qıpçaq atlısı)
- **Dünya imperiyaları:** Massagetlər (Tomris), Əhəmənilər (Kir II), Makedoniya (İsgəndər), Roma (Yuli Sezar), Fransa (Napoleon) — xüsusi vahidlər: Saka atlı oxçusu, Ölümsüzlər, Falanqa, Legioner, İmperator qvardiyası
- **Yeni imperiyalar:** Babur İmperiyası (Baburlular), Maratha (Şivaji), Rusiya (I Pyotr), İspaniya (V Karl), Prussiya (Böyük Fridrix), İngiltərə (I Elizabet), Çin (Qin Şi Huanq), Monqollar (Çingiz Xan), Yaponiya (Oda Nobunaqa) — xüsusi vahidlər: Kazak, Konkistador, Qrenadir, Bargir, Uzun yaylı oxçu, Çukonu, Keşik, Samuray
- Hər hökmdarın öz SVG portreti var (cəmi 22 xalq)
- Hər oyunda 3 təsadüfi rəqib
- **Tur sistemi:** hamı eyni anda planlaşdırır; tur bitəndə əmrlər oyunçu ardıcıllığı ilə icra olunur və canlı göstərilir. **Sıra oyunun əvvəlində püşklə təyin olunur:** N oyunçu (insan + kompüter, 16-ya qədər) 1-dən N-ə qədər rəqəm çəkir, hər rəqəm bir dəfə düşür, 1 birinci oynayır. Ortada rəqəm barabanı fırlanır və hər oyunçu üçün öz rəqəmində dayanır. Sıra oyunun sonuna qədər dəyişmir; məğlub olan sıradan çıxır. Online-da püşkü server atır. Xəritənin sağında sıra paneli (toxunanda bütün sıra, çəkilən rəqəmlər və statuslar)
- **Kəndlər:** boş kəndə əsgər apar, növbəti tur "Tut" bas (Hunlar gəldiyi turda tutur)
- **Limitlər:** hər şəhər `səviyyə + 1` kəndli və ayrıca `səviyyə + 1` əsgər yeri verir (bütün şəhərlər toplanır). Kəndli binalardan az olur, hansı binada işləyəcəyini sən seçirsən. Kral və sərkərdələr sayılmır
- **Resurslar:** 🍖 ət, 🪵 taxta, 🪨 daş, 🪙 qızıl. Heyvan və meyvə öz-özünə heç nə vermir: öz ərazində bina tikirsən (ovçu daxması, meyvə bağı, tarla, odunçu, daş ocağı, qızıl mədəni, balıqçılıq) və binaya **kəndli göndərirsən**. Kəndlisiz bina qazanc vermir. Kəndlilər bütün imperiyanın ortaq hovuzudur: şəhərdə hazırlanır və istənilən boş kəndli öz torpağındakı istənilən binaya göndərilə bilər. Tarla 2 turda yetişir
- **Araşdırma** qızılla: 6 qol (Torpaq, At, Meşə, Dağ, Dəniz, Dövlət), 62 araşdırma, hökmdarın ətrafında dairəvi ağac. Dağa çıxmaq Dağçılıq tələb edir, dağa yol çəkmək olmur; limanlar 3 səviyyəli, gəmilər böyüdülür; Kəşfiyyat qolu (Casuslar → Xəfiyyə → Böyük xəritə → Casus şəbəkəsi) düşməni göstərir. Qiymət: səviyyə × 2 + (şəhər − 1) + hər 2 araşdırmaya +1; Yazı və Mədrəsə ucuzlaşdırır
- **Bina səviyyələri:** hər iqtisadi bina 3 səviyyəlidir; araşdırma səviyyəni açır, hər binanı ayrıca resursla yüksəldirsən (tarla 2→3→5 ət, qızıl mədəni 3→4→6 qızıl...) Hər səviyyənin öz görünüşü var (ulduz yoxdur): tarla → hasar + ot tayası → böyük sahə + yel dəyirmanı; bağ → meyvə ağacı → hasarlı bağ + anbar; ovçu → dəri qurutma → gözətçi qülləsi + ov iti; odunçu → odun yığını → mişar tövləsi; daş ocağı → bloklar → kran; qızıl mədəni → vaqon → şaxta qülləsi; balıqçılıq → tor → liman daxması + 2 qayıq
- **Şəkillər:** 20 hökmdarın rəsm portreti və xəritədə bina/heyvan şəkilləri (`assets/portraits`, `assets/map`); şəkli olmayanlar vektorla çəkilir
- **Hesab silmə** tətbiqdə və serverin `/delete-account` səhifəsində, məxfilik siyasəti `/privacy`-də
- **Play Market:** bax [`store/PLAY_STORE.md`](store/PLAY_STORE.md)
- **Yollar:** yolda hərəkət 2 qat sürətli; paytaxta yolla bağlı şəhər əlavə qızıl verir
- **Kral:** öləndə 3 tur üsyan — heç bir əmr, qazanc, tikinti yoxdur; sonra paytaxtda (paytaxt yoxdursa ən güclü şəhərdə) qayıdır
- **Şəhər böyüməsi:** hər yeni bina və hər bina səviyyəsi yüksəlişi (tarla, bağ, mədən...) şəhərə +1 artım verir
- **Sərkərdələr:** şəhər 4-cü səviyyədən sonra hər yeni səviyyədə tarixi sərkərdə gəlir (hər xalqın ən azı 15 sərkərdəsi var: Bleda, Barbaros, Allahverdi Xan, Subutay...). Ölən sərkərdə qayıtmır
- **Diplomatiya (🤝):** müharibə / sülh / ittifaq. Sülhdə hücum və şəhər tutmaq olmur; müttəfiqlər bir-birinin gördüyünü görür və birlikdə qalib gəlir. Təkliflər: resurs ↔ resurs, şəhər (torpaq) ↔ qızıl, sülh və ittifaq təklifi, müharibə elanı. Məğlub olan kompüter hökmdarı qalibə xəracla barışıq təklif edir. İnsan cavabı növbəti turda verir, kompüter dərhal
- **Gəmilər əsgər daşıyır:** kiçik qayıq (Balıqçılıq) 1, döyüş gəmisi (Gəmiçilik) 2, böyük gəmi (Naviqasiya) 3 əsgər. Gəmilər əsgər limitinə daxil deyil — hər liman 1 gəmi yeri verir. Gəmi batsa, içindəki əsgərlər də ölür. Kompüter də adalar arasında ordu daşıyır
- **Xəritə tipləri (Polytopia kimi):** Quraqlıq, Göllər, Pangeya, Qitələr, Arxipelaq, Su dünyası
- **Məğlubiyyət:** məğlub olan xalqın adı siyahıda açılır, kim tərəfindən yıxıldığı göstərilir və ekranda bildiriş çıxır
- **Döyüş:** Polytopia düsturu, nizəçi atlıya, atlı oxçuya, oxçu piyadaya üstün; şəhərdə müdafiə bonusu, divar 3 qat
- **Müharibə dumanı:** xəritə buludla örtülüdür, vahidlər və şəhərlər ətrafı görür. Görünməyən rəqib vahidləri və onların sakit hərəkətləri (tikinti, araşdırma) gizlidir; döyüş, şəhər tutma və kral ölümü hamıya bəlli olur. Kompüter də ancaq gördüyünü bilir və kəşf edir. Tur nəticəsində yalnız öz hərəkətlərin və rəqiblərin **sənin görə bildiyin yerdə** etdikləri göstərilir (kimin nə etdiyi aşağıda hamıya yazılmır); yalnız məğlub olan xalq hamıya elan olunur. Kəşf olunmuş, amma indi görünməyən yerlər son gördüyün kimi qalır — rəqibin oradakı yeni binası, tutulan şəhəri sən gedib baxana qədər görünmür (online-da server hər oyunçunun yaddaşını saxlayır)
- Oyun ancaq kralla başlayır: kəndliləri (🍖2) və əsgərləri şəhərdə özün hazırlayırsan
- Xəritə vektor qrafika ilə çəkilir (3D xana blokları, ağaclar, dağlar, heyvanlar, binalar, şəhərlər, bulud dumanı, hər vahid növü üçün Polytopia tərzli fiqurlar, binalarda işləyən kəndlilər və can zolaqları); barmaqla sürüşdürmə, iki barmaqla böyütmə, ＋/－ və 🎯 (paytaxta qayıt) düymələri
- **Qələbə:** xal limiti (3000 / 5000 / 8000 / 12000) — ilk çatan qalib; və ya **fəth** — bütün rəqib şəhərləri alan qalib. Hər iki rejimdə hamını fəth etmək və ya qalanların hamısının müttəfiq olması oyunu bitirir
- **Kompüterin çətinliyi:** Asan (gəlir ×0.55, ehtiyatlı, tez barışır), Normal, Çətin (gəlir ×1.3, əlavə başlanğıc resursu, cəsarətli), Xaqan (gəlir ×1.5, böyük ehtiyat, aqressiv, çətin barışır). Kompüter heç vaxt dumanın arxasını görmür. Simulyasiyada normal oyunçunun 3 rəqibə qarşı qələbəsi: 54% / 13% / 8% / 0%
- **Dillər:** Azərbaycan, Türk, İngilis, Rus — Profil → Dil (və ya qeydiyyat ekranındakı bayraqlar). Mənbə dil Azərbaycancadır: interfeys mətnləri `t('…')` ilə `src/i18n/{en,ru,tr}.ts` lüğətlərindən, xalq/araşdırma/vahid adları `src/i18n/data/` cədvəllərindən gəlir. Mühərrik dildən asılı deyil: səhv mesajlarını Azərbaycanca şablon + parametr kimi göndərir, tətbiq tərcümə edir. Sərkərdə və şəhər adları xüsusi ad kimi dəyişmir
- **Online-da çıxan oyunçu:** 3 tur əmr göndərməyən və ya bağlantısı 1 dəqiqədən çox kəsilən oyunçu üçün digərlərində "Yerini kompüterə ver" düyməsi çıxır; xalqı kompüter oyunun çətinliyi ilə idarə edir (vahidlər, şəhərlər, resurslar, ittifaqlar qalır). Qayıdanda "İdarəni geri al"
- **Oyun içi ayarlar (⚙️):** döyüş səsləri, əsgər cavabı, hamısını söndür — Profildəki ayarlarla eyni, oyunu dayandırmır
- **Profil:** ad, e-poçt, online statistika (bitən oyun, qələbə, davam edən, dost), dil, çıxış, hesabı sil
- **Dostlar:** istifadəçi adı ilə istək göndər, qəbul et/rədd et, sil; kim onlayndır; gözləmə otağından dosta dəvət — dəvət dostun "Dostlar" səhifəsində görünür, bir toxunuşla qoşulur
- **Pəncərələr** (`components/Sheet.tsx`) Android-in status və naviqasiya zolaqlarına girmir — düymələr həmişə toxunula biləndir
- **Sürət:** tur hissə-hissə hesablanır (ekran donmur), replay yalnız gördüyün hadisələri göstərir, xəritədə yalnız dəyişən xanalar yenidən çəkilir

## Struktur

```
src/game/      oyun mühərriki (təmiz TypeScript, UI-dan asılı deyil)
  types.ts     məlumat tipləri
  civs.ts      xalqlar, hökmdarlar, sərkərdələr, səviyyələr
  techs.ts     araşdırma ağacı
  rules.ts     hərəkət, döyüş, ərazi, gəlir
  turn.ts      turun həlli (eyni vaxtda plan → ardıcıl icra)
  ai.ts        kompüter rəqib
  mapgen.ts    xəritə yaradılması
src/app/       ekranlar (Expo Router)
src/components izometrik xəritə
```

## Növbəti addımlar

- Qalan xalqlar (Nadir Şah, Ağqoyunlu, Qaraqoyunlu, Hannibal, Səlahəddin, Osmanlıdan əvvəlki bəyliklər)
- Səviyyələr (2-ci və 3-cü səviyyə qəhrəmanları, pullu açılış)
- Reytinqli online oyunlar, bildirişlər, kampaniyalar (Çaldıran, Ankara, Malazgird)
- Animasiyalar (vahid hərəkəti, döyüş effektləri), səs və musiqi
