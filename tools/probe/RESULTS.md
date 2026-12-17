# OnAutoProbe results

Tested on 2026-12-17, Forever client, Interface 16001, Fedora + Lutris, OnAuto v1 loaded alongside the probe.

Fill in each blank. Paste the probe's chat lines where useful.

## C9: Interface number
- Interface printed at load: 16001 (`/dump select(4, GetBuildInfo())` also gives 16001). Matches the .toc.

## C1: auto-run
- Hook lines for the Toggle Autorun key: `hook ToggleAutoRun()` on each press. On the first press PLAYER_STARTED_MOVING fires just before the hook line. On the second press PLAYER_STOPPED_MOVING fires just before the hook line (about 0.15 s apart in the log). This is why OnAuto reads IsPlayerMoving() at the toggle (fix in #20).
- Hook lines for Num Lock: not tested
- Hook lines for the default mouse binding (if any): not tested
- Hook lines for gamepad auto-run: not tested
- While auto-running, does it stop, and which lines appear, for (not tested individually; the auto-run icon behaved correctly in normal play):
  - forward: not tested
  - back: not tested
  - strafe: not tested
  - jump: not tested
  - both mouse buttons: not tested
  - click-to-move: not tested
  - mount: not tested
  - die: not tested
  - taxi: not tested
  - loading screen: not tested

## C2: auto-run into a wall
- Does PLAYER_STOPPED_MOVING fire at a wall? not tested
- While stunned: not tested
- While rooted: not tested

## C3: follow
- `/follow` a party member, AUTOFOLLOW_BEGIN with their name? `/follow` works. The follow icon showed and hid correctly in play, so AUTOFOLLOW_BEGIN and AUTOFOLLOW_END fire.
- Does AUTOFOLLOW_END fire when you break follow by (individual break methods not tested):
  - moving: not tested
  - distance: not tested
  - leader takes a taxi: not tested
  - zone change: not tested
  - combat: not tested
- Note: while following, the probe prints many PLAYER_STARTED/STOPPED_MOVING lines whenever the leader stops and starts. This is the probe's own chat output, not an OnAuto cost.

## C4: after /reload
- While following: not tested
- While auto-running: not tested
- While walking: not tested

## C6: speed (current / run values for each)
- Walking: current=2.5, run=7
- Running on foot: current=7, run=7 (standing: current=0, run=7)
- Mounted: not tested
- Swimming: not tested. The swim value reported was 4.7222218513489 while not swimming.
- Moving backwards: not tested
- With a speed buff: not tested
- With a snare: not tested
- Does run speed stay normal while walk mode is on? yes (run stays 7)

## C7: hidden values (are the values secret?)
Out of combat in the open world, all GetUnitSpeed values are secret=false, access=true.
- In combat: not tested
- In a dungeon: not tested
- In a battleground: not tested

## C8: Run/Walk
- Does the ToggleRun line appear for `/`? Yes, `hook ToggleRun()` appears when pressing numpad `/` (the default Toggle Run/Walk key). The main-keyboard `/` opens chat.
- ... for the gamepad walk toggle? not tested
- Walk mode still on after /reload? not tested
- Walk mode still on after relog? not tested

## C5: Edit Mode
- EditMode.Enter line appears? yes (OnAuto's Edit Mode support works in game)
- EditMode.Exit line appears? yes (OnAuto's Edit Mode support works in game)

## Taint
- `Logs\taint.log` lines naming OnAutoProbe: not checked
- "Interface action failed because of an AddOn" seen? no

## 11: performance tooling (`/probe perf`)
- C_AddOnProfiler.IsEnabled(): true
- Do the memory calls return numbers? yes. OnAutoProbe 63.0 KB before /reload, 15.25 KB after. OnAuto 87.0 KB, 85.7 KB after /reload.
- Do the RecentAverageTime and PeakTime metrics return numbers? yes. OnAuto: RecentAverageTime 0 ms, PeakTime 28.24 ms. OnAutoProbe: RecentAverageTime 0, PeakTime 0.2272 ms. Both PeakTime values were the same before and after /reload, so PeakTime is not reset by /reload. OnAuto's peak is a one-time cost at login/load, not during play.
- Any `missing:` lines: none
