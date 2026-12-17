# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Addon skeleton for WoW Forever (interface 16001): `.toc`, event handling and a strings table. (#2)
- Account-wide saved settings (`OnAuto_DB`) with defaults merged on each load and a schema version. (#2)
- `/onauto` command, which for now prints "OnAuto: options coming soon." (#2)
- Unit tests for the saved settings and the state handling. (#2)
