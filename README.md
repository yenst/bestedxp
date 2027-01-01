<p align="center"><img src="assets/bestedxp-curseforge.png" width="128" alt="BestedXP logo"></p>

# BestedXP

Performance-first frontend and runtime module killer for **RestedXP Guides** (`RXPGuides`) on **World of Warcraft: Forever** (`Interface: 16001`).

Uses `RXPGuides` for quest, step and waypoint data. BestedXP replaces the guide window, item bar and waypoint arrow, with optional party panels and Active Targets. You can disable eight background modules individually.

## Measured Performance (WoW Forever `16001`)

Benchmarked live on **WoW Forever (`16001`)** using Blizzard's zero-overhead `C_AddOnProfiler` API (`RecentAverageTime` while actively questing, looting, and navigating with the waypoint arrow):

| Metric | RestedXP Alone | With BestedXP | Result |
|---|---:|---:|---|
| **Live CPU (`RecentAverageTime`)** | `0.194 ms` | **`0.030 ms`** | **~6.5× faster (-85% CPU)** |
| **UI Addon Steady-State CPU** | `0.194 ms` | **`0.000 ms`** | Below `0.5 µs/frame` |
| **Peak Frame Time** | `88.71 ms` | **`2.58 ms`** | Zero UI stutter spikes (BestedXP UI) |
| **Addon Memory Footprint** | `16.1 MB` | **`~327 KB`** | ~50× smaller UI shell |
| **RXP Sidecar Modules Killed** | `0 / 8` | **`8 / 8`** | Zero background tickers |

*(Startup RAM/disk size from `RXPGuides` itself is still loaded once at login so 100% of guides, quest auto-completion, and imported strings keep working; BestedXP eliminates the **runtime** CPU, GC churn, and UI bloat.)*

### Verify It Yourself

Run `/bxp bench` anytime in-game, or compare A/B with `BestedXP` off vs on using Blizzard's built-in profiler:

```lua
/run local g,m=C_AddOnProfiler.GetAddOnMetric,Enum.AddOnProfilerMetric;for _,n in ipairs{"RXPGuides","BestedXP"}do print(n,format("%.3f %.3f %.2f",g(n,m.SessionAverageTime)or 0,g(n,m.RecentAverageTime)or 0,g(n,m.PeakTime)or 0))end
```

## Where the Performance Wins Come From

- **Replaces RXP's 75 ms `LegacyUpdateLoop` ticker:** Eliminates RXP's `/istep` branch (which spawns up to 10 `C_Timer.After(0)` closures every 75 ms), legacy `BottomFrame`/`SetStepFrameAnchor` layout churn, and per-tick debug string concatenation. Pauses completely during loading screens.
- **Kills 8 heavy sidecar modules at runtime:** `Targeting` (cancels proximity unitscan ticker & restores Blizzard's `ADDON_ACTION_FORBIDDEN` handler), `InventoryManager` (bag/loot/junk loops), `ItemUpgrades` (+ AH scanner), `LevelingTracker`, `Communications`, `Talents`, `Tips` (movement/actionbar hooks), and `VendorTreasures`.
- **Replaces AceGUI V2 & legacy `RXPFrame`:** Pooled flat rows, coalesced 1-per-frame redraws (`C_Timer.After(0)`), zero steady-state `OnUpdate`, and cached pure-Lua RXP color/NPC-ID formatting (skipping hidden tooltip NPC scans on English clients).
- **Zero-idle Waypoint Arrow:** Completely detaches `OnUpdate` (`nil`) when idle or in instances (`0.000 ms` idle CPU), throttles to 25 Hz when active, caches waypoint labels once per element, and uses `SetFormattedText` only when integer yards change.
- **Event-driven Quest Items Bar:** Combat-safe `SecureActionButtonTemplate` buttons (defers changes during `InCombatLockdown()`), zero `OnUpdate` cooldowns, and skips `BAG_UPDATE_DELAYED` completely on steps with no active quest items.

## Features

- **Step Card (`BestedXP_Card`):** Flat-dark EllesmereUI styling with falcon header logo, EllesmereUI header icons, live 2px header progress bar, Background Opacity slider (`0%–100%`), collapsible header, inline searchable Guide Picker, clickable checkboxes, sticky-step badges with one-click dismiss (`×`), `#hidewindow` filtering, and height-aware upcoming steps preview (auto-fills as you resize).
- **Quest Tracker Replacement:** Optional setting (**Hide quest tracker while a guide is active** / `/bxp tracker`) hides the DaylightUI, EllesmereUI or Blizzard tracker while a guide is active (including combat-safe `alpha=0` clamping) and restores only what was visible before.
- **Quest Items Bar (`BestedXP_Items`):** Clean horizontal strip for `.use` / `.cast` / macro steps with instant icon resolution for uncached custom quest items, stack counts, tooltips, cooldown spirals, and `Bindings.xml` hotkey support (`Use Active Quest Item 1`).
- **Waypoint Arrow (`BestedXP_Arrow`)** — Open `/bxp settings` → **Widgets → Arrow Style**. **Dynamic** (default) changes color with heading and distance. **Fixed color** keeps your UI accent. **RestedXP** uses the untinted RXP arrow, its label styling and the `(42yd)` distance format. Switching styles keeps your position, scale, right-click skip and 25 Hz update limit.
- **Full EllesmereUI Integration:** Live accent/font tracking via `EllesmereUI.RegisterSkin("BestedXP", ...)` and independent Unlock Mode positioning (plus Card width & max-height resizing). Works standalone with matching flat-dark defaults if EllesmereUI isn't installed.

### Optional party pins and active targets

Open `/bxp settings` to enable either feature. Both start off.

With Active Targets enabled, bind **Target and Mark Step NPC** under **Options → Keybindings → BestedXP**. On a step change BestedXP checks the current target, mouseover, interacting NPC and visible nameplates once. It prepares the first matching live NPC or falls back to the first guide name on that step. Press the key to target and mark it. Forever requires a player action. The binding ignores extra zone rares and keeps its previous action during combat until lockdown ends.

- **Party → Remember party pins by name** saves your pins across groups and reloads. When a teammate shares progress again, their panel reopens. Live sync requires **Kill Communications** unchecked under Performance and a reload. Pins are account-wide and match character names without realm suffixes. Unpin to forget one name, or turn the option off to clear all saved pins.
- **Widgets → Use BestedXP Active Targets** shows a compact grid of NPCs from active guide steps. Each button shows a raid marker until WoW supplies a matching portrait through a nameplate, target, mouseover or NPC interaction. Hover for names or disable **Compact portrait buttons** for named rows. Click to clear your target, select an exact match and apply the displayed raid marker when permitted. A miss leaves you without a target. **Include zone rares** adds possible spawns from RXP’s zone list. It does not detect whether they are alive. You can leave **Kill Targeting** enabled.
- Enabling BestedXP Active Targets hides RXP’s own window without changing the **Kill Targeting** setting. In EllesmereUI Unlock Mode, move **BestedXP Active Targets** and set its maximum width. The compact grid fits its contents during play and shows its title and full width while moving. You can also move it with `/bxp move`. Changes to secure buttons wait until combat ends.

## DaylightUI

BestedXP follows the Daylight font, accent, panel colors and window controls when Daylight is loaded. Install either suite or run standalone. If both are enabled, Daylight takes priority.

Use `/dui unlock` to move the step card, party pop-out, quest items, Active Targets and waypoint arrow together with your other frames. Daylight saves those positions in its active profile. The original drag controls and `/bxp move` still work. Finish one move mode before starting the other. The **BestedXP** launcher also appears in Daylight’s data text list when LibDataBroker is loaded.

To share one spot, align the step card and quest tracker in `/dui unlock` and enable **Hide quest tracker while a guide is active**. The guide takes over the spot, including the space used by the quest header and item buttons. Closing BestedXP or clearing the guide restores Daylight’s tracker. With no guide selected the empty card stays out of the way. Use `/bxp guides` to pick one.

Both frames are available in move mode. Swaps that affect protected quest items wait until combat ends. BestedXP preserves Daylight’s tracker choice and visibility settings. This integration uses Daylight 3.5’s separate quest item holder.

## Slash Commands

- `/bxp` (or `/bestedxp`) — print performance status and commands
- `/bxp bench` — print live `C_AddOnProfiler` CPU, combat avg, peak, `>5ms` spikes, and memory stats
- `/bxp perf` — print killed RXP modules, arrow tick state, and BestedXP memory usage
- `/bxp settings` — open Settings window (also under **Options → AddOns → BestedXP**)
- `/bxp guides` — open searchable Guide Picker (`Escape` to close)
- `/bxp next` / `/bxp prev` / `/bxp skip` — step navigation
- `/bxp min` — collapse/expand step card
- `/bxp show` / `/bxp hide` — show or hide BestedXP
- `/bxp tracker` — toggle replacing the DaylightUI, EllesmereUI or Blizzard tracker while a guide is active
- `/bxp lock` / `/bxp reset` — lock direct dragging or reset all positions

## Development

```bash
lua5.1 tests/run.lua     # Pure Lua 5.1 unit tests
lua5.1 tests/smoke.lua   # Mocked WoW Forever + RXPGuides + EllesmereUI smoke tests
lua5.1 tests/daylight.lua # Daylight UI styling, movers, combat and launcher
tools/install.sh         # Symlink into WoW Forever Interface/AddOns/BestedXP
```
