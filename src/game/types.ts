// Tengri: War of Khans — core game types

export type Terrain = 'field' | 'forest' | 'mountain' | 'water' | 'ocean';
export type TileResource = 'fruit' | 'animal' | 'fish' | 'gold' | 'pearl';

export type ResourceKind = 'food' | 'wood' | 'stone' | 'gold';
export type Resources = Record<ResourceKind, number>;

export type BuildingType =
  | 'hunter' // ovçu daxması — heyvanlı meşədə ət
  | 'gatherer' // meyvə bağı — meyvəli çöldə ət
  | 'farm' // tarla — ət (yemək), böyüməsi vaxt aparır
  | 'lumber' // odunçu — taxta
  | 'quarry' // daş ocağı — daş
  | 'goldmine' // qızıl mədəni — qızıl
  | 'fishery' // balıqçılıq — ət
  | 'port' // liman — gəmilər burada hazırlanır
  | 'road' // yol
  | 'walls' // divar (şəhər xanasında)
  | 'market'
  | 'barracks'; // bazar — resurs mübadiləsi, yolla bağlı bazarlar arasında karvan qızılı

export interface Building {
  type: BuildingType;
  /** Turns until it starts producing (crops growing). 0 = ready. */
  growIn: number;
  /** A villager works here. Buildings produce nothing without one. */
  worked: boolean;
  /** 1–3. Missing = 1 (older saves). Raised with an 'upgrade' order once the tech is known. */
  level?: number;
  /** Health; missing = full. Enemies burn or tear it down; it mends +2 a round when no enemy stands on it. */
  hp?: number;
}

export interface Tile {
  x: number;
  y: number;
  terrain: Terrain;
  resource?: TileResource;
  /** City/village on this tile */
  cityId?: string;
  /** Territory owner (player id) */
  owner?: string;
  /** City that owns this tile's territory */
  ownerCity?: string;
  building?: Building;
  road?: boolean;
  /** Health of the road / bridge on this tile; missing = full. Enemies tear roads up and burn bridges;
   *  it mends +2 a round when no enemy stands on it. */
  roadHp?: number;
}

export interface City {
  id: string;
  name: string;
  x: number;
  y: number;
  /** null = neutral village */
  owner: string | null;
  level: number;
  /** progress to next level */
  pop: number;
  isCapital: boolean;
  /** commander already granted for this city */
  commanderGiven: boolean;
  walls: boolean;
}

export type UnitType =
  | 'militia'
  | 'warrior' // piyada
  | 'spearman' // nizəçi
  | 'archer' // oxçu
  | 'rider' // atlı
  | 'horseArcher' // atlı oxçu
  | 'catapult' // mancanaq / top
  | 'boat' // kiçik gəmi (1 əsgər daşıyır)
  | 'ship' // orta gəmi (2 əsgər)
  | 'bigShip' // böyük gəmi (3 əsgər)
  | 'janissary' // Yeniçəri (Osmanlı)
  | 'qizilbash' // Qızılbaş (Səfəvi)
  | 'boru' // Börü atlısı (Göytürk)
  | 'ghulam' // Qulam (Səlcuqlu)
  | 'elephant' // Döyüş fili (Teymurilər)
  | 'kipchak' // Qıpçaq atlısı (Qızıl Orda)
  | 'legionary' // Legioner (Roma)
  | 'guard' // İmperator qvardiyası (Fransa)
  | 'phalanx'
  | 'spartan'
  | 'berserker' // Falanqa (Makedoniya)
  | 'immortal' // Ölümsüzlər (Əhəmənilər)
  | 'sakaArcher' // Saka atlı oxçusu (Massagetlər)
  | 'cossack' // Kazak (Rusiya)
  | 'conquistador' // Konkistador (İspaniya)
  | 'lancer' // Nizəli atlı (Üzəngi ilə, hamıda)
  | 'teppo' // Teppo tüfəngçisi (Yaponiya, Tanegaşima)
  | 'zamburak' // Zənburək — dəvə topu (Əfşarlar)
  | 'grenadier' // Qrenadir (Prussiya)
  | 'bargir' // Bargir atlısı (Maratha)
  | 'longbowman' // Uzun yaylı oxçu (İngiltərə)
  | 'chukonu' // Çukonu arbaletçisi (Çin)
  | 'keshik' // Keşik mühafizəsi (Monqollar)
  | 'samurai' // Samuray (Yaponiya)
  // hökmdar orduları 10 / 11 / 12 (shared/units.json, scripts/armies-data.py)
  | 'deli'
  | 'sipahi'
  | 'turkmenRaider'
  | 'malazgirdArcher'
  | 'tufangchi'
  | 'qorchu'
  | 'tarkhanArcher'
  | 'ironFoot'
  | 'whistlingArcher'
  | 'chanyuGuard'
  | 'hunArmored'
  | 'lassoRider'
  | 'germanAlly'
  | 'logadGuard'
  | 'fireCamel'
  | 'tavachi'
  | 'bahadur'
  | 'steppeArcher'
  | 'mingghan'
  | 'baatur'
  | 'barqandaz'
  | 'mansabdarCav'
  | 'turkmenRider'
  | 'beyOglanlari'
  | 'akkoyunluArmored'
  | 'karakoyunluArcher'
  | 'turkmenBeyRider'
  | 'hindRegiment'
  | 'khaganGuard'
  | 'uyghurArmored'
  | 'khaganArchers'
  | 'sogdianGuard'
  | 'bughraGuard'
  | 'naffat'
  | 'bahriMamluk'
  | 'jazayerchi'
  | 'nasaqchi'
  | 'hephHeavy'
  | 'atabegGhulam'
  | 'nakhchivanDef'
  | 'praetorian'
  | 'ballista'
  | 'hetairoi'
  | 'hypaspist'
  | 'camelArcher'
  | 'achChariot'
  | 'sagaris'
  | 'sakaArmored'
  | 'cuirassier'
  | 'horseArtillery'
  | 'redcoat'
  | 'highlander'
  | 'strelets'
  | 'preobrazhensky'
  | 'arquebusier'
  | 'tercio'
  | 'deathHussar'
  | 'prussianCuirassier'
  | 'fireLance'
  | 'fireArrowCart'
  | 'sohei'
  | 'mavala'
  | 'peshwaGuard'
  | 'medjay'
  | 'pharaohChariot'
  | 'nubianArcher'
  | 'wingedHussar'
  | 'pancerni'
  | 'hungarianHussar'
  | 'blackArmyArq'
  | 'blackArmyHeavy'
  | 'mamlukCav'
  | 'kurdishRider'
  | 'trebuchet'
  | 'ironSword'
  | 'hittiteSpear'
  | 'fidalgo'
  | 'carrack'
  | 'marine'
  | 'geuzen'
  | 'mauriceFoot'
  | 'monaspa'
  | 'georgianArcher'
  | 'whiteShield'
  | 'uthulwana'
  | 'varangian'
  | 'klibanophoros'
  | 'dromon'
  | 'clibanarii'
  | 'babylonGuard'
  | 'slinger'
  | 'babylonChariot'
  | 'assyrianChariot'
  | 'shieldArchers'
  | 'assyrianRam'
  | 'pandur'
  | 'habsburgCuirassier'
  | 'carolean'
  | 'hakkapeliitta'
  | 'regimentalGun'
  | 'tontigi'
  | 'desertCamel'
  | 'poisonArcher'
  | 'incaVeteran'
  | 'antisuyu'
  | 'huaraca'
  | 'jaguar'
  | 'eagleWarrior'
  | 'otomi'
  | 'skirit'
  | 'hippeis'
  | 'huskarl'
  | 'ulfhednar'
  | 'tigraxauda'
  | 'sakaLancer'
  | 'goldenWarrior'
  | 'slavAlly'
  | 'boyarCav'
  | 'avarLancer'
  | 'lithuanianRider'
  | 'samogitian'
  | 'king' // kral
  | 'commander' // sərkərdə
  // a ruler's 11th soldier (shared/units.json royal_*, scripts/build-roster.py)
  | `royal_${string}`;

export interface UnitStats {
  hp: number;
  attack: number;
  defense: number;
  move: number;
  range: number;
  naval?: boolean;
}

export interface Unit {
  id: string;
  owner: string;
  type: UnitType;
  x: number;
  y: number;
  hp: number;
  /** Named heroes: king & commanders */
  name?: string;
  /** Position at the start of the round (for capture rule) */
  startX: number;
  startY: number;
  moved: boolean;
  attacked: boolean;
  /** Spawned this round — cannot act */
  fresh: boolean;
  /** Fit verən ox: hit by a whistling arrow — one move less in this round (the round number) */
  slowedRound?: number;
  /** Soldiers on board (ships only). They are off the map until they land. */
  cargo?: Unit[];
}

export interface PlayerStats {
  earned: Resources;
  spent: Resources;
  trainedByType: Partial<Record<UnitType, number>>;
  unitsTrained: number;
  unitsKilled: number;
  unitsLost: number;
  buildingsBuilt: number;
  citiesCaptured: number;
  peakCities: number;
  techsCount: number;
}

export interface Player {
  id: string;
  civId: CivId;
  name: string;
  color: string;
  isAI: boolean;
  resources: Resources;
  techs: string[];
  /** Rounds of rebellion left after the king died. 0 = normal. */
  rebellion: number;
  alive: boolean;
  commandersUsed: number;
  /** Fog of war: 1 = tile has been seen at least once (index = y * width + x) */
  explored: number[];
  /** Villagers the player has trained (empire-wide pool) */
  villagers: number;
  /** Ids of players this one has met (seen a unit, city or border of). Missing = none (older saves). */
  met?: string[];
  /** Who took this player's last city (set when they are knocked out) */
  eliminatedBy?: string;
  /** Round they were knocked out */
  eliminatedRound?: number;
  /** Who most recently took a city from this player */
  lastLostTo?: string;
  /** Online team mode: players with the same team are allies for the whole game */
  team?: number;
  /** Online: a person who left can hand their seat to the computer ('bot') and take it back. Missing = 'human'. */
  controlledBy?: 'human' | 'bot';
  /** Online: this person gave up ("Təslim ol"). The computer plays the empire for the rest of the game and it can't be taken back. */
  surrendered?: boolean;
  /** Which of the civ's three rulers leads (0, 1, 2 = rulers.ts order). Missing = the civ's default king. */
  ruler?: number;
  /** The roster ruler that leads (shared/roster.json id). Set = the 10+1 army: the shared units and this ruler's own soldier, not the civ's old army. */
  rulerId?: string;
  /** Cumulative match statistics; only revealed after the game ends. */
  stats?: PlayerStats;
}

/** war = default; peace = no fighting; alliance = no fighting + shared sight + shared victory */
export type Treaty = 'war' | 'peace' | 'alliance';

/** One side of a deal: resources and cities */
export interface Deal {
  food?: number;
  wood?: number;
  stone?: number;
  gold?: number;
  cities?: string[];
}

export interface Offer {
  id: string;
  from: string;
  to: string;
  give: Deal;
  want: Deal;
  /** A treaty that comes with the deal */
  treaty?: 'peace' | 'alliance';
  round: number;
  /** the resources in `give` were taken from the sender when the offer went out (returned if it fails) */
  paid?: boolean;
  /** Tələb (ultimatum): the sender wants `want` for nothing; a refusal means war */
  demand?: boolean;
}

export interface Diplomacy {
  /** key = sorted "pA|pB" */
  relations: Record<string, Treaty>;
  /** round the current treaty was signed (same key) */
  since: Record<string, number>;
  /** waiting for an answer */
  offers: Offer[];
  /** Exclusive round when the temporary non-aggression period expires, keyed by sorted player IDs. */
  warGrace?: Record<string, number>;
  /** last round a player sent an offer to another (key "from>to") — keeps the computer from spamming */
  lastOffer?: Record<string, number>;
}

export type WinMode = 'score' | 'conquest' | 'rounds';
/** How strong the computer rivals are */
export type Difficulty = 'easy' | 'normal' | 'hard' | 'khagan';
export type MapType = 'drylands' | 'lakes' | 'pangea' | 'continents' | 'archipelago' | 'waterWorld';

export type CivId =
  | 'europeanHuns'
  | 'greatHuns'
  | 'ottoman'
  | 'safavid'
  | 'gokturk'
  | 'seljuk'
  | 'timurid'
  | 'goldenHorde'
  | 'rome'
  | 'france'
  | 'macedon'
  | 'persia'
  | 'bulgar'
  | 'avar'
  | 'saka'
  | 'mughal'
  | 'maratha'
  | 'russia'
  | 'spain'
  | 'prussia'
  | 'england'
  | 'china'
  | 'mongols'
  | 'japan'
  | 'akkoyunlu'
  | 'karakoyunlu'
  | 'afshar'
  | 'ghaznavid'
  | 'khazar'
  | 'uyghur'
  | 'karakhanid'
  | 'khwarazm'
  | 'mamluk'
  | 'hephthalite'
  | 'eldiguzid'
  | 'egypt'
  | 'poland'
  | 'lithuania'
  | 'hungary'
  | 'ayyubid'
  | 'byzantium'
  | 'sassanid'
  | 'babylon'
  | 'assyria'
  | 'hittite'
  | 'austria'
  | 'sweden'
  | 'portugal'
  | 'netherlands'
  | 'georgia'
  | 'zulu'
  | 'mali'
  | 'inca'
  | 'aztec'
  | 'sparta'
  | 'vikings';

export type Order =
  | { kind: 'move'; unitId: string; x: number; y: number }
  /** The blow falls on a tile, not on one soldier: x, y = the tile aimed at (left out: where targetId stood
   *  when the armies set out). Whichever enemy stands there when this ruler's turn comes is hit. */
  | { kind: 'attack'; unitId: string; targetId: string; x?: number; y?: number }
  | { kind: 'capture'; unitId: string }
  /** x, y = the barracks or the port the player chose (left out: any free one of the city) */
  | { kind: 'train'; cityId: string; unitType: UnitType; x?: number; y?: number }
  | { kind: 'trainVillager'; cityId: string }
  | { kind: 'build'; x: number; y: number; building: BuildingType }
  | { kind: 'research'; techId: string }
  /** Send a villager to a building (on) or call them back (off) */
  | { kind: 'assign'; x: number; y: number; on: boolean }
  /** Raise a building one level (needs that level's tech) */
  | { kind: 'upgrade'; x: number; y: number }
  /** a boat -> war ship, or war ship -> big ship, in its own port */
  | { kind: 'upgradeShip'; unitId: string }
  /** A soldier steps onto a ship next to it */
  | { kind: 'embark'; unitId: string; shipId: string }
  /** A soldier steps off a ship onto a land tile next to it */
  | { kind: 'disembark'; shipId: string; unitId: string; x: number; y: number }
  /** Diplomacy: send an offer (trade and/or treaty) */
  | { kind: 'offer'; to: string; give: Deal; want: Deal; treaty?: 'peace' | 'alliance'; demand?: boolean }
  /** Hədiyyə: hand resources or a town to an ally at once, nothing back */
  | { kind: 'gift'; to: string; give: Deal }
  /** Answer an offer someone sent you */
  | { kind: 'respond'; offerId: string; accept: boolean }
  /** End peace or an alliance */
  | { kind: 'declareWar'; target: string }
  /** At a market: give 3 of one resource for 1 of another */
  | { kind: 'exchange'; give: ResourceKind; get: ResourceKind }
  /** Strike an enemy building (burn the field, shoot the mine), kill the villager working it, or tear up
   *  the road / burn the bridge on that tile */
  | { kind: 'raid'; unitId: string; x: number; y: number; target: 'building' | 'villager' | 'road' }
  /** Mend whatever of ours is damaged on this tile (the building and the road / bridge) to full health */
  | { kind: 'repair'; x: number; y: number }
  /** Tear down a building of ours: the city loses the growth it gave (1 per level); costs half its build price */
  | { kind: 'demolish'; x: number; y: number }
  /** Cut down a forest of ours: the tile becomes open field (costs food) */
  | { kind: 'clearForest'; x: number; y: number };

export type GameEvent =
  | { kind: 'movementBoundary'; playerId: string; boundary: 'start' | 'end' }
  | { kind: 'phase'; playerId: string; text: string }
  /** short: the unit stopped on the way, the screen says why (blocked = the path closed, far = it walked towards a target it could not reach) */
  | { kind: 'move'; playerId: string; unitId: string; from: [number, number]; to: [number, number]; short?: 'blocked' | 'far' }
  | {
      kind: 'attack';
      playerId: string;
      unitId: string;
      targetId: string;
      damage: number;
      retaliation: number;
      killed: boolean;
      attackerDied: boolean;
      /** owner of the unit that was hit */
      targetOwner?: string;
      /** the attacker fell earlier in this round's fight and still struck (fighting is simultaneous) */
      fallen?: boolean;
    }
  /** an attack on a tile the enemy had already left */
  | { kind: 'miss'; playerId: string; unitId: string; x: number; y: number }
  | { kind: 'capture'; playerId: string; cityId: string; from: string | null }
  | { kind: 'train'; playerId: string; unitId: string; cityId: string }
  | { kind: 'trainVillager'; playerId: string; cityId: string }
  | { kind: 'build'; playerId: string; x: number; y: number; building: BuildingType }
  | { kind: 'research'; playerId: string; techId: string }
  | { kind: 'assign'; playerId: string; x: number; y: number; on: boolean }
  | { kind: 'upgrade'; playerId: string; x: number; y: number; level: number }
  | { kind: 'upgradeShip'; playerId: string; unitId: string; to: UnitType }
  | { kind: 'levelUp'; playerId: string; cityId: string; level: number }
  | { kind: 'commander'; playerId: string; unitId: string }
  | { kind: 'kingDied'; playerId: string; /** who killed the ruler */ by?: string }
  | { kind: 'kingReturns'; playerId: string; cityId: string }
  | { kind: 'rebellion'; playerId: string; roundsLeft: number }
  | { kind: 'eliminated'; playerId: string; by?: string }
  | { kind: 'embark'; playerId: string; unitId: string; shipId: string }
  | { kind: 'disembark'; playerId: string; unitId: string; shipId: string; x: number; y: number }
  | { kind: 'offer'; playerId: string; to: string; offerId: string }
  | { kind: 'deal'; playerId: string; from: string; accepted: boolean; treaty?: 'peace' | 'alliance'; text: string; demand?: boolean }
  | { kind: 'gift'; playerId: string; to: string; text: string }
  | { kind: 'war'; playerId: string; target: string }
  | {
      kind: 'raid';
      playerId: string;
      unitId: string;
      x: number;
      y: number;
      target: 'building' | 'villager' | 'road';
      /** 'road' when the road or bridge was struck */
      building: BuildingType;
      /** the road struck was a bridge over water */
      bridge?: boolean;
      /** health knocked off the building (0 when the villager was the target) */
      damage: number;
      /** the building burned down / was torn down */
      destroyed: boolean;
      /** owner of the tile */
      tileOwner: string;
      /** a destroyed building takes its growth from the city (never a level) */
      cityId?: string;
      growthLost?: number;
    }
  /** we tore down a building of ours: the city loses its growth (1 per level, never a level) */
  | { kind: 'demolish'; playerId: string; x: number; y: number; building: BuildingType; cityId?: string; growthLost?: number }
  /** we cut down a forest of ours: it is open field now */
  | { kind: 'clearForest'; playerId: string; x: number; y: number }
  /** text = Azerbaijani template ("{city}: …"); the app translates it and fills in params */
  | { kind: 'notice'; playerId: string; text: string; params?: Record<string, string | number> }
  | { kind: 'fail'; playerId: string; text: string; params?: Record<string, string | number>; unitId?: string };

export interface WorldRelation {
  a: string;
  b: string;
  treaty: Treaty;
  /** Remaining non-aggression rounds after war was declared. */
  warGrace: number;
  /** Both peoples have researched Embassy. */
  embassy: boolean;
}

/**
 * simple — Elçilik and Andlaşma are researched as usual;
 * alliance — Elçilik, Andlaşma and İttifaq ticarəti are open from the start;
 * noAlliance — no offers at all (war only): the alliance techs leave the tree, Casuslar grows from Törə.
 */
export type DiplomacyMode = 'simple' | 'alliance' | 'noAlliance';

/** Fair turn order: a saved schedule, see src/game/order.ts */
export interface TurnPlan {
  /** the stored lot order (s.turnOrder) this plan was made for; if the two differ the plan is out of date */
  lot: string[];
  /** round in which rows[0] is played */
  start: number;
  /** 0 for the first schedule, +1 after each knock-out */
  epoch: number;
  /** the whole cycle: 2N rows of ruler ids */
  rows: string[][];
}

export interface GameState {
  /** View-only diplomatic matrix for peoples this viewer has met. */
  worldRelations?: WorldRelation[];
  seed: number;
  rngState: number;
  width: number;
  height: number;
  tiles: Tile[];
  cities: Record<string, City>;
  units: Record<string, Unit>;
  players: Player[];
  round: number;
  maxRounds: number;
  nextId: number;
  winner?: string;
  /** Allies who won together with the winner */
  winners?: string[];
  over: boolean;
  /** How the game is won. Missing = 'rounds' (older saves). */
  winMode?: WinMode;
  /** First to this score wins (winMode 'score') */
  scoreLimit?: number;
  mapType?: MapType;
  /** computer rivals' strength; missing = normal */
  difficulty?: Difficulty;
  /** Online team mode: alliances are fixed by team for the whole game */
  teamMode?: boolean;
  /** Diplomacy mode; missing = 'simple' (the tree as it is) */
  diplomacyMode?: DiplomacyMode;
  diplomacy?: Diplomacy;
  /**
   * Who acts first, second… Drawn by lot (numbers 1…N) when the game starts and never changed;
   * knocked-out players are taken out. Missing = older save (made once from the player list).
   */
  turnOrder?: string[];
  /** The number (1…N) each player drew for the order; 1 acts first */
  turnDraw?: Record<string, number>;
  /** The fair turn-order schedule of the current epoch (src/game/order.ts). Missing = older save, made once on load. */
  turnPlan?: TurnPlan;
  /** Events of the last resolved round (for replay) */
  lastEvents: GameEvent[];
}
