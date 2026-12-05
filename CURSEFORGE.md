
## Summary (1-line)

Ultra-lightweight EllesmereUI-styled frontend & runtime module killer for RestedXP Guides — cuts live RXP CPU by ~85%.

---

## Description

**BestedXP** is a performance-first, flat-dark replacement UI and runtime module killer for **RestedXP Guides** (`RXPGuides`) on **World of Warcraft: Forever** (`16001`).

RestedXP's guides are great, but its runtime isn't: AceGUI V2 windows, a 75 ms legacy loop spamming `C_Timer` closures, an unthrottled per-frame arrow, and 8 background sidecar modules (`Targeting`, `InventoryManager`, `ItemUpgrades`/AH scanner, `LevelingTracker`, `Communications`, `Talents`, `Tips`, `VendorTreasures`). **BestedXP** keeps `RXPGuides` running purely as a headless quest/step/waypoint engine — preserving 100% of your guides, progress, auto-completion, and imported strings — while shutting down the bloat and rendering just the three things you actually need: **Step Card**, **Quest Items**, and **Waypoint Arrow**.

### Measured Benchmarks (WoW Forever `16001`)

Measured live in-game using Blizzard's zero-overhead `C_AddOnProfiler` API (`RecentAverageTime` during active questing, looting, and waypoint navigation):

| Metric | RestedXP Alone | RestedXP + BestedXP (Combined) | Improvement |
|---|---:|---:|---|
| **Live CPU (`RecentAverageTime`)** | `0.194 ms/frame` | **`0.030 ms/frame`** (`0.030` + `0.000`) | **~6.5× faster (-85% CPU)** |
| **BestedXP Steady-State CPU** | — | **`0.000 ms/frame`** | Under `0.5 µs/frame` |
| **BestedXP Memory Footprint** | — | **`~327 KB`** (vs `16.1 MB` RXP) | ~50× smaller UI shell |
| **RXP Sidecar Modules Killed** | `0 / 8` | **`8 / 8`** | Zero background tickers |

You can verify live numbers on your own machine anytime with **`/bxp bench`**.

*(Note: `RXPGuides` must stay installed and enabled — BestedXP eliminates runtime CPU, GC allocations, and UI stutter while letting RXP handle guide parsing and quest/step evaluation.)*

### What BestedXP Replaces & Kills

- **Step Card (`BestedXP_Card`):** Crisp flat-dark card with recycled row pools, coalesced 1-per-frame redraws, zero `OnUpdate`, clickable checkboxes, sticky-step badges with one-click dismiss, live 2px header progress bar, Background Opacity slider (`0%–100%`), collapsible header with EllesmereUI icons, `#hidewindow` filtering, height-aware upcoming steps preview (auto-fills as you resize), and a fast searchable **Guide Picker** (`Escape` to close).
- **Quest Tracker Replacement:** Optional toggle (**Hide quest tracker while a guide is active** / `/bxp tracker`) cleanly hides `EUI_CustomQuestTracker` / `ObjectiveTrackerFrame` while a guide is loaded (combat-safe `alpha=0` clamping, non-destructive restore).
- **Quest Items Bar (`BestedXP_Items`):** Combat-safe `SecureActionButtonTemplate` strip for `.use` / `.cast` / macro steps with instant uncached item icon resolution and keybind support (`Options → Keybindings → AddOns → BestedXP`). Defers changes cleanly during combat lockdown, updates cooldowns purely on WoW events (zero `OnUpdate`), and skips bag events entirely when no quest item is active.
- **Waypoint Arrow (`BestedXP_Arrow`):** Clean outlined directional arrow + cached step label + yard readout. Detaches `OnUpdate` completely when idle or inside dungeons (`0.000 ms` idle CPU), throttles to 25 Hz when active, and allocates zero Lua strings per yard moved.
- **RXP Runtime Module Killer:** Disables RXP's legacy & V2 AceGUI windows, replaces its 75 ms `LegacyUpdateLoop` with a lean loading-screen-safe headless loop, and shuts down 8 sidecar modules (each toggleable in Settings):
  - `Targeting` (cancels proximity unitscan ticker, stops targeting chat spam, and restores Blizzard's `ADDON_ACTION_FORBIDDEN` handler)
  - `InventoryManager`, `ItemUpgrades` (+ AH scanner), `LevelingTracker`, `Communications`, `Talents`, `Tips`, and `VendorTreasures`
- **EllesmereUI Native Integration:** Automatically tracks your live **EllesmereUI** accent color & font (`EllesmereUI.RegisterSkin`) and registers **Card**, **Quest Items**, and **Arrow** independently in **EllesmereUI Unlock Mode** (including Card width & max-height resizing). Works standalone with matching flat-dark defaults if you don't use EllesmereUI.

### Slash Commands

- `/bxp` (or `/bestedxp`) — status summary and command list
- `/bxp bench` — live `C_AddOnProfiler` CPU, combat avg, peak, `>5ms` spikes, and memory stats
- `/bxp perf` — killed RXP modules, arrow tick state, and BestedXP memory usage
- `/bxp settings` — open Settings (also in **Options → AddOns → BestedXP**)
- `/bxp guides` — open searchable Guide Picker
- `/bxp next` / `/bxp prev` / `/bxp skip` — step navigation
- `/bxp min` — collapse/expand step card
- `/bxp show` / `/bxp hide` — show or hide BestedXP
- `/bxp tracker` — toggle hiding the quest tracker while a guide is active
- `/bxp lock` / `/bxp reset` — lock direct dragging or reset all positions

### Requirements

- **World of Warcraft: Forever** (`16001`)
- **RestedXP Guides** (`RXPGuides`) — required dependency (installed & enabled)
- **EllesmereUI** — optional dependency (full live theme, icons & Unlock Mode integration when installed)

### Disclaimer

BestedXP is an independent, unofficial UI companion for RestedXP Guides and is not affiliated with or endorsed by RestedXP. It bundles no RestedXP code, guides, or assets, and does not unlock or bypass any paid guides — it only displays guides already installed in your `RXPGuides` addon.

### Source & Issues

Open source (MIT) on GitHub: https://github.com/yenst/bestedxp
