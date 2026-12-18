// Replay lines for the app, in the chosen language (the server never uses this file).
import { ordinalAz, t } from '@/i18n';
import { buildingName, kingOf, civTitle, engineText, playerName, techNameById, unitName } from '@/i18n/data';
import { isFlammable } from './rules';
import type { GameEvent, GameState, Unit } from './types';

function unitLabel(u: Unit | undefined): string {
  if (!u) return t('vahid');
  return u.name ? `${u.name}` : unitName(u.type);
}

/** Human-readable line for a replay event. `before` = state before the round. */
export function describeEvent(e: GameEvent, before: GameState, after: GameState): string {
  const pl = (id: string) => after.players.find((p) => p.id === id) ?? before.players.find((p) => p.id === id);
  const pname = (id: string) => {
    const p = pl(id);
    return p ? playerName(p) : id;
  };
  const inCargo = (st: GameState, id: string) => {
    for (const u of Object.values(st.units)) for (const c of u.cargo ?? []) if (c.id === id) return c;
    return undefined;
  };
  const findUnit = (id: string) => after.units[id] ?? before.units[id] ?? inCargo(after, id) ?? inCargo(before, id);
  const ruler = (id: string) => {
    const p = pl(id);
    return p ? `${civTitle(p.civId)} ${kingOf(p)}` : t('Hökmdar');
  };
  const p = pname(e.playerId);
  switch (e.kind) {
    case 'movementBoundary':
      return '';
    case 'phase':
      return `▶ ${t('{name} hərəkət edir', { name: p })}`;
    case 'move':
      return t('{p}: {u} hərəkət etdi', { p, u: unitLabel(findUnit(e.unitId)) });
    case 'attack': {
      const a = unitLabel(findUnit(e.unitId));
      const d = unitLabel(findUnit(e.targetId));
      let s = `⚔️ ${p}: ${a} → ${d} (−${e.damage})`;
      if (e.killed) s += ', ' + t('{u} öldü', { u: d });
      else if (e.retaliation) s += ', ' + t('geri zərbə −{n}', { n: e.retaliation });
      if (e.attackerDied) s += ', ' + t('{u} həlak oldu', { u: a });
      return s;
    }
    case 'capture':
      return `🏳️ ${t('{p} {city} tutdu', { p, city: after.cities[e.cityId]?.name ?? '?' })}`;
    case 'trainVillager':
      return `👨‍🌾 ${t('{p}: yeni kəndli hazırlandı', { p })}`;
    case 'train':
      return t('{p}: {u} hazırlandı', { p, u: unitLabel(findUnit(e.unitId)) });
    case 'build':
      return t('{p}: {b} tikildi', { p, b: buildingName(e.building) });
    case 'assign':
      return `👨‍🌾 ${e.on ? t('{p}: kəndli işə göndərildi', { p }) : t('{p}: kəndli geri çağırıldı', { p })}`;
    case 'upgradeShip':
      return `⛵ ${t('{p}: gəmi böyüdü — {u}', { p, u: unitName(e.to) })}`;
    case 'upgrade': {
      const b = after.tiles[e.y * after.width + e.x]?.building;
      return `⏫ ${t('{p}: {b} {ord} səviyyəyə yüksəldi', { p, b: b ? buildingName(b.type) : t('bina'), ord: ordinalAz(e.level), n: e.level })}`;
    }
    case 'research':
      return `📜 ${t('{p}: {tech} öyrənildi', { p, tech: techNameById(e.techId) })}`;
    case 'levelUp':
      return `⬆️ ${t('{city} {ord} səviyyəyə çatdı', { city: after.cities[e.cityId]?.name ?? '?', ord: ordinalAz(e.level), n: e.level })}`;
    case 'commander':
      return `🎖️ ${t('{p}: ordaya yeni sərkərdə qoşuldu', { p })}`;
    case 'kingDied':
      return `👑💀 ${t('{p}: {ruler} həlak oldu! İmperiyada üsyan başladı', { p, ruler: ruler(e.playerId) })}`;
    case 'kingReturns':
      return `👑 ${t('{p}: {ruler} {city} şəhərinə qayıtdı', { p, ruler: ruler(e.playerId), city: after.cities[e.cityId]?.name ?? '?' })}`;
    case 'rebellion':
      return `🔥 ${t('{p}: üsyan davam edir', { p })}`;
    case 'eliminated':
      return e.by ? `☠️ ${t('{a} məğlub oldu — onu {b} öldürdü', { a: p, b: pname(e.by) })}` : `☠️ ${t('{a} məğlub oldu', { a: p })}`;
    case 'embark':
      return `⛵ ${t('{p}: {u} gəmiyə mindi', { p, u: unitLabel(findUnit(e.unitId)) })}`;
    case 'disembark':
      return `⚓ ${t('{p}: {u} sahilə düşdü', { p, u: unitLabel(findUnit(e.unitId)) })}`;
    case 'offer':
      return `📨 ${t('{a} → {b}: təklif göndərildi', { a: p, b: pname(e.to) })}`;
    case 'deal': {
      const what = e.demand ? t('tələbini') : e.treaty === 'peace' ? t('sülh təklifini') : e.treaty === 'alliance' ? t('ittifaq təklifini') : t('ticarət təklifini');
      return e.accepted
        ? `🤝 ${t('{a} {b} tərəfindən gələn {what} qəbul etdi', { a: p, b: pname(e.from), what })} (${e.text})`
        : `✋ ${t('{a} {b} tərəfindən gələn {what} rədd etdi', { a: p, b: pname(e.from), what })}`;
    }
    case 'gift':
      return `🎁 ${t('{a} {b} dövlətinə hədiyyə göndərdi', { a: p, b: pname(e.to) })} (${e.text})`;
    case 'war':
      return `⚔️ ${t('{a} → {b}: müharibə elan olundu', { a: p, b: pname(e.target) })}`;
    case 'raid': {
      if (e.target === 'road') {
        if (e.destroyed) return e.bridge ? `🔥 ${t('{p}: körpü yandırıldı', { p })}` : `💥 ${t('{p}: yol dağıdıldı', { p })}`;
        return e.bridge ? `🔥 ${t('{p}: körpü vuruldu (−{n})', { p, n: e.damage })}` : `💥 ${t('{p}: yol vuruldu (−{n})', { p, n: e.damage })}`;
      }
      const b = buildingName(e.building);
      if (e.target === 'villager') return `🗡️ ${t('{p}: kəndli öldürüldü ({b})', { p, b })}`;
      if (e.destroyed) {
        const head = isFlammable(e.building) ? `🔥 ${t('{p}: {b} yandırıldı', { p, b })}` : `💥 ${t('{p}: {b} dağıdıldı', { p, b })}`;
        const c = e.cityId ? after.cities[e.cityId] ?? before.cities[e.cityId] : undefined;
        return c && e.growthLost ? `${head} · ${t('{city}: inkişaf −{n}', { city: c.name, n: e.growthLost })}` : head;
      }
      return `${isFlammable(e.building) ? '🔥' : '💥'} ${t('{p}: {b} vuruldu (−{n})', { p, b, n: e.damage })}`;
    }
    case 'demolish': {
      const head = `🔨 ${t('{p}: {b} dağıdıldı', { p, b: buildingName(e.building) })}`;
      const c = e.cityId ? after.cities[e.cityId] ?? before.cities[e.cityId] : undefined;
      return c && e.growthLost ? `${head} · ${t('{city}: inkişaf −{n}', { city: c.name, n: e.growthLost })}` : head;
    }
    case 'clearForest':
      return `🪓 ${t('{p}: meşə qırıldı', { p })}`;
    case 'miss':
      return `💨 ${t('{p}: zərbə boş xanaya düşdü', { p })}`;
    case 'notice':
      return `⚠️ ${engineText(e.text, e.params)}`;
    case 'fail':
      return `✖ ${p}: ${engineText(e.text, e.params)}`;
  }
}
