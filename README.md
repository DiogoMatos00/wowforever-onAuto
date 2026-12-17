# OnAuto

OnAuto shows small, silent icons while auto-run, follow or walk mode is on, so you can see at a glance whether your character is on autopilot or walking. It only displays state. It never starts or stops anything.

Made for World of Warcraft: Forever (interface 16001, patch 1.60.1). It is meant to work with both the Classic and Enhanced Experience Presets.

## Status

This is the base of the addon. It loads, keeps its saved settings and registers one command. **The icons, the options panel and the indicators are not available yet.** They are planned for later releases:

- Auto-run icon (planned)
- Follow icon, with the leader's name (planned)
- Walk icon (planned)
- Options panel and a movable, lockable icon frame (planned)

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
| `locked` | `true` | Keep the icon frame from being dragged |
| `scale` | `1.0` | Icon size multiplier |
| `alpha` | `1.0` | Icon opacity |
| `position` | not set | Saved icon position. Not set means the default position |
| `schemaVersion` | `1` | Version of the saved data layout |

These settings have no effect yet, because the icons are not built.

## Performance

OnAuto is designed to be cheap: no per-frame updates, no timers while idle, and nothing is created when nothing changed. The target is under 100 KB of memory and near-zero CPU.

## Privacy

Settings are stored locally in your WoW account folder. OnAuto uses no libraries, plays no sound and makes no network connections. No data leaves your computer.

## Development

Contributor notes are in `CONTRIBUTING.md`.

## License

To be decided.
