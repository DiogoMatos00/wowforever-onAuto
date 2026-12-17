# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Addon skeleton for WoW Forever (interface 16001): `.toc`, event handling and a strings table. (#2)
- Account-wide saved settings (`OnAuto_DB`) with defaults merged on each load and a schema version. (#2)
- `/onauto` command, which for now prints "OnAuto: options coming soon." (#2)
- Unit tests for the saved settings and the state handling. (#2)
- Icon display: an autopilot icon (follow, auto-run, or follow with a run badge, plus the leader's name) and a walk icon, side by side with no gaps and hidden when inactive. (#3)
- Hover tooltips for each icon. (#3)
- Lock and unlock: locked icons let clicks through; unlocked shows placeholders and can be dragged. The position is saved. (#3)
- Default position below the minimap, with reset, and `scale` and `alpha` applied from the saved settings. (#3)
- In combat, dragging is blocked and layout changes wait until combat ends. (#3)
