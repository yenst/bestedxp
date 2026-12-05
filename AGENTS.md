# AGENTS.md

BestedXP is a performance-focused, EllesmereUI-styled frontend and runtime module killer for RestedXP Guides (`RXPGuides`) on World of Warcraft: Forever (`Interface: 16001`, Lua 5.1).

## Commands

Run from the repository root:

- Unit tests (pure Lua 5.1, no UI): `lua5.1 tests/run.lua`
- Smoke tests (mocked WoW Forever + RXPGuides + EllesmereUI): `lua5.1 tests/smoke.lua`
- Install symlink into WoW Forever: `tools/install.sh`

## Architecture & Boundaries

- **Namespace & load order:** Every file receives `local ADDON, ns = ...` and loads in the order listed in `BestedXP.toc`. Keep everything `local` unless intentionally exposed on `ns` or required by WoW (`BestedXPDB`, `SLASH_*`, `SlashCmdList`).
- **UI separation:** Keep `Init.lua` free of WoW frame/UI dependencies so it stays testable under plain `lua5.1`.
- **Performance discipline:**
  - Zero steady-state `OnUpdate` on the Step Card and Quest Items Bar.
  - Waypoint Arrow must detach `OnUpdate` (`nil`) whenever hidden/idle, throttle to 25 Hz (`ns.ARROW_TICK_INTERVAL`) when active, cache waypoint labels per element, and use `SetFormattedText` only when integer yards change.
  - Coalesce bursty RXP refreshes through `Killer.RequestRefresh(...)`.
  - Respect `InCombatLockdown()` on all `SecureActionButtonTemplate` attribute/visibility updates.
- **Lua 5.1 target:** Do not use Lua 5.2+ features (`goto`, `//`, bitwise operators, `_ENV`).
- Always run `lua5.1 tests/run.lua` and `lua5.1 tests/smoke.lua` before finishing.
