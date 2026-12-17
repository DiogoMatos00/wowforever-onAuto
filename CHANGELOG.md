# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.0.1] - 2026-12-17

### Removed

- The run badge on the follow icon. Following and auto-run never overlap in game (starting one stops the other), so it could never show. (#33)

## [1.0.0] - 2026-12-17

### Added

- Logo, shown next to OnAuto in the in-game AddOns list. (#25)
- MIT license. (#23)
- Player-only packaging: `scripts/package.sh` builds the release zip with only the files the .toc lists and the license, and `.pkgmeta` holds the same rules for the BigWigs packager. (#23)
- Addon skeleton for WoW Forever (interface 16001): `.toc`, event handling and a strings table. (#2)
- Account-wide saved settings (`OnAuto_DB`) with defaults merged on each load and a schema version. (#2)
- `/onauto` command. (#2)
- Unit tests for the saved settings and the state handling. (#2)
- Icon display: an autopilot icon (follow, auto-run, or follow with a run badge, plus the leader's name) and a walk icon, side by side with no gaps and hidden when inactive. (#3)
- Hover tooltips for each icon. (#3)
- Lock and unlock: locked icons let clicks through; unlocked shows placeholders and can be dragged. The position is saved. (#3)
- Default position below the minimap, with reset, and `scale` and `alpha` applied from the saved settings. (#3)
- In combat, dragging is blocked and layout changes wait until combat ends. (#3)
- Options panel: an "OnAuto" category in the game's Settings with checkboxes for the auto-run, follow, leader name and walk indicators and for locking the position, sliders for scale (0.5 to 2.0) and opacity (0.2 to 1.0), and a Reset position button. (#4)
- `/onauto` opens the options panel; `/onauto lock`, `unlock` and `reset` change the position settings. In combat the confirmation says the change applies when combat ends. (#4)
- Right-clicking an unlocked icon opens the options panel. (#4)
- Follow indicator: the follow icon and the leader's name show while you follow a player, and turning "Show follow indicator" off stops it at once. (#5)
- The follow icon clears when follow ends, on loading screens, on death and on loss of control. A hidden leader name is ignored. After login or `/reload` it shows nothing until the next follow starts. (#5)
- Auto-run indicator: the run icon shows while auto-run is on. The state is inferred from the auto-run and movement keys (forward or backward cancels it, strafing and jumping keep it), and turning "Show auto-run indicator" off stops it. (#6)
- The auto-run icon clears when the character stops moving, on loading screens, on death and on loss of control. After login or `/reload` it stays hidden until the next auto-run key press. Running into an obstacle may leave it on. (#6)
- With follow and auto-run both on, the follow icon shows a small run badge. (#6)
- Walk mode indicator: the walk icon shows in the second slot while walk mode is on. It is inferred by comparing current speed with full run, swim or flight speed (walking at 45% or less, running at 85% or more, in between keeps the last state). (#7)
- Walk checks run once when you start moving and then twice a second while moving, out of combat only; nothing runs while standing still or in combat. The Run/Walk key flips a known state at once, and hidden speed values keep the last state. (#7)
- Turning "Show walk mode indicator" off stops the walk check. After login or `/reload` the icon stays hidden until the first check. Strong slows (55% or more) can read as walking. (#7)
- Edit Mode support: while the game's Edit Mode is open, the icons act as unlocked (placeholders, dragging, right-click) without changing the saved lock setting. Closing Edit Mode ends any drag, saves the position and restores the saved lock. (#8)
- If combat starts while Edit Mode is open, the change applies when combat ends. If the Edit Mode notifications are not available, nothing changes and `/onauto unlock` still works. (#8)
- `/onauto lock` while Edit Mode is open saves the setting, but the icons stay movable until Edit Mode closes. (#8)
- Integration tests covering the addon as a whole. (#8)

### Fixed

- Auto-run icon stayed on after pressing the auto-run key a second time. The key now turns the icon off when it is on, and turns it on only if your character is moving right after the press; if that cannot be read, the icon stays off. (#20)

[1.0.1]: https://github.com/DiogoMatos00/wowforever-onAuto/releases/tag/v1.0.1
[1.0.0]: https://github.com/DiogoMatos00/wowforever-onAuto/releases/tag/v1.0.0
