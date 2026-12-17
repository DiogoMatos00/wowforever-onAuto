# OnAuto

OnAuto shows small, silent icons while auto-run, follow or walk mode is on, so you can see at a glance whether your character is on autopilot or walking. It only displays state. It never starts or stops anything.

Made for World of Warcraft: Forever (interface 16001, patch 1.60.1). It is meant to work with both the Classic and Enhanced Experience Presets.

## Status

The icon display is built. Detecting auto-run, follow and walk, the options panel and the slash subcommands are not, so the icons do not appear during normal play yet. They are planned for later releases:

- Detecting auto-run (planned)
- Detecting follow, with the leader's name (planned)
- Detecting walk mode (planned)
- Options panel and slash commands to lock, unlock and reset the icons (planned)

## The icons

There are two small square icons (about 32 px at scale 1) with a thin dark border, side by side:

- **Autopilot icon:** a footsteps icon while following, with the leader's name under it (if `showLeaderName` is on). A running icon while auto-run is on. If both are on, the follow icon shows with a small run badge in its corner.
- **Walk icon:** a walking icon while walk mode is on.

Only active icons are shown, and they close up: the first visible icon always sits at the anchor, with no gap. When nothing is active, nothing is shown. An icon whose `show...` setting is off stays hidden.

Hover an icon for a tooltip ("Auto-run is on", "Following <name>" or "Walk mode is on"). The icons are silent: no sound, no flashing.

**Position.** By default the icons sit just below the minimap, at the top right of the screen. Scale and opacity come from the `scale` and `alpha` settings.

**Moving them.** While locked (the default), the icons ignore clicks, so clicks go through to the game world, but the tooltip still shows. When unlocked, faint placeholders show for both icons so you can see where they are. Drag with the left mouse button to move both together. The position is saved and kept after `/reload` and logout. Right-clicking an unlocked icon opens the options panel once it exists. Lock, unlock and reset-position controls will be added with the options panel; until then you can change `locked` and `position` in the saved settings.

**In combat.** Icons still show and hide. You cannot start a drag in combat, and a drag in progress stops and saves when combat starts. Changes to scale, opacity, position or lock made in combat wait until combat ends.

The icon pictures are built-in game textures that are still to be confirmed on the Forever client, so they may change.

## Install

1. Copy the `OnAuto` folder to `World of Warcraft\_forever_\Interface\AddOns\OnAuto\`.
2. The folder must be named `OnAuto`, to match `OnAuto.toc`.
3. Start the game, or type `/reload` if it is already running.

## Usage

| Command | What it does now |
|---|---|
| `/onauto` | Prints "OnAuto: options coming soon." The options panel will open here later. |

## Saved settings

Settings are saved account-wide in `OnAuto_DB`. On each load, missing values are filled with the defaults below and values of the wrong type are reset. The `schemaVersion` field lets future versions convert older saved data.

| Setting | Default | Meaning |
|---|---|---|
| `showAutorun` | `true` | Show the auto-run icon |
| `showFollow` | `true` | Show the follow icon |
| `showLeaderName` | `true` | Show the leader's name next to the follow icon |
| `showWalk` | `true` | Show the walk icon |
| `locked` | `true` | Keep the icons from being dragged (clicks pass through) |
| `scale` | `1.0` | Icon size multiplier |
| `alpha` | `1.0` | Icon opacity |
| `position` | not set | Saved icon position. Not set means the default position (below the minimap) |
| `schemaVersion` | `1` | Version of the saved data layout |

`scale`, `alpha`, `locked` and `position` are applied to the icons. The `show...` settings only matter once the states are detected.

## Performance

OnAuto is designed to be cheap: no per-frame updates, no timers while idle, and nothing is created when nothing changed. The target is under 100 KB of memory and near-zero CPU.

## Privacy

Settings are stored locally in your WoW account folder. OnAuto uses no libraries, plays no sound and makes no network connections. No data leaves your computer.

## Development

Contributor notes are in `CONTRIBUTING.md`.

## License

To be decided.
