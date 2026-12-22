// TENGRI: WAR OF KHANS — the website's texts in the game's languages (godot/scripts/app.gd LANGS: az, tr, en, ru).
// index.html carries the English text, so the page reads in English before this runs and without JavaScript.
// An element with data-i18n="key" gets the text, data-i18n-html="key" the text with its <br>/<span>, and
// data-i18n-attr="attribute:key; …" its attributes. The kingdoms' names come from the game's own translations
// (website/data/kingdoms.json "t", made by scripts/build-website.py). Add a language: one entry in LANGS and one text
// per key below.
window.TENGRI_I18N = {
  // [code, the language's own name], in the game's order
  LANGS: [["az", "Azərbaycanca"], ["tr", "Türkçe"], ["en", "English"], ["ru", "Русский"]],
  FALLBACK: "en",
  T: {
    "meta.title": {
      en: "Tengri: War of Khans — free turn-based strategy game",
      az: "Tengri: War of Khans — pulsuz növbəli strategiya oyunu",
      tr: "Tengri: War of Khans — ücretsiz sıra tabanlı strateji oyunu",
      ru: "Tengri: War of Khans — бесплатная пошаговая стратегия",
    },
    "meta.description": {
      en: "Free turn-based strategy game in your browser. Lead Attila, Genghis Khan, Suleiman, Timur, Caesar or Napoleon and build an empire. Also on Windows and macOS.",
      az: "Brauzerdə pulsuz növbəli strategiya oyunu. Atilla, Çingiz Xan, Sultan Süleyman, Əmir Teymur, Şah İsmayıl və ya Napoleon ilə imperiya qur. Windows və macOS-da da var.",
      tr: "Tarayıcıda ücretsiz sıra tabanlı strateji oyunu. Attila, Cengiz Han, Kanuni, Fatih, Timur veya Napolyon ile imparatorluğunu kur. Windows ve macOS'ta da var.",
      ru: "Бесплатная пошаговая стратегия в браузере. Веди Аттилу, Чингисхана, Сулеймана, Тимура, Цезаря или Наполеона и строй империю. Также на Windows и macOS.",
    },
    "meta.ogDescription": {
      en: "Lead legendary khanates, build an empire and shape history.",
      az: "Əfsanəvi xanlıqlara başçılıq et, imperiya qur və tarixi dəyiş.",
      tr: "Efsanevi hanlıklara liderlik et, bir imparatorluk kur ve tarihi şekillendir.",
      ru: "Веди легендарные ханства, строй империю и меняй историю.",
    },
    "lang.label": { en: "Language", az: "Dil", tr: "Dil", ru: "Язык" },
    "nav.rulers": { en: "Rulers", az: "Hökmdarlar", tr: "Hükümdarlar", ru: "Правители" },
    "nav.home": { en: "TENGRI: War of Khans — home", az: "TENGRI: War of Khans — ana səhifə", tr: "TENGRI: War of Khans — ana sayfa", ru: "TENGRI: War of Khans — на главную" },
    "nav.game": { en: "The game", az: "Oyun", tr: "Oyun", ru: "Об игре" },
    "nav.kingdoms": { en: "Kingdoms", az: "Dövlətlər", tr: "Devletler", ru: "Государства" },
    "nav.screens": { en: "Screenshots", az: "Ekran şəkilləri", tr: "Ekran görüntüleri", ru: "Скриншоты" },
    "nav.download": { en: "Download", az: "Yüklə", tr: "İndir", ru: "Скачать" },
    "nav.menu": { en: "Menu", az: "Menyu", tr: "Menü", ru: "Меню" },
    "cta.playNow": { en: "Play now", az: "İndi oyna", tr: "Hemen oyna", ru: "Играть" },
    "cta.playBrowser": { en: "Play in browser", az: "Brauzerdə oyna", tr: "Tarayıcıda oyna", ru: "Играть в браузере" },

    "hero.eyebrow": { en: "Turn-based grand strategy", az: "Növbəli qlobal strategiya", tr: "Sıra tabanlı büyük strateji", ru: "Пошаговая глобальная стратегия" },
    "hero.title": {
      en: "Rise from the steppe.<br><span>Rule your destiny.</span>",
      az: "Çöldən yüksəl.<br><span>Taleyinə hökm et.</span>",
      tr: "Bozkırdan yüksel.<br><span>Kaderine hükmet.</span>",
      ru: "Восстань из степи.<br><span>Правь своей судьбой.</span>",
    },
    "hero.lead": {
      en: "Unite the khanates, command legendary rulers and forge an empire that echoes through history. Free to play on Android, Windows, macOS and in your browser, with one account everywhere.",
      az: "Xanlıqları birləşdir, əfsanəvi hökmdarlara başçılıq et və tarixdə iz qoyan bir imperiya qur. Android, Windows, macOS və brauzerdə pulsuz oyna, hər yerdə bir hesabla.",
      tr: "Hanlıkları birleştir, efsanevi hükümdarlara komuta et ve tarihte iz bırakan bir imparatorluk kur. Android, Windows, macOS ve tarayıcıda ücretsiz oyna, her yerde tek hesapla.",
      ru: "Объедини ханства, веди за собой легендарных правителей и создай империю, которая войдёт в историю. Бесплатно на Android, Windows, macOS и в браузере, с одним аккаунтом везде.",
    },
    "hero.platforms": { en: "Platforms", az: "Platformalar", tr: "Platformlar", ru: "Платформы" },
    "hero.scroll": { en: "Scroll down", az: "Aşağı sürüşdür", tr: "Aşağı kaydır", ru: "Прокрутить вниз" },

    "game.eyebrow": { en: "The age of khans", az: "Xanlar dövrü", tr: "Hanlar çağı", ru: "Эпоха ханов" },
    "game.title": {
      en: "History is not<br><span>yet written.</span>",
      az: "Tarix hələ<br><span>yazılmayıb.</span>",
      tr: "Tarih henüz<br><span>yazılmadı.</span>",
      ru: "История ещё<br><span>не написана.</span>",
    },
    "f1.title": { en: "Legendary rulers", az: "Əfsanəvi hökmdarlar", tr: "Efsanevi hükümdarlar", ru: "Легендарные правители" },
    "f1.text": {
      en: "Collect historic khans, sultans and emperors. Each one brings an elite unit and a play style of their own.",
      az: "Tarixi xanları, sultanları və imperatorları topla. Hər biri özü ilə seçmə bir dəstə və öz oyun tərzini gətirir.",
      tr: "Tarihî hanları, sultanları ve imparatorları topla. Her biri seçkin bir birlik ve kendine özgü bir oyun tarzı getirir.",
      ru: "Собирай исторических ханов, султанов и императоров. Каждый приводит элитный отряд и свой стиль игры.",
    },
    "f2.title": { en: "Every turn counts", az: "Hər tur önəmlidir", tr: "Her tur önemli", ru: "Важен каждый ход" },
    "f2.text": {
      en: "Give your orders, end the turn and watch the world move at once. Plan ahead, because your rivals do.",
      az: "Əmrlərini ver, turu bitir və bütün dünyanın birdən hərəkətə gəlməsini izlə. Qabaqcadan düşün, çünki rəqiblərin də düşünür.",
      tr: "Emirlerini ver, turu bitir ve tüm dünyanın aynı anda harekete geçişini izle. Önceden plan yap, çünkü rakiplerin de yapıyor.",
      ru: "Отдай приказы, заверши ход и смотри, как весь мир приходит в движение разом. Планируй наперёд: соперники тоже не дремлют.",
    },
    "f3.title": { en: "Grow an empire", az: "İmperiyanı böyüt", tr: "İmparatorluğunu büyüt", ru: "Расширяй империю" },
    "f3.text": {
      en: "Found cities, research technologies, build an economy and an army strong enough to hold what you take.",
      az: "Şəhərlər sal, texnologiyalar araşdır, aldığını qoruyacaq qədər güclü iqtisadiyyat və ordu qur.",
      tr: "Şehirler kur, teknolojiler araştır, aldığını elde tutacak kadar güçlü bir ekonomi ve ordu kur.",
      ru: "Основывай города, изучай технологии, создавай экономику и армию, способную удержать завоёванное.",
    },
    "f4.title": { en: "Play your way", az: "İstədiyin kimi oyna", tr: "İstediğin gibi oyna", ru: "Играй по-своему" },
    "f4.text": {
      en: "Against the computer, with friends on one device, or online against players from around the world.",
      az: "Kompüterə qarşı, bir cihazda dostlarla və ya onlayn, dünyanın hər yerindən oyunçulara qarşı.",
      tr: "Bilgisayara karşı, tek cihazda arkadaşlarınla ya da çevrim içi olarak dünyanın dört bir yanından oyunculara karşı.",
      ru: "Против компьютера, с друзьями на одном устройстве или онлайн против игроков со всего мира.",
    },
    "stats.civs": { en: "Civilizations", az: "Dövlət", tr: "Devlet", ru: "Государств" },
    "stats.rulers": { en: "Historic rulers", az: "Tarixi hökmdar", tr: "Tarihî hükümdar", ru: "Правителей" },
    "stats.platforms": { en: "Platforms", az: "Platforma", tr: "Platform", ru: "Платформы" },
    "stats.account": { en: "Account everywhere", az: "Hesab, hər yerdə", tr: "Hesap, her yerde", ru: "Аккаунт везде" },

    "kingdoms.eyebrow": { en: "Choose your legacy", az: "Mirasını seç", tr: "Mirasını seç", ru: "Выбери своё наследие" },
    "kingdoms.title": { en: "The <span>kingdoms</span>", az: "<span>Dövlətlər</span>", tr: "<span>Devletler</span>", ru: "<span>Государства</span>" },
    "kingdoms.search": { en: "Search kingdoms or rulers", az: "Dövlət və ya hökmdar axtar", tr: "Devlet ya da hükümdar ara", ru: "Поиск государств и правителей" },
    "kingdoms.loading": { en: "Summoning the kingdoms…", az: "Dövlətlər toplanır…", tr: "Devletler toplanıyor…", ru: "Созываем государства…" },
    "kingdoms.none": { en: "No kingdom matches your search", az: "Axtarışa uyğun dövlət tapılmadı", tr: "Aramana uyan devlet bulunamadı", ru: "Ничего не найдено" },
    "kingdoms.failed": {
      en: "The kingdoms could not be loaded. Please refresh the page.",
      az: "Dövlətləri yükləmək alınmadı. Səhifəni yenilə.",
      tr: "Devletler yüklenemedi. Lütfen sayfayı yenile.",
      ru: "Не удалось загрузить государства. Обнови страницу.",
    },
    "kingdoms.ruler": { en: "Ruler", az: "Hökmdar", tr: "Hükümdar", ru: "Правитель" },

    "screens.eyebrow": { en: "A glimpse into the empire", az: "İmperiyaya bir baxış", tr: "İmparatorluğa bir bakış", ru: "Взгляд на империю" },
    "screens.title": { en: "The world of <span>Tengri</span>", az: "<span>Tengri</span> dünyası", tr: "<span>Tengri</span> dünyası", ru: "Мир <span>Tengri</span>" },
    "screens.shot": { en: "Screenshot {n}", az: "Ekran şəkli {n}", tr: "Ekran görüntüsü {n}", ru: "Скриншот {n}" },
    "screens.close": { en: "Close", az: "Bağla", tr: "Kapat", ru: "Закрыть" },

    "download.eyebrow": { en: "Your empire is waiting", az: "İmperiyan səni gözləyir", tr: "İmparatorluğun seni bekliyor", ru: "Твоя империя ждёт" },
    "download.title": { en: "Will you be <span>remembered?</span>", az: "Adın <span>yaddaşlarda qalacaqmı?</span>", tr: "<span>Hatırlanacak</span> mısın?", ru: "Тебя <span>запомнят?</span>" },
    "download.sub": {
      en: "Choose your platform and begin your rise. One account works on every platform.",
      az: "Platformanı seç və yüksəlişinə başla. Bir hesab bütün platformalarda işləyir.",
      tr: "Platformunu seç ve yükselişine başla. Tek hesap tüm platformlarda çalışır.",
      ru: "Выбери платформу и начни своё восхождение. Один аккаунт работает на всех платформах.",
    },
    "download.play": { en: "Android · Get it on", az: "Android · Yüklə", tr: "Android · Hemen indir", ru: "Android · Доступно в" },
    "download.for": { en: "Download for", az: "Yüklə", tr: "İndir", ru: "Скачать для" },
    "download.itch": { en: "Windows · macOS on", az: "Windows · macOS", tr: "Windows · macOS", ru: "Windows · macOS на" },
    "download.web": { en: "No download", az: "Yükləmədən", tr: "İndirmeden", ru: "Без загрузки" },
    "download.macNote": {
      en: "The macOS build is not notarized yet: on the first start, right-click the app and choose Open.",
      az: "macOS versiyası hələ Apple-ın yoxlamasından keçməyib: ilk açılışda tətbiqin üstünə sağ klik et və «Open» seç.",
      tr: "macOS sürümü henüz Apple onayından geçmedi: ilk açılışta uygulamaya sağ tıkla ve «Aç»ı seç.",
      ru: "Версия для macOS пока не заверена Apple: при первом запуске нажми на приложение правой кнопкой и выбери «Открыть».",
    },

    "footer.legal": { en: "Legal", az: "Hüquqi məlumat", tr: "Yasal bilgiler", ru: "Правовая информация" },
    "footer.privacy": { en: "Privacy Policy", az: "Məxfilik siyasəti", tr: "Gizlilik politikası", ru: "Политика конфиденциальности" },
    "footer.terms": { en: "Terms of Service", az: "İstifadə şərtləri", tr: "Kullanım koşulları", ru: "Условия использования" },
    "footer.contact": { en: "Contact", az: "Əlaqə", tr: "İletişim", ru: "Контакты" },
    "footer.delete": { en: "Delete account", az: "Hesabı sil", tr: "Hesabı sil", ru: "Удалить аккаунт" },
    "footer.rights": {
      en: "All rights reserved. The artwork may not be copied or reused.",
      az: "Bütün hüquqlar qorunur. Şəkilləri köçürmək və başqa yerdə işlətmək olmaz.",
      tr: "Tüm hakları saklıdır. Görseller kopyalanamaz ve başka yerde kullanılamaz.",
      ru: "Все права защищены. Изображения нельзя копировать и использовать повторно.",
    },
  },
};
