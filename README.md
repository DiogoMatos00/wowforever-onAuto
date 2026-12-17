<p align="center"><img src="art/logo-400.png" alt="OnAuto logo" width="128"></p>

# OnAuto

OnAuto shows small, silent icons while auto-run, follow or walk mode is on, so you can see at a glance whether your character is on autopilot or walking. It only displays state. It never starts or stops anything.

![What the OnAuto icons mean: auto-run, following, following with auto-run, and walk mode](art/icons-explained.png)

Made for World of Warcraft: Forever (interface 16001, patch 1.60.1). It is meant to work with both the Classic and Enhanced Experience Presets.

## Status

Version 1 is feature-complete and has been tested in game on the Forever client (interface 16001): the follow, auto-run and walk icons, the options panel, the `/onauto` commands and Edit Mode support all work. Walking reads 2.5 against a run speed of 7, and run speed stays 7 in walk mode. No "Interface action failed" message appears. Some cases are still untested (see Known limits). Report anything that fails to show or to clear.

## The icons

There are two small square icons (about 32 px at scale 1) with a thin dark border, side by side:

- **Autopilot icon:** a footsteps icon while following, with the leader's name under it (if `showLeaderName` is on). A running icon while auto-run is on. If both are on, the follow icon shows with a small run badge in its corner.
- **Walk icon:** a walking icon while walk mode is on.

Only active icons are shown, and they close up: the first visible icon always sits at the anchor, with no gap. When nothing is active, nothing is shown. An icon whose `show...` setting is off stays hidden.

Hover an icon for a tooltip ("Auto-run is on", "Following <name>" or "Walk mode is on"). The icons are silent: no sound, no flashing.

The icon pictures are built-in game textures. They display correctly on the Forever client, but they may change in a later version.

## What each icon shows

**Follow.** Shows, with the leader's name under it, while you follow another player. It clears when follow ends, on a loading screen or zoning, on death and when you lose control of your character. After login or `/reload`, nothing shows until the next time you start following, even if you were already following. Turning off "Show follow indicator" stops it at once. If the game hides the leader's name, that follow start is ignored and no icon shows.

**Auto-run.** Shows while auto-run is on. The game gives addons no way to ask whether auto-run is on, so OnAuto infers it from your key presses: the auto-run key turns it off when it is on, and turns it on only if your character is actually moving right after the key press (if that cannot be read, the icon stays off), and pressing forward or backward cancels it. Strafing and jumping keep it on. It clears when your character stops moving, on a loading screen or zoning, on death and when you lose control. Turning off "Show auto-run indicator" stops it.

**Walk mode.** Shows in the second slot while walk mode is on. The game gives addons no way to ask, so OnAuto compares your current speed with your full run speed (or your swim or flight speed while swimming or flying). At most 45% of it reads as walking and at least 85% as running; anything in between keeps the last state. It checks once when you start moving and then twice a second while you move, out of combat only. Nothing runs while you stand still or are in combat. Pressing the Run/Walk key flips a known state at once. Turning off "Show walk mode indicator" stops it.

## Position and moving the icons

By default the icons sit just below the minimap, at the top right of the screen. Scale and opacity come from the `scale` and `alpha` settings.

**Lock and unlock.** While locked (the default), the icons ignore clicks, so clicks go through to the game world, but the tooltip still shows. When unlocked, faint placeholders show for both icons so you can see where they are. Drag with the left mouse button to move both together. The position is saved and kept after `/reload` and logout. Right-clicking an unlocked icon opens the options panel. You can also lock, unlock and reset the position from the options panel or with `/onauto` (see below).

**Moving the icons with Edit Mode.** While the game's Edit Mode is open, the icons behave as if unlocked: the placeholders show, you can drag them and right-click them. Your saved lock setting does not change. When you close Edit Mode, any drag ends, the position is saved and the saved lock setting applies again. If combat starts while Edit Mode is open, the change applies when combat ends. If you use `/onauto lock` while Edit Mode is open, the setting is saved but the icons stay movable until Edit Mode closes.

**In combat.** Icons still show and hide. You cannot start a drag in combat, and a drag in progress stops and saves when combat starts. Changes to scale, opacity, position or lock made in combat wait until combat ends. If you use `/onauto lock`, `unlock` or `reset` in combat, the confirmation adds "(Applies when combat ends.)".

## Known limits

Auto-run icon:

- Because it is inferred, it can be wrong. Running into a wall or other obstacle may leave the icon on until something clears it.
- After login or `/reload`, the icon stays hidden until the next auto-run key press, even if you were already auto-running.
- Pressing the auto-run key while something stops you from moving (a root, or standing against a wall) leaves the icon off, because OnAuto only shows it once you are moving.
- Auto-run started some other way than the standard key bindings may not be noticed.

Walk icon:

- It is inferred from speed, so it can be wrong. A strong slow (55% or more) can read as walking.
- After login or `/reload`, the icon stays hidden until the first check, which happens when you start moving.
- In combat nothing is checked, so the icon keeps its last state until combat ends and you move.
- In some restricted situations the game hides speed values. The icon then keeps its last state.

All icons:

- Not tested yet: gamepad bindings, and speed values in combat, in dungeons and in battlegrounds. If the Edit Mode notifications are not available, Edit Mode has no effect and `/onauto unlock` still works.

## Install

1. Download the release zip (`OnAuto-<version>.zip`).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns\` so you get `AddOns\OnAuto\OnAuto.toc`.
3. The folder must be named `OnAuto`, to match `OnAuto.toc`.
4. Start the game, or type `/reload` if it is already running.

## Options

Open the game's options (Esc, Options, AddOns) and pick **OnAuto**, or type `/onauto`. The panel has:

![The OnAuto options panel in the game's Options, under AddOns](art/options.png)

| Option | What it does |
|---|---|
| Show auto-run indicator | Show an icon while auto-run is on |
| Show follow indicator | Show an icon while you follow another player |
| Show leader name | Show the name of the player you follow under the icon |
| Show walk mode indicator | Show an icon while walk mode is on |
| Lock position | When locked, clicks pass through the icons. When unlocked, drag to move them |
| Scale | Icon size, from 0.5 to 2.0 |
| Opacity | Icon opacity, from 0.2 to 1.0 |
| Reset position | Move the icons back to the default place below the minimap |

Changes apply at once and are saved.

## Usage

| Command | What it does |
|---|---|
| `/onauto` | Opens the OnAuto options |
| `/onauto lock` | Locks the position |
| `/onauto unlock` | Unlocks the position so you can drag the icons |
| `/onauto reset` | Moves the icons back to the default position |

Any other text after `/onauto` prints a short list of these commands. In combat, lock, unlock and reset are confirmed with a note that the change applies when combat ends.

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

All of these can be changed in the options panel. `scale` and `alpha` are kept within 0.5 to 2.0 and 0.2 to 1.0 when the panel loads. The `show...` settings take effect at once.

## Performance

OnAuto is designed to be cheap: no per-frame updates, no timers while idle, and nothing is created when nothing changed. Measured in game: about 86 KB of memory and 0 ms average CPU.

## Privacy

Settings are stored locally in your WoW account folder. OnAuto uses no libraries, plays no sound and makes no network connections. No data leaves your computer.

## Development

Contributor notes are in `CONTRIBUTING.md`.

### Building the zip

`scripts/package.sh` builds `.release/OnAuto-<version>.zip` with only the files listed in `OnAuto.toc` and `LICENSE`. The zip also includes `Media/` (the in-game icon). `art/` holds images for the project pages (the logo, the icon guide and the options screenshot) and is left out. The `.pkgmeta` file holds the same rules for the BigWigs packager.

## License

MIT. See `LICENSE`.
