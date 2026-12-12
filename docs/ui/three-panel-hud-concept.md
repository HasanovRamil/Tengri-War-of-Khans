# TENGRI HUD — Three-panel concept

Status: visual concept only. This is not an implementation spec approval and does not change the game UI.

## Desktop / tablet layout

The HUD uses three persistent bottom regions:

1. **Left — Troops / selected unit**
   - When an own city is selected, show only units recruitable from that city.
   - If an own unit is stationed in the selected city, show its compact health and combat/movement stats alongside the recruitable units.
   - When a non-city tile is selected and an own unit stands there, replace recruitment cards with that unit's health, attack strength, and movement range.
   - If neither recruitment nor a selected own unit applies, collapse this region rather than wasting map space.

2. **Center — Contextual management**
   - City: city name and level, population, garrison, per-turn production, building access, upgrade cost, and next-level benefits.
   - Building / resource tile: current level and production, upgrade cost, and a compact preview of what the next level yields or unlocks.
   - Apply the same information pattern to farms, barracks, lumber camps, gardens, hunting huts, fisheries, and ports.
   - Never show recruitment controls for a non-city building.

3. **Right — Persistent actions**
   - Research, diplomacy, back/other global actions, and the prominent End Turn button.
   - This region remains visible regardless of map selection.

## Top bar

- Far left: TENGRI emblem and wordmark.
- Resource order: Food, Wood, Stone, Gold.
- Compact counters: population, army, ports, idle workers.
- Far right: turn, score/progress, player badge, settings.
- Keep all counters in one compact desktop/tablet row where space permits.

## Responsive behavior

- Desktop/tablet: three bottom regions in one horizontal row; keep the map as large as possible.
- Phone portrait: compact top indicators and a vertically space-efficient bottom HUD. Keep the persistent actions accessible; allow the contextual content to scroll horizontally or vertically instead of shrinking text to unreadable sizes.
- Selection state controls visibility. Do not reserve empty panels for unavailable actions.

## Visual direction

- Dark navy / obsidian panels, antique gold borders and accents.
- Compact, readable typography and icon-led resource counters.
- The map remains the visual focus; panels should not cover more area than necessary.

## Interaction states to implement

- Nothing selected.
- Own city selected, with and without an own unit stationed there.
- Own building/resource tile selected, with and without an own unit.
- Own unit selected outside a city.
- Enemy / neutral tile selected.

## Important

This document records the requested concept for review. Do not implement or merge HUD code until the user approves the visual design.