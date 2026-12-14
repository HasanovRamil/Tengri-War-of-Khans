#!/usr/bin/env python3
"""Writes shared/achievements.json: the achievement library (categories, rarities, stats, achievements, frames).

    python3 scripts/make-achievements.py      then: npx tsx scripts/sync-shared.ts

Every text is given in all four languages (az / en / tr / ru), like rulers.json and commanders.json.
A stat is counted per game by src/game/achievements.ts (= godot/engine/achievements.gd) and kept per account
on the server: "sum" adds every game, "max" keeps the best game, "set" counts different values, "meta" counts
unlocked achievements. An achievement is reached when its stat's value is at least its target.
Rewards are only cosmetic: a medal (every achievement), a badge (gold and up), a profile title (platinum and up)
and a profile frame per rarity. Nothing here changes the game.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')


def L(az, en, tr, ru):
    return {'az': az, 'en': en, 'tr': tr, 'ru': ru}


RARITIES = [
    {'id': 'bronze', 'color': '#cd7f32', 'name': L('Tunc', 'Bronze', 'Bronz', 'Бронза')},
    {'id': 'silver', 'color': '#c9d1d9', 'name': L('Gümüş', 'Silver', 'Gümüş', 'Серебро')},
    {'id': 'gold', 'color': '#d4af37', 'name': L('Qızıl', 'Gold', 'Altın', 'Золото')},
    {'id': 'platinum', 'color': '#9fe3e8', 'name': L('Platin', 'Platinum', 'Platin', 'Платина')},
    {'id': 'legendary', 'color': '#ff7a2f', 'name': L('Əfsanəvi', 'Legendary', 'Efsanevi', 'Легенда')},
]

CATEGORIES = [
    ('military', '⚔', L('Hərbi', 'Military', 'Askerî', 'Военные')),
    ('conquest', '🏰', L('Ərazi və fəth', 'Territory & Conquest', 'Toprak ve Fetih', 'Земли и завоевания')),
    ('rule', '👑', L('Hökmdarlıq', 'Rulership', 'Hükümdarlık', 'Правление')),
    ('economy', '💰', L('İqtisadiyyat və xəzinə', 'Economy & Treasury', 'Ekonomi ve Hazine', 'Экономика и казна')),
    ('build', '🏗', L('Tikinti və şəhər', 'Construction & Cities', 'İnşaat ve Şehir', 'Строительство и города')),
    ('science', '📜', L('Elm və kəşf', 'Science & Research', 'Bilim ve Araştırma', 'Наука и исследования')),
    ('army', '🛡', L('Ordu və təlim', 'Army & Training', 'Ordu ve Eğitim', 'Армия и обучение')),
    ('diplomacy', '🤝', L('Diplomatiya və ittifaq', 'Diplomacy & Alliances', 'Diplomasi ve İttifaklar', 'Дипломатия и союзы')),
    ('explore', '🧭', L('Kəşfiyyat və xəritə', 'Exploration & Discovery', 'Keşif ve Harita', 'Разведка и карта')),
    ('naval', '⚓', L('Dəniz və daşıma', 'Naval & Transport', 'Deniz ve Taşıma', 'Флот и перевозки')),
    ('siege', '🏹', L('Mühasirə, hücum, müdafiə', 'Sieges, Attack & Defense', 'Kuşatma, Saldırı, Savunma', 'Осада, штурм и оборона')),
    ('multiplayer', '🌐', L('Online və rəqabət', 'Multiplayer & Competition', 'Çevrim İçi ve Rekabet', 'Сетевая игра')),
    ('challenge', '🔥', L('Çətinlik və sınaqlar', 'Difficulty & Challenges', 'Zorluk ve Sınavlar', 'Сложность и испытания')),
    ('factions', '🐺', L('Dövlətlər və sivilizasiyalar', 'Factions & Civilizations', 'Devletler ve Medeniyetler', 'Державы и цивилизации')),
    ('legend', '🌟', L('Gizli və əfsanəvi', 'Hidden & Legendary', 'Gizli ve Efsanevi', 'Тайные и легендарные')),
]

# id, src (the per-game value), agg, one (target 1), many ({n})
STATS = []


def stat(id, src, agg, one, many):
    STATS.append({'id': id, 'src': src, 'agg': agg, 'one': one, 'many': many})


# ---------- military ----------
stat('kills', 'kills', 'sum',
     L('Döyüşdə qalib gəl', 'Win a battle', 'Bir savaş kazan', 'Выиграй сражение'),
     L('Döyüş qazan: {n}', 'Win battles: {n}', 'Savaş kazan: {n}', 'Выиграй сражения: {n}'))
stat('killsBest', 'kills', 'max', None,
     L('Bir oyunda döyüş qazan: {n}', 'Win battles in one game: {n}', 'Tek oyunda savaş kazan: {n}', 'Выиграй сражения за одну игру: {n}'))
stat('kingsSlain', 'kingsSlain', 'sum',
     L('Düşmən hökmdarını döyüşdə öldür', 'Slay an enemy ruler in battle', 'Düşman hükümdarını savaşta öldür', 'Срази вражеского правителя в бою'),
     L('Düşmən hökmdarı öldür: {n}', 'Slay enemy rulers: {n}', 'Düşman hükümdarı öldür: {n}', 'Срази вражеских правителей: {n}'))
stat('heroesSlain', 'heroesSlain', 'sum',
     L('Düşmən sərkərdəsini məğlub et', 'Defeat an enemy commander', 'Düşman komutanını yen', 'Победи вражеского полководца'),
     L('Düşmən sərkərdəsi məğlub et: {n}', 'Defeat enemy commanders: {n}', 'Düşman komutanı yen: {n}', 'Победи вражеских полководцев: {n}'))
stat('attacks', 'attacks', 'sum', None,
     L('Hücum et: {n}', 'Launch attacks: {n}', 'Saldırı yap: {n}', 'Проведи атаки: {n}'))
# ---------- conquest ----------
stat('captures', 'captures', 'sum',
     L('İlk ərazini (şəhər və ya kənd) ələ keçir', 'Capture your first territory (a town or village)', 'İlk toprağını (şehir ya da köy) ele geçir', 'Захвати первую территорию (город или деревню)'),
     L('Ərazi ələ keçir: {n}', 'Capture territories: {n}', 'Toprak ele geçir: {n}', 'Захвати территории: {n}'))
stat('capturesPlayer', 'capturesPlayer', 'sum',
     L('Rəqibdən şəhər al', 'Take a town from a rival', 'Rakipten şehir al', 'Отбей город у соперника'),
     L('Rəqiblərdən şəhər al: {n}', 'Take towns from rivals: {n}', 'Rakiplerden şehir al: {n}', 'Отбей города у соперников: {n}'))
stat('peakCities', 'peakCities', 'max', None,
     L('Bir oyunda eyni anda şəhərə sahib ol: {n}', 'Hold towns at once in one game: {n}', 'Bir oyunda aynı anda şehre sahip ol: {n}', 'Владей городами одновременно: {n}'))
stat('peakTiles', 'peakTiles', 'max', None,
     L('Bir oyunda torpaq xanasına sahib ol: {n}', 'Rule tiles of land in one game: {n}', 'Bir oyunda toprak karesine hükmet: {n}', 'Владей клетками земли в одной игре: {n}'))
stat('eliminations', 'eliminations', 'sum',
     L('Bir xalqı oyundan çıxar', 'Knock a people out of the game', 'Bir halkı oyundan çıkar', 'Выбей народ из игры'),
     L('Xalqı oyundan çıxar: {n}', 'Knock peoples out of the game: {n}', 'Halkı oyundan çıkar: {n}', 'Выбей народы из игры: {n}'))
# ---------- rule ----------
stat('played', 'played', 'sum',
     L('İlk oyununu sona çatdır', 'Finish your first game', 'İlk oyununu bitir', 'Доиграй первую партию'),
     L('Oyunu sona çatdır: {n}', 'Finish games: {n}', 'Oyun bitir: {n}', 'Доиграй партии: {n}'))
stat('won', 'won', 'sum',
     L('İlk qələbəni qazan', 'Win your first game', 'İlk zaferini kazan', 'Одержи первую победу'),
     L('Qələbə qazan: {n}', 'Win games: {n}', 'Zafer kazan: {n}', 'Одержи победы: {n}'))
stat('roundsAlive', 'roundsAlive', 'sum', None,
     L('Tur boyu hökm sür: {n}', 'Rule for turns: {n}', 'Tur boyunca hükmet: {n}', 'Правь на протяжении ходов: {n}'))
stat('commanders', 'commanders', 'sum',
     L('İlk sərkərdəni qazan', 'Gain your first commander', 'İlk komutanını kazan', 'Получи первого полководца'),
     L('Sərkərdə qazan: {n}', 'Gain commanders: {n}', 'Komutan kazan: {n}', 'Получи полководцев: {n}'))
stat('kingReturns', 'kingReturns', 'sum',
     L('Üsyandan sonra hökmdarını taxta qaytar', 'Bring your ruler back to the throne after a rebellion', 'İsyandan sonra hükümdarını tahta geri getir', 'Верни правителя на трон после мятежа'),
     L('Hökmdarını taxta qaytar: {n}', 'Restore your ruler to the throne: {n}', 'Hükümdarını tahta döndür: {n}', 'Верни правителя на трон: {n}'))
stat('peakScore', 'peakScore', 'max', None,
     L('Bir oyunda xal topla: {n}', 'Reach points in one game: {n}', 'Bir oyunda puan topla: {n}', 'Набери очков за одну игру: {n}'))
stat('cityLevel', 'cityLevel', 'max', None,
     L('Şəhəri bu səviyyəyə qaldır: {n}', 'Raise a town to level {n}', 'Bir şehri bu seviyeye çıkar: {n}', 'Подними город до уровня {n}'))
stat('villagers', 'villagers', 'sum', None,
     L('Kəndli yetişdir: {n}', 'Train villagers: {n}', 'Köylü yetiştir: {n}', 'Обучи крестьян: {n}'))
# ---------- economy ----------
stat('goldEarned', 'goldEarned', 'sum', None,
     L('Qızıl qazan: {n}', 'Earn gold: {n}', 'Altın kazan: {n}', 'Заработай золота: {n}'))
stat('foodEarned', 'foodEarned', 'sum', None,
     L('Ərzaq topla: {n}', 'Gather food: {n}', 'Yiyecek topla: {n}', 'Собери еды: {n}'))
stat('woodEarned', 'woodEarned', 'sum', None,
     L('Taxta topla: {n}', 'Gather wood: {n}', 'Odun topla: {n}', 'Собери дерева: {n}'))
stat('stoneEarned', 'stoneEarned', 'sum', None,
     L('Daş çıxart: {n}', 'Quarry stone: {n}', 'Taş çıkar: {n}', 'Добудь камня: {n}'))
stat('resEarned', 'resEarned', 'sum', None,
     L('Cəmi resurs topla: {n}', 'Gather resources in total: {n}', 'Toplam kaynak topla: {n}', 'Собери ресурсов всего: {n}'))
stat('peakGold', 'peakGold', 'max', None,
     L('Xəzinədə eyni anda qızıl saxla: {n}', 'Hold gold in the treasury at once: {n}', 'Hazinede aynı anda altın biriktir: {n}', 'Накопи золота в казне: {n}'))
stat('goldSpent', 'goldSpent', 'sum', None,
     L('Qızıl xərclə: {n}', 'Spend gold: {n}', 'Altın harca: {n}', 'Потрать золота: {n}'))
# ---------- construction ----------
stat('built', 'built', 'sum',
     L('İlk binanı tik', 'Raise your first building', 'İlk binanı kur', 'Возведи первую постройку'),
     L('Bina tik və ya yüksəlt: {n}', 'Build or upgrade buildings: {n}', 'Bina kur ya da yükselt: {n}', 'Построй или улучши постройки: {n}'))
stat('farms', 'b_farm', 'sum', None,
     L('Tarla sal: {n}', 'Plant farms: {n}', 'Tarla kur: {n}', 'Заложи поля: {n}'))
stat('goldmines', 'b_goldmine', 'sum',
     L('Qızıl mədəni aç', 'Open a gold mine', 'Altın madeni aç', 'Открой золотой рудник'),
     L('Qızıl mədəni aç: {n}', 'Open gold mines: {n}', 'Altın madeni aç: {n}', 'Открой золотые рудники: {n}'))
stat('markets', 'b_market', 'sum',
     L('Bazar qur', 'Build a market', 'Pazar kur', 'Построй рынок'),
     L('Bazar qur: {n}', 'Build markets: {n}', 'Pazar kur: {n}', 'Построй рынки: {n}'))
stat('roads', 'b_road', 'sum', None,
     L('Yol çək: {n}', 'Lay roads: {n}', 'Yol döşe: {n}', 'Проложи дороги: {n}'))
stat('upgrades', 'upgrades', 'sum',
     L('Binanı yüksəlt', 'Upgrade a building', 'Bir binayı yükselt', 'Улучши постройку'),
     L('Bina yüksəlt: {n}', 'Upgrade buildings: {n}', 'Bina yükselt: {n}', 'Улучши постройки: {n}'))
stat('barracks', 'b_barracks', 'sum',
     L('Qışla tik', 'Build barracks', 'Kışla kur', 'Построй казарму'),
     L('Qışla tik: {n}', 'Build barracks: {n}', 'Kışla kur: {n}', 'Построй казармы: {n}'))
stat('producers', 'producers', 'sum', None,
     L('Ovçu, bağ, odunçu, daş ocağı və ya balıqçılıq qur: {n}', 'Build hunters, orchards, lumber camps, quarries or fisheries: {n}', 'Avcı, bahçe, oduncu, taş ocağı ya da balıkçı kur: {n}', 'Построй охотничьи, сады, лесопилки, каменоломни или рыбные промыслы: {n}'))
# ---------- science ----------
stat('research', 'research', 'sum',
     L('İlk kəşfini et', 'Make your first discovery', 'İlk keşfini yap', 'Соверши первое открытие'),
     L('Texnologiya öyrən: {n}', 'Research technologies: {n}', 'Teknoloji araştır: {n}', 'Изучи технологии: {n}'))
stat('techsBest', 'techs', 'max', None,
     L('Bir oyunda texnologiyaya sahib ol: {n}', 'Know technologies in one game: {n}', 'Bir oyunda teknolojiye sahip ol: {n}', 'Владей технологиями в одной игре: {n}'))
# ---------- army ----------
stat('trained', 'trained', 'sum',
     L('İlk əsgərini hazırla', 'Train your first soldier', 'İlk askerini yetiştir', 'Обучи первого воина'),
     L('Əsgər hazırla: {n}', 'Train soldiers: {n}', 'Asker yetiştir: {n}', 'Обучи воинов: {n}'))
stat('peakArmy', 'peakArmy', 'max', None,
     L('Eyni anda ordu saxla: {n} əsgər', 'Field an army at once: {n} soldiers', 'Aynı anda ordu besle: {n} asker', 'Держи армию одновременно: {n} воинов'))
stat('cavalryTrained', 'cavalryTrained', 'sum', None,
     L('Atlı hazırla: {n}', 'Train cavalry: {n}', 'Atlı yetiştir: {n}', 'Обучи всадников: {n}'))
# ---------- diplomacy ----------
stat('peaces', 'peaces', 'sum',
     L('Sülh müqaviləsi bağla', 'Sign a peace treaty', 'Barış antlaşması imzala', 'Заключи мир'),
     L('Sülh bağla: {n}', 'Sign peace treaties: {n}', 'Barış imzala: {n}', 'Заключи мирные договоры: {n}'))
stat('alliances', 'alliances', 'sum',
     L('İttifaq qur', 'Form an alliance', 'İttifak kur', 'Заключи союз'),
     L('İttifaq qur: {n}', 'Form alliances: {n}', 'İttifak kur: {n}', 'Заключи союзы: {n}'))
stat('deals', 'deals', 'sum',
     L('Razılaşma bağla', 'Close a deal', 'Anlaşma yap', 'Заключи сделку'),
     L('Razılaşma bağla: {n}', 'Close deals: {n}', 'Anlaşma yap: {n}', 'Заключи сделки: {n}'))
stat('gifts', 'gifts', 'sum',
     L('Müttəfiqə hədiyyə göndər', 'Send a gift to an ally', 'Müttefike hediye gönder', 'Отправь дар союзнику'),
     L('Hədiyyə göndər: {n}', 'Send gifts: {n}', 'Hediye gönder: {n}', 'Отправь дары: {n}'))
stat('tributes', 'tributes', 'sum',
     L('Ultimatumla xərac al', 'Win tribute with an ultimatum', 'Ültimatomla haraç al', 'Получи дань ультиматумом'),
     L('Xərac al: {n}', 'Collect tribute: {n}', 'Haraç al: {n}', 'Получи дань: {n}'))
stat('metBest', 'met', 'max', None,
     L('Bir oyunda xalqla tanış ol: {n}', 'Meet peoples in one game: {n}', 'Bir oyunda halkla tanış: {n}', 'Познакомься с народами за одну игру: {n}'))
# ---------- exploration ----------
stat('exploredBest', 'explored', 'max', None,
     L('Bir oyunda xəritənin {n}%-ni kəşf et', 'Explore {n}% of the map in one game', 'Bir oyunda haritanın %{n} kadarını keşfet', 'Исследуй {n}% карты за одну игру'))
stat('metTotal', 'met', 'sum', None,
     L('Xalqlarla tanış ol (cəmi): {n}', 'Meet peoples (in total): {n}', 'Halklarla tanış (toplam): {n}', 'Познакомься с народами (всего): {n}'))
stat('villagesTaken', 'villagesTaken', 'sum',
     L('Neytral kəndi tut', 'Claim a neutral village', 'Tarafsız bir köyü al', 'Займи нейтральную деревню'),
     L('Neytral kənd tut: {n}', 'Claim neutral villages: {n}', 'Tarafsız köy al: {n}', 'Займи нейтральные деревни: {n}'))
stat('mapsPlayed', 'mapType', 'set', None,
     L('Müxtəlif xəritə növlərində oyun bitir: {n}', 'Finish games on different map types: {n}', 'Farklı harita türlerinde oyun bitir: {n}', 'Доиграй на разных типах карт: {n}'))
stat('mapsWon', 'mapWon', 'set', None,
     L('Müxtəlif xəritə növlərində qalib gəl: {n}', 'Win on different map types: {n}', 'Farklı harita türlerinde kazan: {n}', 'Победи на разных типах карт: {n}'))
# ---------- naval ----------
stat('ships', 'ships', 'sum',
     L('İlk gəmini suya burax', 'Launch your first ship', 'İlk gemini suya indir', 'Спусти на воду первый корабль'),
     L('Gəmi inşa et: {n}', 'Build ships: {n}', 'Gemi inşa et: {n}', 'Построй корабли: {n}'))
stat('embarks', 'embarks', 'sum',
     L('Əsgəri gəmiyə mindir', 'Put a soldier aboard a ship', 'Askeri gemiye bindir', 'Посади воина на корабль'),
     L('Gəmiyə mindir: {n}', 'Embark soldiers: {n}', 'Gemiye bindir: {n}', 'Посади воинов на корабли: {n}'))
stat('landings', 'landings', 'sum',
     L('Sahilə desant çıxar', 'Land troops on a shore', 'Kıyıya çıkarma yap', 'Высади десант'),
     L('Desant çıxar: {n}', 'Land troops: {n}', 'Çıkarma yap: {n}', 'Высади десанты: {n}'))
stat('navalKills', 'navalKills', 'sum',
     L('Gəmi ilə döyüşdə qalib gəl', 'Win a battle with a ship', 'Gemiyle bir savaş kazan', 'Выиграй бой кораблём'),
     L('Gəmi ilə döyüş qazan: {n}', 'Win battles with ships: {n}', 'Gemiyle savaş kazan: {n}', 'Выиграй бои кораблями: {n}'))
stat('shipUpgrades', 'shipUpgrades', 'sum',
     L('Gəmini yüksəlt', 'Upgrade a ship', 'Gemiyi yükselt', 'Улучши корабль'),
     L('Gəmi yüksəlt: {n}', 'Upgrade ships: {n}', 'Gemi yükselt: {n}', 'Улучши корабли: {n}'))
stat('ports', 'b_port', 'sum',
     L('Liman tik', 'Build a port', 'Liman kur', 'Построй порт'),
     L('Liman tik: {n}', 'Build ports: {n}', 'Liman kur: {n}', 'Построй порты: {n}'))
# ---------- siege ----------
stat('capitalsTaken', 'capitalsTaken', 'sum',
     L('Düşmən paytaxtını al', 'Take an enemy capital', 'Düşman başkentini al', 'Возьми вражескую столицу'),
     L('Paytaxt al: {n}', 'Take capitals: {n}', 'Başkent al: {n}', 'Возьми столицы: {n}'))
stat('wallsStormed', 'wallsStormed', 'sum',
     L('Divarlı şəhəri hücumla al', 'Storm a walled town', 'Surlu bir şehri fethet', 'Возьми штурмом город со стенами'),
     L('Divarlı şəhər al: {n}', 'Storm walled towns: {n}', 'Surlu şehir fethet: {n}', 'Возьми штурмом города со стенами: {n}'))
stat('wallsBuilt', 'b_walls', 'sum',
     L('Şəhərə divar hör', 'Wall a town', 'Şehre sur ör', 'Обнеси город стеной'),
     L('Divar hör: {n}', 'Build walls: {n}', 'Sur ör: {n}', 'Построй стены: {n}'))
stat('raids', 'raids', 'sum',
     L('Düşmən torpağına basqın et', 'Raid enemy land', 'Düşman toprağına akın yap', 'Соверши набег на вражеские земли'),
     L('Basqın et: {n}', 'Carry out raids: {n}', 'Akın yap: {n}', 'Соверши набеги: {n}'))
stat('razed', 'razed', 'sum',
     L('Düşmən binasını dağıt', 'Destroy an enemy building', 'Düşman binasını yık', 'Разрушь вражескую постройку'),
     L('Düşmən binası dağıt: {n}', 'Destroy enemy buildings: {n}', 'Düşman binası yık: {n}', 'Разрушь вражеские постройки: {n}'))
stat('wonFlawless', 'wonFlawless', 'sum',
     L('Heç bir şəhər itirmədən qalib gəl', 'Win without losing a single town', 'Hiç şehir kaybetmeden kazan', 'Победи, не потеряв ни одного города'),
     L('Şəhər itirmədən qələbə: {n}', 'Wins without losing a town: {n}', 'Şehir kaybetmeden zafer: {n}', 'Победы без потери городов: {n}'))
# ---------- multiplayer ----------
stat('onlinePlayed', 'onlinePlayed', 'sum',
     L('İlk online oyununu bitir', 'Finish your first online game', 'İlk çevrim içi oyununu bitir', 'Доиграй первую сетевую партию'),
     L('Online oyun bitir: {n}', 'Finish online games: {n}', 'Çevrim içi oyun bitir: {n}', 'Доиграй сетевые партии: {n}'))
stat('onlineWon', 'onlineWon', 'sum',
     L('İlk online qələbəni qazan', 'Win your first online game', 'İlk çevrim içi zaferini kazan', 'Одержи первую сетевую победу'),
     L('Online qələbə: {n}', 'Online wins: {n}', 'Çevrim içi zafer: {n}', 'Сетевые победы: {n}'))
stat('pvpKills', 'pvpKills', 'sum',
     L('Canlı oyunçunun əsgərinə qalib gəl', 'Win a battle against a real player', 'Gerçek bir oyuncuya karşı savaş kazan', 'Выиграй бой против живого игрока'),
     L('Canlı oyunçulara qarşı döyüş qazan: {n}', 'Win battles against real players: {n}', 'Gerçek oyunculara karşı savaş kazan: {n}', 'Выиграй бои против живых игроков: {n}'))
stat('pvpCaptures', 'pvpCaptures', 'sum',
     L('Canlı oyunçudan şəhər al', 'Take a town from a real player', 'Gerçek bir oyuncudan şehir al', 'Отбей город у живого игрока'),
     L('Canlı oyunçulardan şəhər al: {n}', 'Take towns from real players: {n}', 'Gerçek oyunculardan şehir al: {n}', 'Отбей города у живых игроков: {n}'))
stat('onlineTeamWon', 'onlineTeamWon', 'sum',
     L('Komanda oyununda qalib gəl', 'Win a team game', 'Takım oyununda kazan', 'Победи в командной игре'),
     L('Komanda oyununda qələbə: {n}', 'Team game wins: {n}', 'Takım oyununda zafer: {n}', 'Победы в командных играх: {n}'))
stat('onlineCrowd', 'onlineCrowd', 'sum',
     L('Ən azı 4 canlı oyunçulu online oyun bitir', 'Finish an online game with at least 4 real players', 'En az 4 gerçek oyunculu bir çevrim içi oyun bitir', 'Доиграй сетевую партию минимум с 4 живыми игроками'),
     L('4+ canlı oyunçulu oyun bitir: {n}', 'Finish games with 4+ real players: {n}', '4+ gerçek oyunculu oyun bitir: {n}', 'Доиграй партии с 4+ живыми игроками: {n}'))
stat('onlineCrowdWon', 'onlineCrowdWon', 'sum',
     L('Ən azı 4 canlı oyunçulu online oyunda qalib gəl', 'Win an online game with at least 4 real players', 'En az 4 gerçek oyunculu bir çevrim içi oyunu kazan', 'Победи в сетевой партии минимум с 4 живыми игроками'),
     L('4+ canlı oyunçulu oyunda qələbə: {n}', 'Wins in games with 4+ real players: {n}', '4+ gerçek oyunculu oyunda zafer: {n}', 'Победы в партиях с 4+ живыми игроками: {n}'))
# ---------- challenge ----------
for d, az, en, tr, ru in [('Easy', 'Asan', 'Easy', 'Kolay', '«Легко»'), ('Normal', 'Normal', 'Normal', 'Normal', '«Нормально»'), ('Hard', 'Çətin', 'Hard', 'Zor', '«Сложно»'), ('Khagan', 'Xaqan', 'Khagan', 'Kağan', '«Каган»')]:
    stat('won' + d, 'won' + d, 'sum',
         L(f'{az} çətinlikdə qalib gəl', f'Win on {en} difficulty', f'{tr} zorlukta kazan', f'Победи на сложности {ru}'),
         L(f'{az} çətinlikdə qələbə: {{n}}', f'Wins on {en} difficulty: {{n}}', f'{tr} zorlukta zafer: {{n}}', f'Победы на сложности {ru}: {{n}}'))
stat('wonConquest', 'wonConquest', 'sum',
     L('Fəth rejimində qalib gəl', 'Win in Conquest mode', 'Fetih modunda kazan', 'Победи в режиме «Завоевание»'),
     L('Fəth rejimində qələbə: {n}', 'Conquest wins: {n}', 'Fetih modunda zafer: {n}', 'Победы в режиме «Завоевание»: {n}'))
stat('wonScore', 'wonScore', 'sum',
     L('Xal limiti rejimində qalib gəl', 'Win in Score Limit mode', 'Puan limiti modunda kazan', 'Победи в режиме «Лимит очков»'),
     L('Xal limiti rejimində qələbə: {n}', 'Score Limit wins: {n}', 'Puan limiti modunda zafer: {n}', 'Победы в режиме «Лимит очков»: {n}'))
stat('wonFast', 'wonFast', 'sum',
     L('Fəth və ya xal limiti rejimində 60 tur bitməmiş qalib gəl', 'Win Conquest or Score Limit before turn 60 is over', 'Fetih ya da puan limiti modunda 60. tur bitmeden kazan', 'Победи в «Завоевании» или «Лимите очков» до конца 60-го хода'),
     L('Fəth və ya xal limitində 60 turdan tez qələbə: {n}', 'Conquest or Score Limit wins within 60 turns: {n}', 'Fetih ya da puan limitinde 60 turdan önce zafer: {n}', 'Победы в «Завоевании» или «Лимите очков» за 60 ходов: {n}'))
stat('wonBig', 'wonBig', 'sum',
     L('Nəhəng və ya massiv xəritədə qalib gəl', 'Win on a Huge or Massive map', 'Dev ya da devasa haritada kazan', 'Победи на огромной или гигантской карте'),
     L('Böyük xəritələrdə qələbə: {n}', 'Wins on Huge or Massive maps: {n}', 'Büyük haritalarda zafer: {n}', 'Победы на огромных картах: {n}'))
stat('wonCrowd', 'wonCrowd', 'sum',
     L('Ən azı 8 xalqlı oyunda qalib gəl', 'Win a game with at least 8 peoples', 'En az 8 halkın olduğu oyunda kazan', 'Победи в игре минимум с 8 народами'),
     L('8+ xalqlı oyunda qələbə: {n}', 'Wins with 8+ peoples: {n}', '8+ halklı oyunda zafer: {n}', 'Победы в играх с 8+ народами: {n}'))
stat('wonNoAlliance', 'wonNoAlliance', 'sum',
     L('İttifaqsız rejimdə qalib gəl', 'Win in No Alliances mode', 'İttifaksız modda kazan', 'Победи в режиме «Без союзов»'),
     L('İttifaqsız rejimdə qələbə: {n}', 'No Alliances wins: {n}', 'İttifaksız modda zafer: {n}', 'Победы в режиме «Без союзов»: {n}'))
stat('wonMaxRivals', 'wonMaxRivals', 'sum',
     L('Xəritənin bütün rəqib yerləri dolu ikən qalib gəl', 'Win with every rival seat of the map taken', 'Haritadaki tüm rakip yerleri doluyken kazan', 'Победи, когда заняты все места соперников на карте'),
     L('Tam dolu xəritədə qələbə: {n}', 'Wins on a full map: {n}', 'Tam dolu haritada zafer: {n}', 'Победы на заполненной карте: {n}'))
# ---------- factions ----------
stat('civsPlayed', 'civ', 'set', None,
     L('Müxtəlif dövlətlərlə oyun bitir: {n}', 'Finish games with different states: {n}', 'Farklı devletlerle oyun bitir: {n}', 'Доиграй за разные державы: {n}'))
stat('civsWon', 'civWon', 'set', None,
     L('Müxtəlif dövlətlərlə qalib gəl: {n}', 'Win with different states: {n}', 'Farklı devletlerle kazan: {n}', 'Победи разными державами: {n}'))
stat('turkWins', 'turkWon', 'sum',
     L('Türk dövləti ilə qalib gəl', 'Win with a Turkic state', 'Bir Türk devletiyle kazan', 'Победи тюркской державой'),
     L('Türk dövlətləri ilə qələbə: {n}', 'Wins with Turkic states: {n}', 'Türk devletleriyle zafer: {n}', 'Победы тюркскими державами: {n}'))
stat('worldWins', 'worldWon', 'sum',
     L('Dünya dövləti ilə qalib gəl', 'Win with a world state', 'Bir dünya devletiyle kazan', 'Победи мировой державой'),
     L('Dünya dövlətləri ilə qələbə: {n}', 'Wins with world states: {n}', 'Dünya devletleriyle zafer: {n}', 'Победы мировыми державами: {n}'))
stat('turkCivsWon', 'turkCivWon', 'set', None,
     L('Müxtəlif türk dövlətləri ilə qalib gəl: {n}', 'Win with different Turkic states: {n}', 'Farklı Türk devletleriyle kazan: {n}', 'Победи разными тюркскими державами: {n}'))
stat('worldCivsWon', 'worldCivWon', 'set', None,
     L('Müxtəlif dünya dövlətləri ilə qalib gəl: {n}', 'Win with different world states: {n}', 'Farklı dünya devletleriyle kazan: {n}', 'Победи разными мировыми державами: {n}'))
# ---------- legend (hidden) ----------
stat('wonOneCity', 'wonOneCity', 'sum',
     L('Yalnız bir şəhərlə qalib gəl (Çətin və ya Xaqan çətinlikdə)', 'Win while holding just one town on Hard or Khagan difficulty', 'Tek bir şehirle kazan (Zor ya da Kağan zorlukta)', 'Победи, владея лишь одним городом на сложности «Сложно» или «Каган»'), None)
stat('wonNoKill', 'wonNoKill', 'sum',
     L('Bir döyüş belə qazanmadan qalib gəl (Çətin və ya Xaqan çətinlikdə)', 'Win without winning a single battle on Hard or Khagan difficulty', 'Tek bir savaş kazanmadan zafer kazan (Zor ya da Kağan zorlukta)', 'Победи, не выиграв ни одного сражения на сложности «Сложно» или «Каган»'), None)
stat('wonNoLoss', 'wonNoLoss', 'sum',
     L('Bir əsgər belə itirmədən qalib gəl (Çətin və ya Xaqan çətinlikdə)', 'Win without losing a single soldier on Hard or Khagan difficulty', 'Tek bir asker kaybetmeden kazan (Zor ya da Kağan zorlukta)', 'Победи, не потеряв ни одного воина на сложности «Сложно» или «Каган»'), None)
stat('wonAfterRebellion', 'wonAfterRebellion', 'sum',
     L('Üsyandan sağ çıxıb qalib gəl', 'Survive a rebellion and win', 'Bir isyandan sağ çıkıp kazan', 'Переживи мятеж и победи'), None)
stat('wonKhaganConquest', 'wonKhaganConquest', 'sum',
     L('Xaqan çətinliyində Fəth rejimində qalib gəl', 'Win Conquest on Khagan difficulty', 'Kağan zorluğunda Fetih modunu kazan', 'Победи в «Завоевании» на сложности «Каган»'), None)
stat('wonKhaganMassive', 'wonKhaganMassive', 'sum',
     L('Xaqan çətinliyində massiv xəritədə qalib gəl', 'Win on a Massive map on Khagan difficulty', 'Kağan zorluğunda devasa haritada kazan', 'Победи на гигантской карте на сложности «Каган»'), None)
stat('wonLightning', 'wonLightning', 'sum',
     L('Fəth və ya xal limiti rejimində 30 tur bitməmiş qalib gəl', 'Win Conquest or Score Limit before turn 30 is over', 'Fetih ya da puan limiti modunda 30. tur bitmeden kazan', 'Победи в «Завоевании» или «Лимите очков» до конца 30-го хода'), None)
stat('wonLastStand', 'wonLastStand', 'sum',
     L('Paytaxtını itirib yenə qalib gəl', 'Lose your capital and still win', 'Başkentini kaybedip yine de kazan', 'Потеряй столицу и всё равно победи'), None)
stat('unlocked', '', 'meta', None,
     L('Nailiyyət qazan: {n}', 'Earn achievements: {n}', 'Başarım kazan: {n}', 'Получи достижения: {n}'))

STAT_IDS = {s['id'] for s in STATS}

# ---------- the achievements: (stat, [(target, rarity, name)]) per category ----------
B, S, G, P, X = 'bronze', 'silver', 'gold', 'platinum', 'legendary'
CHAINS = {}


def chain(cat, st, tiers, hidden=False):
    assert st in STAT_IDS, st
    CHAINS.setdefault(cat, []).append((st, tiers, hidden))


chain('military', 'kills', [
    (1, B, L('İlk qan', 'First Blood', 'İlk Kan', 'Первая кровь')),
    (5, B, L('Sərhəd keşikçisi', 'Border Guard', 'Sınır Muhafızı', 'Пограничный страж')),
    (25, S, L('Alp', 'Alp', 'Alp', 'Алп')),
    (50, S, L('Döyüş qurdu', 'War Wolf', 'Savaş Kurdu', 'Боевой волк')),
    (100, G, L('Yüzbaşı', 'Centurion', 'Yüzbaşı', 'Сотник')),
    (250, G, L('Minbaşı', 'Commander of a Thousand', 'Binbaşı', 'Тысячник')),
    (500, P, L('Tümən başı', 'Lord of Ten Thousand', 'Tümen Başı', 'Темник')),
    (1000, X, L('Ərənlərin ərəni', 'Hero of Heroes', 'Erenlerin Ereni', 'Герой героев')),
])
chain('military', 'killsBest', [
    (10, B, L('Qızğın gün', 'A Fierce Day', 'Kızgın Gün', 'Жаркий день')),
    (25, S, L('Qanlı səhra', 'Bloody Field', 'Kanlı Ova', 'Кровавое поле')),
    (50, G, L('Yenilməz sel', 'Unstoppable Flood', 'Durdurulamaz Sel', 'Неудержимый поток')),
    (100, P, L('Yüz döyüşlük dastan', 'Saga of a Hundred Battles', 'Yüz Savaşlık Destan', 'Сказ о ста битвах')),
])
chain('military', 'kingsSlain', [
    (1, S, L('Taxt sarsıdan', 'Throne Shaker', 'Taht Sarsan', 'Сотрясатель тронов')),
    (3, G, L('Tac yıxan', 'Crown Breaker', 'Taç Kıran', 'Сокрушитель корон')),
    (10, P, L('Hökmdarlar qənimi', 'Bane of Rulers', 'Hükümdarların Belası', 'Гроза правителей')),
    (25, X, L('Xaqanlar xaqanı', 'Khagan of Khagans', 'Kağanlar Kağanı', 'Каган каганов')),
])
chain('military', 'heroesSlain', [
    (5, B, L('Sərkərdə ovçusu', 'Commander Hunter', 'Komutan Avcısı', 'Охотник на полководцев')),
    (25, S, L('Bayraq endirən', 'Banner Taker', 'Sancak İndiren', 'Срыватель знамён')),
    (100, G, L('Qəhrəmanlar qəhrəmanı', 'Champion of Champions', 'Kahramanlar Kahramanı', 'Победитель героев')),
])
chain('military', 'attacks', [
    (10, B, L('İlk hücum', 'Opening Strike', 'İlk Hamle', 'Первый удар')),
    (100, S, L('Hücum ustası', 'Master of Assault', 'Hücum Ustası', 'Мастер натиска')),
    (500, G, L('Polad yumruq', 'Iron Fist', 'Demir Yumruk', 'Железный кулак')),
    (2000, P, L('Sonsuz yürüş', 'Endless March', 'Sonsuz Yürüyüş', 'Бесконечный поход')),
])

chain('conquest', 'captures', [
    (1, B, L('İlk torpaq', 'First Ground', 'İlk Toprak', 'Первая земля')),
    (3, B, L('Yurd genişlədən', 'Homeland Builder', 'Yurt Genişleten', 'Расширитель юрта')),
    (5, B, L('Bəy torpağı', 'Bey\'s Domain', 'Bey Toprağı', 'Владения бея')),
    (10, S, L('Ölkə yığan', 'Land Gatherer', 'Diyar Toplayan', 'Собиратель земель')),
    (25, S, L('Fatih', 'Conqueror', 'Fatih', 'Завоеватель')),
    (50, G, L('Elxan', 'Ilkhan', 'İlhan', 'Ильхан')),
    (100, P, L('Dünya fatehi', 'Conqueror of the World', 'Cihan Fatihi', 'Покоритель мира')),
    (250, X, L('Göy altındakı hər yer', 'All Beneath the Sky', 'Gök Kubbe Altındaki Her Yer', 'Всё под небом')),
])
chain('conquest', 'capturesPlayer', [
    (1, B, L('Yad bayraq endi', 'A Foreign Flag Falls', 'Yabancı Bayrak İndi', 'Чужой флаг спущен')),
    (5, S, L('Qala alan', 'Fort Taker', 'Kale Alan', 'Взявший крепости')),
    (25, G, L('Şəhərlər yiyəsi', 'Master of Cities', 'Şehirler Sahibi', 'Хозяин городов')),
    (100, P, L('İmperiya yıxan', 'Empire Breaker', 'İmparatorluk Yıkan', 'Сокрушитель империй')),
])
chain('conquest', 'peakCities', [
    (5, B, L('Üç şəhər', 'Three Towns', 'Üç Şehir', 'Три города')),
    (8, S, L('Beşşəhər bəyliyi', 'Five-Town Beylik', 'Beş Şehirli Beylik', 'Бейлик пяти городов')),
    (12, G, L('Səkkiz ulduz', 'Eight Stars', 'Sekiz Yıldız', 'Восемь звёзд')),
    (20, P, L('On iki qapı', 'Twelve Gates', 'On İki Kapı', 'Двенадцать ворот')),
    (30, X, L('İyirmi tacın sahibi', 'Lord of Twenty Crowns', 'Yirmi Tacın Sahibi', 'Владыка двадцати корон')),
])
chain('conquest', 'peakTiles', [
    (50, B, L('Otlaq', 'Pasture', 'Otlak', 'Пастбище')),
    (100, S, L('Çöl yurdu', 'Steppe Yurt', 'Bozkır Yurdu', 'Степной юрт')),
    (200, G, L('Geniş el', 'Vast Realm', 'Geniş İl', 'Обширный край')),
    (400, P, L('Ucsuz-bucaqsız', 'Boundless', 'Uçsuz Bucaksız', 'Бескрайний')),
])
chain('conquest', 'eliminations', [
    (1, S, L('Tarixə qovuşdu', 'Gone into History', 'Tarihe Karıştı', 'Ушёл в историю')),
    (5, G, L('Xalqlar hakimi', 'Judge of Nations', 'Halkların Hâkimi', 'Вершитель народов')),
    (15, P, L('Sonuncu ayaqda qalan', 'Last One Standing', 'Ayakta Kalan Son Kişi', 'Последний устоявший')),
    (40, X, L('Dövran dəyişən', 'Changer of Ages', 'Devran Değiştiren', 'Меняющий эпохи')),
])

chain('rule', 'played', [
    (1, B, L('Taxta çıxış', 'Ascension', 'Tahta Çıkış', 'Восшествие')),
    (5, B, L('Gənc bəy', 'Young Bey', 'Genç Bey', 'Молодой бей')),
    (10, S, L('Təcrübəli hökmdar', 'Seasoned Ruler', 'Tecrübeli Hükümdar', 'Опытный правитель')),
    (25, S, L('Qurultay ağsaqqalı', 'Elder of the Kurultai', 'Kurultay Aksakalı', 'Старейшина курултая')),
    (50, G, L('Sülalə qurucusu', 'Founder of a Dynasty', 'Hanedan Kurucusu', 'Основатель династии')),
    (100, P, L('Əsrlərin hökmdarı', 'Ruler of the Ages', 'Asırların Hükümdarı', 'Правитель веков')),
    (250, X, L('Əbədi xan', 'Eternal Khan', 'Ebedî Han', 'Вечный хан')),
])
chain('rule', 'won', [
    (1, B, L('İlk zəfər', 'First Triumph', 'İlk Zafer', 'Первый триумф')),
    (5, S, L('Zəfər yolu', 'Road of Victory', 'Zafer Yolu', 'Путь побед')),
    (10, S, L('On zəfərli', 'Ten Triumphs', 'On Zaferli', 'Десять триумфов')),
    (25, G, L('Taleyin seçdiyi', 'Chosen by Fate', 'Kaderin Seçtiği', 'Избранник судьбы')),
    (50, P, L('Zəfərlər xanı', 'Khan of Triumphs', 'Zaferler Hanı', 'Хан триумфов')),
    (100, X, L('Tanrının seçdiyi', 'Chosen of Tengri', 'Tanrı\'nın Seçtiği', 'Избранник Тенгри')),
])
chain('rule', 'roundsAlive', [
    (50, B, L('Uzun ömür', 'Long Reign', 'Uzun Saltanat', 'Долгое правление')),
    (250, S, L('Nəsillər boyu', 'Through Generations', 'Nesiller Boyu', 'Через поколения')),
    (1000, G, L('Min turluq taxt', 'Throne of a Thousand Turns', 'Bin Turluk Taht', 'Трон тысячи ходов')),
    (5000, P, L('Zamanın özü', 'Time Itself', 'Zamanın Kendisi', 'Само время')),
])
chain('rule', 'commanders', [
    (5, B, L('Sadiq sərkərdə', 'Loyal Commander', 'Sadık Komutan', 'Верный полководец')),
    (25, S, L('Sərkərdələr şurası', 'Council of Commanders', 'Komutanlar Divanı', 'Совет полководцев')),
    (100, G, L('Qəhrəmanlar ordası', 'Horde of Heroes', 'Kahramanlar Ordusu', 'Орда героев')),
])
chain('rule', 'peakScore', [
    (2500, B, L('Adı eşidilən', 'Name Spoken', 'Adı Duyulan', 'Громкое имя')),
    (5000, S, L('Şöhrətli', 'Renowned', 'Şöhretli', 'Прославленный')),
    (10000, G, L('Dastanlara düşən', 'Sung in Epics', 'Destanlara Giren', 'Воспетый в эпосах')),
    (20000, P, L('Ulu xaqan', 'Great Khagan', 'Ulu Kağan', 'Великий каган')),
])
chain('rule', 'cityLevel', [
    (5, B, L('Böyüyən qəsəbə', 'Growing Settlement', 'Büyüyen Kasaba', 'Растущее поселение')),
    (8, S, L('Şəhər', 'True City', 'Gerçek Şehir', 'Настоящий город')),
    (12, G, L('Paytaxt incisi', 'Pearl of the Capital', 'Başkentin İncisi', 'Жемчужина столицы')),
    (16, P, L('Dünyanın göbəyi', 'Navel of the World', 'Dünyanın Göbeği', 'Пуп земли')),
])
chain('rule', 'villagers', [
    (25, B, L('Zəhmətkeş el', 'Hardworking Folk', 'Çalışkan Halk', 'Трудолюбивый народ')),
    (100, S, L('Bərəkətli oba', 'Bountiful Camp', 'Bereketli Oba', 'Обильное кочевье')),
    (500, G, L('Xalqın atası', 'Father of the People', 'Halkın Babası', 'Отец народа')),
    (2000, P, L('Milyonların səsi', 'Voice of Multitudes', 'Kalabalıkların Sesi', 'Голос множеств')),
])
chain('rule', 'kingReturns', [
    (1, G, L('Taxta qayıdış', 'Return to the Throne', 'Tahta Dönüş', 'Возвращение на трон')),
], hidden=True)

chain('economy', 'goldEarned', [
    (100, B, L('İlk sikkə', 'First Coin', 'İlk Sikke', 'Первая монета')),
    (1000, B, L('Dolu kisə', 'Full Purse', 'Dolu Kese', 'Полный кошель')),
    (5000, S, L('Tacir', 'Merchant', 'Tüccar', 'Купец')),
    (25000, G, L('Xəzinədar', 'Treasurer', 'Hazinedar', 'Казначей')),
    (100000, P, L('Qızıl qapı', 'Golden Gate', 'Altın Kapı', 'Золотые врата')),
])
chain('economy', 'foodEarned', [
    (500, B, L('Dolu anbar', 'Full Granary', 'Dolu Ambar', 'Полный амбар')),
    (5000, S, L('Bolluq', 'Abundance', 'Bolluk', 'Изобилие')),
    (50000, G, L('Ac qalmayan el', 'A People Never Hungry', 'Aç Kalmayan İl', 'Народ без голода')),
])
chain('economy', 'woodEarned', [
    (500, B, L('Odun yığan', 'Woodgatherer', 'Odun Toplayan', 'Дровосек')),
    (5000, S, L('Meşə ağası', 'Lord of the Forest', 'Orman Ağası', 'Хозяин леса')),
    (50000, G, L('Min ağaclı yurd', 'Land of a Thousand Trees', 'Bin Ağaçlı Yurt', 'Край тысячи деревьев')),
])
chain('economy', 'stoneEarned', [
    (500, B, L('Daşyonan', 'Stonecutter', 'Taşçı', 'Каменотёс')),
    (5000, S, L('Dağ ustası', 'Master of the Mountain', 'Dağ Ustası', 'Мастер гор')),
    (50000, G, L('Daş üstündə daş', 'Stone upon Stone', 'Taş Üstüne Taş', 'Камень на камне')),
])
chain('economy', 'resEarned', [
    (10000, S, L('Zəngin diyar', 'Rich Land', 'Zengin Diyar', 'Богатый край')),
    (100000, G, L('Bərəkət qaynağı', 'Wellspring of Plenty', 'Bereket Kaynağı', 'Источник изобилия')),
    (500000, P, L('Var-dövlət dənizi', 'Sea of Wealth', 'Servet Denizi', 'Море богатства')),
])
chain('economy', 'peakGold', [
    (250, B, L('Kiçik xəzinə', 'Small Hoard', 'Küçük Hazine', 'Малый клад')),
    (1000, S, L('Qızıl sandıq', 'Golden Chest', 'Altın Sandık', 'Золотой сундук')),
    (3000, G, L('Qarunun xəzinəsi', 'Treasure of Croesus', 'Karun\'un Hazinesi', 'Сокровища Креза')),
])
chain('economy', 'goldSpent', [
    (500, B, L('Səxavətli əl', 'Open Hand', 'Cömert El', 'Щедрая рука')),
    (5000, S, L('Böyük xərc', 'Grand Spender', 'Büyük Harcama', 'Большие траты')),
    (50000, G, L('Əli açıq xan', 'Generous Khan', 'Eli Açık Han', 'Щедрый хан')),
])

chain('build', 'built', [
    (1, B, L('İlk kərpic', 'First Brick', 'İlk Tuğla', 'Первый кирпич')),
    (25, B, L('Usta', 'Builder', 'Usta', 'Строитель')),
    (100, S, L('Memar', 'Architect', 'Mimar', 'Зодчий')),
    (250, S, L('Şəhərsalan', 'City Planner', 'Şehir Kurucu', 'Градостроитель')),
    (500, G, L('Ulu memar', 'Grand Architect', 'Ulu Mimar', 'Великий зодчий')),
    (1000, P, L('Daş kitabə', 'Stone Inscription', 'Taş Kitabe', 'Каменная надпись')),
    (2500, X, L('Əbədi abidələr', 'Eternal Monuments', 'Ebedî Anıtlar', 'Вечные памятники')),
])
chain('build', 'farms', [
    (10, B, L('Əkinçi', 'Farmer', 'Çiftçi', 'Земледелец')),
    (50, S, L('Sünbül çölü', 'Fields of Grain', 'Başak Ovası', 'Хлебные нивы')),
    (250, G, L('Ana torpaq', 'Mother Earth', 'Ana Toprak', 'Мать-земля')),
])
chain('build', 'goldmines', [
    (1, B, L('Qızıl damarı', 'Vein of Gold', 'Altın Damarı', 'Золотая жила')),
    (10, S, L('Mədənçi', 'Miner', 'Madenci', 'Рудокоп')),
    (50, G, L('Qızıl dağ', 'Mountain of Gold', 'Altın Dağ', 'Золотая гора')),
])
chain('build', 'markets', [
    (1, B, L('Bazar günü', 'Market Day', 'Pazar Günü', 'Базарный день')),
    (5, S, L('Karvansaray', 'Caravanserai', 'Kervansaray', 'Караван-сарай')),
    (25, G, L('İpək yolu', 'Silk Road', 'İpek Yolu', 'Шёлковый путь')),
])
chain('build', 'roads', [
    (10, B, L('Cığır', 'Footpath', 'Patika', 'Тропа')),
    (50, S, L('Karvan yolu', 'Caravan Route', 'Kervan Yolu', 'Караванный путь')),
    (200, G, L('Yollar şəbəkəsi', 'Web of Roads', 'Yollar Ağı', 'Сеть дорог')),
])
chain('build', 'upgrades', [
    (10, B, L('Daha yaxşısı', 'Better Still', 'Daha İyisi', 'Ещё лучше')),
    (100, S, L('Mükəmməlliyə doğru', 'Toward Perfection', 'Mükemmelliğe Doğru', 'К совершенству')),
    (500, G, L('Usta əli', 'Master\'s Touch', 'Usta Eli', 'Рука мастера')),
    (2000, P, L('Qüsursuz şəhər', 'Flawless City', 'Kusursuz Şehir', 'Безупречный город')),
])
chain('build', 'barracks', [
    (1, B, L('Əsgər yurdu', 'Soldiers\' Home', 'Asker Yurdu', 'Дом воинов')),
    (10, S, L('Ordugah', 'War Camp', 'Ordugâh', 'Военный стан')),
])
chain('build', 'producers', [
    (25, B, L('Təsərrüfat', 'Homestead', 'Çiftlik', 'Хозяйство')),
    (100, S, L('Sənət ocağı', 'Hearth of Crafts', 'Zanaat Ocağı', 'Очаг ремёсел')),
    (500, G, L('Zəngin torpaqlar', 'Rich Lands', 'Zengin Topraklar', 'Богатые земли')),
])

chain('science', 'research', [
    (1, B, L('İlk kəşf', 'First Discovery', 'İlk Keşif', 'Первое открытие')),
    (25, B, L('Şagird', 'Apprentice', 'Çırak', 'Ученик')),
    (100, S, L('Alim', 'Scholar', 'Âlim', 'Учёный')),
    (250, S, L('Müdrik', 'Sage', 'Bilge', 'Мудрец')),
    (500, G, L('Biliklər xəzinəsi', 'Treasury of Knowledge', 'Bilgi Hazinesi', 'Сокровищница знаний')),
    (1000, P, L('Ulduzları sayan', 'Counter of Stars', 'Yıldızları Sayan', 'Считающий звёзды')),
    (2500, X, L('Bilik dənizi', 'Ocean of Wisdom', 'Bilgi Denizi', 'Океан мудрости')),
])
chain('science', 'techsBest', [
    (15, B, L('Oyanış', 'Awakening', 'Uyanış', 'Пробуждение')),
    (30, S, L('Elm evi', 'House of Learning', 'İlim Evi', 'Дом знаний')),
    (45, G, L('Kitabxana', 'Great Library', 'Büyük Kütüphane', 'Великая библиотека')),
    (60, P, L('Dövrünü qabaqlayan', 'Ahead of Its Time', 'Çağını Aşan', 'Опередивший время')),
])

chain('army', 'trained', [
    (1, B, L('İlk əsgər', 'First Recruit', 'İlk Asker', 'Первый рекрут')),
    (25, B, L('Onluq', 'Squad of Ten', 'Onluk', 'Десяток')),
    (100, S, L('Yüzlük', 'Company', 'Yüzlük', 'Сотня')),
    (250, S, L('Alay', 'Regiment', 'Alay', 'Полк')),
    (500, G, L('Ordu', 'Army', 'Ordu', 'Войско')),
    (1000, P, L('Tümən', 'Tumen', 'Tümen', 'Тумен')),
    (2500, X, L('Sonsuz orda', 'Endless Horde', 'Sonsuz Orda', 'Бесконечная орда')),
])
chain('army', 'peakArmy', [
    (15, B, L('Keşik', 'Guard', 'Keşik', 'Стража')),
    (30, S, L('Böyük qoşun', 'Great Host', 'Büyük Ordu', 'Великое воинство')),
    (60, G, L('Yeri titrədən', 'Earthshaker', 'Yeri Titreten', 'Сотрясатель земли')),
    (100, P, L('Üfüqü örtən', 'Covering the Horizon', 'Ufku Örten', 'Застилающий горизонт')),
])
chain('army', 'cavalryTrained', [
    (10, B, L('Atlı dəstə', 'Mounted Band', 'Atlı Bölük', 'Конный отряд')),
    (50, S, L('Süvari', 'Cavalier', 'Süvari', 'Кавалерист')),
    (250, G, L('Çölün tufanı', 'Storm of the Steppe', 'Bozkırın Fırtınası', 'Буря степи')),
    (1000, P, L('Min at nalı', 'A Thousand Hooves', 'Bin Nal', 'Тысяча копыт')),
])

chain('diplomacy', 'peaces', [
    (1, B, L('Ağ bayraq', 'White Flag', 'Beyaz Bayrak', 'Белый флаг')),
    (5, S, L('Sülhsevər', 'Peacemaker', 'Barışsever', 'Миротворец')),
    (20, G, L('Əbədi sülh', 'Eternal Peace', 'Ebedî Barış', 'Вечный мир')),
])
chain('diplomacy', 'alliances', [
    (1, B, L('And içmiş', 'Sworn Brothers', 'Kan Kardeşi', 'Побратимы')),
    (5, S, L('İttifaqlar ustası', 'Master of Alliances', 'İttifaklar Ustası', 'Мастер союзов')),
    (20, G, L('Böyük konfederasiya', 'Grand Confederation', 'Büyük Konfederasyon', 'Великая конфедерация')),
])
chain('diplomacy', 'deals', [
    (1, B, L('Əl sıxışma', 'Handshake', 'Tokalaşma', 'Рукопожатие')),
    (10, S, L('Elçi', 'Envoy', 'Elçi', 'Посол')),
    (50, G, L('Böyük vəzir', 'Grand Vizier', 'Sadrazam', 'Великий визирь')),
])
chain('diplomacy', 'gifts', [
    (1, B, L('Ərməğan', 'Token of Friendship', 'Armağan', 'Знак дружбы')),
    (10, S, L('Comərd', 'Benefactor', 'Cömert', 'Благодетель')),
    (30, G, L('Dostluq körpüsü', 'Bridge of Friendship', 'Dostluk Köprüsü', 'Мост дружбы')),
])
chain('diplomacy', 'tributes', [
    (1, S, L('Xərac', 'Tribute', 'Haraç', 'Дань')),
    (10, G, L('Qorxu salan', 'Dread Lord', 'Korku Salan', 'Наводящий страх')),
])
chain('diplomacy', 'metBest', [
    (2, B, L('Qonşular', 'Neighbors', 'Komşular', 'Соседи')),
    (4, S, L('Qonaqpərvər', 'Hospitable', 'Misafirperver', 'Гостеприимный')),
    (6, G, L('Xalqlar qovşağı', 'Crossroads of Nations', 'Halkların Kavşağı', 'Перекрёсток народов')),
    (8, P, L('Dünya qurultayı', 'World Kurultai', 'Dünya Kurultayı', 'Всемирный курултай')),
])

chain('explore', 'exploredBest', [
    (25, B, L('İlk addımlar', 'First Steps', 'İlk Adımlar', 'Первые шаги')),
    (50, B, L('Kəşfiyyatçı', 'Scout', 'Keşifçi', 'Разведчик')),
    (75, S, L('Yolçu', 'Wayfarer', 'Yolcu', 'Странник')),
    (90, G, L('Səyyah', 'Voyager', 'Seyyah', 'Путешественник')),
    (98, P, L('Hər daşı tanıyan', 'Knows Every Stone', 'Her Taşı Bilen', 'Знающий каждый камень')),
])
chain('explore', 'metTotal', [
    (5, B, L('Yeni simalar', 'New Faces', 'Yeni Yüzler', 'Новые лица')),
    (25, S, L('Elçilər yolu', 'Path of Envoys', 'Elçiler Yolu', 'Путь послов')),
    (100, G, L('Dünyagörmüş', 'Well-Traveled', 'Dünya Görmüş', 'Повидавший мир')),
])
chain('explore', 'villagesTaken', [
    (1, B, L('Kənd ağsaqqalı', 'Village Elder', 'Köy Aksakalı', 'Сельский старейшина')),
    (10, S, L('Obalar birliyi', 'Union of Camps', 'Obalar Birliği', 'Союз кочевий')),
    (50, G, L('Elləri birləşdirən', 'Uniter of Clans', 'Boyları Birleştiren', 'Объединитель родов')),
])
chain('explore', 'mapsPlayed', [
    (3, B, L('Fərqli üfüqlər', 'Different Horizons', 'Farklı Ufuklar', 'Иные горизонты')),
    (6, S, L('Bütün torpaqlar', 'Every Land', 'Bütün Topraklar', 'Все земли')),
])
chain('explore', 'mapsWon', [
    (3, G, L('Hər yerdə zəfər', 'Victory Everywhere', 'Her Yerde Zafer', 'Победа везде')),
    (6, P, L('Dünyanın dörd bucağı', 'Four Corners of the World', 'Dünyanın Dört Bucağı', 'Четыре края света')),
])

chain('naval', 'ships', [
    (1, B, L('İlk yelkən', 'First Sail', 'İlk Yelken', 'Первый парус')),
    (5, B, L('Kiçik donanma', 'Small Fleet', 'Küçük Filo', 'Малый флот')),
    (25, S, L('Dəniz xanı', 'Sea Khan', 'Deniz Hanı', 'Морской хан')),
    (100, G, L('Armada', 'Armada', 'Armada', 'Армада')),
])
chain('naval', 'embarks', [
    (1, B, L('Göyərtədə', 'All Aboard', 'Güvertede', 'На борту')),
    (10, B, L('Su yolu', 'Waterway', 'Su Yolu', 'Водный путь')),
    (50, S, L('Dəniz karvanı', 'Sea Caravan', 'Deniz Kervanı', 'Морской караван')),
    (200, G, L('Okean körpüsü', 'Bridge over the Ocean', 'Okyanus Köprüsü', 'Мост через океан')),
])
chain('naval', 'landings', [
    (1, B, L('Sahilə çıxış', 'Beachhead', 'Kıyıbaşı', 'Плацдарм')),
    (10, S, L('Dəniz piyadası', 'Marine', 'Deniz Piyadesi', 'Морской пехотинец')),
    (50, G, L('Dəniz aşırı yürüş', 'March Across the Sea', 'Deniz Aşırı Sefer', 'Поход за море')),
])
chain('naval', 'navalKills', [
    (1, B, L('Dalğalar üstündə', 'Upon the Waves', 'Dalgalar Üstünde', 'На волнах')),
    (10, S, L('Dəniz qurdu', 'Sea Wolf', 'Deniz Kurdu', 'Морской волк')),
    (50, G, L('Kapudan paşa', 'Grand Admiral', 'Kaptan-ı Derya', 'Великий адмирал')),
])
chain('naval', 'shipUpgrades', [
    (1, B, L('Yeni dor ağacı', 'New Mast', 'Yeni Direk', 'Новая мачта')),
    (5, S, L('Gəmiqayıran', 'Shipwright', 'Gemi Ustası', 'Корабел')),
    (20, G, L('Dənizlərin hakimi', 'Master of the Seas', 'Denizlerin Hâkimi', 'Владыка морей')),
])
chain('naval', 'ports', [
    (1, B, L('Liman şəhəri', 'Harbor Town', 'Liman Şehri', 'Портовый город')),
    (5, S, L('Sahil boyu', 'Along the Coast', 'Kıyı Boyunca', 'Вдоль побережья')),
    (20, G, L('Dəniz imperiyası', 'Maritime Empire', 'Deniz İmparatorluğu', 'Морская империя')),
])

chain('siege', 'capitalsTaken', [
    (1, S, L('Paytaxt düşdü', 'The Capital Falls', 'Başkent Düştü', 'Столица пала')),
    (5, G, L('Taxtları alan', 'Taker of Thrones', 'Tahtları Alan', 'Взявший троны')),
    (15, P, L('Paytaxtlar fatehi', 'Conqueror of Capitals', 'Başkentler Fatihi', 'Покоритель столиц')),
    (50, X, L('Qızıl almanın sahibi', 'Holder of the Golden Apple', 'Kızıl Elma\'nın Sahibi', 'Обладатель Красного яблока')),
])
chain('siege', 'wallsStormed', [
    (1, S, L('Divarlar yıxıldı', 'The Walls Come Down', 'Surlar Yıkıldı', 'Стены пали')),
    (5, G, L('Qala qapısı', 'Gatebreaker', 'Kapı Kıran', 'Ломатель ворот')),
    (20, P, L('Mancanaq ustası', 'Master of the Trebuchet', 'Mancınık Ustası', 'Мастер требушетов')),
])
chain('siege', 'wallsBuilt', [
    (1, B, L('Daş hasar', 'Stone Fence', 'Taş Çit', 'Каменная ограда')),
    (5, S, L('Qala şəhər', 'Fortress Town', 'Kale Şehir', 'Город-крепость')),
    (20, G, L('Böyük sədd', 'Great Wall', 'Büyük Sur', 'Великая стена')),
])
chain('siege', 'raids', [
    (10, B, L('Akıncı', 'Raider', 'Akıncı', 'Налётчик')),
    (100, S, L('Sərhəd basqını', 'Border Raid', 'Sınır Akını', 'Пограничный набег')),
    (500, G, L('Tozlu yollar', 'Dusty Roads', 'Tozlu Yollar', 'Пыльные дороги')),
    (2000, P, L('Çöl yanğını', 'Steppe Fire', 'Bozkır Yangını', 'Степной пожар')),
])
chain('siege', 'razed', [
    (1, B, L('Yanan tarla', 'Burning Field', 'Yanan Tarla', 'Горящее поле')),
    (10, S, L('Dağıdıcı', 'Despoiler', 'Yıkıcı', 'Разоритель')),
    (50, G, L('Kül və tüstü', 'Ash and Smoke', 'Kül ve Duman', 'Пепел и дым')),
])
chain('siege', 'wonFlawless', [
    (1, G, L('Toxunulmaz', 'Untouchable', 'Dokunulmaz', 'Неприкосновенный')),
    (5, P, L('Sarsılmaz qala', 'Unbreakable Fortress', 'Sarsılmaz Kale', 'Несокрушимая крепость')),
    (20, X, L('Dəmir qapı', 'The Iron Gate', 'Demir Kapı', 'Железные врата')),
])

chain('multiplayer', 'onlinePlayed', [
    (1, B, L('Meydana çıx', 'Enter the Arena', 'Meydana Çık', 'Выйти на арену')),
    (5, B, L('Qurultay üzvü', 'Kurultai Member', 'Kurultay Üyesi', 'Участник курултая')),
    (10, S, L('Tanınmış sima', 'Familiar Face', 'Tanınan Yüz', 'Знакомое лицо')),
    (25, G, L('Meydan qəhrəmanı', 'Champion of the Arena', 'Meydan Kahramanı', 'Герой арены')),
    (50, P, L('Online əfsanə', 'Online Legend', 'Çevrim İçi Efsane', 'Сетевая легенда')),
    (100, X, L('Yüz döyüşün sahibi', 'Veteran of a Hundred Wars', 'Yüz Savaşın Sahibi', 'Ветеран ста войн')),
])
chain('multiplayer', 'onlineWon', [
    (1, S, L('Canlı zəfər', 'Victory over Rivals', 'Rakiplere Zafer', 'Победа над соперниками')),
    (5, G, L('Rəqiblərin qorxusu', 'Feared by Rivals', 'Rakiplerin Korkusu', 'Страх соперников')),
    (10, G, L('Meydanın xanı', 'Khan of the Arena', 'Meydanın Hanı', 'Хан арены')),
    (25, P, L('Yenilməz rəqib', 'Unbeatable Rival', 'Yenilmez Rakip', 'Непобедимый соперник')),
    (50, X, L('Qurultayın seçdiyi', 'Chosen by the Kurultai', 'Kurultayın Seçtiği', 'Избранник курултая')),
])
chain('multiplayer', 'pvpKills', [
    (1, B, L('Qılınclar çarpışır', 'Swords Cross', 'Kılıçlar Çarpışır', 'Скрещённые клинки')),
    (25, S, L('Duelçi', 'Duelist', 'Düellocu', 'Дуэлянт')),
    (100, G, L('Rəqib qıran', 'Rival Breaker', 'Rakip Kıran', 'Сокрушитель соперников')),
])
chain('multiplayer', 'pvpCaptures', [
    (1, S, L('Qonşunun qalası', 'The Neighbor\'s Fort', 'Komşunun Kalesi', 'Крепость соседа')),
    (10, G, L('Torpaq davası', 'Land Feud', 'Toprak Kavgası', 'Спор за землю')),
])
chain('multiplayer', 'onlineTeamWon', [
    (1, S, L('Çiyin-çiyinə', 'Shoulder to Shoulder', 'Omuz Omuza', 'Плечом к плечу')),
    (10, G, L('Qardaşlıq', 'Brotherhood', 'Kardeşlik', 'Братство')),
])
chain('multiplayer', 'onlineCrowd', [
    (1, S, L('Böyük qurultay', 'Great Kurultai', 'Büyük Kurultay', 'Великий курултай')),
    (5, G, L('Kalabalıq meydan', 'Crowded Arena', 'Kalabalık Meydan', 'Шумная арена')),
])
chain('multiplayer', 'onlineCrowdWon', [
    (1, P, L('Hamıdan üstün', 'Above All', 'Herkesten Üstün', 'Превыше всех')),
])

chain('challenge', 'wonEasy', [
    (1, B, L('İlk sınaq', 'First Trial', 'İlk Sınav', 'Первое испытание')),
    (10, S, L('Arxayın addım', 'Steady Step', 'Emin Adım', 'Уверенный шаг')),
])
chain('challenge', 'wonNormal', [
    (1, B, L('Layiqli rəqib', 'Worthy Rival', 'Layık Rakip', 'Достойный соперник')),
    (10, S, L('Təcrübəli sərkərdə', 'Seasoned General', 'Tecrübeli Komutan', 'Опытный полководец')),
    (25, G, L('Bacarıqlı xan', 'Skilled Khan', 'Becerikli Han', 'Искусный хан')),
])
chain('challenge', 'wonHard', [
    (1, S, L('Çətin yol', 'The Hard Road', 'Zorlu Yol', 'Трудный путь')),
    (10, G, L('Polad iradə', 'Iron Will', 'Çelik İrade', 'Стальная воля')),
    (25, P, L('Sınaqlardan keçən', 'Tried and Tested', 'Sınavlardan Geçen', 'Прошедший испытания')),
])
chain('challenge', 'wonKhagan', [
    (1, G, L('Xaqana layiq', 'Worthy of a Khagan', 'Kağana Layık', 'Достойный кагана')),
    (5, P, L('Göy Tanrının oğlu', 'Son of the Blue Sky', 'Gök Tanrı\'nın Oğlu', 'Сын Синего Неба')),
    (10, X, L('Xaqanların ən böyüyü', 'Greatest of Khagans', 'Kağanların En Büyüğü', 'Величайший из каганов')),
])
chain('challenge', 'wonConquest', [
    (1, S, L('Hamısını fəth et', 'Conquer Them All', 'Hepsini Fethet', 'Покори всех')),
    (10, G, L('Fəthlər silsiləsi', 'Chain of Conquests', 'Fetihler Zinciri', 'Цепь завоеваний')),
    (25, P, L('Bütün xəritə mənimdir', 'The Whole Map Is Mine', 'Bütün Harita Benim', 'Вся карта моя')),
])
chain('challenge', 'wonScore', [
    (1, B, L('Xal yarışı', 'Race for Points', 'Puan Yarışı', 'Гонка за очками')),
    (10, S, L('Ustalıqla', 'With Mastery', 'Ustalıkla', 'Мастерски')),
    (25, G, L('Qızıl xal', 'Golden Score', 'Altın Puan', 'Золотой счёт')),
])
chain('challenge', 'wonFast', [
    (1, S, L('Tez zəfər', 'Swift Victory', 'Hızlı Zafer', 'Быстрая победа')),
    (5, G, L('İldırım yürüşü', 'Lightning March', 'Yıldırım Yürüyüşü', 'Молниеносный поход')),
])
chain('challenge', 'wonBig', [
    (1, S, L('Geniş dünya', 'A Wide World', 'Geniş Dünya', 'Широкий мир')),
    (5, G, L('Nəhəng fateh', 'Giant Conqueror', 'Dev Fatih', 'Великан-завоеватель')),
])
chain('challenge', 'wonCrowd', [
    (1, S, L('Xalqlar arasında', 'Among Many Nations', 'Halklar Arasında', 'Среди народов')),
    (5, G, L('Kalabalığın xanı', 'Khan of the Crowd', 'Kalabalığın Hanı', 'Хан многолюдья')),
])
chain('challenge', 'wonNoAlliance', [
    (1, S, L('Tək qurd', 'Lone Wolf', 'Yalnız Kurt', 'Одинокий волк')),
    (5, G, L('Kimsəyə möhtac deyil', 'Needs No One', 'Kimseye Muhtaç Değil', 'Никому не обязан')),
])
chain('challenge', 'wonMaxRivals', [
    (1, G, L('Hamıya qarşı', 'Against Everyone', 'Herkese Karşı', 'Против всех')),
    (5, P, L('Sıxlıqdan çıxan', 'Out of the Throng', 'Kalabalıktan Sıyrılan', 'Вырвавшийся из толпы')),
])

chain('factions', 'civsPlayed', [
    (3, B, L('Fərqli bayraqlar', 'Different Banners', 'Farklı Sancaklar', 'Разные знамёна')),
    (10, S, L('Tarixçi', 'Historian', 'Tarihçi', 'Историк')),
    (25, G, L('Çağlar boyu', 'Through the Ages', 'Çağlar Boyu', 'Сквозь века')),
    (50, P, L('Bütün dövlətlərin xanı', 'Khan of Every State', 'Tüm Devletlerin Hanı', 'Хан всех держав')),
])
chain('factions', 'civsWon', [
    (3, S, L('Üç bayraq altında', 'Under Three Banners', 'Üç Sancak Altında', 'Под тремя знамёнами')),
    (10, G, L('Çoxüzlü xan', 'Many-Faced Khan', 'Çok Yüzlü Han', 'Многоликий хан')),
    (25, P, L('Tarixi yenidən yazan', 'Rewriter of History', 'Tarihi Yeniden Yazan', 'Переписавший историю')),
    (50, X, L('Bütün tarix mənimdir', 'All of History Is Mine', 'Bütün Tarih Benim', 'Вся история моя')),
])
chain('factions', 'turkWins', [
    (1, B, L('Bozqurdun izi', 'Track of the Grey Wolf', 'Bozkurt\'un İzi', 'След серого волка')),
    (10, S, L('Ergenekon', 'Ergenekon', 'Ergenekon', 'Эргенекон')),
    (50, G, L('Türk dünyasının sütunu', 'Pillar of the Turkic World', 'Türk Dünyasının Direği', 'Опора тюркского мира')),
])
chain('factions', 'worldWins', [
    (1, B, L('Uzaq ellər', 'Distant Lands', 'Uzak Diyarlar', 'Далёкие края')),
    (10, S, L('Dünya səyyahı', 'World Wanderer', 'Dünya Gezgini', 'Странник мира')),
    (50, G, L('Bütün qitələrin hakimi', 'Ruler of All Continents', 'Tüm Kıtaların Hâkimi', 'Властелин всех континентов')),
])
chain('factions', 'turkCivsWon', [
    (5, S, L('Türk elləri', 'Turkic Realms', 'Türk İlleri', 'Тюркские земли')),
    (12, G, L('Bir ağacın budaqları', 'Branches of One Tree', 'Bir Ağacın Dalları', 'Ветви одного древа')),
    (23, X, L('Turan', 'Turan', 'Turan', 'Туран')),
])
chain('factions', 'worldCivsWon', [
    (5, S, L('Yad ölkələr', 'Foreign Lands', 'Yabancı Ülkeler', 'Чужие страны')),
    (15, G, L('Sivilizasiyalar beşiyi', 'Cradle of Civilizations', 'Medeniyetler Beşiği', 'Колыбель цивилизаций')),
    (33, X, L('Dünyanın dörd tərəfi', 'All Four Winds', 'Dört Bir Yan', 'Все четыре стороны')),
])

chain('legend', 'wonOneCity', [(1, P, L('Tək qala', 'The Lone Fortress', 'Tek Kale', 'Одинокая крепость'))], hidden=True)
chain('legend', 'wonNoKill', [(1, P, L('Qılıncsız qələbə', 'Victory Without a Sword', 'Kılıçsız Zafer', 'Победа без меча'))], hidden=True)
chain('legend', 'wonNoLoss', [(1, X, L('Bir tük də əskik olmadı', 'Not a Hair Lost', 'Kılı Bile Kıpırdamadı', 'Ни волоска не потеряно'))], hidden=True)
chain('legend', 'wonAfterRebellion', [(1, P, L('Küldən doğulan', 'Born from the Ashes', 'Küllerinden Doğan', 'Возрождённый из пепла'))], hidden=True)
chain('legend', 'wonKhaganConquest', [(1, X, L('Göy və yer bir oldu', 'Heaven and Earth as One', 'Gök ile Yer Bir Oldu', 'Небо и земля едины'))], hidden=True)
chain('legend', 'wonKhaganMassive', [(1, X, L('Cahangir', 'Jahangir, Seizer of the World', 'Cihangir', 'Джахангир — покоритель мира'))], hidden=True)
chain('legend', 'wonLightning', [(1, X, L('Gəldim, gördüm, aldım', 'I Came, I Saw, I Took', 'Geldim, Gördüm, Aldım', 'Пришёл, увидел, взял'))], hidden=True)
chain('legend', 'wonLastStand', [(1, P, L('Son nəfəsə qədər', 'To the Last Breath', 'Son Nefese Kadar', 'До последнего вздоха'))], hidden=True)
chain('legend', 'unlocked', [
    (100, G, L('Nailiyyət ovçusu', 'Achievement Hunter', 'Başarım Avcısı', 'Охотник за достижениями')),
    (175, P, L('Dastan qəhrəmanı', 'Hero of the Epic', 'Destan Kahramanı', 'Герой эпоса')),
    (250, X, L('Tanrının əbədi seçimi', 'Tengri\'s Eternal Choice', 'Tanrı\'nın Ebedî Seçimi', 'Вечный избранник Тенгри')),
])

FRAMES = [
    {'id': r['id'], 'rarity': r['id'], 'name': L(*{
        'bronze': ('Tunc çərçivə', 'Bronze frame', 'Bronz çerçeve', 'Бронзовая рамка'),
        'silver': ('Gümüş çərçivə', 'Silver frame', 'Gümüş çerçeve', 'Серебряная рамка'),
        'gold': ('Qızıl çərçivə', 'Gold frame', 'Altın çerçeve', 'Золотая рамка'),
        'platinum': ('Platin çərçivə', 'Platinum frame', 'Platin çerçeve', 'Платиновая рамка'),
        'legendary': ('Əfsanəvi çərçivə', 'Legendary frame', 'Efsanevi çerçeve', 'Легендарная рамка'),
    }[r['id']])}
    for r in RARITIES
]

ACH = []
for cat, _icon, _name in CATEGORIES:
    for st, tiers, hidden in CHAINS.get(cat, []):
        for i, (target, rarity, name) in enumerate(tiers):
            rank = [r['id'] for r in RARITIES].index(rarity)
            rewards = ['medal'] + (['badge'] if rank >= 2 else []) + (['title'] if rank >= 3 else [])
            a = {'id': f'{st}_{target}', 'cat': cat, 'stat': st, 'target': target, 'rarity': rarity, 'name': name, 'rewards': rewards}
            if hidden:
                a['hidden'] = True
            ACH.append(a)

STAT_BY = {s['id']: s for s in STATS}
for a in ACH:
    st = STAT_BY[a['stat']]
    if a['target'] == 1:
        assert st['one'] or st['many'], a['id']
    else:
        assert st['many'], a['id']
    for lang in ('az', 'en', 'tr', 'ru'):
        assert a['name'][lang].strip(), (a['id'], lang)
    assert set(a['rewards']) <= {'medal', 'badge', 'title'}, a['id']
for cat, tiers in CHAINS.items():
    for st, ts, _h in tiers:
        targets = [t for t, _r, _n in ts]
        assert targets == sorted(set(targets)), (st, targets)
        ranks = [[r['id'] for r in RARITIES].index(r) for _t, r, _n in ts]
        assert ranks == sorted(ranks), (st, ranks)

out = {
    'version': 1,
    'rarities': RARITIES,
    'categories': [{'id': c, 'icon': i, 'name': n} for c, i, n in CATEGORIES],
    'stats': STATS,
    'achievements': ACH,
    'frames': FRAMES,
}
path = os.path.join(ROOT, 'shared', 'achievements.json')
with open(path, 'w', encoding='utf-8') as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
    f.write('\n')
counts = {}
for a in ACH:
    counts[a['cat']] = counts.get(a['cat'], 0) + 1
print(f'{len(ACH)} achievements in {len(counts)} categories → shared/achievements.json')
print(counts)
