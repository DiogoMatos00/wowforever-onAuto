# OnAutoProbe

A throwaway addon that prints movement events, hook calls and speed readings, so the OnAuto design can be checked against the live Forever client. It is not part of the OnAuto release.

## Install
1. Copy the `OnAutoProbe` folder (the one that holds `OnAutoProbe.toc`) into `World of Warcraft\_forever_\Interface\AddOns\`.
2. Start Forever (or `/reload`). If it shows as out of date, tick "Load out of date AddOns" on the character screen.
3. Chat should show `OnAutoProbe loaded` and `Interface: <n>`.

## Commands
- `/probe` lists the commands.
- `/probe speed` prints `GetUnitSpeed("player")` with `issecretvalue` and `canaccessvalue` for each value, plus `IsPlayerMoving()`, `IsMounted()`, `IsSwimming()` and `InCombatLockdown()`.
- `/probe watch` toggles a 0.5 s ticker that prints the same line while you move.
- `/probe perf` prints the profiler status, memory and the `RecentAverageTime` and `PeakTime` metrics.

Events and hook calls print on their own with a timestamp.

## Taint check
Run `/console taintLog 1`, play in combat (action bars, spellbook, talents), then look in `Logs\taint.log` for lines that name OnAutoProbe.

## Results
Fill in `RESULTS.md` as you go, then send it back.

## Remove
Delete the `OnAutoProbe` folder from `AddOns` when done.
