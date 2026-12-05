# Changelog

## v0.1.0

- Initial release of **BestedXP** for World of Warcraft: Forever (`16001`).
- Headless RestedXP bridge & runtime module killer:
  - Suppresses legacy & AceGUI V2 windows, replaces RXP's 75 ms legacy ticker with a loading-screen-safe 150 ms headless loop, and kills 8 background sidecar modules (`Targeting`, `InventoryManager`, `ItemUpgrades`, `LevelingTracker`, `Communications`, `Talents`, `Tips`, `VendorTreasures`).
  - Measured live CPU reduction from `0.194 ms/frame` to `0.030 ms/frame` combined (~6.5× faster, -85% live CPU), with BestedXP itself at `0.000 ms` steady-state and `~327 KB` memory.
- Three flat-dark EllesmereUI-integrated frames with live theme/font tracking (`EllesmereUI.RegisterSkin`) and independent Unlock Mode positioning:
  - **Step Card** with live 2px header progress bar, ascending active/sticky step ordering, one-click sticky dismiss, filtered upcoming steps preview, and searchable Guide Picker.
  - **Quest Items Bar** (`SecureActionButtonTemplate`, combat-safe deferred updates, zero-`OnUpdate` cooldowns, keybindable via `Bindings.xml`).
  - **Waypoint Arrow** (0 ms detached idle `OnUpdate`, 25 Hz active throttle, 3-state alignment tint, right-click skip waypoint).
- Full two-column native **Options → AddOns → BestedXP** settings panel, `/bxp bench`, `/bxp perf`, `/bxp debug`, and custom low-poly falcon icon assets.
