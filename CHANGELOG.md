# Changelog

## v0.3.9

- The World Refresh countdown and its minimize button now appear above the guide, party pop-out, quest items, Active Targets and waypoint arrow.
- Open `/bxp settings` → **Widgets → Arrow Style** to choose **Dynamic** (the default), **Fixed color** for your UI accent or **RestedXP** for the original arrow and labels. All three keep your position, scale and right-click skip, update at most 25 times per second while navigating and stop updating when idle.
- The Dynamic arrow now changes color when you cross the 20-yard threshold without turning.
- Clearing a route removes stale arrows. The arrow resumes after zoning and updates its label when switching between your corpse and a Spirit Healer.

## v0.3.8

- Use `/dui unlock` to position the guide, party panel, quest items, Active Targets and waypoint arrow. BestedXP follows your DaylightUI theme and offers a data text launcher.
- Enable **Hide quest tracker while a guide is active** to share one spot with Daylight’s tracker, header and quest items. Closing or clearing the guide restores the tracker. Changes to protected buttons wait until combat ends.
- Use `/bxp guides` to pick a guide even when the empty card is hidden.

## v0.3.7

- Open `/bxp settings` → **Party** and enable **Remember party pins by name** to reopen pinned panels when teammates resume sharing steps after zoning, rejoining or reloading.
- Under **Widgets**, enable **Use BestedXP Active Targets** to replace the RXP window with clickable portraits or named rows. Move and resize the grid in EllesmereUI Unlock Mode or move it with `/bxp move`. Optional zone rares are possible spawns, with no background scanning.
- Bind **Target and Mark Step NPC** under **Options → Keybindings → BestedXP**. BestedXP checks visible units once on a step change. Press the key to target and mark the selected NPC.
- Settings, guide selection and import windows use EllesmereUI's skin when available. Standalone action buttons have rounded corners.

## v0.3.6

- The Import Guides window now lists saved guides for other characters and shows how many guides RestedXP loaded for your current character. You can search and delete guides marked **saved only**.
- The import summary counts each guide key once, even when a pack includes duplicates.
- To find starter guides bundled with RestedXP, open the guide picker with `/bxp guides` and search by zone.

## v0.3.5

- Use /bxp move or Shift-click the minimap button to position the Step Card, Party Pop-Out, Quest Items and Waypoint Arrow, even when hidden. Right-click a single overlay to reset it.
- Navigation, guide selection, import and close buttons now use bundled icons without EllesmereUI.

## v0.3.4

- On shared active steps, pinned cards, party tabs, and tooltips now show your guide's instructions alongside your teammate's progress. If BestedXP can't match the step and objectives, it shows the teammate's full text.
- Pinned cards now follow your Step Card's width and font size by default. Shared instructions and objectives use the same spacing so they wrap consistently.
- Existing custom pop-out widths are preserved. Resizing the pop-out in EllesmereUI Unlock Mode sets an independent width. To link it again, enable **Match party pop-out width to Step Card** under **Settings → Party**.

## v0.3.3

- Added **full hide & reopen controls** across the Step Card, Quest Items Bar, and Waypoint Arrow:
  - Hovering the Step Card top bar reveals a circular **close orb (`X`)** on the outer corner (zero `OnUpdate`, flips cleanly with **Expand steps upwards**) that hides BestedXP completely and restores the quest tracker if suppressed.
  - Added a **minimap launcher icon** (`LibDataBroker-1.1` / `LibDBIcon-1.0` with embedded packager externals): left-click toggles BestedXP visibility, right-click opens Settings, and `/bxp minimap` (or **Show minimap icon** in Settings) toggles the icon.
  - Typing bare `/bxp` while hidden now immediately reopens BestedXP (in addition to `/bxp show`, `/bxp hide`, and `/bxp toggle`).
- Added **"Hide in battlegrounds and raids"** setting under **General → Display & Feel** (enabled by default):
  - Automatically hides the Step Card, Quest Items Bar, and Waypoint Arrow (detaching its `OnUpdate`) when entering Battlegrounds or Raids without overwriting your manual enabled state, and automatically restores them when leaving.
  - Clicking the minimap icon or typing `/bxp` while inside a BG or Raid temporarily reopens BestedXP for that instance visit.

## v0.3.2

- Fixed **Previous Step** (`<`) getting stuck on completed, `#sticky`, `#hidewindow`, or `#requires`-gated steps (e.g. stepping back from the final step of completed attunement guides like *Onyxia Attunement*):
  - Added `ns.FindAdjacentStep` to skip `#sticky`, `#hidewindow`, `#hidetip`, and level-gated steps when stepping backward or forward, and walk past `#requires` bounces when navigating backward.
  - Clears `step.completed`, `RXPCData.stepSkip`, and manual element `skip` flags on the target step before invoking `rxp.SetStep`, and holds steady on already-completed steps visited via `<` so the headless tick won't auto-bounce forward (automatically releasing the hold on `>`, `Skip`, element toggle, or incomplete steps).
- Added a clean **"Guide complete."** empty state in the Step Card when on a completed/hidden final step instead of rendering a blank box.

## v0.3.1

- Removed the optional `StagedImport.lua` entry from `BestedXP.toc` so packaged/CurseForge installs no longer log `LUA_WARNING: BestedXP/BestedXP.toc:24 Error loading BestedXP/StagedImport.lua` (`tools/import.sh` now adds/removes it only when staging a local file).
- Added automatic `RXPDB` cache deduplication (`Importer.DeduplicateCachedGuides`) after every guide import so re-importing a guide pack prunes older `key|ncache` duplicates instead of bloating `RXPGuides.lua` and slowing down loading screens.

## v0.3.0

- Added a non-blocking, EllesmereUI-styled **Guide Importer** (`Importer.lua`, `/bxp import`, Step Card header icon button, and buttons in **Select Guide** & **Settings**):
  - **Chunked paste capture:** Inlined `OnChar` buffer flushes 4,096-character chunks (`~64 KB` peak scratch table) with zero `GetTime()` calls or `#t` lookups, eliminating mid-paste GC stalls on multi-megabyte guide strings.
  - **Smooth time-budgeted background import (`~7 ms/frame`):** Allocation-lean chunked RC4 decryption, early zlib header/checksum validation, yield-friendly Adler-32 verification, and time-budgeted `RXPGuides.ImportGuide` loading without per-guide AceGUI dropdown rebuilds. Zero steady-state `OnUpdate` when idle.
  - **Clean grouped imported-guides manager:** Searchable grouped list with per-guide removal (cleaning both `rxp.guides` and `rxp.db.profile.guides`), 2-click **Purge**, **Cancel**, and **Reload** controls.
  - **Optional 0 ms-paste file helper (`tools/import.sh`):** Stages downloaded guide files into gitignored `StagedImport.lua` for instant `/reload` background import with automatic deduplication.
- Fixed phantom `names_` entries appearing in **Select Guide** by skipping RestedXP internal `*_` metadata keys in `rxp.guideList` and resolving string guide references cleanly.
- Fixed Z-order bleed-through between overlapping BestedXP windows (**Settings**, **Select Guide**, **Import Guides**) by making `W.Window` toplevel with dynamic frame-level raising and recursive `bgFrame` level syncing.

## v0.2.1

- Fixed party step-number desync across different classes (e.g. Druid Step 77 vs. Priest Step 80):
  - Resolves teammates' positions using RestedXP's class-independent `step.stepId` (`linenumber + guide.guideId`) via `guide.stepIds`, with nearest-`stepId` interpolation when a friend is momentarily on a class-only step filtered out of your guide.
  - Border portrait placement, off-card step deltas, tooltips, and side-pinned headers now display your mapped local step.
- Replaced inline party expansion with a **Side-Pinned Party Pop-Out Panel** (`BestedXP_PartySide`, zero steady-state `OnUpdate`):
  - **Minimalist mode:** Clicking any border portrait or off-card pill pins your teammate's live step log right beside your Step Card so both logs stay visible side-by-side without hiding your upcoming steps.
  - **Tabbed mode:** Dragging or right-clicking any teammate tab pops them out into the same side-by-side panel (switching the main card back to **You**).
  - **EllesmereUI Unlock Mode & free dragging:** Registered `BestedXP_PartySide` in Unlock Mode with live preview, custom top-anchored pop-out positioning, width resizing (`180–420 px`), and one-click snap-back docking (`<` button or Reset Position).

## v0.2.0

- Added **RestedXP V2 Party Share** support directly inside the BestedXP Step Card (uncheck **Kill Communications** under **Performance** and `/reload` to activate live party sync):
  - Keeps RXP's native AceGUI party window suppressed while intercepting incoming V2 `STEP` comms and broadcasting your own deduplicated active steps so duo partners on vanilla RestedXP also see your live progress.
  - **Minimalist mode (default):** Pins teammate portraits (`18×18` with class-colored border, live portrait in range with class-icon fallback) along the card's outer **Left** or **Right** border aligned with their current step, upcoming row, or compact off-card pill (behind / far ahead / different guide). Hover any portrait for live step progress, or click to pin/expand an inline detail block underneath.
  - **Tabbed mode:** Adds a sticky `You` + teammate tab bar inside the Step Card so you can switch between your own steps and any party member's active & sticky steps in one window.
  - Added **Test Party** button (and `/bxp testparty` / `/bxp party [minimal|tabs]` commands) to preview both party styles directly on top of your active guide while solo.
- Added **Font Size** slider (`9 px` – `18 px`) in Settings, scaling Step Card titles, banners, objectives, upcoming rows, and party views live.
- Reorganized `/bxp settings` and **Options → AddOns → BestedXP** into 4 clean tabs (**General**, **Widgets**, **Party**, **Performance**) with live Comms status and Portrait Side (`Left Border` / `Right Border`) controls.
- Refactored `Card.lua` layout helpers, shared portrait/button primitives in `Widgets.lua`, and unified multiline RXP text formatting with zero steady-state `OnUpdate`.

## v0.1.4

- Added **"Expand steps upwards from header"** setting (`Display & Feel` in `/bxp settings` and Blizzard Options):
  - Anchors the Step Card header at the bottom so steps expand/collapse upwards above the header without shifting its position.
  - Preserves on-screen position when toggling direction, supports direct drag/resize and EllesmereUI Unlock Mode bottom-anchor normalization, and flips the collapse/expand arrow and header progress bar to match.
- Parented the 2px header progress bar directly to the header frame so it renders crisply above the solid header background.

## v0.1.3

- Automated GitHub & CurseForge release pipeline via BigWigs packager on tag push.

## v0.1.2

- Fixed making an inn your home (`.home` / `CONFIRM_BINDER`) and Spirit Healer confirmation (`.deathskip`) failing while BestedXP is enabled:
  - Kept pooled RXP `elementFrame`s and parent `stepframe`s logically shown (at `alpha = 0`, offscreen) inside the fast-path `CurrentStepFrame.UpdateText` so WoW fires their one-shot `OnUpdate` confirmation callbacks.
  - Properly disabled `rxp.v2:IsGuideWindowEnabled()` and cleared stale V2 event watchers (`ClearActiveStepEventWatchers`) on attach.

## v0.1.1

- Fixed Step Card growing vertically from the middle when step lists change height:
  - Normalized non-top anchors (`CENTER`, `LEFT`, `RIGHT`, `BOTTOM*`) saved by EllesmereUI Unlock Mode or existing `BestedXPDB` into top-anchored equivalents (`TOP`, `TOPLEFT`, `TOPRIGHT`), keeping the header pinned in place while the list grows/shrinks downward.
  - Fixed EllesmereUI Unlock Mode listener key collision across Card, Quest Items, and Waypoint Arrow so all three frames receive Unlock Mode enter/exit events independently.

## v0.1.0

- Initial release of **BestedXP** for World of Warcraft: Forever (`16001`).
- Headless RestedXP bridge & runtime module killer:
  - Suppresses legacy & AceGUI V2 windows, replaces RXP's 75 ms legacy ticker with a loading-screen-safe 150 ms headless loop, and kills 8 background sidecar modules (`Targeting`, `InventoryManager`, `ItemUpgrades`, `LevelingTracker`, `Communications`, `Talents`, `Tips`, `VendorTreasures`).
  - Measured live CPU reduction from `0.194 ms/frame` to `0.030 ms/frame` combined (~6.5× faster, -85% live CPU), with BestedXP itself at `0.000 ms` steady-state and `~327 KB` memory.
- Three flat-dark EllesmereUI-integrated frames with live theme/font tracking (`EllesmereUI.RegisterSkin`) and independent Unlock Mode positioning:
  - **Step Card** with falcon header logo, EllesmereUI header icons, live 2px header progress bar, Background Opacity slider (`0%–100%`), ascending active/sticky step ordering, one-click sticky dismiss, `#hidewindow` filtering, height-aware upcoming steps auto-fill, optional combat-safe quest tracker replacement (`/bxp tracker`), and searchable Guide Picker.
  - **Quest Items Bar** (`SecureActionButtonTemplate`, instant uncached item icon resolution, combat-safe deferred updates, zero-`OnUpdate` cooldowns, keybindable via `Bindings.xml`).
  - **Waypoint Arrow** (0 ms detached idle `OnUpdate`, 25 Hz active throttle, 3-state alignment tint, right-click skip waypoint).
- Full two-column native **Options → AddOns → BestedXP** settings panel, `/bxp bench`, `/bxp perf`, `/bxp debug`, and custom low-poly falcon icon assets.
