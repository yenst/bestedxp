<!--
Paste-ready CurseForge listing for BestedXP.
Copy the Summary line into CurseForge's "Summary" field, and everything under
"Description" into the main project description box (Markdown).
-->

## Summary (1-line)

A cleaner, much faster UI for RestedXP Guides — cuts live CPU usage by ~85% and fits right into EllesmereUI.

---

## Description

**BestedXP** gives **RestedXP Guides** a clean, modern flat-dark look and cuts out the heavy background extras that slow your game down — built for **World of Warcraft: Forever** (`16001`).

RestedXP's routes and guides are great, but the addon comes packed with extras most players don't use (target scanners, chat spam, AH upgrade scanners, bag/junk managers, leveling splits, tips) on top of a bulky window. **BestedXP** keeps all of your RestedXP guides, saved progress, and automatic step completion working behind the scenes, while replacing the screen clutter with just the three things you actually need while leveling:

- **Step Card** — clean, readable current step + upcoming steps
- **Quest Items Bar** — clickable quest items, spells, and macros for your current step
- **Waypoint Arrow** — crisp directional arrow with distance readout

### Measured Performance

Tested live in-game on **WoW Forever (`16001`)** while actively questing, looting, and running with the waypoint arrow:

| Metric | RestedXP Alone | With BestedXP | Difference |
|---|---:|---:|---|
| **Live CPU (per frame)** | `0.194 ms` | **`0.030 ms`** | **~6.5× faster (~85% less CPU)** |
| **UI addon CPU** | `0.194 ms` | **`0.000 ms`** | BestedXP UI adds virtually zero CPU |
| **Peak frame spike** | `88.7 ms` | **`2.6 ms`** | Smooth UI, zero stutter spikes |
| **Addon memory** | `16.1 MB` | **`~327 KB`** | Tiny UI shell (~50× smaller than RXP) |
| **Background extras off** | `0 / 8` | **`8 / 8`** | No targeting spam or background scans |

Want to check the numbers on your own PC? Type **`/bxp bench`** in-game anytime.

*(Keep **RestedXP Guides** installed and enabled — BestedXP uses it under the hood for your guides and quest tracking.)*

### Features

- **Clean Step Card:**
  - Compact flat-dark layout with a thin progress bar across the top showing how far you are through the current guide.
  - Resize the card taller or shorter and it automatically fills the space with more upcoming steps.
  - Click checkboxes to check off objectives, click **`x`** on sticky steps to dismiss them, click **`<`** / **`>`** to step back or forward (right-click **`>`** to skip a step), or click the guide icon to open a fast searchable **Guide Picker**.
  - **Background Opacity slider (`0%–100%`):** Fade the dark background all the way down to clean floating text over the game world.
  - **Replace Your Quest Tracker (Optional):** Turn on **"Hide quest tracker while a guide is active"** in Settings (or `/bxp tracker`) to automatically hide your quest tracker while following a guide and save screen space. It comes right back whenever you hide BestedXP or don't have a guide active.
- **Quest Items Bar:**
  - Shows clickable buttons for quest items, spells, and macros needed on your current step, complete with stack counts, tooltips, and cooldowns.
  - Supports keybindings! Bind **Use Active Quest Item 1** or **Skip Current Step** under **Options → Keybindings → AddOns → BestedXP**.
- **Minimal Waypoint Arrow:**
  - Smooth directional arrow with step label and yard distance.
  - Under **Widgets → Arrow Style**, choose **Dynamic** for direction and distance colors, **Fixed color** for your UI accent or **RestedXP** for the original arrow and labels. All three keep BestedXP's 25 Hz update limit.
  - **Right-click the arrow** to skip a stuck waypoint right away.
  - Automatically goes completely idle in dungeons or when there's no waypoint.
- **Built for EllesmereUI (and great standalone):**
  - Automatically matches your **EllesmereUI** accent color, fonts, and header icons.
  - Move and resize the **Step Card**, **Quest Items Bar**, and **Waypoint Arrow** independently inside **EllesmereUI Unlock Mode**.
  - Works out of the box with a clean flat-dark look even if you don't use EllesmereUI.
- **Easy In-Game Settings:**
  - Configure everything cleanly under **Options → AddOns → BestedXP** (or `/bxp settings`), including toggles for which RestedXP background extras to disable.

### Slash Commands

- `/bxp` — quick status and command list
- `/bxp settings` — open Settings
- `/bxp guides` — open the searchable Guide Picker
- `/bxp bench` — show live CPU and memory numbers
- `/bxp tracker` — toggle hiding your quest tracker while a guide is active
- `/bxp min` — collapse or expand the step card
- `/bxp next` / `/bxp prev` / `/bxp skip` — navigate steps
- `/bxp show` / `/bxp hide` — show or hide BestedXP
- `/bxp lock` / `/bxp reset` — lock dragging or reset all frame positions

### Requirements

- **World of Warcraft: Forever** (`16001`)
- **RestedXP Guides** — required (must stay installed & enabled)
- **EllesmereUI** — optional (for live theme, icons & Unlock Mode positioning)

### Disclaimer

BestedXP is an independent, unofficial UI companion for RestedXP Guides and is not affiliated with or endorsed by RestedXP. It does not bundle any RestedXP code, guides, or assets, and does not unlock or bypass any paid guides — it only displays the guides you already have in RestedXP.

### Source & Issues

Open source (MIT) on GitHub: https://github.com/yenst/bestedxp
